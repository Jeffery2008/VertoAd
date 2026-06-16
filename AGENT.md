# VertoAD Agent Guide

This file is the operating guide for future Codex agents working on VertoAD.
Read this before making plans, writing code, changing docs, or running project
commands.

## Project Identity

VertoAD is a full advertising network and ad delivery platform with three first
class portals:

- Admin console for platform operations, review, billing, risk, support, logs,
  configuration, and reporting.
- Advertiser console for organizations, points recharge, campaigns, creatives,
  targeting, budgets, reports, OAuth/API clients, webhooks, and support.
- Publisher console for organizations, site verification, ad slots, SDK
  integration, revenue reports, withdrawals, and support.

The authoritative product and technical target is `goal.md`. This file records
agent behavior, constraints, and self-evolution rules. If `goal.md` and this
file conflict, stop and resolve the documentation conflict before implementing.

Current backend runtime target: PHP 8.4.22.

## Non-Negotiable Architecture

- Repository shape: parent repo plus two Git submodules, `frontend` and
  `backend`.
- Branch/deploy flow: `dev` deploys to staging; `main` deploys to production;
  staging to production requires a PR merge.
- Frontend: React + Vite + pnpm, shadcn/ui, ECharts, Modern SaaS Ad Console
  style, deployed to Cloudflare Pages.
- Backend: PHP 8.4.22 + Slim 4 on Apache 2.4, compatible with Windows Server
  2012.
- Backend data layer: Doctrine DBAL + Repository pattern; Phinx for migrations.
- Database: MySQL 8.
- Cache/queue/locks: Redis 8.8.0 cloud app, exposed via shared IP and dedicated
  external port, currently protected by strong password only.
- Object storage: S3-compatible API through AWS S3 SDK; initial provider is
  Cloudflare R2.
- Network: Cloudflare proxy in front of frontend, API, SDK, ad serving, and
  assets.
- Background work: protected Cron API called externally by GET with fixed key
  plus IP allowlist. Do not assume system cron, Windows Task Scheduler, systemd,
  or always-on workers.
- IP geo is a backend middleware plus async queue and canonical geo store. Ad
  serving, track, click, and risk paths must not synchronously call external IP
  geo providers.

## Product Rules

- Billing uses platform points, not direct cash balance. 100 points = 1 CNY.
- Advertiser spend, campaign budgets, publisher earnings, reversals, and
  withdrawals are all represented in points.
- Ledger history is append-only. Never mutate historical ledger entries; use
  reversal or adjustment entries with reason and audit metadata.
- Recharge keys must be viewable again by privileged admins. Store encrypted
  plaintext plus a validation hash, and audit every view.
- Publisher withdrawals are manual: request, review, mark paid, attach proof or
  note.
- Supported billing models are CPM and CPC. CPA is not a billing model, but
  full conversion attribution is required for ROI reporting.
- Campaign budgets support total, daily, and hourly caps.
- Valid impressions require iframe visibility threshold and dwell time.
- Valid clicks require redirect tracking, deduplication, fraud checks, and a
  prior valid impression where applicable.
- Publisher sites require domain ownership verification. After site
  verification, ad slots can be self-created without admin review.

## Ad Delivery And Creative Rules

- Publisher integration is JS SDK plus sandbox iframe.
- The SDK must be available as a hosted script and an npm package.
- The SDK stores a first-party `viewer_id` on the publisher domain; do not rely
  on third-party cookies.
- Ad serving uses quality-weighted bidding with targeting, bid, budget,
  frequency cap, historical CTR, quality score, and risk score.
- Ad serving cache lives in Redis and must be invalidated when review, budget,
  targeting, or configuration changes.
- Geo targeting reads `canonical_geo_code` from the canonical IP geo store.
  Missing or stale geo queues an async lookup for the protected `ip-geo-resolve`
  Cron job; unknown geo must not block serving and may only exclude candidates
  that require an explicit geo match.
- The `serving.geo_provider` business config is the async provider registry:
  `enabled`, `include_builtins`, `providers[]`, `batch_size`, `max_attempts`,
  `retry_backoff_seconds`, `cache_ttl_seconds`, `queue_source`, and
  `default_country_code`. Provider entries use stable `id`, HTTPS
  `endpoint_template`, `fields` mappings, `regions`, `weight`,
  `timeout_seconds`, optional `api_key_env_var`, and optional `headers`.
  Provider secrets must be referenced through deployment secrets, never stored
  as config values.
- Built-in free IP geo providers are allowed for local/staging and no-key
  startup. Production selection must be controlled through
  `include_builtins`, provider region/weight/failover policy, and field
  mappings rather than ad-serving code changes.
- Landing page clicks must go through platform redirect tracking.
- Do not allow advertiser-uploaded arbitrary HTML or JavaScript.
- Supported creative types: image, text, Fabric structured creative, and
  restricted video.
- Creative editor uses Fabric.js. Store Fabric JSON plus asset references, and
  generate PNG/WebP snapshots for preview, review, and fallback.
- Video upload is restricted and not transcoded server-side. Validate format,
  size, duration, resolution, MIME, and magic bytes.

## Data, Analytics, And Storage Rules

- Event ingestion path: serve/track/click writes to Redis buffer first; Cron API
  jobs batch events into MySQL.
- MySQL event tables must be time partitioned for hot data.
- Raw events are retained permanently, but hot data is archived to S3-compatible
  object storage as Parquet by `event_type/date/hour`.
- Aggregated report tables stay in MySQL permanently.
- Cold data queries are asynchronous DuckDB jobs reading Parquet from object
  storage.
- Required analytics include impressions, clicks, CTR, spend, revenue, geo,
  device, browser, resolution, time, campaign/ad/slot/site dimensions, video
  funnel, iframe-only interaction heatmap, invalid traffic, risk score, ROI,
  and conversion attribution.
- Conversion tracking supports both browser pixel and Server API. Default
  attribution is last-click with configurable windows.

## Security And Compliance Rules

- OAuth2 is a core platform feature, implemented with `league/oauth2-server`.
- First-party SPA uses Authorization Code + PKCE.
- Third-party server clients support Client Credentials and Authorization Code.
- Access tokens are short-lived; refresh tokens rotate and are revocable.
- API paths are versioned as `/api/v1/...`.
- API responses use a JSON envelope with `data`, `error`, `meta`, and
  `request_id`.
- OpenAPI 3.1 is the contract source for public APIs.
- Use Cloudflare Turnstile for high-risk human verification entries. Do not
  implement custom Proof of Work unless the product direction changes.
- RBAC plus fine-grained permission codes is required.
- MFA is optional for all users, including admins.
- Sensitive operations require audit logs.
- PHP/API runtime errors must be captured into the database and shown in an
  operations dashboard.
- Operations APIs must support request-correlation drilldown across audit logs,
  PHP/API errors, system logs, webhook deliveries, serve/track/click events,
  risk decisions, and IP geo lookup tasks. Filters include `request_id`, actor,
  action, subject, IP, endpoint, and time range, with timeline-ready entries for
  the admin logs page.
- `request_id` is the primary correlation key. Within one HTTP request, audit
  logs, error logs, system logs, webhook records, serving/tracking/click
  records, risk decisions, and IP geo lookup tasks must reuse the request entry
  ID instead of generating independent IDs.
- Admin real-time IP geo lookup is an authenticated and audited operations
  endpoint for log/support diagnostics only. It accepts only `ip_address`; the
  backend `serving.geo_provider` policy controls provider selection and
  canonical store persistence, and ad delivery must not depend on this endpoint.
- Full raw error context is visible only to super admins.
- Business configuration is managed in the admin UI, versioned, auditable, and
  rollback-capable. `.env` is only for base infrastructure secrets such as DB
  connection and application master key.
- Logs are currently allowed to store raw content. Treat this as high risk:
  restrict access, audit views, and avoid expanding exposure.
- Redis is currently protected by strong password only. Treat this as high
  risk: use long random credentials, disable dangerous commands when possible,
  isolate prefixes/users where available, and add failure alerts.

## AI Review, Fraud, And Feature Flags

- AI review uses an OpenAI-compatible API. Provider base URL, API key, model,
  and prompts are configurable.
- AI review checks creative snapshots, video snapshots, Fabric text, ad copy,
  landing URL, and fetched landing-page summary.
- AI review is a pre-review step; human final review is required.
- Fraud detection is offline training plus online rule scoring. Do not put
  real-time model inference in the ad request path.
- Online fraud scoring uses stored risk features/scores from MySQL or Redis.
- High-risk events are not billed or enter review.
- Feature flags are a full grayscale platform supporting environment,
  organization, user, role, percentage, time window, site, and ad slot.

## Development Standards

- Prefer small, bounded modules with explicit interfaces. Do not create giant
  service classes or UI files.
- Backend services must separate controllers, services, repositories,
  validators, DTO/request models, and infrastructure providers.
- Database migrations must be forward-safe and reviewed with rollback or
  remediation notes.
- Public API changes require OpenAPI updates in the same change.
- Money/points logic must be deterministic and covered by tests.
- Any code touching ledger, billing, OAuth, ad serving, tracking, or permissions
  requires tests before it is considered complete.
- Do not store generated files, local env files, secrets, or build artifacts in
  Git.
- Do not introduce a framework or service that conflicts with Windows Server
  2012 + Apache + PHP 8.4.22 deployment unless the architecture document is first
  updated and approved.

## Frontend Standards

- Use shadcn/ui primitives and a restrained Modern SaaS Ad Console style.
- Use ECharts for dashboards and analytics.
- Keep operational UI dense, scannable, and task-focused. Avoid marketing-style
  landing pages for product consoles.
- Use responsive constraints so tables, filters, toolbars, cards, dialogs, and
  editor panels do not overlap on desktop or mobile.
- Use icons for common tool actions where available.
- The ad editor must remain a real tool, not a static mockup.

## Testing And Verification

Use a full testing pyramid:

- Backend unit tests for repositories, services, ledger, budget, OAuth, fraud,
  and validators.
- Backend integration tests for MySQL, Redis, S3-compatible storage, Turnstile
  mock, and AI provider mock.
- API contract tests to verify OpenAPI and implementation match.
- Security tests for auth, permissions, OAuth PKCE, refresh rotation, rate
  limits, CORS, CSRF where applicable, and webhook signatures.
- Frontend component tests for forms, tables, dashboards, permissions, and
  editor interactions.
- E2E tests for login, recharge key redemption, campaign creation, creative
  upload, review, site verification, ad slot creation, SDK delivery, click
  redirect, conversion attribution, and withdrawal request.
- Performance checks for serve/track/click throughput, Redis backlog, MySQL
  partition queries, DuckDB archive queries, and presigned uploads.

Before claiming completion, run the relevant verification commands and report
what passed. If verification cannot run, state exactly why.

## Self-Evolution Rules

This file must evolve with the project. Future agents must update `AGENT.md`
when any of the following changes:

- Product scope or role behavior changes.
- Backend, frontend, database, Redis, storage, deployment, or network
  architecture changes.
- Billing, ledger, points, recharge key, withdrawal, or revenue-share rules
  change.
- OAuth, RBAC, Turnstile, logging, audit, or security policy changes.
- Event ingestion, raw retention, archive, analytics, attribution, or DuckDB
  query strategy changes.
- AI review, fraud scoring, or feature flag behavior changes.
- Repository layout, branch policy, deployment flow, or environment strategy
  changes.
- New high-risk implementation lessons are learned during development.

When updating this file:

1. Update the relevant rule in place instead of appending contradictory notes.
2. If a decision supersedes a prior rule, explicitly remove or rewrite the old
   rule.
3. Keep this file actionable for a coding agent; avoid vague product language.
4. Cross-check `goal.md`; update it too when the product/architecture source of
   truth changes.
5. Add a dated entry to the change log below.

## Change Log

- 2026-06-06: Backend runtime target updated to PHP 8.4.22 and synced with
  `goal.md`.
- 2026-06-06: Initial agent guide created from `goal.md` and the product/tech
  route decisions made during planning.
