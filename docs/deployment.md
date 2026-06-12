# Deployment Notes

## Branch Flow

- Push local development to `dev`.
- Staging pulls `dev`.
- Production only pulls `main` after a reviewed PR merge.

## Frontend

Cloudflare Pages should build from the `frontend` repository.

Expected build command:

```powershell
pnpm install --frozen-lockfile
pnpm build
```

Expected output directory:

```text
dist
```

## Backend

Windows Server 2012 + Apache 2.4 should serve `backend/public`.

Deployment steps:

```powershell
composer install --no-dev --classmap-authoritative
vendor/bin/phinx migrate -e production
powershell -ExecutionPolicy Bypass -File scripts/healthcheck.ps1
```

The backend must not rely on system cron, Windows Task Scheduler, systemd, or an
always-on worker. External schedulers call protected GET Cron API endpoints with
a fixed key and IP allowlist.

### Redis

Redis is required outside `local`/`testing` for serving event buffering, app
rate limits, and Cron locks. `prod`/`staging` must fail fast when
`REDIS_PASSWORD` is missing instead of falling back to in-memory stores.

Required runtime variables:

```text
REDIS_HOST
REDIS_PORT
REDIS_DRIVER=auto
REDIS_PASSWORD
REDIS_PREFIX
REDIS_DATABASE
REDIS_TIMEOUT_SECONDS
REDIS_READ_TIMEOUT_SECONDS
REDIS_SERVING_EVENT_VISIBILITY_TIMEOUT_SECONDS
REDIS_SERVING_EVENT_RETENTION_SECONDS
```

`REDIS_DRIVER=auto` uses `phpredis` when the PHP extension exists and otherwise
uses the project-level `predis/predis` client, which keeps Windows deployments
working without host-level PHP extension changes. Use environment-specific
prefixes such as `vertoad:staging:` and `vertoad:prod:`.

Security note: the current architecture allows public Redis with password-only
protection, which is high risk. Use a 32+ character random password, disable
dangerous commands where the provider allows it, monitor failed auth/connect
attempts, and prefer IP allowlisting or TLS when available.

### S3-compatible Object Storage / Cloudflare R2

Object storage is configured through the backend's S3-compatible contract. The
initial provider is Cloudflare R2, but deployments must use the generic `S3_*`
variable names consumed by the backend instead of provider-specific names.

Required runtime variables:

```text
S3_ENDPOINT
S3_REGION=auto
S3_BUCKET
S3_ACCESS_KEY_ID
S3_SECRET_ACCESS_KEY
S3_PATH_STYLE_ENDPOINT=true
R2_PUBLIC_BASE_URL
```

For Cloudflare R2, `S3_ENDPOINT` should use the account-level S3 API endpoint:

```text
https://<account_id>.r2.cloudflarestorage.com
```

Use path-style addressing for R2 by setting `S3_PATH_STYLE_ENDPOINT=true`.
Staging and production must use separate buckets, for example
`vertoad-assets-staging` and `vertoad-assets-prod`; do not rely on prefixes in a
shared bucket for environment isolation.

`R2_PUBLIC_BASE_URL` is the public asset base URL used for uploaded creatives and
generated snapshots, such as `https://assets.vertoad.example` in production or a
staging-specific assets domain. It should point at the Cloudflare-routed custom
domain or public bucket URL that serves objects, not at the private S3 API
endpoint.

Keep `S3_ACCESS_KEY_ID` and `S3_SECRET_ACCESS_KEY` in the deployment secret
store. Never commit real R2/S3 credentials, account IDs tied to private
deployments, or production bucket names in example files beyond placeholder
values.

Creative upload limits are not deployment variables. Upload intent TTL, blocked
extensions/content types, per-type size, dimensions, video duration, allowed
content types, and magic signatures are read from the active
`system_config_versions.assets.upload_policy` record. Keep only the S3/R2
endpoint, bucket, public asset base URL, and access secrets in `.env` or the
deployment secret store.

### AI Review

AI creative pre-review is part of the production review workflow and must use a
real OpenAI-compatible provider outside `local`/`testing`. `prod`/`staging` must
fail fast when the versioned provider policy or provider API key is incomplete
instead of falling back to the deterministic local provider.

Required runtime secret:

```text
AI_REVIEW_API_KEY
```

Required versioned business configuration:

```text
system_config_versions.review.ai_policy.enabled=true
system_config_versions.review.ai_policy.provider=openai_compatible
system_config_versions.review.ai_policy.base_url
system_config_versions.review.ai_policy.model
system_config_versions.review.ai_policy.prompt
system_config_versions.review.ai_policy.timeout_seconds
system_config_versions.review.ai_policy.max_input_tokens
system_config_versions.review.ai_policy.max_output_tokens
system_config_versions.review.ai_policy.temperature
```

Keep staging and production on separate provider credentials or API keys, and
rotate the key through the deployment secret store instead of committing it to
the repository. Provider base URL, model, prompt, timeout, token limits, and
temperature are not deployment variables; change them through auditable config
versions so rollback uses the same operations path as other business policy.
