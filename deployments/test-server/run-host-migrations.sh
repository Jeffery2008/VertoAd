#!/usr/bin/env bash

set -Eeuo pipefail

runtime_dir="${VERTOAD_RUNTIME_DIR:-/opt/vertoad-runtime}"
archive="${VERTOAD_MIGRATION_ARCHIVE:-/opt/vertoad-migration-host.tar.gz}"
database_name="${VERTOAD_DB_NAME:-vertoad_staging}"
reset_database=0
remove_archive=0
ignore_php_platform=0

usage() {
    cat <<'USAGE'
Usage: run-host-migrations.sh [options]

Options:
  --reset-database  Drop all tables/views in the configured database first.
  --remove-archive  Remove the migration archive after the run.
  --ignore-php-platform
                    Allow the test host's PHP patch version to differ from composer.json.
  --help             Show this help.

The database credentials are read only from ${VERTOAD_RUNTIME_DIR}/mysql.env.
USAGE
}

for argument in "$@"; do
    case "$argument" in
        --reset-database) reset_database=1 ;;
        --remove-archive) remove_archive=1 ;;
        --ignore-php-platform) ignore_php_platform=1 ;;
        --help) usage; exit 0 ;;
        *) printf 'error: unknown option: %s\n' "$argument" >&2; usage >&2; exit 2 ;;
    esac
done

die() {
    printf 'error: %s\n' "$1" >&2
    exit 1
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "required command is unavailable: $1"
}

for command_name in awk composer date find mktemp mysql php rm sha256sum stat tar timeout tr wc; do
    require_command "$command_name"
done

[[ -f "$archive" ]] || die "migration archive does not exist: $archive"
[[ -f "$runtime_dir/mysql.env" ]] || die "runtime database environment does not exist: $runtime_dir/mysql.env"
[[ "$(stat -c '%a' "$runtime_dir/mysql.env")" == "600" ]] || die 'runtime database environment must have mode 0600'
[[ "$database_name" =~ ^[a-z][a-z0-9_]{0,63}$ ]] || die 'VERTOAD_DB_NAME must be a safe lowercase MySQL identifier'

set -a
. "$runtime_dir/mysql.env"
set +a

: "${DB_HOST:?mysql.env is missing DB_HOST}"
: "${DB_PORT:?mysql.env is missing DB_PORT}"
: "${DB_DATABASE:?mysql.env is missing DB_DATABASE}"
: "${DB_USERNAME:?mysql.env is missing DB_USERNAME}"
: "${DB_PASSWORD:?mysql.env is missing DB_PASSWORD}"
[[ "$DB_DATABASE" == "$database_name" ]] || die 'database name does not match mysql.env'
[[ "$DB_USERNAME" =~ ^[a-z][a-z0-9_]{0,31}$ ]] || die 'DB_USERNAME is not a safe MySQL account name'

mysql_exec() {
    MYSQL_PWD="$DB_PASSWORD" mysql \
        --protocol=tcp \
        --host="$DB_HOST" \
        --port="$DB_PORT" \
        --user="$DB_USERNAME" \
        --database="$DB_DATABASE" \
        --batch --skip-column-names "$@"
}

mysql_version="$(mysql_exec -e 'SELECT VERSION()')"
[[ "$mysql_version" == 8.4.* ]] || die "expected MySQL 8.4, found $mysql_version"
mysql_exec -e 'SELECT 1' >/dev/null || die 'database connection failed'

run_dir="$(mktemp -d /tmp/vertoad-host-migration.XXXXXX)"
cleanup() {
    rm -rf "$run_dir"
    if [[ "$remove_archive" -eq 1 ]]; then
        rm -f "$archive"
    fi
}
trap cleanup EXIT

archive_sha="$(sha256sum "$archive" | awk '{print $1}')"
tar -xzf "$archive" -C "$run_dir"
cd "$run_dir"

export VERTOAD_ENV_FILE="$runtime_dir/mysql.env"
export APP_ENV="staging"
export PHINX_ENVIRONMENT="production"

composer_args=(install --no-dev --no-interaction --prefer-dist --no-progress)
if [[ "$ignore_php_platform" -eq 1 ]]; then
    composer_args+=(--ignore-platform-req=php)
fi
COMPOSER_ALLOW_SUPERUSER=1 timeout 600 composer "${composer_args[@]}"

if [[ "$reset_database" -eq 1 ]]; then
    while IFS=$'\t' read -r object_type object_name; do
        [[ -n "$object_name" ]] || continue
        [[ "$object_name" =~ ^[A-Za-z0-9_]+$ ]] || die 'unsafe database object name'
        if [[ "$object_type" == "VIEW" ]]; then
            mysql_exec -e "DROP VIEW IF EXISTS $object_name"
        else
            mysql_exec -e "SET FOREIGN_KEY_CHECKS=0; DROP TABLE IF EXISTS $object_name"
        fi
    done < <(mysql_exec -e "SELECT TABLE_TYPE, TABLE_NAME FROM information_schema.tables WHERE table_schema = DATABASE() ORDER BY TABLE_NAME")
fi

timeout 900 php vendor/bin/phinx migrate --environment=production --configuration=phinx.php

expected_migrations="$(find db/migrations -maxdepth 1 -type f -name '*.php' -printf '%f\n' | wc -l | tr -d ' ')"
migration_count="$(mysql_exec -e 'SELECT COUNT(*) FROM phinxlog')"
webhook_trigger_count="$(mysql_exec -e "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME LIKE 'trg_webhook_%'")"
[[ "$migration_count" == "$expected_migrations" ]] || die "migration count mismatch: expected $expected_migrations, found $migration_count"
[[ "$webhook_trigger_count" == "7" ]] || die "webhook trigger count mismatch: expected 7, found $webhook_trigger_count"

probe_id="host-migration-probe-$(date +%s%N)"
probe="$(mysql_exec -e "
START TRANSACTION;
INSERT INTO webhook_outbox_events (
  event_id, organization_id, event_type, api_version, aggregate_type, aggregate_id,
  data_json, request_id, occurred_at, status, attempt_count, available_at, created_at
) VALUES (
  '$probe_id', 0, 'probe', 'test', 'probe', 'migration',
  JSON_OBJECT(), NULL, UTC_TIMESTAMP(6), 'pending', 0, UTC_TIMESTAMP(6), UTC_TIMESTAMP(6)
);
SELECT COUNT(*) FROM webhook_outbox_events WHERE event_id = '$probe_id';
ROLLBACK;
SELECT COUNT(*) FROM webhook_outbox_events WHERE event_id = '$probe_id';
")"
mapfile -t probe_values <<< "$probe"
[[ "${probe_values[0]:-}" == "1" && "${probe_values[1]:-}" == "0" ]] || die 'transaction rollback probe failed'

printf 'host-migrations-ok mysql=%s migrations=%s triggers=%s archive_sha256=%s\n' \
    "$mysql_version" "$migration_count" "$webhook_trigger_count" "$archive_sha"
