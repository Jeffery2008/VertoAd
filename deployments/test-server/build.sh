#!/usr/bin/env bash

set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(git -C "$script_dir/../.." rev-parse --show-toplevel)"

source "$script_dir/common.sh"

require_command git
require_command docker

image_repository="${IMAGE_REPOSITORY:-vertoad/backend}"
source_revision="$(git -C "$repo_root" rev-parse HEAD)"
backend_revision="$(git -C "$repo_root/backend" rev-parse HEAD)"
image_tag="${IMAGE_TAG:-${source_revision:0:12}}"
platform="${DOCKER_PLATFORM:-linux/amd64}"
http_port="${VERTOAD_HTTP_PORT:-18080}"

[[ "$image_repository" =~ ^[a-zA-Z0-9./_-]+$ ]] || die 'IMAGE_REPOSITORY contains unsupported characters'
[[ "$image_tag" =~ ^[a-zA-Z0-9_.-]+$ ]] || die 'IMAGE_TAG contains unsupported characters'
assert_port "$http_port"
[[ "$http_port" == '18080' ]] || die 'the staging artifact uses the fixed loopback port 18080'

image_ref="${image_repository}:${image_tag}"
build_label_revision="$source_revision"
source_dirty=false
backend_dirty=false
if [[ -n "$(git -C "$repo_root" status --porcelain --untracked-files=normal)" ]]; then
    source_dirty=true
fi
if [[ -n "$(git -C "$repo_root/backend" status --porcelain --untracked-files=normal)" ]]; then
    backend_dirty=true
fi

build_context="$(mktemp -d "${TMPDIR:-/tmp}/vertoad-build-context.XXXXXX")"
image_id_file="$build_context/image-id"
cleanup() {
    rm -rf "$build_context"
}
trap cleanup EXIT

install -d "$build_context/backend"
for file in composer.json composer.lock phinx.php; do
    cp -p "$repo_root/backend/$file" "$build_context/backend/$file"
done
for directory in config db public src; do
    cp -a "$repo_root/backend/$directory" "$build_context/backend/$directory"
done
cp -p "$script_dir/Dockerfile" "$build_context/Dockerfile"
cp -p "$script_dir/apache-vhost.conf" "$build_context/apache-vhost.conf"
cp -p "$script_dir/php-production.ini" "$build_context/php-production.ini"
test ! -e "$build_context/backend/.env"
test ! -e "$build_context/backend/.env.test-server"
secret_file="$(find "$build_context/backend" -xdev \( -name '.env' -o -name '.env.*' -o -name '*.pem' -o -name '*.key' \) -print -quit)"
[[ -z "$secret_file" ]] || die 'the build context contains a secret-like file'

docker build \
    --pull \
    --platform "$platform" \
    --file "$script_dir/Dockerfile" \
    --build-arg "APACHE_PORT=$http_port" \
    --label "org.opencontainers.image.revision=$build_label_revision" \
    --label "org.vertoad.backend.revision=$backend_revision" \
    --label "org.vertoad.source-dirty=$source_dirty" \
    --label "org.vertoad.backend-dirty=$backend_dirty" \
    --iidfile "$image_id_file" \
    --tag "$image_ref" \
    "$build_context" >&2

image_id="$(<"$image_id_file")"
[[ "$image_id" =~ ^sha256:[0-9a-fA-F]{64}$ ]] || die 'Docker returned an invalid image identifier'
assert_immutable_image_ref "$image_id"

config_environment="$(docker image inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$image_id")"
if printf '%s\n' "$config_environment" | grep -Eiq '(PASSWORD|SECRET|TOKEN|PRIVATE_KEY|ACCESS_KEY)='; then
    die 'the built image contains a credential-like environment variable'
fi

docker run --rm --read-only --tmpfs /tmp:rw,noexec,nosuid,nodev "$image_id" \
    php -r 'exit(PHP_VERSION === "8.4.22" ? 0 : 1);' >&2
docker run --rm --read-only --tmpfs /tmp:rw,noexec,nosuid,nodev "$image_id" \
    apache2ctl -t >&2

if docker image inspect --format '{{json .Config.Labels}}' "$image_id" | grep -F 'org.vertoad.runtime.apache' >/dev/null; then
    :
else
    die 'the built image is missing runtime labels'
fi

printf 'image-built tag_ref=%s immutable_ref=%s source_revision=%s platform=%s http_port=%s\n' \
    "$image_ref" "$image_id" "$source_revision" "$platform" "$http_port" >&2
printf '%s\n' "$image_id"
