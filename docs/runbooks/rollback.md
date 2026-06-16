# Rollback Runbook

Use the smallest rollback that restores service.

## Backend Code Rollback

```powershell
cd backend
git fetch --all --prune
git checkout main
git pull --ff-only
composer install --no-dev --classmap-authoritative
vendor\bin\phinx migrate -e production
powershell -ExecutionPolicy Bypass -File .\scripts\healthcheck.ps1 -Url "https://api.example.com/api/v1/health"
```

For staging, use `dev` instead of `main`.

If the fix is a source revert, revert through Git and redeploy the branch rather
than editing files directly on the server.

## Business Config Rollback

Use the implemented operations config rollback endpoint with a privileged
operator session:

```powershell
Invoke-RestMethod -Method Post `
  -Headers @{ Authorization = "Bearer <admin-access-token>" } `
  "https://api.example.com/api/v1/operations/config/versions/<version_id>/rollback"
```

Then refresh runtime cache:

```powershell
Invoke-RestMethod -Method Get `
  -Headers @{ "X-Cron-Token" = $env:CRON_API_TOKEN } `
  "https://api.example.com/api/v1/cron/jobs/config-cache-refresh/run"
```

## Frontend Rollback

- In Cloudflare Pages, promote the previous successful deployment for the same environment.
- If branch state caused the issue, revert through PR and let Pages rebuild from `main` or `dev`.
- Verify the SPA and SDK asset URL after promotion or rebuild.

## Database Notes

- Do not run destructive migration rollback on production unless a written recovery plan names the exact migration and data impact.
- Prefer forward fixes for schema changes.
- If data repair is needed, capture SQL, operator, timestamp, affected rows, and rollback evidence.

## Recovery Evidence

- Backend health returns HTTP 200.
- Cron status is reachable from an allowed operator IP.
- `config-cache-refresh` completes after config rollback.
- The targeted acceptance scenario from [Acceptance Matrix](../acceptance.md) has fresh evidence.
