# Deploy Backend on Windows Server 2012

Target: Windows Server 2012, Apache 2.4, PHP 8.4.22, MySQL 8, Redis 8.8, and
the backend served from `backend/public`.

## Preconditions

- Staging server is on `dev`; production server is on `main` after a reviewed PR merge.
- Apache `DocumentRoot` points to `backend/public`, not the repository root.
- The backend runtime env file is copied from the matching template into a
  secret-managed absolute path outside the Git checkout.
- Run the following from an elevated PowerShell session so Apache, Phinx, CLI
  checks, and the web installer all resolve the same file:

```powershell
$runtimeEnv = "C:\vertoad\env\staging.env"
$env:VERTOAD_ENV_FILE = $runtimeEnv
[Environment]::SetEnvironmentVariable("VERTOAD_ENV_FILE", $runtimeEnv, "Machine")
```

  Use `C:\vertoad\env\prod.env` in production. Restart Apache after changing
  the machine-level value. Never copy the secret file into `backend/.env`.

## PHP TLS Trust Store

PHP HTTPS clients must verify provider certificates. Install the current curl
CA bundle for the exact PHP installation used by both Apache and the CLI; never
set AWS SDK, cURL, Guzzle, Turnstile, AI, or webhook clients to `verify=false`.

```powershell
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$phpExe = (Get-Command php.exe -ErrorAction Stop).Source
$phpDir = Split-Path -Parent $phpExe
$caFile = Join-Path $phpDir "cacert.pem"
$caHashFile = Join-Path $phpDir "cacert.pem.sha256"

Invoke-WebRequest -UseBasicParsing https://curl.se/ca/cacert.pem -OutFile $caFile
Invoke-WebRequest -UseBasicParsing https://curl.se/ca/cacert.pem.sha256 -OutFile $caHashFile

$expected = ((Get-Content -Raw $caHashFile).Trim() -split '\s+')[0]
$actual = (Get-FileHash -Algorithm SHA256 $caFile).Hash
if ($actual -ine $expected) { throw "curl CA bundle SHA-256 mismatch" }
```

Set both directives in the loaded `php.ini`, using the absolute path with
forward slashes:

```ini
curl.cainfo = "C:/path/to/php/cacert.pem"
openssl.cafile = "C:/path/to/php/cacert.pem"
```

Restart Apache, then verify the CLI and Apache use the same PHP installation and
non-empty CA paths:

```powershell
php --ini
php -r "foreach (['curl.cainfo','openssl.cafile'] as `$key) { `$path=ini_get(`$key); if (!is_string(`$path) || `$path==='' || !is_file(`$path)) { fwrite(STDERR, `$key.' is invalid'.PHP_EOL); exit(1); } echo `$key.'='.`$path.PHP_EOL; }"
Restart-Service Apache2.4
```

Treat the bundle as a maintained deployment dependency. Re-download it, verify
the published SHA-256, restart Apache, and rerun provider smoke tests during
regular certificate-store maintenance.

## Fresh Installation

Create a minimal secret file containing the target environment and a unique,
high-entropy installer token:

```text
APP_ENV=staging
INSTALL_TOKEN=<at least 32 characters and 12 distinct characters>
```

Validate this bootstrap file before exposing the installer:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 `
  -Env staging -Path C:\vertoad\env\staging.env -InstallerBootstrap
Restart-Service Apache2.4
```

Open `https://api.example.com/install`, complete the database, administrator,
organization, and public endpoint form, and record the generated public SPA
OAuth client ID. This first-party client has no secret and permits only
Authorization Code + refresh-token grants with S256 PKCE. Configure the same ID
as `VITE_OAUTH_CLIENT_ID` in the frontend deployment. Remote installation
requires HTTPS, matching-origin CSRF validation,
and the installer token. On success the installer atomically updates the same
external env file, creates OAuth keys, writes `backend/storage/install.lock`,
and clears `INSTALL_TOKEN`; `/install` is then permanently disabled.

Add the remaining Redis, S3/R2, withdrawal-proof, backup, archive, Turnstile,
Cloudflare, and AI settings to the external env file. It must then pass the full
runtime check:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\verify-deployment-env.ps1 -Env staging -Path C:\vertoad\env\staging.env
```

Use `-Env prod -Path C:\vertoad\env\prod.env` for production. The committed
`*.example.env` files are templates and should keep failing strict staging/prod
checks until placeholders are replaced outside Git.

The runtime file must define `SDK_PUBLIC_BASE_URL` and `ADS_PUBLIC_BASE_URL` as
HTTP(S) origins/base URLs; staging and production values must use HTTPS. Do not use `APP_URL`, `SDK_URL`, or `ADS_URL` as
substitutes, and do not include `/vertoad-sdk.js` in the SDK base value.

The host must also provide `mysqldump.exe` and `mysql.exe` at the configured
`BACKUP_MYSQL_DUMP_BINARY` and `BACKUP_MYSQL_RESTORE_BINARY` paths. Configure a
dedicated HTTPS `BACKUP_S3_*` target and writable `BACKUP_TEMP_DIR`; see
[Backup And Restore](backup-restore.md). Production restore must remain disabled.
Also configure a dedicated private HTTPS `WITHDRAWAL_PROOF_S3_*` bucket with
SSE enabled. It must not reuse the public asset bucket or backup target.

Verify snapshot runtime dependencies from the same PHP installation and service
account used by Apache before accepting the deployment:

```powershell
php -r "if (!extension_loaded('gd') || !function_exists('imagewebp')) { fwrite(STDERR, 'GD WebP support missing' . PHP_EOL); exit(1); } echo 'GD WebP support ready' . PHP_EOL;"
& $env:CRON_ASSET_SNAPSHOT_FFMPEG_BINARY -version
```

The external env file must define `ASSET_S3_MAX_READ_BYTES`, snapshot cache
control, and all `CRON_ASSET_SNAPSHOT_*` values. Use a positive FFmpeg timeout,
bounded attempts, and an absolute FFmpeg path on hosted Windows deployments.

## Upgrade An Installed Environment

```powershell
cd backend
git fetch --all --prune
git checkout dev
git pull --ff-only
composer install --no-dev --classmap-authoritative
vendor\bin\phinx migrate -e production
powershell -ExecutionPolicy Bypass -File .\scripts\healthcheck.ps1 -Url "https://api.example.com/api/v1/health"
```

For production, use `git checkout main` before `git pull --ff-only`.
`phinx.php` and the API both load the absolute file referenced by
`VERTOAD_ENV_FILE`; the deployment shell must set it even when the machine-level
value is already configured for Apache.

## Refresh Runtime Cache

Use the protected Cron API from an allowed operator IP:

```powershell
Invoke-RestMethod -Method Get `
  -Headers @{ "X-Cron-Token" = $env:CRON_API_TOKEN } `
  "https://api.example.com/api/v1/cron/jobs/config-cache-refresh/run"
```

The shared secret is accepted only in the `X-Cron-Token` header. The legacy
`token` query parameter is rejected even when a valid header is also present.
Never place the Cron token in a URL because proxy and Apache access logs record
request URLs.

Configure the external scheduler to treat HTTP 200 as a completed or lock-skipped
invocation, HTTP 404 as an unknown job configuration error, and HTTP 500 as a
job execution failure requiring its retry or alert policy. A failed
`backup-check`, including missing operational controls, follows the HTTP 500 path.

## Health Checks

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\healthcheck.ps1 -Url "https://api.example.com/api/v1/health"
Invoke-RestMethod -Method Get -Headers @{ "X-Cron-Token" = $env:CRON_API_TOKEN } "https://api.example.com/api/v1/cron/status"
```

Expected evidence:

- Composer install exits 0 and does not install dev packages.
- Phinx migrations exit 0.
- `composer run openapi:check` reports `documented_routes=105`.
- Health endpoint returns HTTP 200.
- Cron status lists the registered jobs, including `config-cache-refresh`,
  `ip-geo-resolve`, `asset-snapshot-generate`, `backup-create`,
  `backup-restore`, `partition-maintenance`, and `webhook-retry`.
- MySQL contains `cpm_billing_accumulators`,
  `cpm_billing_event_allocations`, `ip_geo_records`,
  `ip_geo_lookup_tasks`, `ip_geo_lookup_request_ids`,
  `operation_system_logs`, `operation_risk_decision_logs`, and
  `operation_backup_jobs` after migration. Run the CPM rehearsal only against a
  separate fully migrated `_test` database; never against staging or production.
- A staging asset upload initially returns `snapshot_status=pending`; after an
  `asset-snapshot-generate` Cron invocation it returns `ready` with accessible
  PNG, WebP, and thumbnail URLs. Exercise an image and a short video before
  production traffic.

## Notes

- Do not use Windows Task Scheduler, system cron, systemd, or always-on workers.
- External schedulers call protected GET Cron API endpoints with fixed key plus IP allowlist.
- Keep staging and production databases, Redis prefixes, R2/S3 buckets, OAuth callback URLs, and business config versions isolated.
