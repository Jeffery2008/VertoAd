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

### AI Review

AI creative pre-review is part of the production review workflow and must use a
real OpenAI-compatible provider outside `local`/`testing`. `prod`/`staging` must
fail fast when the provider identity is incomplete instead of falling back to the
deterministic local provider.

Required runtime variables:

```text
AI_REVIEW_BASE_URL
AI_REVIEW_API_KEY
AI_REVIEW_MODEL
```

Recommended runtime variables:

```text
AI_REVIEW_PROMPT
AI_REVIEW_TIMEOUT_SECONDS
AI_REVIEW_MAX_INPUT_TOKENS
AI_REVIEW_MAX_OUTPUT_TOKENS
AI_REVIEW_TEMPERATURE
```

Keep staging and production on separate provider credentials or API keys, and
rotate the key through the deployment secret store instead of committing it to
the repository.
