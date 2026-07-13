#!/usr/bin/env bash

set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
git -C "$script_dir/../.." rev-parse --show-toplevel >/dev/null

source "$script_dir/common.sh"

require_command bash
require_command git

shell_files=(
    "$script_dir/common.sh"
    "$script_dir/build.sh"
    "$script_dir/migrate.sh"
    "$script_dir/health.sh"
    "$script_dir/deploy.sh"
    "$script_dir/verify.sh"
    "$script_dir/bootstrap-installer.sh"
)
for shell_file in "${shell_files[@]}"; do
    bash -n "$shell_file"
done

for required_file in "$script_dir/Dockerfile" "$script_dir/apache-vhost.conf" "$script_dir/php-production.ini" "$script_dir/compose.staging.yml" "$script_dir/compose.installer.yml"; do
    [[ -f "$required_file" ]] || die 'required deployment file is missing'
done

grep -F 'php:8.4.22-apache-bookworm@sha256:' "$script_dir/Dockerfile" >/dev/null || die 'Dockerfile does not pin the PHP base image digest'
grep -F 'composer install' "$script_dir/Dockerfile" >/dev/null || die 'Dockerfile does not run Composer install'
grep -F -- '--no-dev' "$script_dir/Dockerfile" >/dev/null || die 'Dockerfile does not disable dev dependencies'
grep -F -- '--classmap-authoritative' "$script_dir/Dockerfile" >/dev/null || die 'Dockerfile does not enable authoritative classmaps'
grep -F 'composer check-platform-reqs --no-dev' "$script_dir/Dockerfile" >/dev/null || die 'Dockerfile does not check platform requirements'
grep -F 'DocumentRoot /var/www/html/public' "$script_dir/apache-vhost.conf" >/dev/null || die 'Apache DocumentRoot is not backend/public'
if grep -F 'ServerTokens ' "$script_dir/apache-vhost.conf" >/dev/null; then
    die 'ServerTokens is invalid inside the Apache virtual host'
fi
grep -F 'apache2ctl -t' "$script_dir/Dockerfile" >/dev/null || die 'Dockerfile does not validate the final Apache configuration'
grep -F "secret_file=\"\$(find" "$script_dir/Dockerfile" >/dev/null || die 'Dockerfile does not scan the image for secret-like files'
grep -F 'network_mode: host' "$script_dir/compose.staging.yml" >/dev/null || die 'staging Compose does not use host networking'
if grep -nE '^[[:space:]]+ports:' "$script_dir/compose.staging.yml" >/dev/null; then
    die 'staging Compose must not publish ports through Docker'
fi
grep -F 'read_only: true' "$script_dir/compose.staging.yml" >/dev/null || die 'staging Compose must use a read-only root filesystem'
grep -F 'target: /run/secrets' "$script_dir/compose.staging.yml" >/dev/null || die 'staging Compose does not mount the runtime secret directory'
grep -F 'VERTOAD_ENV_FILE: /run/secrets/vertoad.env' "$script_dir/compose.staging.yml" >/dev/null || die 'staging Compose does not point VERTOAD_ENV_FILE at the mount'
grep -F 'target: /run/secrets' "$script_dir/compose.installer.yml" >/dev/null || die 'installer Compose does not mount the runtime secret directory'
grep -F 'read_only: false' "$script_dir/compose.installer.yml" >/dev/null || die 'installer Compose does not explicitly enable the temporary writable mount'
grep -F 'assert_secret_env_directory' "$script_dir/bootstrap-installer.sh" >/dev/null || die 'installer bootstrap does not validate the secret directory'
grep -F "chown root:33 \"\$env_path\"" "$script_dir/bootstrap-installer.sh" >/dev/null || die 'installer finalize does not normalize env ownership'
grep -F "chmod 0640 \"\$env_path\"" "$script_dir/bootstrap-installer.sh" >/dev/null || die 'installer finalize does not normalize env permissions'
grep -F 'deploy.sh' "$script_dir/bootstrap-installer.sh" >/dev/null || die 'installer bootstrap does not finalize through the read-only deploy path'
grep -F "ensure_compose_image_available \"\$image_ref\"" "$script_dir/deploy.sh" >/dev/null || die 'deploy does not use the conditional immutable image resolver'
grep -F "ensure_compose_image_available \"\$image_ref\"" "$script_dir/migrate.sh" >/dev/null || die 'migration does not use the conditional immutable image resolver'
grep -F "assert_runtime_image \"\$image_ref\"" "$script_dir/migrate.sh" >/dev/null || die 'migration does not validate the runtime image contract'
grep -F 'release_compose_snapshot' "$script_dir/deploy.sh" >/dev/null || die 'deploy does not use release Compose snapshots for rollback'
if grep -nE 'compose .* pull' "$script_dir/deploy.sh" "$script_dir/migrate.sh" >/dev/null; then
    die 'deploy and migration must not pull images outside the conditional immutable image resolver'
fi
grep -F "printf '%s\\n' \"\$image_id\"" "$script_dir/build.sh" >/dev/null || die 'build does not emit the immutable local image ID on stdout'
grep -F -- "--iidfile \"\$image_id_file\"" "$script_dir/build.sh" >/dev/null || die 'build does not obtain its immutable result through Docker iidfile'
if grep -E "docker (image inspect|run).*\"\\\$image_ref\"" "$script_dir/build.sh" >/dev/null; then
    die 'build post-checks must inspect the immutable image ID rather than the mutable build tag'
fi

verify_immutable_image_contract() (
    local known_local_id missing_local_id registry_ref registry_ref_without_port
    known_local_id="sha256:$(printf '1%.0s' {1..64})"
    missing_local_id="sha256:$(printf '2%.0s' {1..64})"
    registry_ref="registry.example:5000/vertoad/backend:release-1@sha256:$(printf '3%.0s' {1..64})"
    registry_ref_without_port="registry.example/vertoad/backend@sha256:$(printf '4%.0s' {1..64})"
    local compose_calls=0
    local -a compose_arguments=()

    docker() {
        local requested_ref="${!#}"
        [[ "$1" == 'image' && "$2" == 'inspect' && "$requested_ref" == "$known_local_id" ]] || return 1
        printf '%s\n' "$known_local_id"
    }

    compose() {
        compose_calls=$((compose_calls + 1))
        compose_arguments=("$@")
    }

    expect_rejected_image_ref() {
        if (assert_immutable_image_ref "$1") >/dev/null 2>&1; then
            die "invalid immutable image reference was accepted: $1"
        fi
    }

    [[ "$(immutable_image_ref_kind "$known_local_id")" == 'local-image-id' ]] || die 'raw image ID classification failed'
    [[ "$(immutable_image_ref_kind "$registry_ref")" == 'registry-digest' ]] || die 'registry digest classification failed'
    [[ "$(immutable_image_ref_kind "$registry_ref_without_port")" == 'registry-digest' ]] || die 'registry digest without port classification failed'
    [[ "$(immutable_image_digest_hex "$known_local_id")" == "${known_local_id#sha256:}" ]] || die 'raw image ID digest extraction failed'
    [[ "$(immutable_image_digest_hex "$registry_ref")" == "${registry_ref##*@sha256:}" ]] || die 'registry digest extraction failed'
    assert_immutable_image_ref "$known_local_id"
    assert_immutable_image_ref "$registry_ref"

    expect_rejected_image_ref "$missing_local_id"
    expect_rejected_image_ref 'vertoad/backend:latest'
    expect_rejected_image_ref "vertoad/backend@sha256:$(printf 'A%.0s' {1..64})"
    expect_rejected_image_ref 'https://registry.example/vertoad/backend@sha256:0000000000000000000000000000000000000000000000000000000000000000'
    expect_rejected_image_ref 'registry.example:65536/vertoad/backend@sha256:0000000000000000000000000000000000000000000000000000000000000000'
    expect_rejected_image_ref 'registry.example/vertoad/backend@sha256:short'

    ensure_compose_image_available "$registry_ref" '/tmp/compose.env' '/tmp/compose.yml' backend
    [[ "$compose_calls" -eq 1 ]] || die 'registry digest did not trigger exactly one Compose pull'
    [[ "${#compose_arguments[@]}" -eq 7 ]] || die 'registry digest Compose pull received unexpected arguments'
    [[ "${compose_arguments[*]}" == '--env-file /tmp/compose.env -f /tmp/compose.yml pull --quiet backend' ]] \
        || die 'registry digest Compose pull arguments are incorrect'

    ensure_compose_image_available "$known_local_id" '/tmp/compose.env' '/tmp/compose.yml' backend
    [[ "$compose_calls" -eq 1 ]] || die 'raw image ID must skip Compose pull'
)

verify_immutable_image_contract
printf 'immutable-image-contract=ok\n'

if command -v docker >/dev/null 2>&1 \
    && { docker compose version >/dev/null 2>&1 || command -v docker-compose >/dev/null 2>&1; }; then
    select_compose
    compose_env="$(mktemp "${TMPDIR:-/tmp}/vertoad-compose-verify.XXXXXX")"
    chmod 0600 "$compose_env"
    cleanup() {
        rm -f "$compose_env"
    }
    trap cleanup EXIT
    write_compose_env "$compose_env" 'registry.invalid/vertoad/backend@sha256:0000000000000000000000000000000000000000000000000000000000000000' '/opt/vertoad-runtime/secrets/vertoad.env' '/opt/vertoad-runtime/storage' 'vertoad-staging-verify'
    compose --env-file "$compose_env" -f "$script_dir/compose.staging.yml" config --quiet
    compose --env-file "$compose_env" -f "$script_dir/compose.staging.yml" -f "$script_dir/compose.installer.yml" config --quiet
    printf 'compose-config=ok implementation=%s\n' "${COMPOSE_BIN[*]}"
else
    printf 'compose-config=skipped reason=docker-compose-unavailable\n'
fi

printf 'shell-syntax=ok dockerfile-contract=ok scope=%s\n' "$script_dir"
