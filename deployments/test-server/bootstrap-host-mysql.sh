#!/usr/bin/env bash

set -Eeuo pipefail

runtime_dir="${VERTOAD_RUNTIME_DIR:-/opt/vertoad-runtime}"
database_name="${VERTOAD_DB_NAME:-vertoad_staging}"
database_user="${VERTOAD_DB_USER:-vertoad_app}"
runtime_env="${runtime_dir}/mysql.env"

die() {
    printf 'error: %s\n' "$1" >&2
    exit 1
}

if [[ -f /etc/my.cnf ]]; then
    mysql_security_config="/etc/my.cnf"
elif [[ -d /etc/mysql/mysql.conf.d ]]; then
    mysql_security_config="/etc/mysql/mysql.conf.d/90-vertoad-security.cnf"
elif [[ -d /etc/mysql/conf.d ]]; then
    mysql_security_config="/etc/mysql/conf.d/90-vertoad-security.cnf"
else
    die 'could not find a MySQL configuration file or include directory'
fi

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "required command is unavailable: $1"
}

read_env_value() {
    local key="$1"
    local file="$2"
    awk -F= -v key="$key" '$1 == key { sub(/^[^=]*=/, ""); print; found = 1 } END { if (!found) exit 1 }' "$file"
}

[[ "${EUID}" -eq 0 ]] || die 'run this script as root'
[[ "$database_name" =~ ^[a-z][a-z0-9_]{0,63}$ ]] || die 'VERTOAD_DB_NAME must be a safe lowercase MySQL identifier'
[[ "$database_user" =~ ^[a-z][a-z0-9_]{0,31}$ ]] || die 'VERTOAD_DB_USER must be a safe lowercase MySQL account name'

for command_name in awk install mysql openssl systemctl; do
    require_command "$command_name"
done

install -d -m 0700 "$runtime_dir"

if [[ -f "$runtime_env" ]]; then
    [[ "$(stat -c '%a' "$runtime_env")" == '600' ]] || die "$runtime_env must have mode 0600"
    existing_database="$(read_env_value DB_DATABASE "$runtime_env")" || die "$runtime_env is missing DB_DATABASE"
    existing_user="$(read_env_value DB_USERNAME "$runtime_env")" || die "$runtime_env is missing DB_USERNAME"
    app_password="$(read_env_value DB_PASSWORD "$runtime_env")" || die "$runtime_env is missing DB_PASSWORD"
    [[ "$existing_database" == "$database_name" ]] || die "$runtime_env belongs to a different database"
    [[ "$existing_user" == "$database_user" ]] || die "$runtime_env belongs to a different database user"
    [[ "$app_password" =~ ^[0-9a-f]{64}$ ]] || die "$runtime_env contains an invalid application password"
else
    app_password="$(openssl rand -hex 32)"
fi

root_option_file="$(mktemp)"
app_option_file="$(mktemp)"
tty_echo_disabled=0
restore_terminal() {
    if [[ "$tty_echo_disabled" -eq 1 && -r /dev/tty ]]; then
        stty echo </dev/tty || true
        tty_echo_disabled=0
    fi
}
cleanup() {
    restore_terminal
    rm -f "$root_option_file" "$app_option_file"
    unset mysql_root_password app_password
}
trap cleanup EXIT
chmod 0600 "$root_option_file" "$app_option_file"

if [[ -n "${MYSQL_ROOT_PASSWORD_FILE:-}" ]]; then
    [[ -f "$MYSQL_ROOT_PASSWORD_FILE" ]] || die 'MYSQL_ROOT_PASSWORD_FILE must name a regular file'
    [[ "$(stat -c '%a' "$MYSQL_ROOT_PASSWORD_FILE")" == '600' ]] \
        || die 'MYSQL_ROOT_PASSWORD_FILE must have mode 0600'
    mysql_root_password="$(<"$MYSQL_ROOT_PASSWORD_FILE")"
elif [[ -t 0 && -r /dev/tty ]]; then
    printf 'MySQL root password: ' >/dev/tty
    stty -echo </dev/tty
    tty_echo_disabled=1
    IFS= read -r mysql_root_password </dev/tty
    stty echo </dev/tty
    tty_echo_disabled=0
    printf '\n' >/dev/tty
else
    IFS= read -r mysql_root_password
fi
mysql_root_password="${mysql_root_password%$'\r'}"
[[ -n "$mysql_root_password" ]] || die 'MySQL root password must not be empty'
printf '[client]\nuser=root\npassword=%s\nprotocol=socket\n' "$mysql_root_password" >"$root_option_file"
unset mysql_root_password

mysql_version="$(mysql --defaults-extra-file="$root_option_file" --batch --skip-column-names -e 'SELECT VERSION()')"
[[ "$mysql_version" == 8.4.* ]] || die "expected MySQL 8.4, found $mysql_version"

mysql --defaults-extra-file="$root_option_file" <<SQL
CREATE DATABASE IF NOT EXISTS \`${database_name}\`
    CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${database_user}'@'localhost'
    IDENTIFIED WITH caching_sha2_password BY '${app_password}';
ALTER USER '${database_user}'@'localhost'
    IDENTIFIED WITH caching_sha2_password BY '${app_password}';
GRANT ALL PRIVILEGES ON \`${database_name}\`.* TO '${database_user}'@'localhost';
FLUSH PRIVILEGES;
SQL

runtime_env_tmp="$(mktemp "${runtime_dir}/mysql.env.XXXXXX")"
chmod 0600 "$runtime_env_tmp"
printf '%s\n' \
    'DB_DRIVER=pdo_mysql' \
    'DB_HOST=127.0.0.1' \
    'DB_PORT=3306' \
    "DB_DATABASE=${database_name}" \
    "DB_USERNAME=${database_user}" \
    "DB_PASSWORD=${app_password}" \
    'DB_CHARSET=utf8mb4' >"$runtime_env_tmp"
mv -f "$runtime_env_tmp" "$runtime_env"
chmod 0600 "$runtime_env"

if [[ "$mysql_security_config" == '/etc/my.cnf' ]]; then
    mysql_config_tmp="$(mktemp /etc/my.cnf.vertoad.XXXXXX)"
    awk '
        /# BEGIN VERTOAD SECURITY MANAGED BLOCK$/ { skip = 1; next }
        /# END VERTOAD SECURITY MANAGED BLOCK$/ { skip = 0; next }
        !skip { print }
    ' /etc/my.cnf >"$mysql_config_tmp"
    printf '%s\n' \
        '' \
        '# BEGIN VERTOAD SECURITY MANAGED BLOCK' \
        '[mysqld]' \
        'bind-address = 127.0.0.1' \
        'mysqlx-bind-address = 127.0.0.1' \
        'local-infile = 0' \
        'log-bin-trust-function-creators = 1' \
        'symbolic-links = 0' \
        '# END VERTOAD SECURITY MANAGED BLOCK' >>"$mysql_config_tmp"
    chmod 0644 "$mysql_config_tmp"
    mv -f "$mysql_config_tmp" /etc/my.cnf
else
    install -m 0644 /dev/stdin "$mysql_security_config" <<'CONFIG'
[mysqld]
bind-address = 127.0.0.1
mysqlx-bind-address = 127.0.0.1
local-infile = 0
log-bin-trust-function-creators = 1
symbolic-links = 0
CONFIG
fi

systemctl restart mysql
systemctl is-active --quiet mysql || die 'MySQL did not become active after restart'

printf '[client]\nuser=%s\npassword=%s\nhost=127.0.0.1\nport=3306\nprotocol=tcp\ndatabase=%s\n' \
    "$database_user" "$app_password" "$database_name" >"$app_option_file"
mysql --defaults-extra-file="$app_option_file" --batch --skip-column-names -e \
    'SELECT IF(VERSION() LIKE "8.4.%", "mysql-8.4-ready", "unexpected-version")'

if command -v ss >/dev/null 2>&1; then
    listeners="$(ss -H -lnt 'sport = :3306 or sport = :33060')"
    [[ -n "$listeners" ]] || die 'MySQL listeners were not found after restart'
    if grep -Eq '(^|[[:space:]])(\*|0\.0\.0\.0|\[::\]):(3306|33060)([[:space:]]|$)' <<<"$listeners"; then
        die 'MySQL still has a wildcard listener'
    fi
fi

printf 'MySQL %s is ready for database %s; credentials are stored in %s (mode 0600).\n' \
    "$mysql_version" "$database_name" "$runtime_env"
