# VertoAD Architecture

## Boundary

The parent repository contains cross-cutting documentation and deployment
orchestration. Product code belongs in the two child repositories:

- `frontend`: browser console, hosted SDK, npm SDK package, developer docs.
- `backend`: REST API, OAuth2, ad serving, tracking, accounting, background
  jobs, migrations, and operational tooling.

## Environments

- `dev` deploys to staging.
- `main` deploys to production.
- Staging and production use separate MySQL databases, Redis credentials, R2
  buckets, OAuth callback URLs, Cloudflare settings, and system configuration.

## Request Domains

- `app.vertoad.example`: unified SPA for admins, advertisers, and publishers.
- `api.vertoad.example`: REST API and OAuth2 endpoints.
- `ads.vertoad.example`: ad serve, iframe render, click redirect, tracking.
- `sdk.vertoad.example`: hosted JavaScript SDK.
- `assets.vertoad.example`: creative and snapshot delivery.
- `docs.vertoad.example`: developer documentation.

## Data Flow

1. Advertisers redeem recharge keys into platform points.
2. Advertisers create campaigns and creatives.
3. AI pre-review produces risk tags; human review makes final approval.
4. Publishers verify sites, create ad slots, and install the SDK.
5. The SDK creates a sandbox iframe served from the ads domain.
6. Serve/track/click events enter Redis first; IP geo lookups enter the durable
   MySQL lookup queue and may use Redis only when explicitly configured.
7. Protected Cron API jobs flush events into MySQL, resolve queued IP geo
   lookups into the canonical MySQL store, and aggregate reports.
8. Old hot event partitions are archived to S3-compatible Parquet.
9. Cold report queries run asynchronously through DuckDB.

## Security Defaults

- API responses use `{ data, error, meta, request_id }`.
- OAuth2 uses Authorization Code + PKCE for the first-party SPA.
- All sensitive operations write audit logs.
- Raw error context is restricted to super admins.
- Request correlation is a first-class platform primitive: operation errors, audit logs, system logs, webhook deliveries, serving events, risk decisions, and IP geo lookups are all linked by `request_id` for operations debugging.
- `request_id` is resolved once at the HTTP entrypoint and must stay stable across all logs emitted by that request; audit, error, and system logs must not generate separate IDs for the same request.
- IP geo is resolved asynchronously through a provider registry, durable MySQL
  queue, and MySQL canonical store; serving endpoints must accept unknown geo.
  Admin operations may perform audited real-time IP geo lookup for log
  investigation, but that lookup is not a serving dependency. The canonical
  store keeps `ip_hash`, `canonical_geo_code`, provider metadata, freshness
  timestamps, and redacted raw payload summaries.
- Redis strong-password-only exposure is treated as high risk and must use long
  random credentials, dangerous command restrictions where supported, isolated
  prefixes/users, and failure alerts.
