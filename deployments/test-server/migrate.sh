#!/usr/bin/env bash

set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(git -C "$script_dir/../.." rev-parse --show-toplevel)"

source "$script_dir/common.sh"

image_ref="${IMAGE_REF:-}"
env_path="${VERTOAD_ENV_PATH:-}"
storage_path="${VERTOAD_STORAGE_PATH:-/opt/vertoad-runtime/storage}"
project_name="${COMPOSE_PROJECT_NAME:-vertoad-staging}"
compose_file="$script_dir/compose.staging.yml"
compose_env=""

usage() {
    cat <<'USAGE'
Usage: migrate.sh --image IMAGE_REF --env-file PATH [--storage-dir PATH]

IMAGE_REF must be either a registry reference with an immutable @sha256 digest
or a raw sha256 image ID already present in the local Docker Engine. The
dedicated environment directory is mounted read-only into a one-shot container
and the secret file is never passed as Compose's --env-file. No secret is
printed.
USAGE
}

while (($# > 0)); do
    case "$1" in
        --image) image_ref="${2:?--image requires a value}"; shift 2 ;;
        --env-file) env_path="${2:?--env-file requires a value}"; shift 2 ;;
        --storage-dir) storage_path="${2:?--storage-dir requires a value}"; shift 2 ;;
        --project) project_name="${2:?--project requires a value}"; shift 2 ;;
        --help) usage; exit 0 ;;
        *) usage >&2; die "unknown option: $1" ;;
    esac
done

assert_immutable_image_ref "$image_ref"
assert_secret_env_file "$env_path" "$repo_root"
assert_secret_env_directory "$env_path" "$repo_root"
ensure_storage_dir "$storage_path" "$repo_root"
select_compose
require_command docker
require_command git

[[ -f "$compose_file" ]] || die 'staging Compose file is missing'

compose_env="$(mktemp "${TMPDIR:-/tmp}/vertoad-migration-compose.XXXXXX")"
chmod 0600 "$compose_env"
cleanup() {
    rm -f "$compose_env"
}
trap cleanup EXIT

write_compose_env "$compose_env" "$image_ref" "$env_path" "$storage_path" "$project_name"
compose --env-file "$compose_env" -f "$compose_file" config --quiet
ensure_compose_image_available "$image_ref" "$compose_env" "$compose_file" backend
assert_runtime_image "$image_ref"

printf 'migration-start image=%s project=%s\n' "$image_ref" "$project_name"
compose --env-file "$compose_env" -f "$compose_file" run \
    --rm \
    --no-deps \
    -T \
    -e PHINX_ENVIRONMENT=production \
    backend \
    php vendor/bin/phinx migrate --environment=production --configuration=phinx.php
printf 'migration-complete image=%s project=%s\n' "$image_ref" "$project_name"
