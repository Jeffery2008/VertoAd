# VertoAD Subagent Backlog

This backlog turns `docs/implementation-roadmap.md` into independent
worker-sized tasks. Each task is scoped so a future worker can take one item,
touch only the listed area, and verify it without coordinating broad refactors.

Global rules for all workers:

- Read `goal.md`, `AGENT.md`, and `docs/implementation-roadmap.md` before
  editing.
- Parent repo changes are docs/deploy orchestration only.
- Frontend and backend changes happen only inside their own submodules.
- Public API behavior changes must include OpenAPI updates and contract tests.
- Ledger, billing, OAuth, ad serving, tracking, permissions, and Cron work must
  include backend tests.

## Task 01: Frontend i18n Foundation

- Repo/scope: frontend
- Module/files area: `frontend/src/i18n/**`, route title helpers, app bootstrap
  wiring, locale switch UI in the shared shell.
- Prerequisites: Phase 0 route shell exists; no real auth dependency required.
- Acceptance checks/commands:
  - `cd frontend && pnpm install`
  - `cd frontend && pnpm test -- i18n`
  - `cd frontend && pnpm build`
  - Manual check: switching languages changes route titles and shell labels.
- Conflict boundaries / files not to touch: do not change backend; do not edit
  campaign, ledger, SDK, or editor feature pages except to consume translated
  labels.

## Task 02: Role-Aware Console Navigation

- Repo/scope: frontend
- Module/files area: `frontend/src/layouts/**`, `frontend/src/navigation/**`,
  permission-gated route metadata.
- Prerequisites: permission inventory or mock permission endpoint shape from
  Phase 1.
- Acceptance checks/commands:
  - `cd frontend && pnpm test -- navigation`
  - `cd frontend && pnpm test -- permissions`
  - `cd frontend && pnpm build`
  - Manual check: admin, advertiser, and publisher nav sets hide unauthorized
    entries.
- Conflict boundaries / files not to touch: do not implement backend
  permissions; do not edit billing, OAuth, SDK, or reporting modules beyond nav
  route registration.

## Task 03: Shared Workflow Tables And States

- Repo/scope: frontend
- Module/files area: shared data table, filters, drawer, dialog, empty, error,
  loading, and pagination components.
- Prerequisites: shadcn/ui baseline and route shell.
- Acceptance checks/commands:
  - `cd frontend && pnpm test -- table`
  - `cd frontend && pnpm test -- states`
  - `cd frontend && pnpm build`
  - Manual check: table toolbar, filter drawer, empty state, and error state fit
    desktop and mobile widths.
- Conflict boundaries / files not to touch: do not create domain-specific API
  calls; do not touch backend or SDK package files.

## Task 04: Auth Screens And Turnstile Surfaces

- Repo/scope: frontend
- Module/files area: login, registration, password reset, MFA setup, Turnstile
  challenge component, auth form validation.
- Prerequisites: Phase 2 auth OpenAPI draft or backend endpoint stubs.
- Acceptance checks/commands:
  - `cd frontend && pnpm test -- auth`
  - `cd frontend && pnpm test -- turnstile`
  - `cd frontend && pnpm build`
  - Manual check: high-risk forms can render a Turnstile challenge and submit a
    challenge token.
- Conflict boundaries / files not to touch: do not implement OAuth consent UI in
  this task; do not change backend authentication logic.

## Task 05: Organization Members And Role Assignment UI

- Repo/scope: frontend
- Module/files area: organization switcher, member list, invite/edit/remove
  dialogs, role assignment forms, permission hints.
- Prerequisites: Task 02 navigation permission metadata; backend org/RBAC
  endpoints or typed mocks.
- Acceptance checks/commands:
  - `cd frontend && pnpm test -- organization`
  - `cd frontend && pnpm test -- role`
  - `cd frontend && pnpm build`
  - Manual check: a user without role-management permission cannot open mutate
    actions.
- Conflict boundaries / files not to touch: do not edit OAuth client screens,
  billing pages, publisher site flows, or backend migrations.

## Task 06: OAuth Client And Consent UI

- Repo/scope: frontend
- Module/files area: advertiser OAuth client list/create/detail pages,
  one-time secret display, authorization consent page, token revocation UI.
- Prerequisites: Phase 2 OAuth OpenAPI endpoints or typed mocks; auth shell.
- Acceptance checks/commands:
  - `cd frontend && pnpm test -- oauth`
  - `cd frontend && pnpm build`
  - Manual check: client secret is shown once, consent lists requested scopes,
    and revoke actions require confirmation.
- Conflict boundaries / files not to touch: do not modify backend OAuth server;
  do not touch recharge keys or SDK settings.

## Task 07: Backend User Auth And Password Reset

- Repo/scope: backend
- Module/files area: auth controllers, request validators, password hashing,
  reset token service, repositories, migrations, OpenAPI auth paths.
- Prerequisites: Phase 0 Slim/DBAL/Phinx skeleton and JSON envelope middleware.
- Acceptance checks/commands:
  - `cd backend && composer install`
  - `cd backend && vendor/bin/phpunit tests/Auth`
  - `cd backend && vendor/bin/phpunit tests/Contract/Auth`
  - Manual check: login, logout/token bridge, registration, and password reset
    return the standard `{data,error,meta,request_id}` envelope.
- Conflict boundaries / files not to touch: do not implement OAuth2 server,
  RBAC role management, ledger, or ad serving in this task.

## Task 08: Backend RBAC And Tenant Isolation

- Repo/scope: backend
- Module/files area: permissions, roles, organization membership, tenant
  boundary middleware, repositories, migrations, OpenAPI permission paths.
- Prerequisites: Task 07 auth identity; Phase 1 permission inventory.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Rbac`
  - `cd backend && vendor/bin/phpunit tests/Security/TenantIsolationTest.php`
  - `cd backend && vendor/bin/phpunit tests/Contract/Permissions`
  - Manual check: cross-organization access attempts return authorization
    errors with request IDs.
- Conflict boundaries / files not to touch: do not edit OAuth token issuance,
  ledger balance logic, publisher site verification, or reporting queries.

## Task 09: Backend OAuth2 Server

- Repo/scope: backend
- Module/files area: `league/oauth2-server` integration, Authorization Code +
  PKCE, Client Credentials, refresh rotation, revocation, consent, OpenAPI OAuth
  paths.
- Prerequisites: Task 07 auth and Task 08 RBAC; OAuth bootstrap tables exist.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/OAuth`
  - `cd backend && vendor/bin/phpunit tests/Security/OAuthPkceTest.php`
  - `cd backend && vendor/bin/phpunit tests/Contract/OAuth`
  - Manual check: refresh token reuse is rejected and audited.
- Conflict boundaries / files not to touch: do not change frontend OAuth UI; do
  not modify ledger, SDK, Cron, or archive modules.

## Task 10: Turnstile, Rate Limits, And Security Audit Events

- Repo/scope: backend
- Module/files area: Turnstile provider, Redis-backed rate limiter, high-risk
  endpoint guards, login/OAuth/permission audit events, OpenAPI rate-limit
  errors.
- Prerequisites: Task 07 auth; Redis connection abstraction; audit log table.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Security/TurnstileTest.php`
  - `cd backend && vendor/bin/phpunit tests/Security/RateLimitTest.php`
  - `cd backend && vendor/bin/phpunit tests/Audit`
  - Manual check: rate-limit responses include standard envelope and
    `request_id`.
- Conflict boundaries / files not to touch: do not implement business config
  center or operations dashboards; do not alter OAuth token internals beyond
  guard integration.

## Task 11: Append-Only Points Ledger Core

- Repo/scope: backend
- Module/files area: ledger migrations, ledger repository, deterministic balance
  service, reversal/adjustment primitives, audit metadata, OpenAPI ledger paths.
- Prerequisites: Task 08 RBAC and audit logging.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Ledger`
  - `cd backend && vendor/bin/phpunit tests/Security/LedgerPermissionTest.php`
  - Manual check: no endpoint mutates historical ledger rows; corrections append
    reversal or adjustment entries.
- Conflict boundaries / files not to touch: do not implement recharge keys,
  campaign budget spend, withdrawals, ad serving, or reporting aggregation.

## Task 12: Recharge Key Batch And Redemption

- Repo/scope: backend
- Module/files area: recharge key batch migrations, encrypted plaintext storage,
  validation hash, redemption service, privileged view audit, OpenAPI recharge
  paths.
- Prerequisites: Task 11 ledger core; application master key configuration.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Billing/RechargeKeyTest.php`
  - `cd backend && vendor/bin/phpunit tests/Billing/ConcurrentRedemptionTest.php`
  - `cd backend && vendor/bin/phpunit tests/Audit/RechargeKeyViewAuditTest.php`
  - Manual check: the same key cannot be redeemed twice under concurrent
    requests.
- Conflict boundaries / files not to touch: do not change campaign budgets,
  withdrawal state machine, frontend recharge UI, or ad serving.

## Task 13: Budget Caps And Spend Primitives

- Repo/scope: backend
- Module/files area: campaign budget models, total/daily/hourly cap service,
  spend reservation, release/commit flows, ledger integration, OpenAPI budget
  paths.
- Prerequisites: Task 11 ledger core; campaign IDs can be referenced by
  fixtures or pending campaign model.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Billing/BudgetCapTest.php`
  - `cd backend && vendor/bin/phpunit tests/Billing/SpendReservationTest.php`
  - Manual check: insufficient balance or exceeded caps stop spend without
    negative balances.
- Conflict boundaries / files not to touch: do not implement full campaign CRUD,
  creative review, publisher earnings, or serve selection.

## Task 14: Publisher Earnings And Withdrawal Flow

- Repo/scope: backend
- Module/files area: revenue share config, publisher earnings ledger entries,
  withdrawal request/review/paid/reject state machine, proof upload metadata,
  OpenAPI withdrawal paths.
- Prerequisites: Task 11 ledger core; Task 08 RBAC; S3-compatible storage
  abstraction.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Billing/WithdrawalTest.php`
  - `cd backend && vendor/bin/phpunit tests/Billing/RevenueShareTest.php`
  - `cd backend && vendor/bin/phpunit tests/Storage/WithdrawalProofTest.php`
  - Manual check: paid, rejected, revoked, and resubmitted states are audited.
- Conflict boundaries / files not to touch: do not edit recharge keys, campaign
  budgets, frontend withdrawal pages, or report dashboards.

## Task 15: Frontend Billing And Withdrawal Workflows

- Repo/scope: frontend
- Module/files area: advertiser balance, recharge redemption, ledger history,
  admin recharge batches, key plaintext view, publisher withdrawal request, admin
  withdrawal review.
- Prerequisites: Tasks 11, 12, and 14 backend APIs or typed mocks.
- Acceptance checks/commands:
  - `cd frontend && pnpm test -- billing`
  - `cd frontend && pnpm test -- withdrawal`
  - `cd frontend && pnpm build`
  - Manual check: plaintext key view and withdrawal payment actions require
    confirmation and show audit-sensitive messaging.
- Conflict boundaries / files not to touch: do not change backend billing
  services; do not edit campaign editor, SDK, or reporting charts.

## Task 16: Asset Upload And Creative Validation

- Repo/scope: backend
- Module/files area: presigned upload/confirm endpoints, image/video validators,
  magic-byte checks, size/dimension/duration rules, snapshot job enqueue,
  OpenAPI asset paths.
- Prerequisites: S3-compatible storage abstraction; Task 08 RBAC.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Assets`
  - `cd backend && vendor/bin/phpunit tests/Storage/PresignedUploadTest.php`
  - Manual check: invalid MIME, extension, magic bytes, dimensions, and video
    duration are rejected before creative approval.
- Conflict boundaries / files not to touch: do not implement Fabric editor UI,
  campaign CRUD, AI review, or ad serving.

## Task 17: AI Review Provider And Review State Machine

- Repo/scope: backend
- Module/files area: OpenAI-compatible AI provider abstraction, configurable
  review prompts/model/base URL, review queue, state transitions, human final
  decision service, OpenAPI review paths.
- Prerequisites: Task 16 creative assets; business config storage or temporary
  provider config table.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Review/AiProviderTest.php`
  - `cd backend && vendor/bin/phpunit tests/Review/ReviewStateMachineTest.php`
  - `cd backend && vendor/bin/phpunit tests/Contract/Review`
  - Manual check: AI can only pre-review and human decision is required before
    active delivery.
- Conflict boundaries / files not to touch: do not implement frontend review
  queue, Fabric editor, ad serving selection, or archive jobs.

## Task 18: Frontend Creative And Review Workflows

- Repo/scope: frontend
- Module/files area: creative library, upload dialogs, Fabric editor shell,
  snapshot preview, campaign review status, admin review queue.
- Prerequisites: Tasks 16 and 17 backend APIs or typed mocks; Fabric.js
  dependency.
- Acceptance checks/commands:
  - `cd frontend && pnpm test -- creative`
  - `cd frontend && pnpm test -- review`
  - `cd frontend && pnpm build`
  - Manual check: image, text, Fabric, and video creative forms surface
    validation and review results without layout overlap.
- Conflict boundaries / files not to touch: do not edit backend review services;
  do not implement full ad serving SDK or reporting dashboards.

## Task 19: Publisher Site Verification Backend

- Repo/scope: backend
- Module/files area: site model, verification token service, HTML meta/DNS
  TXT/file verification checks, verification history, audit logs, OpenAPI site
  paths.
- Prerequisites: Task 08 RBAC; HTTP and DNS mock test utilities.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Publisher/SiteVerificationTest.php`
  - `cd backend && vendor/bin/phpunit tests/Contract/PublisherSites`
  - Manual check: verified sites can be distinguished from pending/rejected
    sites and all retry attempts are recorded.
- Conflict boundaries / files not to touch: do not implement slot CRUD, frontend
  publisher UI, SDK bootstrap, or ad serving.

## Task 20: Publisher Slot Backend And API Contract

- Repo/scope: backend
- Module/files area: slot model, preset/custom/responsive size validation,
  self-service slot creation after site verification, slot health metadata,
  OpenAPI slot paths.
- Prerequisites: Task 19 site verification backend.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Publisher/SlotTest.php`
  - `cd backend && vendor/bin/phpunit tests/Security/PublisherSlotPermissionTest.php`
  - `cd backend && vendor/bin/phpunit tests/Contract/PublisherSlots`
  - Manual check: unverified sites cannot create active slots.
- Conflict boundaries / files not to touch: do not modify SDK, iframe renderer,
  campaign targeting, or reporting modules.

## Task 21: Publisher Site And Slot Frontend

- Repo/scope: frontend
- Module/files area: publisher site creation, verification instructions,
  retry/status UI, slot creation, size presets, responsive rules, SDK snippet
  preview.
- Prerequisites: Tasks 19 and 20 backend APIs or typed mocks.
- Acceptance checks/commands:
  - `cd frontend && pnpm test -- publisher`
  - `cd frontend && pnpm test -- slot`
  - `cd frontend && pnpm build`
  - Manual check: meta, DNS TXT, and verification-file instructions are copyable
    and scoped to the selected site.
- Conflict boundaries / files not to touch: do not edit backend publisher APIs;
  do not implement hosted SDK package logic or ad serving.

## Task 22: SDK Package And Sandbox Iframe Bootstrap

- Repo/scope: frontend
- Module/files area: hosted SDK package workspace, SDK config parser,
  first-party `viewer_id` storage, lazy loading, sandbox iframe creation,
  message protocol, fallback placeholder.
- Prerequisites: Task 20 slot API contract; approved creative iframe bootstrap
  contract.
- Acceptance checks/commands:
  - `cd frontend && pnpm test -- sdk`
  - `cd frontend && pnpm test -- iframe`
  - `cd frontend && pnpm build`
  - Manual check: hosted-script and npm-package entry points create the same
    iframe protocol and persist `viewer_id` on publisher origin.
- Conflict boundaries / files not to touch: do not edit backend serve/track/click
  logic; do not change publisher site management UI except SDK snippet inputs.

## Task 23: Ad Serve Selection And Redis Cache

- Repo/scope: backend
- Module/files area: serve endpoint, quality-weighted candidate selection,
  targeting filters, bid/budget checks, frequency caps, Redis cache snapshots,
  cache invalidation hooks, OpenAPI serve paths.
- Prerequisites: Tasks 13, 17, and 20; Redis abstraction exists.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Serving/CandidateSelectionTest.php`
  - `cd backend && vendor/bin/phpunit tests/Serving/CacheInvalidationTest.php`
  - `cd backend && vendor/bin/phpunit tests/Serving/FrequencyCapTest.php`
  - Manual check: review, budget, targeting, slot, campaign, and config changes
    invalidate affected serve cache keys.
- Conflict boundaries / files not to touch: do not implement event ingestion,
  click redirect billing, SDK code, or report aggregation.

## Task 24: Track, Click Redirect, Event Buffer, And Billing

- Repo/scope: backend
- Module/files area: track endpoint, click redirect endpoint, valid impression
  rules, click dedupe, prior-impression checks, fraud rule gate, Redis event
  buffer, CPM/CPC billing integration, OpenAPI event paths.
- Prerequisites: Task 23 serve selection; Task 11 ledger; Task 13 budgets.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Serving/ImpressionValidityTest.php`
  - `cd backend && vendor/bin/phpunit tests/Serving/ClickFraudTest.php`
  - `cd backend && vendor/bin/phpunit tests/Billing/AdEventBillingTest.php`
  - Manual check: invalid impressions/clicks do not bill advertisers or credit
    publishers.
- Conflict boundaries / files not to touch: do not implement Cron consumers,
  archive jobs, frontend SDK internals, or reporting dashboards.

## Task 25: Protected Cron API And Background Jobs

- Repo/scope: backend
- Module/files area: protected GET Cron controller, fixed-key plus IP allowlist
  guard, Redis distributed locks, idempotent jobs for event consumption,
  aggregation, AI queue, fraud features, token cleanup, cache refresh, backup
  checks, webhook retry.
- Prerequisites: Tasks 10, 17, and 24; Redis lock abstraction.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Cron`
  - `cd backend && vendor/bin/phpunit tests/Cron/LockIdempotencyTest.php`
  - `cd backend && vendor/bin/phpunit tests/Security/CronAuthTest.php`
  - Manual check: repeated Cron calls with the same lock window do not double
    consume or double bill events.
- Conflict boundaries / files not to touch: do not implement serve endpoint
  selection, frontend operations UI, DuckDB archive querying, or backup restore
  runbooks.

## Task 26: Reporting Aggregates And Dashboards

- Repo/scope: frontend/backend
- Module/files area: backend aggregate report repositories and OpenAPI report
  paths; frontend admin/advertiser/publisher ECharts dashboards and filter
  forms.
- Prerequisites: Task 25 event aggregation; shared metric and dimension catalog.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Reporting`
  - `cd backend && vendor/bin/phpunit tests/Contract/Reports`
  - `cd frontend && pnpm test -- reports`
  - `cd frontend && pnpm build`
  - Manual check: dashboards show impressions, clicks, CTR, spend, revenue,
    geo, device, browser, resolution, time, campaign/ad/slot/site, invalid
    traffic, and risk-score dimensions.
- Conflict boundaries / files not to touch: do not edit ledger transaction
  logic, serve selection, archive jobs, or unrelated workflow pages.

## Task 27: Attribution, Archive, And DuckDB Cold Queries

- Repo/scope: backend
- Module/files area: conversion pixel, Server API, last-click attribution,
  configurable windows, Parquet archive jobs by `event_type/date/hour`, archive
  manifests, async DuckDB query jobs, OpenAPI archive/query paths.
- Prerequisites: Task 25 Cron API; Task 26 reporting aggregates; object storage
  abstraction.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Attribution`
  - `cd backend && vendor/bin/phpunit tests/Archive`
  - `cd backend && vendor/bin/phpunit tests/Archive/DuckDbQueryTest.php`
  - Manual check: cold query jobs are asynchronous and persist result metadata
    without blocking API requests.
- Conflict boundaries / files not to touch: do not change frontend dashboards,
  serve/click billing, AI review, or operations log access.

## Task 28: Operations Logs, Config, Webhooks, And Security Hardening

- Repo/scope: frontend/backend
- Module/files area: backend PHP/API error capture, raw-context permissioning,
  audit-on-view, config versions and rollback, webhook signing/retry/failure
  logs, backup status, Redis hardening inventory; frontend operations dashboards
  and permission-sensitive log views.
- Prerequisites: Task 08 RBAC; Task 10 audit/rate-limit foundation; webhook
  event types from billing/review/reporting tasks.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Operations`
  - `cd backend && vendor/bin/phpunit tests/Security/RawLogPermissionTest.php`
  - `cd backend && vendor/bin/phpunit tests/Webhooks`
  - `cd frontend && pnpm test -- operations`
  - `cd frontend && pnpm build`
  - Manual check: only super admins can view full raw error context, and every
    raw-context view writes an audit event.
- Conflict boundaries / files not to touch: do not change core auth token
  issuance, ledger arithmetic, ad serving selection, or archive partition
  formats.

