#!/usr/bin/env bash

set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(git -C "$script_dir/../.." rev-parse --show-toplevel)"

source "$script_dir/common.sh"

compose_file="$script_dir/compose.staging.yml"
installer_compose_file="$script_dir/compose.installer.yml"
image_ref="${IMAGE_REF:-}"
env_path="${VERTOAD_ENV_PATH:-}"
storage_path="${VERTOAD_STORAGE_PATH:-/opt/vertoad-runtime/storage}"
runtime_root="${VERTOAD_RUNTIME_ROOT:-/opt/vertoad-deploy-state}"
project_name="${COMPOSE_PROJECT_NAME:-vertoad-staging}"
health_port="${VERTOAD_HTTP_PORT:-18080}"
attempts="${VERTOAD_INSTALLER_ATTEMPTS:-60}"
state_dir=""
state_file=""
lock_file=""
compose_env=""
action="${1:-}"

usage() {
    cat <<'USAGE'
Usage: bootstrap-installer.sh ACTION [options]

Actions:
  start       Start the protected installer with a writable secret directory.
  finalize    Verify the completed installation and switch to read-only deploy.
  stop        Stop an unfinished installer without changing the database.

Options for start:
  --image IMAGE_REF       Immutable local image ID or registry digest.
  --env-file PATH         External runtime environment file.
  --storage-dir PATH      Persistent application storage directory.
  --runtime-dir PATH      External deployment state directory.
  --project NAME          Docker Compose project name.

The writable mount is limited to the external secret directory and is removed
by finalize before the normal read-only deployment is started. No secret value
is printed by this script.
USAGE
}

if [[ "$action" == "" || "$action" == "--help" || "$action" == "-h" ]]; then
    usage
    [[ "$action" != "" ]] && exit 0
    exit 2
fi
shift

while (($# > 0)); do
    case "$1" in
        --image) image_ref="${2:?--image requires a value}"; shift 2 ;;
        --env-file) env_path="${2:?--env-file requires a value}"; shift 2 ;;
        --storage-dir) storage_path="${2:?--storage-dir requires a value}"; shift 2 ;;
        --runtime-dir) runtime_root="${2:?--runtime-dir requires a value}"; shift 2 ;;
        --project) project_name="${2:?--project requires a value}"; shift 2 ;;
        --help|-h) usage; exit 0 ;;
        *) usage >&2; die "unknown option: $1" ;;
    esac
done

require_command git
require_command docker
require_command flock
require_command curl
require_command ss
select_compose
assert_absolute_path "$runtime_root"
assert_outside_checkout "$(canonical_path "$runtime_root")" "$repo_root"
assert_project_name "$project_name"
assert_port "$health_port"
[[ "$attempts" =~ ^[1-9][0-9]*$ ]] || die 'installer attempt count must be positive'
[[ -f "$compose_file" ]] || die 'staging Compose file is missing'
[[ -f "$installer_compose_file" ]] || die 'installer Compose override is missing'

state_dir="$runtime_root/staging-backend"
state_file="$state_dir/installer.state"
lock_file="$state_dir/installer.lock"
install -d -m 0700 "$runtime_root" "$state_dir"
exec 9>"$lock_file"
flock -n 9 || die 'another installer operation is already running'

read_state_value() {
    local key="$1"
    local file="$2"
    [[ -f "$file" ]] || return 1
    awk -F= -v wanted="$key" '$1 == wanted { sub(/^[^=]*=/, ""); print; found=1; exit } END { if (!found) exit 1 }' "$file"
}

write_state() {
    local phase="$1"
    local temporary
    temporary="$(mktemp "$state_dir/installer-state.XXXXXX")"
    chmod 0600 "$temporary"
    printf '%s\n' \
        "phase=$phase" \
        "image=$image_ref" \
        "env_path=$env_path" \
        "storage_path=$storage_path" \
        "project=$project_name" >"$temporary"
    mv -f "$temporary" "$state_file"
}

cleanup() {
    if [[ -n "$compose_env" ]]; then
        rm -f "$compose_env"
    fi
}
trap cleanup EXIT

prepare_compose_env() {
    compose_env="$(mktemp "${TMPDIR:-/tmp}/vertoad-installer-compose.XXXXXX")"
    chmod 0600 "$compose_env"
    write_compose_env "$compose_env" "$image_ref" "$env_path" "$storage_path" "$project_name"
    compose --env-file "$compose_env" \
        -f "$compose_file" \
        -f "$installer_compose_file" \
        config --quiet
}

wait_for_installer() {
    local response_file status listener_matches wildcard_matches attempt
    response_file="$(mktemp "${TMPDIR:-/tmp}/vertoad-installer-response.XXXXXX")"

    for ((attempt = 1; attempt <= attempts; attempt++)); do
        listener_matches="$(ss -H -ltn | awk -v port=":$health_port" '$4 == "127.0.0.1" port { print $4 }')"
        wildcard_matches="$(ss -H -ltn | awk -v port=":$health_port" '$4 ~ /^(0\.0\.0\.0|\*|\[::\]):/ && $4 ~ port { print $4 }')"
        [[ -z "$wildcard_matches" ]] || die 'the installer listener is not loopback-only'
        if [[ -n "$listener_matches" ]]; then
            status="$(curl --silent --show-error --max-time 5 --output "$response_file" --write-out '%{http_code}' "http://127.0.0.1:${health_port}/install" 2>/dev/null || true)"
            if [[ "$status" == '200' ]] && grep -F 'Secure installation' "$response_file" >/dev/null; then
                rm -f "$response_file"
                printf 'installer-ready url=http://127.0.0.1:%s/install attempts=%s\n' "$health_port" "$attempt"
                return 0
            fi
        fi
        sleep 2
    done

    rm -f "$response_file"
    return 1
}

assert_installation_complete() {
    local key
    [[ -f "$storage_path/install.lock" ]] || die 'installer lock was not created; installation is incomplete'
    grep -Eq '^APP_INSTALLED=(true|1|yes)$' "$env_path" || die 'APP_INSTALLED is not enabled in the runtime environment'
    grep -Eq '^INSTALL_TOKEN=(""|)$' "$env_path" || die 'INSTALL_TOKEN was not cleared by the installer'
    for key in APP_KEY APP_INSTALLATION_ID DB_HOST DB_DATABASE DB_USERNAME DB_PASSWORD OAUTH_ENCRYPTION_KEY CRON_API_TOKEN WEBHOOK_SIGNING_SECRET; do
        grep -Eq "^${key}=" "$env_path" || die "installed environment is missing ${key}"
    done
}

start_installer() {
    assert_immutable_image_ref "$image_ref"
    assert_secret_env_file "$env_path" "$repo_root"
    assert_secret_env_directory "$env_path" "$repo_root"
    ensure_storage_dir "$storage_path" "$repo_root"
    [[ ! -f "$state_file" ]] || die 'an installer state already exists; use finalize or stop first'

    prepare_compose_env
    ensure_compose_image_available "$image_ref" "$compose_env" "$compose_file" backend
    assert_runtime_image "$image_ref"
    compose --env-file "$compose_env" \
        -f "$compose_file" \
        -f "$installer_compose_file" \
        up -d --no-deps --force-recreate backend
    write_state running
    if ! wait_for_installer; then
        die 'installer endpoint did not become ready'
    fi
}

load_state() {
    [[ -f "$state_file" ]] || die 'no installer state exists'
    local phase
    phase="$(read_state_value phase "$state_file")"
    [[ "$phase" == 'running' ]] || die "installer state is not running: $phase"
    image_ref="$(read_state_value image "$state_file")"
    env_path="$(read_state_value env_path "$state_file")"
    storage_path="$(read_state_value storage_path "$state_file")"
    project_name="$(read_state_value project "$state_file")"
}

finalize_installer() {
    load_state
    assert_absolute_path "$env_path"
    [[ -f "$env_path" && ! -L "$env_path" ]] || die 'the installed environment file must be a regular file'
    chown root:33 "$env_path"
    chmod 0640 "$env_path"
    assert_secret_env_file "$env_path" "$repo_root"
    assert_secret_env_directory "$env_path" "$repo_root"
    ensure_storage_dir "$storage_path" "$repo_root"
    assert_installation_complete
    prepare_compose_env
    compose --env-file "$compose_env" \
        -f "$compose_file" \
        -f "$installer_compose_file" \
        down --remove-orphans
    "$script_dir/deploy.sh" \
        --image "$image_ref" \
        --env-file "$env_path" \
        --storage-dir "$storage_path" \
        --runtime-dir "$runtime_root" \
        --project "$project_name"
    write_state finalized
    printf 'installer-finalized project=%s image=%s\n' "$project_name" "$image_ref"
}

stop_installer() {
    load_state
    [[ ! -f "$storage_path/install.lock" ]] \
        || die 'installation is complete; use finalize instead of stop'
    prepare_compose_env
    compose --env-file "$compose_env" \
        -f "$compose_file" \
        -f "$installer_compose_file" \
        down --remove-orphans
    rm -f "$state_file"
    printf 'installer-stopped project=%s\n' "$project_name"
}

case "$action" in
    start) start_installer ;;
    finalize) finalize_installer ;;
    stop) stop_installer ;;
    *) usage >&2; die "unknown action: $action" ;;
esac
