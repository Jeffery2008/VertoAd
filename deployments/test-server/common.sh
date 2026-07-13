#!/usr/bin/env bash

set -Eeuo pipefail

if [[ "${VERTOAD_TEST_SERVER_COMMON_LOADED:-0}" == "1" ]]; then
    return 0
fi
readonly VERTOAD_TEST_SERVER_COMMON_LOADED=1

die() {
    printf 'error: %s\n' "$1" >&2
    exit 1
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "required command is unavailable: $1"
}

assert_absolute_path() {
    local path="$1"
    [[ "$path" == /* ]] || die 'paths must be absolute on the Linux test server'
    [[ "$path" != *$'\n'* && "$path" != *$'\r'* ]] || die 'paths must not contain newlines'
}

assert_port() {
    local port="$1"
    [[ "$port" =~ ^[0-9]+$ ]] || die 'HTTP port must be numeric'
    (( port >= 1024 && port <= 65535 )) || die 'HTTP port must be between 1024 and 65535'
}

assert_project_name() {
    local project_name="$1"
    [[ "$project_name" =~ ^[a-z0-9][a-z0-9_-]{0,62}$ ]] \
        || die 'Compose project name must contain only lowercase letters, numbers, underscores, or hyphens'
}

checkout_root() {
    local script_dir="$1"
    git -C "$script_dir/../.." rev-parse --show-toplevel 2>/dev/null \
        || die 'the deployment scripts must be run from a Git checkout'
}

canonical_existing_path() {
    realpath "$1" 2>/dev/null || die "path does not exist: $1"
}

canonical_path() {
    realpath -m "$1" 2>/dev/null || die "unable to resolve path: $1"
}

assert_outside_checkout() {
    local candidate="$1"
    local checkout="$2"
    case "$candidate/" in
        "$checkout/"*) die 'runtime paths must be outside the Git checkout' ;;
    esac
}

assert_secret_env_file() {
    local env_file="$1"
    local checkout="$2"

    assert_absolute_path "$env_file"
    [[ "$(basename -- "$env_file")" == 'vertoad.env' ]] \
        || die 'the runtime environment file must be named vertoad.env'
    [[ -f "$env_file" ]] || die 'the runtime environment file does not exist'
    [[ ! -L "$env_file" ]] || die 'the runtime environment file must not be a symlink'
    [[ "$(stat -c '%a' "$env_file")" == '640' ]] || die 'the runtime environment file must have mode 0640'
    [[ "$(stat -c '%u:%g' "$env_file")" == '0:33' ]] || die 'the runtime environment file must be owned by root:www-data'
    local resolved
    resolved="$(canonical_existing_path "$env_file")"
    assert_outside_checkout "$resolved" "$checkout"
}

assert_secret_env_directory() {
    local env_file="$1"
    local checkout="$2"
    local directory unexpected_entry

    assert_absolute_path "$env_file"
    directory="$(dirname -- "$env_file")"
    [[ -d "$directory" ]] || die 'the runtime environment directory does not exist'
    [[ ! -L "$directory" ]] || die 'the runtime environment directory must not be a symlink'
    [[ "$(stat -c '%a' "$directory")" == '770' ]] || die 'the runtime environment directory must have mode 0770'
    [[ "$(stat -c '%u:%g' "$directory")" == '0:33' ]] || die 'the runtime environment directory must be owned by root:www-data'
    unexpected_entry="$(find "$directory" -mindepth 1 -maxdepth 1 ! -name 'vertoad.env' -print -quit)"
    [[ -z "$unexpected_entry" ]] \
        || die 'the runtime environment directory must contain only vertoad.env'
    local resolved
    resolved="$(canonical_existing_path "$directory")"
    assert_outside_checkout "$resolved" "$checkout"
}

ensure_storage_dir() {
    local storage_dir="$1"
    local checkout="$2"

    assert_absolute_path "$storage_dir"
    if [[ -e "$storage_dir" && -L "$storage_dir" ]]; then
        die 'the runtime storage directory must not be a symlink'
    fi
    install -d -o root -g 33 -m 0770 "$storage_dir"
    local resolved
    resolved="$(canonical_existing_path "$storage_dir")"
    assert_outside_checkout "$resolved" "$checkout"
    [[ "$(stat -c '%a' "$resolved")" == '770' ]] \
        || die 'the runtime storage directory must have mode 0770'
    [[ "$(stat -c '%u:%g' "$resolved")" == '0:33' ]] \
        || die 'the runtime storage directory must be owned by root:www-data'
}

immutable_image_ref_kind() {
    local image_ref="$1"
    local repository_component='[a-z0-9]+(([._]|__|-+)[a-z0-9]+)*'
    local tag='[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}'
    local digest='sha256:[0-9a-f]{64}'

    if [[ "$image_ref" =~ ^${digest}$ ]]; then
        printf 'local-image-id\n'
        return 0
    fi

    if [[ "$image_ref" =~ ^${repository_component}(/${repository_component})*(:${tag})?@${digest}$ ]]; then
        printf 'registry-digest\n'
        return 0
    fi

    if [[ "$image_ref" =~ ^${repository_component}:([0-9]{1,5})/${repository_component}(/${repository_component})*(:${tag})?@${digest}$ ]]; then
        local registry_authority="${image_ref%%/*}"
        local registry_port="${registry_authority##*:}"
        (( 10#$registry_port >= 1 && 10#$registry_port <= 65535 )) || return 1
        printf 'registry-digest\n'
        return 0
    fi

    return 1
}

assert_local_image_id_exists() {
    local image_id="$1"
    local inspected_id

    require_command docker
    inspected_id="$(docker image inspect --format '{{.Id}}' "$image_id" 2>/dev/null)" \
        || die "local IMAGE_REF does not exist: $image_id"
    [[ "$inspected_id" == "$image_id" ]] \
        || die 'Docker resolved the local IMAGE_REF to a different image ID'
}

assert_immutable_image_ref() {
    local image_ref="$1"
    local image_kind

    [[ -n "$image_ref" ]] || die 'IMAGE_REF is required'
    [[ "$image_ref" != *$'\n'* && "$image_ref" != *$'\r'* ]] || die 'IMAGE_REF must not contain newlines'
    image_kind="$(immutable_image_ref_kind "$image_ref")" \
        || die 'IMAGE_REF must be a registry digest (repository@sha256:<64 lowercase hex>) or an existing local image ID (sha256:<64 lowercase hex>)'

    if [[ "$image_kind" == 'local-image-id' ]]; then
        assert_local_image_id_exists "$image_ref"
    fi
}

immutable_image_digest_hex() {
    local image_ref="$1"
    local image_kind

    image_kind="$(immutable_image_ref_kind "$image_ref")" \
        || die 'cannot extract a digest from an invalid immutable image reference'
    case "$image_kind" in
        local-image-id) printf '%s\n' "${image_ref#sha256:}" ;;
        registry-digest) printf '%s\n' "${image_ref##*@sha256:}" ;;
        *) die 'unsupported immutable image reference kind' ;;
    esac
}

select_compose() {
    if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
        COMPOSE_BIN=(docker compose)
        return 0
    fi
    if command -v docker-compose >/dev/null 2>&1; then
        COMPOSE_BIN=(docker-compose)
        return 0
    fi
    die 'Docker Compose v2 or docker-compose is required'
}

compose() {
    "${COMPOSE_BIN[@]}" "$@"
}

ensure_compose_image_available() {
    local image_ref="$1"
    local compose_env="$2"
    local compose_file="$3"
    local service="$4"
    local image_kind

    assert_immutable_image_ref "$image_ref"
    image_kind="$(immutable_image_ref_kind "$image_ref")"
    case "$image_kind" in
        registry-digest)
            compose --env-file "$compose_env" -f "$compose_file" pull --quiet "$service"
            ;;
        local-image-id)
            # A raw image ID has no registry repository and cannot be pulled.
            ;;
        *)
            die 'unsupported immutable image reference kind'
            ;;
    esac
}

assert_runtime_image() {
    local image_ref="$1"
    local runtime_php runtime_apache runtime_port config_environment secret_scan_status

    assert_immutable_image_ref "$image_ref"
    config_environment="$(docker image inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$image_ref")" \
        || die "unable to inspect runtime image: $image_ref"
    if printf '%s\n' "$config_environment" | grep -Eiq '(PASSWORD|SECRET|TOKEN|PRIVATE_KEY|ACCESS_KEY)='; then
        die 'the runtime image contains a credential-like environment variable'
    fi

    runtime_php="$(docker image inspect --format '{{index .Config.Labels "org.vertoad.runtime.php"}}' "$image_ref")"
    runtime_apache="$(docker image inspect --format '{{index .Config.Labels "org.vertoad.runtime.apache"}}' "$image_ref")"
    runtime_port="$(docker image inspect --format '{{index .Config.Labels "org.vertoad.runtime.http-port"}}' "$image_ref")"
    [[ "$runtime_php" == '8.4.22' ]] || die 'the runtime image PHP label is not 8.4.22'
    [[ "$runtime_apache" == '2.4' ]] || die 'the runtime image Apache label is not 2.4'
    [[ "$runtime_port" == '18080' ]] || die 'the runtime image HTTP port label is not 18080'

    docker run --rm --network none --read-only \
        --tmpfs /tmp:rw,noexec,nosuid,nodev \
        "$image_ref" \
        php -d opcache.enable_cli=1 -r '
            $required = ["bcmath", "curl", "exif", "gd", "intl", "mbstring", "pdo_mysql", "sockets", "zip", "Zend OPcache"];
            foreach ($required as $extension) {
                if (!extension_loaded($extension)) {
                    fwrite(STDERR, "missing:" . $extension . PHP_EOL);
                    exit(1);
                }
            }
            exit(PHP_VERSION === "8.4.22" ? 0 : 1);
        ' >/dev/null
    docker run --rm --network none --read-only \
        --tmpfs /tmp:rw,noexec,nosuid,nodev \
        "$image_ref" apache2ctl -t >/dev/null
    docker run --rm --network none --read-only \
        --tmpfs /tmp:rw,noexec,nosuid,nodev \
        "$image_ref" sh -c '! command -v composer >/dev/null 2>&1'
    secret_scan_status=0
    docker run --rm --network none --read-only \
        --tmpfs /tmp:rw,noexec,nosuid,nodev \
        "$image_ref" sh -c 'find /var/www/html -xdev \( -name ".env" -o -name ".env.*" -o -name "*.pem" -o -name "*.key" \) -print -quit | grep -q .' \
        || secret_scan_status=$?
    case "$secret_scan_status" in
        0) die 'the runtime image contains a secret-like file' ;;
        1) ;;
        *) die 'unable to scan the runtime image for secret-like files' ;;
    esac
}

write_compose_env() {
    local destination="$1"
    local image_ref="$2"
    local env_path="$3"
    local storage_path="$4"
    local project_name="$5"

    for value in "$destination" "$image_ref" "$env_path" "$storage_path" "$project_name"; do
        [[ "$value" != *$'\n'* && "$value" != *$'\r'* ]] || die 'deployment values must not contain newlines'
    done
    [[ "$(basename -- "$env_path")" == 'vertoad.env' ]] \
        || die 'the runtime environment file must be named vertoad.env'
    assert_project_name "$project_name"

    local temporary
    temporary="$(mktemp "${TMPDIR:-/tmp}/vertoad-compose-env.XXXXXX")"
    chmod 0600 "$temporary"
    printf '%s\n' \
        "IMAGE_REF=$image_ref" \
        "VERTOAD_ENV_PATH=$env_path" \
        "VERTOAD_ENV_DIR=$(dirname -- "$env_path")" \
        "VERTOAD_STORAGE_PATH=$storage_path" \
        "COMPOSE_PROJECT_NAME=$project_name" >"$temporary"
    install -D -m 0600 "$temporary" "$destination"
    rm -f "$temporary"
}

wait_for_compose_health() {
    local compose_file="$1"
    local compose_env="$2"
    local service="$3"
    local attempts="${4:-60}"

    local container_id status attempt
    for ((attempt = 1; attempt <= attempts; attempt++)); do
        container_id="$(compose --env-file "$compose_env" -f "$compose_file" ps -q "$service" 2>/dev/null || true)"
        if [[ -n "$container_id" ]]; then
            status="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$container_id" 2>/dev/null || true)"
            case "$status" in
                healthy) return 0 ;;
                unhealthy|dead) return 1 ;;
            esac
        fi
        sleep 2
    done
    return 1
}
