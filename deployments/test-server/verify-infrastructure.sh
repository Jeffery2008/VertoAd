#!/bin/sh

set -eu

cd "$(dirname "$0")"

compose() {
    docker-compose --env-file .env -f compose.infrastructure.yml "$@"
}

mysql_container="$(compose ps -q mysql)"
redis_container="$(compose ps -q redis)"

if [ -z "$mysql_container" ] || [ -z "$redis_container" ]; then
    echo "Infrastructure containers are not running." >&2
    exit 1
fi

attempt=0
while :; do
    mysql_health="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$mysql_container")"
    redis_health="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$redis_container")"

    if [ "$mysql_health" = "healthy" ] && [ "$redis_health" = "healthy" ]; then
        break
    fi

    attempt=$((attempt + 1))
    if [ "$attempt" -ge 60 ]; then
        printf 'mysql_health=%s redis_health=%s\n' "$mysql_health" "$redis_health" >&2
        compose ps >&2
        exit 1
    fi

    sleep 2
done

printf 'mysql_health=%s redis_health=%s\n' "$mysql_health" "$redis_health"
compose ps

compose exec -T mysql sh -ec '
    MYSQL_PWD="$MYSQL_PASSWORD" mysql \
        --protocol=tcp \
        --host=127.0.0.1 \
        --user=vertoad_test \
        --database=vertoad_test \
        --batch \
        --skip-column-names <<"SQL"
SELECT CONCAT("mysql_version=", VERSION());
CREATE TABLE IF NOT EXISTS readiness_probe (
    id INT PRIMARY KEY,
    checked_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
INSERT INTO readiness_probe (id) VALUES (1)
    ON DUPLICATE KEY UPDATE checked_at = CURRENT_TIMESTAMP;
SELECT CONCAT("mysql_roundtrip=", COUNT(*)) FROM readiness_probe WHERE id = 1;
DROP TABLE readiness_probe;
SQL
'

compose exec -T redis sh -ec '
    printf "redis_version="
    REDISCLI_AUTH="$REDIS_PASSWORD" redis-cli --raw INFO server \
        | sed -n "s/^redis_version://p" \
        | tr -d "\r"

    key="vertoad:readiness:$(date +%s):$$"
    REDISCLI_AUTH="$REDIS_PASSWORD" redis-cli --raw SET "$key" ready EX 30 \
        | grep -qx OK
    test "$(REDISCLI_AUTH="$REDIS_PASSWORD" redis-cli --raw GET "$key")" = ready
    ttl="$(REDISCLI_AUTH="$REDIS_PASSWORD" redis-cli --raw TTL "$key")"
    test "$ttl" -gt 0 && test "$ttl" -le 30
    REDISCLI_AUTH="$REDIS_PASSWORD" redis-cli --raw DEL "$key" >/dev/null
    printf "redis_roundtrip=ok ttl=%s\n" "$ttl"

    for command_spec in "FLUSHALL" "FLUSHDB" "CONFIG GET maxmemory"; do
        set -- $command_spec
        result="$(REDISCLI_AUTH="$REDIS_PASSWORD" redis-cli --raw ACL DRYRUN default "$@" 2>&1 || true)"
        printf "%s" "$result" | grep -qi "no permissions"
        command_name="$(printf "%s" "$1" | tr "A-Z" "a-z")"
        printf "acl_%s=denied\n" "$command_name"
    done

    redis_uid="$(id -u redis)"
    process_uid="$(awk "/^Uid:/{print \$2}" /proc/1/status)"
    test "$process_uid" = "$redis_uid"
    printf "redis_process_uid=%s user=redis\n" "$process_uid"
'

echo "loopback_bindings:"
ss -lnt | awk '$4 ~ /^127[.]0[.]0[.]1:(13306|16379)$/ {print $4}' | sort

loopback_count="$(ss -lnt | awk '$4 ~ /^127[.]0[.]0[.]1:(13306|16379)$/ {count++} END {print count+0}')"
public_count="$(ss -lnt | awk '$4 ~ /:(13306|16379)$/ && $4 !~ /^127[.]0[.]0[.]1:/ {count++} END {print count+0}')"

test "$loopback_count" -eq 2
test "$public_count" -eq 0
echo "public_bindings=0"
