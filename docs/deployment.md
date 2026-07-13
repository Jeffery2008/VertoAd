# Deployment Notes

## Branch Flow

- Push local development to `dev`.
- Staging pulls `dev`.
- Production only pulls `main` after a reviewed PR merge.

## Runbooks

- [Deploy Backend on Baota LAMP](runbooks/deploy-backend-baota.md)
- [Deploy Backend on Windows Server 2012](runbooks/deploy-backend-windows.md)
- [Deploy Frontend to Cloudflare Pages](runbooks/deploy-frontend-pages.md)
- [Rollback Runbook](runbooks/rollback.md)
- [Backup And Restore Runbook](runbooks/backup-restore.md)
- [Acceptance Matrix](acceptance.md)

## Env Validation

Validate parent-repo deployment templates and real deployment env files with:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -Env local -Path .\deployments\local.example.env
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -Env staging -Path C:\vertoad\env\staging.env
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -Env prod -Path C:\vertoad\env\prod.env
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -SelfTest
```

Local examples may contain placeholders. Staging and production examples are
templates only; copy them into the target environment's secret location, replace
all placeholder values, and validate the real runtime file before deployment.
Running strict validation directly against either checked-in hosted template is
a safety check and is expected to fail only with `placeholder-ish` findings.
Any `missing`, `unsupported`, or format finding indicates template/validator
contract drift and must be fixed before using that template.

### Publisher Integration Public Bases

Publisher integration code uses two backend runtime variables:

```text
SDK_PUBLIC_BASE_URL=https://sdk.vertoad.example
ADS_PUBLIC_BASE_URL=https://ads.vertoad.example
```

Both values are HTTP(S) origins or base URLs. They may include a deployment base
path, but must not include credentials, a query, or a fragment.
`SDK_PUBLIC_BASE_URL` must not include a JavaScript filename: the integration
endpoint appends `/vertoad-sdk.js`. The ads endpoint similarly appends paths such
as `/api/v1/ads/serve` to `ADS_PUBLIC_BASE_URL`.

`APP_URL` identifies the SPA origin and is never a fallback for either public
base. Local and test runtime defaults are `http://localhost:5173` for the SDK and
`http://localhost:8080` for ads. Staging and production require both variables;
both must use HTTPS. The backend fails closed when either is absent, and the deployment validator
rejects missing or malformed values. Legacy `SDK_URL` and `ADS_URL` keys are
rejected to avoid mixing a script URL with a public base URL.

### Browser CORS

Staging and production must explicitly configure the exact browser origins that
may call authenticated API routes:

```text
CORS_ALLOWED_ORIGINS=https://app.vertoad.example,https://docs.vertoad.example
```

The value is a comma-separated list of HTTP(S) origins. Hosted entries must use
HTTPS and may contain only scheme, host, and an optional non-default port; one
trailing `/` is accepted and normalized by the backend. Empty values or list
items, `null`, wildcards, credentials, paths, queries, and fragments are
rejected. Do not rely on the backend's `APP_URL` fallback in a hosted
environment: the deployment validator requires `CORS_ALLOWED_ORIGINS` to be
present and non-placeholder.

Only list trusted first-party app or documentation origins that need the
authenticated API. Publisher origins do not belong in this list: public
`/api/v1/ads/*` routes use credential-free wildcard CORS for delivery and event
reporting.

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

Staging uses a Debian 12 server with a Baota-managed Apache 2.4 site and a
dedicated PHP-FPM 8.4.22 runtime. Apache serves `backend/public`; it must never
serve the checkout root. The checkout is pulled from the backend repository's
`dev` branch, and the external env/storage contract is documented in
[Deploy Backend On Baota LAMP](runbooks/deploy-backend-baota.md). The older
Windows Apache runbook remains available for environments that still need it.

Keep the runtime env outside the checkout and point both Apache and CLI tools at
it with the absolute `VERTOAD_ENV_FILE` machine environment variable. The API,
Phinx, and installer use that same file. A fresh hosted installation begins with
`APP_ENV` plus a strong `INSTALL_TOKEN` and is validated with
`verify-deployment-env.ps1 -InstallerBootstrap`; after `/install` writes
`storage/install.lock` and clears the token, populate all remaining runtime
settings and run the normal strict validation. See the Windows deployment
runbook for the full sequence.

The installer creates one first-party public OAuth client bound to the supplied
SPA callback. It stores `secret_hash=NULL`, permits only `authorization_code`
and `refresh_token`, and requires S256 PKCE. The returned client ID becomes the
frontend `VITE_OAUTH_CLIENT_ID`; no installer or frontend client secret exists.

Deployment steps:

```powershell
composer install --no-dev --classmap-authoritative
vendor/bin/phinx migrate -e production
powershell -ExecutionPolicy Bypass -File scripts/healthcheck.ps1
```

The backend must not rely on system cron, Windows Task Scheduler, systemd, or an
always-on worker. External schedulers call protected GET Cron API endpoints with
a fixed key and IP allowlist.

### CPM Billing State

Migration `20260711080000_create_cpm_billing_state.php` creates
`cpm_billing_accumulators` and `cpm_billing_event_allocations`. Hosted
environments must use these MySQL tables; a missing or unreadable schema is a
billing failure and must not silently switch production traffic to in-memory
state. The accumulator identity intentionally excludes the revenue-share rule so
gross CPM fractions remain continuous when a publisher rule changes. Each event
allocation records the rule and weighted publisher entitlement used for that
event so replay, audit, and settlement remain deterministic.

After Phinx succeeds, verify both tables exist and run the dedicated rehearsal
against a fully migrated, exclusively owned database whose name ends in `_test`:

```powershell
cd backend
$env:TEST_DB_DATABASE = 'vertoad_cpm_test'
composer run test:mysql-cpm-billing-rehearsal
```

Never point this rehearsal at staging or production. A release result is valid
only when it proves rule switching, fractional accumulation, duplicate locking,
insufficient-balance finality, transaction rollback, and restoration of the
pre-run row counts. Exact expected metrics are maintained in
[Acceptance Matrix](acceptance.md#cpm-mysql-billing-gate).

### Redis

Redis is required outside `local`/`testing` for serving event buffering, app
rate limits, and Cron locks. `prod`/`staging` must fail fast when
`REDIS_PASSWORD` is missing instead of falling back to in-memory stores.
IP geo uses the MySQL durable queue and canonical store by default; Redis is
only used for IP geo when `IP_GEO_REPOSITORY=redis` is explicitly configured.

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
attempts, and prefer IP allowlisting or TLS when available. The deployment env
validator fails staging and production when the password is shorter than 32
characters, `FLUSHALL`/`FLUSHDB`/`CONFIG` are absent from the declared disabled
command inventory, or authentication-failure alerting is not declared enabled.
The inventory is not proof of the provider's live ACL, so deployment acceptance
must also run a non-destructive ACL dry-run against the hosted Redis service.
Run the backend readiness command against the exact staging or production env
file before enabling traffic; it performs an authenticated write/read/TTL
round-trip, checks the Redis version and password policy, and uses `ACL DRYRUN`
without executing dangerous commands:

```powershell
cd backend
composer run redis:readiness -- --env-file=C:\vertoad\env\staging.env
```

### IP Geo Store

Production and staging should keep the default durable adapter:

```text
IP_GEO_REPOSITORY=database
IP_GEO_VISIBILITY_TIMEOUT_SECONDS=300
```

The `ip-geo-resolve` Cron job leases rows from `ip_geo_lookup_tasks`, resolves
them through the active `serving.geo_provider` registry, and writes canonical
records to `ip_geo_records`. `ip_geo_lookup_request_ids` indexes every request
ID associated with a lookup so operations request-correlation queries can find
serving, tracking, click, risk, and admin lookup activity by the same
`request_id`.

`serving.geo_provider.cache_ttl_seconds` is the canonical record freshness
window for the database adapter. Expired or missing records are queued for
asynchronous refresh; serve/track/click/risk requests continue with unknown geo
instead of waiting for a provider.

`IP_GEO_REPOSITORY=memory` is only for local/testing. `IP_GEO_REPOSITORY=redis`
is retained as an explicit optional adapter for experiments, but the production
baseline is MySQL persistence.

`serving.geo_provider` is versioned business configuration, not an environment
JSON blob. Its release contract includes `enabled`, `include_builtins`,
`providers[]`, `batch_size`, `max_attempts`, `retry_backoff_seconds`,
`cache_ttl_seconds`, `queue_source`, and `default_country_code`. Provider entries
use stable `id`, HTTPS `endpoint_template`, `fields`, `regions`, `weight`,
`timeout_seconds`, optional `headers`, and optional `api_key_env_var`. The value
of an API key is stored only in the external deployment secret named by
`api_key_env_var`; it must never be written into a config version. Built-in
no-key providers can bootstrap local/staging, while production routing and
failover are changed through provider region/weight policy without changing the
serve code.

Register `GET /api/v1/cron/jobs/ip-geo-resolve/run` with the external scheduler
and monitor pending, processing, failed, and dead task counts. The authenticated
`POST /api/v1/operations/ip-geo/lookup` endpoint is only for administrator log
diagnostics, accepts only `ip_address`, and is audited. It must never become a
synchronous dependency of serve, track, click, or risk handling. Before enabling
traffic, retain the real Cloudflare gate described in
[Acceptance Matrix](acceptance.md#cloudflare-real-ip-gate); unit tests or a
direct origin request do not prove `CF-Connecting-IP` behavior.

### Operations Correlation Logs

Migration `20260618050000_create_operation_correlation_log_tables.php` creates
the durable `operation_system_logs` and `operation_risk_decision_logs` tables and
their request, endpoint, IP, subject, and serving-context indexes. They augment
audit logs, PHP/API errors, webhook deliveries, serving events, and IP geo lookup
tasks; they do not replace those source records. Secondary system/risk writes
are best-effort and must not change the primary error, serve, track, or click
response when an operations-log repository is temporarily unavailable.

The request middleware creates or accepts one `request_id` at HTTP entry. Every
record produced by that request must reuse it; repositories and secondary log
writers must not generate independent IDs. Operators use:

- `GET /api/v1/operations/request-correlations` for filters including
  `request_id`, actor/user, action, subject, IP, endpoint, `entry_type`, and time;
- `GET /api/v1/operations/request-correlations/{request_id}` for grouped
  request drilldown and the normalized vertical timeline;
- `POST /api/v1/operations/ip-geo/lookup` for an audited diagnostic lookup.

Search and grouped results are redacted by default. They require
`ops.dashboard.read.platform` or `ops.error_log.read_redacted.platform` as
documented by each route. Raw PHP/API context remains behind
`ops.error_log.view_raw.platform`, and every raw-context view is audited.

Before release, run the targeted repository/action/OpenAPI tests and the hosted
browser acceptance gate. The hosted result must show one stable request ID across
error, system, and audit records; working table and vertical-timeline views;
default redaction; audit-on-view; and cleanup of temporary MySQL, Redis, browser,
and process resources. See [Acceptance Matrix](acceptance.md).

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
ASSET_S3_MAX_READ_BYTES=262144000
ASSET_S3_SNAPSHOT_CACHE_CONTROL="public, max-age=31536000, immutable"
ASSET_S3_SERVER_SIDE_ENCRYPTION=
CRON_ASSET_SNAPSHOT_BATCH_SIZE=25
CRON_ASSET_SNAPSHOT_LEASE_SECONDS=300
CRON_ASSET_SNAPSHOT_MAX_ATTEMPTS=3
CRON_ASSET_SNAPSHOT_RETRY_BACKOFF_SECONDS=300
CRON_ASSET_SNAPSHOT_FFMPEG_BINARY=C:\tools\ffmpeg\bin\ffmpeg.exe
CRON_ASSET_SNAPSHOT_FFMPEG_TIMEOUT_SECONDS=30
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

Upload confirmation validates the authoritative object through the authenticated
S3 API, persists the asset, and queues a durable snapshot job. It returns
`snapshot_status=pending` without waiting for image or video processing. The
protected `asset-snapshot-generate` Cron job later verifies the stored checksum,
generates PNG/WebP/thumbnail artifacts, uploads them under an
organization-scoped derived-object key, and changes the asset status to `ready`.
Retryable failures use a lease and bounded exponential backoff; permanent or
exhausted failures become `failed` and remain inspectable rather than blocking
the request path.

`ASSET_S3_MAX_READ_BYTES` must be an integer of at least `209715200` bytes so it
cannot undercut the supported video upload ceiling. Generated artifacts use
`ASSET_S3_SNAPSHOT_CACHE_CONTROL`; optional server-side encryption accepts empty,
`AES256`, `aws:kms`, or explicit `R2-AES256` for a Cloudflare R2 account
endpoint. R2 automatically encrypts objects at rest with AES-256 but does not
return AWS SSE-S3 metadata, so `R2-AES256` readiness records provider-managed
evidence. All snapshot Cron numeric settings must be
positive integers. PHP GD must include WebP support, and the configured FFmpeg
binary must be executable by the backend service account.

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

### Private Withdrawal Payment Proof Storage

Payment receipts contain financial and personal data and must not be stored in
the public creative asset bucket. Staging and production require a dedicated
private S3-compatible bucket:

```text
WITHDRAWAL_PROOF_S3_ENDPOINT=https://private-minio.example.com
WITHDRAWAL_PROOF_S3_REGION=us-east-1
WITHDRAWAL_PROOF_S3_BUCKET=vertoad-withdrawal-proofs-prod
WITHDRAWAL_PROOF_S3_ACCESS_KEY_ID=<secret>
WITHDRAWAL_PROOF_S3_SECRET_ACCESS_KEY=<secret>
WITHDRAWAL_PROOF_S3_PATH_STYLE_ENDPOINT=true
WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION=AES256
WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES=10485760
```

The endpoint must use HTTPS. `WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES` must remain
`10485760`, matching the API and database payment-proof limit. Its endpoint + bucket pair must differ from both
the public `S3_*` asset location and the `BACKUP_S3_*` backup target. Do not
publish this bucket through a CDN or anonymous bucket policy. The API signs a
provider-encrypted PUT and later reads the object through authenticated S3 calls
to compute SHA-256 and validate MIME, size, magic bytes, and provider encryption
evidence. AWS/MinIO modes validate returned SSE metadata; R2 uses `R2-AES256`
and its documented managed AES-256 guarantee. Clients never provide trusted
proof checksums.

### Dedicated Backup Storage

Backups use the independent `BACKUP_S3_*` configuration documented in the
[backup and restore runbook](runbooks/backup-restore.md). The backend rejects a
staging/production backup endpoint without HTTPS and rejects a backup target
that resolves to the same endpoint and bucket as primary `S3_*` object storage.
AWS/MinIO targets report configured SSE metadata; Cloudflare R2 targets may use
explicit `R2-AES256` provider-managed AES-256 evidence.
This keeps a primary bucket deletion or credential incident from destroying the
recovery copy at the same time.

The protected `backup-create` job processes one queued backup. The protected
`backup-restore` job processes one staging-only restore request. Production
must keep `BACKUP_RESTORE_ALLOWED_ENVIRONMENTS=staging`, so restore remains
unavailable even to an authenticated operator.

Migration `20260710020000_create_operation_backup_jobs.php` is the durable job
ledger. A completed backup is not release evidence unless its trusted
`manifest_sha256` matches a `vertoad-backup-manifest-v2` object, every MySQL,
configuration, and source object matches exact bytes plus SHA-256, and the backup
provider reports the configured server-side encryption, or R2 readiness records
the provider-managed AES-256 evidence. Critical sources are
`assets`, `withdrawal_proofs`, and `archive`; the independent `BACKUP_S3_*`
target must not match any source endpoint and bucket. A staging restore must also
produce `vertoad-restore-evidence-v1` and independently verify the restored
objects in each source. In-memory tests cannot replace this hosted rehearsal;
follow [Backup And Restore](runbooks/backup-restore.md) and retain its required
evidence before promotion.

### Archive / DuckDB Cold Data

Production and staging must use the real DuckDB + S3-compatible archive
adapters. Local and test environments may use deterministic/fixture adapters so
unit tests do not require DuckDB or object storage.

Required runtime variables outside `local`/`testing`:

```text
ARCHIVE_WRITER=duckdb-s3
ARCHIVE_COLD_QUERY_RUNNER=duckdb-s3
ARCHIVE_RAW_EVENTS_BASE_OBJECT_KEY=s3://<archive-bucket>/raw-events
ARCHIVE_QUERY_RESULTS_BASE_OBJECT_KEY=s3://<archive-bucket>/query-results
ARCHIVE_DUCKDB_BINARY=C:\tools\duckdb\duckdb.exe
ARCHIVE_TEMP_DIR=C:\vertoad\archive-tmp
ARCHIVE_COMMAND_TIMEOUT_SECONDS=120
ARCHIVE_MAX_SCANNED_OBJECTS=500
ARCHIVE_MAX_RESULT_BYTES=10485760
```

`archive-parquet` writes real Parquet partition objects through the DuckDB CLI
using `event_type/date/hour` paths and uploads them through the same
S3-compatible SDK configuration used for R2/S3. `duckdb-cold-query` downloads
completed manifest objects to `ARCHIVE_TEMP_DIR`, creates a DuckDB `archive`
view over those Parquet files, executes a single read-only `SELECT`, and uploads
the JSON result object to `ARCHIVE_QUERY_RESULTS_BASE_OBJECT_KEY`.

Event tables are MySQL monthly partitions with a `p_future` catch-all partition.
Run `partition-maintenance` before archive and aggregate jobs so the lookahead
window is created before new traffic lands in future months.

Partition maintenance variable:

```text
CRON_PARTITION_MAINTENANCE_LOOKAHEAD_MONTHS=3
```

`partition-maintenance` checks both `raw_events` and `ad_serving_events`. If
`p_future` already contains rows, the job fails closed and does not reorganize
that table; investigate the unexpected future-dated rows before retrying.

The external scheduler should call jobs in this order for cold data:

```text
GET /api/v1/cron/jobs/partition-maintenance/run
GET /api/v1/cron/jobs/redis-events-consume/run
GET /api/v1/cron/jobs/aggregate-statistics/run
GET /api/v1/cron/jobs/archive-parquet/run
GET /api/v1/cron/jobs/duckdb-cold-query/run
```

Recommended cadence: run `partition-maintenance` daily in staging and
production, and manually after changing `CRON_PARTITION_MAINTENANCE_LOOKAHEAD_MONTHS`.
The job is idempotent when all required monthly partitions already exist.

Before first staging deployment, run the destructive MySQL partition rehearsal
against a disposable MySQL 8 database:

```powershell
$env:VERTOAD_MYSQL_PARTITION_REHEARSAL='1'
$env:VERTOAD_MYSQL_PARTITION_REHEARSAL_CONNECT_TIMEOUT_SECONDS='3'
composer run test:mysql-partition-rehearsal -- --now=2026-10-15T00:00:00+00:00
```

The rehearsal resets the configured Phinx `testing` database, runs all
migrations, runs partition maintenance, and verifies both hot event tables have
the required monthly partitions plus `p_future`. The script refuses production-
looking database names unless
`VERTOAD_MYSQL_PARTITION_REHEARSAL_ALLOW_NON_TEST_DB=1` is set.

Keep staging and production on separate buckets or bucket-level isolation.
`ARCHIVE_TEMP_DIR` must be writable by the Apache/PHP user and should be on a
local disk with enough space for the largest configured query scan and result.
The DuckDB binary is an operational dependency; verify it during deployment with
the backend health check and targeted archive tests before enabling cold-query
jobs.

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
