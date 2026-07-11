# Deploy Backend on Windows Server 2012

Target: Windows Server 2012, Apache 2.4, PHP 8.4.22, MySQL 8, Redis 8.8, and
the backend served from `backend/public`.

## Preconditions

- Staging server is on `dev`; production server is on `main` after a reviewed PR merge.
- Apache `DocumentRoot` points to `backend/public`, not the repository root.
- The backend runtime env file is copied from the matching template into a
  secret-managed path, has real values, and passes:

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

## Deploy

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

## Refresh Runtime Cache

Use the protected Cron API from an allowed operator IP:

```powershell
Invoke-RestMethod -Method Get `
  -Headers @{ "X-Cron-Token" = $env:CRON_API_TOKEN } `
  "https://api.example.com/api/v1/cron/jobs/config-cache-refresh/run"
```

## Health Checks

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\healthcheck.ps1 -Url "https://api.example.com/api/v1/health"
Invoke-RestMethod -Method Get -Headers @{ "X-Cron-Token" = $env:CRON_API_TOKEN } "https://api.example.com/api/v1/cron/status"
```

Expected evidence:

- Composer install exits 0 and does not install dev packages.
- Phinx migrations exit 0.
- Health endpoint returns HTTP 200.
- Cron status lists the registered jobs, including `config-cache-refresh`,
  `backup-create`, and `backup-restore`.

## Notes

- Do not use Windows Task Scheduler, system cron, systemd, or always-on workers.
- External schedulers call protected GET Cron API endpoints with fixed key plus IP allowlist.
- Keep staging and production databases, Redis prefixes, R2/S3 buckets, OAuth callback URLs, and business config versions isolated.
