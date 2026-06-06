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

