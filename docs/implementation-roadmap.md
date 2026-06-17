# VertoAD Implementation Roadmap

This roadmap decomposes `goal.md` into staged engineering work for future
subagents. Keep product requirements in `goal.md`; use this document to assign
bounded implementation phases across the parent repo, `frontend`, and `backend`.

## Operating Rules

- Do foundation and contracts before feature UI or service work.
- Every phase that changes public behavior must update OpenAPI, permissions,
  migrations, audit events, and tests in the same submodule change.
- Parent repo work is limited to cross-cutting docs and deployment orchestration.
- Frontend and backend work happens in their respective submodules.
- Preserve branch flow: `dev` to staging, PR merge to `main` for production.

## Phase 0: Repo And Deploy Foundation

Goal: make the split repository, environment model, and deployment process
repeatable before product features land.

Dependencies: none.

Frontend deliverables:
- Vite/pnpm baseline, shadcn/ui setup, route shell for admin/advertiser/publisher
  portals, shared auth layout, ECharts dependency, SDK package workspace shape.
- Cloudflare Pages build settings for `dev` and `main`.

Backend deliverables:
- Slim 4 skeleton on PHP 8.4.22, Apache public root, Doctrine DBAL, Phinx,
  repository/service/controller layout, JSON envelope middleware, request IDs.
- Environment loader limited to infrastructure secrets; healthcheck endpoint.
- Base migrations for users, organizations, permissions, config versions, audit
  logs, error logs, OAuth bootstrap tables, and system settings.

Contracts deliverables:
- Initial OpenAPI 3.1 layout with envelope schema, auth errors, pagination,
  request ID, and versioned `/api/v1` paths.
- Deployment docs for staging/prod isolation, Cloudflare domains, R2 buckets,
  Redis credentials, MySQL, and Cron API security.

Tests deliverables:
- Frontend build smoke test.
- Backend PHPUnit bootstrap, migration smoke test, healthcheck test, envelope
  middleware test, and deployment healthcheck script.

## Phase 1: Frontend I18n And Console Workflows

Goal: establish the unified SPA structure and task flows for all three portals.

Dependencies: Phase 0 contracts, auth placeholders, route shell.

Frontend deliverables:
- I18n system with language switch, message extraction convention, and route
  titles for admin, advertiser, and publisher workflows.
- Dense SaaS console shell: sidebar, top bar, organization switcher, role-aware
  navigation, tables, filters, drawers, dialogs, empty/error/loading states.
- Admin workflows for users, organizations, review queues, billing operations,
  configuration, logs, reports, support, and feature flags.
- Advertiser workflows for recharge, campaigns, creatives, targeting, budgets,
  reports, OAuth clients, webhooks, and support.
- Publisher workflows for site verification, slots, SDK instructions, revenue,
  withdrawals, and support.

Backend deliverables:
- Read-only fixture or mock endpoints where backend domains are not complete,
  clearly marked and removed as real APIs land.
- Permission metadata endpoint for navigation and UI gating.

Contracts deliverables:
- Frontend route inventory mapped to required permissions and API endpoints.
- Shared enum definitions for statuses, billing models, review states, site
  verification methods, withdrawal states, and audit event types.

Tests deliverables:
- Component tests for shell, navigation permission gating, tables, forms, i18n
  fallback, and responsive layout.
- E2E smoke for login placeholder, portal switching, and core route access.

## Phase 2: Backend Auth, RBAC, OAuth, And Platform Security

Goal: complete identity, organization access, OAuth2, and high-risk controls.

Dependencies: Phase 0 schema conventions, Phase 1 permission inventory.

Frontend deliverables:
- Login, registration, password reset, optional MFA setup, organization/member
  management, role assignment, OAuth authorization consent, OAuth client UI, API
  key display rules, and Turnstile challenge surfaces.

Backend deliverables:
- User auth, sessions or token bridge for SPA, password reset, optional MFA,
  organization membership, RBAC plus fine-grained permission codes.
- `league/oauth2-server` with Authorization Code + PKCE, Client Credentials,
  refresh token rotation, revocation, scoped third-party clients, and consent.
- Cloudflare Turnstile verification for high-risk entries.
- Redis-backed rate limiting by IP, user, organization, client, and endpoint.
- Audit logging for login, permission, OAuth, MFA, and sensitive admin actions.

Contracts deliverables:
- OpenAPI auth, users, organizations, roles, permissions, OAuth clients, token
  management, consent, Turnstile, and rate-limit error schemas.
- Security matrix for role permissions and tenant boundaries.

Tests deliverables:
- Unit and integration tests for auth, RBAC, tenant isolation, OAuth PKCE,
  refresh rotation, revocation, Turnstile mock, rate limits, CORS/CSRF posture,
  and audit logs.

## Phase 3: Ledger, Recharge, Budget, And Withdrawal

Goal: implement deterministic points accounting and manual payout operations.

Dependencies: Phase 2 identity, permissions, audit logs.

Frontend deliverables:
- Advertiser balance, recharge key redemption, ledger history, campaign budget
  controls, spend records, and billing reports.
- Admin recharge key batch generation, privileged key plaintext view, ledger
  adjustment/reversal, withdrawal review, payment proof/note upload, and audit
  views.
- Publisher earnings ledger, withdrawal request, withdrawal status, and payout
  history.

Backend deliverables:
- Append-only points ledger with deterministic balance calculations, source
  references, reversal/adjustment entries, and concurrency controls.
- Recharge key batches with encrypted plaintext, validation hash, redemption,
  privileged view auditing, and one-time use enforcement.
- Budget reservation/spend primitives for total, daily, and hourly caps.
- Publisher revenue share configuration, withdrawal request/review/paid/reject
  flows, proof object storage, and admin notes.

Contracts deliverables:
- OpenAPI for ledger, recharge keys, redemption, budgets, revenue share config,
  withdrawals, proof uploads, and audit events.
- Points arithmetic and state-transition contract notes.

Tests deliverables:
- Ledger unit tests, concurrent redemption tests, budget cap tests, reversal and
  adjustment tests, withdrawal state-machine tests, permission tests, and S3
  mock tests for proof uploads.

## Phase 4: Creative Review, Assets, AI, And Advertiser Campaigns

Goal: let advertisers create safe creatives and campaigns that can be reviewed.

Dependencies: Phase 2 auth/RBAC, Phase 3 budget primitives, object storage.

Current status:
- Creative template/design/version persistence and API contract are implemented
  for the Fabric designer slice. The backend owns platform and organization
  templates, organization-owned designs, append-only design versions,
  permission checks, request IDs, audit events, OpenAPI schemas, and contract
  tests.
- The frontend designer consumes the typed creative API, loads platform plus
  organization templates, applies Fabric JSON through the adapter, saves either
  an initial design or a new backend version, renders backend history apart
  from local autosaves, and keeps the workflow fully localized.
- Remaining Phase 4 work still includes the broader creative library,
  campaign CRUD completion, AI/human review queue expansion, video validation,
  and end-to-end campaign launch coverage.

Frontend deliverables:
- Creative library for image, text, Fabric structured creative, and restricted
  video.
- Fabric.js editor with layers, text, image, shapes, filters, history,
  undo/redo, autosave, templates, version history, preview snapshots, and
  fallback rendering.
- Campaign creation/edit flows for targeting, schedule, CPM/CPC bids, budgets,
  landing pages, review status, AI results, and human review feedback.
- Admin review queues for AI pre-review output and human final decisions.

Backend deliverables:
- Presigned asset upload/confirm flow driven by
  `system_config_versions.assets.upload_policy`, including upload intent TTL,
  blocked extensions/content types, per-type allowed content types, magic bytes,
  size, dimensions, video duration/resolution, and snapshot jobs.
- S3/R2 endpoint, bucket, public base URL, and access secrets remain deployment
  runtime settings; upload limits are not `.env` variables.
- Creative, template, campaign, targeting, schedule, bid, landing page, and
  review state models.
- AI review provider abstraction for OpenAI-compatible APIs with configurable
  base URL, key, model, prompts, and inputs from snapshots, Fabric text, copy,
  landing URL, and fetched landing summary.
- Human review decisions, rejection reasons, cache invalidation events, and
  audit logs.

Contracts deliverables:
- OpenAPI for uploads, creatives, templates, campaigns, targeting, review,
  AI-review configuration, and review webhooks.
- Creative JSON schema and documentation for the policy-backed upload
  constraints.

Tests deliverables:
- Upload validator tests, Fabric JSON schema tests, AI provider mock tests,
  campaign validation tests, review state-machine tests, permission tests, and
  frontend editor/component smoke tests.

## Phase 5: Publisher Site, Slot, SDK, And Iframe Delivery Shell

Goal: allow publishers to verify inventory and integrate the ad SDK safely.

Dependencies: Phase 2 org permissions, Phase 4 approved creative model.

Frontend deliverables:
- Publisher site creation, HTML meta/DNS TXT/file verification instructions,
  verification retry/status UI, slot creation, size presets, responsive rules,
  SDK code generator, debug mode, and integration docs.
- Admin inventory views for sites, slots, verification history, and slot health.

Backend deliverables:
- Site verification tokens, verification checks for meta/DNS/file, domain
  ownership history, site status, and audit logs.
- Slot model with preset/custom/responsive sizes and self-service creation after
  site verification.
- Hosted SDK artifact endpoint, npm package release path, SDK config format,
  first-party `viewer_id` storage design, sandbox iframe bootstrap, fallback
  placeholder, and iframe renderer for approved creative types.

Contracts deliverables:
- OpenAPI for publisher sites, verification, slots, SDK config, iframe bootstrap,
  and integration docs data.
- SDK public API contract, event callback contract, sandbox attribute policy,
  and iframe message protocol.

Tests deliverables:
- Verification tests with DNS/HTTP mocks, slot validation tests, SDK unit tests,
  iframe sandbox tests, viewer ID persistence tests, and E2E publisher install
  smoke.

## Phase 6: Ad Serving, Events, Redis, Cron, And Fraud Scoring

Goal: deliver ads, track valid events, buffer them in Redis, and bill safely.

Dependencies: Phases 3, 4, and 5.

Frontend deliverables:
- Admin operations dashboards for serve health, Redis backlog, invalid traffic,
  risk queues, request correlations, IP geo lookups, feature flags, and config cache state.
- Advertiser and publisher report placeholders fed by aggregate endpoints.

Backend deliverables:
- Serve endpoint with quality-weighted bidding using targeting, bid, budgets,
  frequency caps, historical CTR, quality score, risk score, and Redis caches.
- Cache invalidation on review, budget, targeting, slot, campaign, and business
  config changes.
- Track endpoint for valid impressions with iframe visibility threshold and
  dwell time; click redirect endpoint with deduplication, prior impression
  checks, fraud rules, and 302 landing redirect.
- IP geo provider registry, asynchronous lookup queue, canonical geo store, and admin lookup endpoint that never block serving.
- Redis event buffers, rate limits, frequency caps, locks, and backlog metrics.
- Protected GET Cron API with fixed key, IP allowlist, Redis locks, idempotent
  jobs for event consumption, aggregation, AI queues, fraud feature computation,
  token cleanup, cache refresh, backup checks, and webhook retry.
- Offline fraud feature pipeline and online rule scoring without model inference
  in the ad request path.

Contracts deliverables:
- OpenAPI for serve, track, click redirect metadata, Cron endpoints, fraud
  queues, request correlation, IP geo lookup, feature flags, and operational metrics.
- Event schemas for serve, impression, click, video funnel, iframe interaction,
  conversion, invalid traffic, and risk decisions.

Tests deliverables:
- Candidate selection tests, budget stop tests, cache invalidation tests,
  frequency cap tests, impression validity tests, click dedupe/fraud tests,
  Redis integration tests, Cron lock/idempotency tests, and serve/track/click
  performance checks.

## Phase 7: Reporting, Attribution, Archive, And DuckDB

Goal: make analytics durable across hot MySQL data and cold Parquet archives.

Dependencies: Phase 6 event ingestion and aggregation.

Frontend deliverables:
- Admin, advertiser, and publisher dashboards for impressions, clicks, CTR,
  spend, revenue, geo, device, browser, resolution, time, campaign/ad/slot/site,
  video funnel, iframe heatmap, invalid traffic, risk score, ROI, attribution,
  and cold query job results.
- Async report job status UI and export/download flows.

Backend deliverables:
- Time-partitioned MySQL hot event tables, permanent aggregate tables, and
  report query repositories.
- Conversion pixel and Server API, last-click attribution with configurable
  windows, ROI/CVR/path analysis, and webhook events.
- Parquet archive jobs partitioned by `event_type/date/hour`, permanent raw
  event retention policy, archive manifests, and restore/query metadata.
- Async DuckDB jobs reading S3-compatible Parquet and persisting result sets.

Contracts deliverables:
- OpenAPI for reports, attribution, conversion pixel/Server API, async cold
  query jobs, exports, archive status, and webhook payloads.
- Report dimension/metric catalog and Parquet partition schema.

Tests deliverables:
- Report aggregation tests, attribution tests, conversion API security tests,
  partition query tests, Parquet archive tests, DuckDB object-storage query
  tests, export tests, and dashboard component tests.

## Phase 8: Operations, Logs, Security Hardening, And Recovery

Goal: close operational risk before production cutover.

Dependencies: all prior phases.

Frontend deliverables:
- Operations dashboards for PHP/API errors, request IDs, raw error access,
  audit logs, config versions, rollback, backups, Redis risk, Cloudflare IP
  parsing, Cron job health, webhook failures, and security events.
- Admin tools for business configuration, feature flags, backup status, restore
  drill evidence, support tickets, and permission-sensitive log viewing.

Backend deliverables:
- PHP/API error capture into database, super-admin-only raw context, redaction
  boundaries where feasible, audit-on-view, request correlation, and IP geo lookup/admin debugging.
- Versioned business configuration center with rollback, cache refresh,
  validation, and full audit history.
- Webhook signing, retry, failure logs, and delivery status.
- Backup and restore checks for MySQL, object storage key metadata, config
  versions, and staging recovery drills.
- Redis hardening checklist implementation where provider supports it: long
  random credentials, dangerous command restrictions, isolated users/prefixes,
  failure alerts, and key namespace inventory.
- Final security review for auth, permissions, OAuth, Turnstile, rate limits,
  CORS/CSRF, webhook signatures, logging access, and deployment secrets.

Contracts deliverables:
- OpenAPI for operations logs, audit search, config versions, feature flags,
  backup status, webhook delivery logs, support tickets, and security events.
- Production readiness checklist and runbooks for deploy, rollback, incident
  response, Redis exposure, archive repair, and restore.

Tests deliverables:
- Permission tests for raw logs and config rollback, error-capture tests,
  webhook signature/retry tests, backup metadata tests, restore drill checklist,
  security regression tests, and final E2E acceptance scenarios from `goal.md`.

## Cross-Phase Acceptance Gates

- Public API changes include OpenAPI updates and contract tests.
- Ledger, billing, OAuth, ad serving, tracking, permissions, and Cron changes
  include backend tests before completion.
- Frontend feature work includes component tests for forms/tables/permission
  gates and E2E smoke for critical workflows.
- Deployment work documents staging/prod differences and includes a healthcheck.
- Operations work proves request IDs connect UI errors, API logs, and audit
  records.
- No phase is production-ready until sensitive operations are audited and role
  access is verified.
