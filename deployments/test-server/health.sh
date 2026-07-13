#!/usr/bin/env bash

set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/common.sh"

port="${VERTOAD_HTTP_PORT:-18080}"
attempts="${VERTOAD_HEALTH_ATTEMPTS:-60}"

usage() {
    cat <<'USAGE'
Usage: health.sh [--port PORT] [--attempts COUNT]

Checks the real GET /api/v1/health route on the loopback-only Apache listener.
The response body is never printed.
USAGE
}

while (($# > 0)); do
    case "$1" in
        --port) port="${2:?--port requires a value}"; shift 2 ;;
        --attempts) attempts="${2:?--attempts requires a value}"; shift 2 ;;
        --help) usage; exit 0 ;;
        *) usage >&2; die "unknown option: $1" ;;
    esac
done

assert_port "$port"
[[ "$attempts" =~ ^[1-9][0-9]*$ ]] || die 'health attempt count must be positive'
require_command curl
require_command ss

validate_health_payload() {
    local payload_file="$1"

    if command -v jq >/dev/null 2>&1; then
        jq --exit-status '
            type == "object"
            and (.data | type == "object")
            and .data.status == "ok"
            and .data.service == "vertoad-api"
            and .error == null
            and (.meta | type == "object")
            and (.request_id | type == "string" and length > 0)
        ' "$payload_file" >/dev/null
        return
    fi

    if command -v python3 >/dev/null 2>&1; then
        python3 - "$payload_file" <<'PY'
import json
import sys

with open(sys.argv[1], "r", encoding="utf-8") as response:
    payload = json.load(response)

valid = (
    isinstance(payload, dict)
    and isinstance(payload.get("data"), dict)
    and payload["data"].get("status") == "ok"
    and payload["data"].get("service") == "vertoad-api"
    and payload.get("error") is None
    and isinstance(payload.get("meta"), dict)
    and isinstance(payload.get("request_id"), str)
    and bool(payload["request_id"].strip())
)
raise SystemExit(0 if valid else 1)
PY
        return
    fi

    die 'health response validation requires jq or python3'
}

temporary="$(mktemp "${TMPDIR:-/tmp}/vertoad-health.XXXXXX")"
error_log="$(mktemp "${TMPDIR:-/tmp}/vertoad-health-error.XXXXXX")"
cleanup() {
    rm -f "$temporary" "$error_log"
}
trap cleanup EXIT

url="http://127.0.0.1:${port}/api/v1/health"
for ((attempt = 1; attempt <= attempts; attempt++)); do
    listener_matches="$(ss -H -ltn | awk -v port=":$port" '$4 == "127.0.0.1" port { print $4 }')"
    wildcard_matches="$(ss -H -ltn | awk -v port=":$port" '$4 ~ /^(0\.0\.0\.0|\*|\[::\]):/ && $4 ~ port { print $4 }')"
    [[ -z "$wildcard_matches" ]] || die 'the backend listener is not loopback-only'
    if [[ -n "$listener_matches" ]] && curl --fail --silent --show-error --max-time 5 --output "$temporary" "$url" 2>"$error_log"; then
        if validate_health_payload "$temporary"; then
            printf 'health-ok url=%s attempts=%s\n' "$url" "$attempt"
            exit 0
        fi
    fi
    sleep 2
done

die "health route did not become ready after $attempts attempts"
