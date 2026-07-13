#!/usr/bin/env bash

set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(git -C "$script_dir/../.." rev-parse --show-toplevel)"

source "$script_dir/common.sh"

image_ref="${IMAGE_REF:-}"
env_path="${VERTOAD_ENV_PATH:-}"
storage_path="${VERTOAD_STORAGE_PATH:-/opt/vertoad-runtime/storage}"
runtime_root="${VERTOAD_RUNTIME_ROOT:-/opt/vertoad-deploy-state}"
project_name="${COMPOSE_PROJECT_NAME:-vertoad-staging}"
compose_file="$script_dir/compose.staging.yml"
state_dir=""
state_file=""
previous_state_file=""
lock_file=""
target_release=""

usage() {
    cat <<'USAGE'
Usage: deploy.sh --image IMAGE_REF --env-file PATH [options]

Options:
  --storage-dir PATH  Persistent application storage outside the checkout.
  --runtime-dir PATH  Deployment state/release directory.
  --project NAME      Docker Compose project name.
  --rollback          Restore the previous recorded image and health-check it.
  --help              Show this help.

IMAGE_REF must be either a registry reference with an @sha256 digest or a raw
sha256 image ID already present in the local Docker Engine. Deployment runs
migration before replacing the container, keeps the previous image state, and
restores that image if the replacement fails its health gate. Database schema
changes are not automatically rolled back.
USAGE
}

rollback=0
while (($# > 0)); do
    case "$1" in
        --image) image_ref="${2:?--image requires a value}"; shift 2 ;;
        --env-file) env_path="${2:?--env-file requires a value}"; shift 2 ;;
        --storage-dir) storage_path="${2:?--storage-dir requires a value}"; shift 2 ;;
        --runtime-dir) runtime_root="${2:?--runtime-dir requires a value}"; shift 2 ;;
        --project) project_name="${2:?--project requires a value}"; shift 2 ;;
        --rollback) rollback=1; shift ;;
        --help) usage; exit 0 ;;
        *) usage >&2; die "unknown option: $1" ;;
    esac
done

require_command git
require_command docker
require_command flock
select_compose
assert_absolute_path "$runtime_root"
assert_outside_checkout "$(canonical_path "$runtime_root")" "$repo_root"
state_dir="$runtime_root/staging-backend"
state_file="$state_dir/active.state"
previous_state_file="$state_dir/previous.state"
lock_file="$state_dir/deploy.lock"
install -d -m 0700 "$runtime_root" "$state_dir" "$state_dir/releases"

exec 9>"$lock_file"
flock -n 9 || die 'another staging deployment is already running'

read_state_value() {
    local key="$1"
    local file="$2"
    [[ -f "$file" ]] || return 1
    awk -F= -v wanted="$key" '$1 == wanted { sub(/^[^=]*=/, ""); print; found=1; exit } END { if (!found) exit 1 }' "$file"
}

write_state() {
    local destination="$1"
    local release="$2"
    local deployed_image="$3"
    local deployed_env="$4"
    local deployed_storage="$5"
    local deployed_project="$6"
    local temporary
    temporary="$(mktemp "$state_dir/state.XXXXXX")"
    chmod 0600 "$temporary"
    printf '%s\n' \
        "release=$release" \
        "image=$deployed_image" \
        "env_path=$deployed_env" \
        "storage_path=$deployed_storage" \
        "project=$deployed_project" >"$temporary"
    mv -f "$temporary" "$destination"
}

release_compose_snapshot() {
    local release="$1"
    local snapshot

    [[ "$release" =~ ^[0-9]{8}T[0-9]{6}([0-9]{9})?Z-[0-9a-f]{16,64}$ ]] || return 1
    snapshot="$state_dir/releases/$release/compose.staging.yml"
    [[ -f "$snapshot" ]] || return 1
    printf '%s\n' "$snapshot"
}

compose_env=""
rollback_env=""
fallback_image=""
fallback_env=""
fallback_storage=""
fallback_project="$project_name"
fallback_release=""

if [[ "$rollback" -eq 1 ]]; then
    [[ -f "$state_file" && -f "$previous_state_file" ]] || die 'no previous deployment state is available for rollback'
    fallback_image="$(read_state_value image "$state_file")"
    fallback_env="$(read_state_value env_path "$state_file")"
    fallback_storage="$(read_state_value storage_path "$state_file")"
    fallback_project="$(read_state_value project "$state_file")"
    fallback_release="$(read_state_value release "$state_file")"
    image_ref="$(read_state_value image "$previous_state_file")"
    env_path="$(read_state_value env_path "$previous_state_file")"
    storage_path="$(read_state_value storage_path "$previous_state_file")"
    project_name="$(read_state_value project "$previous_state_file")"
    target_release="$(read_state_value release "$previous_state_file")"
    target_compose_file="$(release_compose_snapshot "$target_release" 2>/dev/null || true)"
    if [[ -n "$target_compose_file" ]]; then
        compose_file="$target_compose_file"
    fi
fi

assert_immutable_image_ref "$image_ref"
assert_secret_env_file "$env_path" "$repo_root"
assert_secret_env_directory "$env_path" "$repo_root"
ensure_storage_dir "$storage_path" "$repo_root"
[[ -f "$compose_file" ]] || die 'staging Compose file is missing'

compose_env="$(mktemp "${TMPDIR:-/tmp}/vertoad-deploy-compose.XXXXXX")"
chmod 0600 "$compose_env"
cleanup() {
    rm -f "$compose_env"
    if [[ -n "$rollback_env" ]]; then
        rm -f "$rollback_env"
    fi
}
trap cleanup EXIT
write_compose_env "$compose_env" "$image_ref" "$env_path" "$storage_path" "$project_name"
compose --env-file "$compose_env" -f "$compose_file" config --quiet
ensure_compose_image_available "$image_ref" "$compose_env" "$compose_file" backend
if [[ "$rollback" -eq 1 ]]; then
    assert_runtime_image "$image_ref"
fi

old_container="$(compose --env-file "$compose_env" -f "$compose_file" ps -q backend 2>/dev/null || true)"

if [[ "$rollback" -eq 0 ]]; then
    if [[ -f "$state_file" ]]; then
        fallback_image="$(read_state_value image "$state_file")"
        fallback_env="$(read_state_value env_path "$state_file")"
        fallback_storage="$(read_state_value storage_path "$state_file")"
        fallback_project="$(read_state_value project "$state_file")"
        fallback_release="$(read_state_value release "$state_file")"
    fi

    "$script_dir/migrate.sh" \
        --image "$image_ref" \
        --env-file "$env_path" \
        --storage-dir "$storage_path" \
        --project "$project_name"
fi

release_id="$(date -u +%Y%m%dT%H%M%S%NZ)-$(immutable_image_digest_hex "$image_ref")"
release_dir="$state_dir/releases/$release_id"
install -d -m 0700 "$release_dir"
cp "$compose_file" "$release_dir/compose.staging.yml"
write_state "$release_dir/active.state" "$release_id" "$image_ref" "$env_path" "$storage_path" "$project_name"

replace_failed=0
if ! compose --env-file "$compose_env" -f "$compose_file" up -d --no-deps --force-recreate backend; then
    replace_failed=1
elif ! "$script_dir/health.sh"; then
    replace_failed=1
fi

new_container="$(compose --env-file "$compose_env" -f "$compose_file" ps -q backend 2>/dev/null || true)"
if [[ "$replace_failed" -eq 0 && -z "$new_container" ]]; then
    replace_failed=1
fi
if [[ "$replace_failed" -eq 0 ]]; then
    new_container_status="$(docker inspect -f '{{.State.Status}}' "$new_container" 2>/dev/null || true)"
    [[ "$new_container_status" == 'running' ]] || replace_failed=1
fi
if [[ "$replace_failed" -eq 0 && -n "$old_container" && "$old_container" == "$new_container" ]]; then
    replace_failed=1
fi

if [[ "$replace_failed" -eq 1 ]]; then
    printf 'deployment-failed image=%s; attempting rollback\n' "$image_ref" >&2
    if [[ -n "$fallback_image" ]]; then
        rollback_compose_file="$compose_file"
        fallback_compose_snapshot="$(release_compose_snapshot "$fallback_release" 2>/dev/null || true)"
        if [[ -n "$fallback_compose_snapshot" ]]; then
            rollback_compose_file="$fallback_compose_snapshot"
        fi
        rollback_env="$(mktemp "${TMPDIR:-/tmp}/vertoad-rollback-compose.XXXXXX")"
        chmod 0600 "$rollback_env"
        write_compose_env "$rollback_env" "$fallback_image" "$fallback_env" "$fallback_storage" "$fallback_project"
        compose --env-file "$rollback_env" -f "$rollback_compose_file" config --quiet
        ensure_compose_image_available "$fallback_image" "$rollback_env" "$rollback_compose_file" backend
        assert_runtime_image "$fallback_image"
        if compose --env-file "$rollback_env" -f "$rollback_compose_file" up -d --no-deps --force-recreate backend \
            && VERTOAD_HTTP_PORT=18080 "$script_dir/health.sh"; then
            write_state "$state_file" "$fallback_release" "$fallback_image" "$fallback_env" "$fallback_storage" "$fallback_project"
            rm -f "$rollback_env"
            rollback_env=""
            die 'new deployment failed; previous healthy image was restored'
        fi
        rm -f "$rollback_env"
        rollback_env=""
        die 'new deployment and automatic rollback both failed'
    fi
    compose --env-file "$compose_env" -f "$compose_file" stop backend >/dev/null 2>&1 || true
    die 'new deployment failed and no previous image was recorded'
fi

if [[ -n "$fallback_image" ]]; then
    write_state "$previous_state_file" "$fallback_release" "$fallback_image" "$fallback_env" "$fallback_storage" "$fallback_project"
fi
write_state "$state_file" "$release_id" "$image_ref" "$env_path" "$storage_path" "$project_name"
printf 'deployment-ok release=%s image=%s project=%s\n' "$release_id" "$image_ref" "$project_name"
