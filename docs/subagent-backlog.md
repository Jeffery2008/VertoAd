# VertoAD Subagent Backlog

This backlog turns `docs/implementation-roadmap.md` into independent
worker-sized tasks. Each task is scoped so a future worker can take one item,
touch only the listed area, and verify it without coordinating broad refactors.

Global rules for all workers:

- Read `goal.md`, `AGENT.md`, and `docs/implementation-roadmap.md` before
  editing.
- Phase 2 auth/RBAC/OAuth implementation has a dedicated plan at
  `docs/superpowers/plans/2026-06-07-phase-2-auth-rbac-oauth.md`; use it before
  starting Tasks 04, 06, 07, 08, 09, or 10.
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

- Status: API contract slice completed in current implementation pass; remaining
  work exists for production verification probes, verification history, and
  fine-grained permission middleware.
- Coordination notes:
  - Backend/PHP implementation stayed in the PM thread to avoid conflicting
    writes across the Publisher domain, repositories, route actions, and tests.
  - OpenAPI-only work was delegated to Erdos (`gpt-5.5`, `xhigh`) with an
    exclusive write scope of `backend/docs/openapi.yaml`; it completed and was
    closed after PM verification.
- Implemented:
  - Persistent publisher site creation/listing support in the existing
    `sites` table, including `PublisherSite::name` hydration.
  - Authenticated `/api/v1/publisher/sites` create/list routes scoped by
    `organization_id`.
  - Authenticated verification challenge and verify routes for HTML meta, DNS
    TXT, and verification-file methods:
    `/api/v1/publisher/sites/{site_id}/verification-challenge` and
    `/api/v1/publisher/sites/{site_id}/verify`.
  - Cross-organization site access returns `publisher_site_not_found` rather
    than leaking site metadata.
  - OpenAPI Publisher paths and schemas for `PublisherSite`,
    `PublisherSiteVerificationChallenge`, create, verify, and error contracts.
- Verification completed:
  - `cd backend && vendor\bin\phpunit tests\PublisherRepositoryTest.php tests\Publisher\PublisherRouteIntegrationTest.php tests\PublisherRouteContractTest.php tests\Contract\PublisherOpenApiContractTest.php`
    -> 12 tests, 141 assertions, passing.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=61`.
  - `cd backend && composer test:coverage` -> 412 tests, 2950 assertions,
    Classes/Methods/Lines all 100%.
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

- Status: API contract slice completed in current implementation pass; remaining
  work exists for slot health metadata, permission middleware, frontend wiring,
  and serve/SDK integration.
- Coordination notes:
  - Backend/PHP implementation stayed in the PM thread because it shared
    repository interfaces and route app wiring with Task 19.
  - OpenAPI-only contract coverage was delegated to Erdos (`gpt-5.5`, `xhigh`)
    and reconciled by PM verification.
- Implemented:
  - `AdSlotRepository::listForSite()` and hydration for preset/custom,
    responsive, status, and responsive-rules metadata.
  - Authenticated `/api/v1/publisher/ad-slot-presets` route.
  - Authenticated `/api/v1/publisher/sites/{site_id}/slots` list/create routes,
    with unverified sites rejected before active slot creation.
  - Preset and custom slot creation through existing `AdSlotSetupService`
    validation, including responsive rule checks.
  - OpenAPI schemas for `PublisherAdSlot`, `PublisherAdSlotPresetMap`,
    responsive rules, and slot create requests.
- Verification completed:
  - `cd backend && vendor\bin\phpunit tests\AdSlotSetupServiceTest.php tests\PublisherRepositoryTest.php tests\Publisher\PublisherRouteIntegrationTest.php`
    -> included in targeted Publisher pass, passing.
  - `cd backend && vendor\bin\phpunit tests\Contract\PublisherOpenApiContractTest.php tests\PublisherRouteContractTest.php`
    -> 2 tests, 28 assertions, passing.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=61`.
  - `cd backend && composer test:coverage` -> 412 tests, 2950 assertions,
    Classes/Methods/Lines all 100%.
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

- Status: completed in current implementation slice.
- Coordination notes:
  - Backend delegated to Raman (`gpt-5.5`, `xhigh`) for reporting aggregate
    domain/repository/service/action/OpenAPI/tests.
  - Frontend delegated to Newton (`gpt-5.5`, `xhigh`) for reporting API client,
    typed dashboard data, dashboard dimension entries, and modern shadcn-like
    dashboard presentation.
  - PM integration pass aligned backend payload with frontend contract:
    `portal`, `organization_id`, `range`, `totals`, `series`, and
    `dimensions` with snake_case backend fields and camelCase frontend mapping.
- Final verification:
  - `cd backend && vendor\bin\phpunit tests\Reporting tests\Contract\Reports`
  - `cd backend && composer openapi:check`
  - `cd backend && composer test:coverage` -> 349 tests / 2324 assertions,
    Classes/Methods/Lines 100%.
  - `cd frontend && pnpm test -- src/api/reporting.test.ts`
  - `cd frontend && pnpm test:coverage` -> 30 test files / 199 tests,
    statements/branches/functions/lines 100%.
  - `cd frontend && pnpm build`
  - Visual QA screenshots:
    `vertoad-task26-admin-desktop.png`,
    `vertoad-task26-advertiser-mobile.png`.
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

- Status: completed in current implementation slice.
- Coordination notes:
  - Backend attribution RED tests delegated to Heisenberg (`gpt-5.5`,
    `xhigh`) for server API conversion, browser pixel conversion, last-click
    attribution, idempotent event IDs, and OpenAPI contract expectations.
  - Backend archive/cold-query RED tests delegated to Maxwell (`gpt-5.5`,
    `xhigh`) for Parquet-style partition manifests and asynchronous DuckDB
    cold-query job metadata.
  - Production implementation was integrated locally because Task 27 touches
    shared backend routing, DI, OpenAPI, and full coverage gates.
- Repo/scope: backend
- Module/files area: conversion pixel, Server API, last-click attribution,
  configurable windows, Parquet archive jobs by `event_type/date/hour`, archive
  manifests, async DuckDB query jobs, OpenAPI archive/query paths.
- Prerequisites: Task 25 Cron API; Task 26 reporting aggregates; object storage
  abstraction.
- Implemented:
  - Attribution domain/repository/service/actions for `/api/v1/attribution/conversions`
    and `/api/v1/attribution/pixel`, with JSON envelope responses, last-click
    model, default/override windows, and conversion-event idempotency.
  - Archive domain/repository/services/actions for `/api/v1/archive/jobs`,
    `/api/v1/archive/manifests/{manifest_id}`, `/api/v1/archive/cold-queries`,
    and `/api/v1/archive/cold-queries/{job_id}`.
  - OpenAPI 3.1 paths and schemas for conversion requests/results,
    attribution metadata, archive manifests/partitions, and cold-query jobs.
- Verification completed:
  - `cd backend && vendor\bin\phpunit tests\Attribution tests\Contract\Attribution tests\Archive tests\Contract\Archive`
    -> 21 tests, 116 assertions, passing.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=41`.
  - `cd backend && composer test:coverage` -> 370 tests, 2446 assertions,
    Classes/Methods/Lines all 100%.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Attribution`
  - `cd backend && vendor/bin/phpunit tests/Archive`
  - `cd backend && vendor/bin/phpunit tests/Archive/DuckDbQueryTest.php`
  - Manual check: cold query jobs are asynchronous and persist result metadata
    without blocking API requests.
- Conflict boundaries / files not to touch: do not change frontend dashboards,
  serve/click billing, AI review, or operations log access.

## Task 28: Operations Logs, Config, Webhooks, And Security Hardening

- Status: completed in current implementation slice.
- Coordination notes:
  - Backend RED contract tests delegated to Averroes (`gpt-5.5`, `xhigh`) for
    operation error capture, raw-context permissioning, config versions,
    webhook signing/retry, route contracts, OpenAPI expectations, and raw log
    permission tests.
  - Frontend operations UI delegated to Euclid (`gpt-5.5`, `xhigh`) for the
    admin-only operations panel, typed data/API surfaces, permission-sensitive
    raw context display, and shadcn-like low-noise panel styling.
  - PM integration completed backend production code, OpenAPI paths/schemas, DI
    wiring, coverage restoration, and frontend API contract realignment so the
    client now aggregates the actual backend operations endpoints instead of a
    synthetic dashboard payload.
- Implemented:
  - Backend operations domain/repository/service/action layer for PHP/API error
    logs, redacted list responses, super-admin raw context access with
    audit-on-view, config version creation/list/rollback, webhook delivery
    queue/deliver/retry, backup status, restore-drill evidence, and Redis
    hardening inventory.
  - Eight HTTP routes under `/api/v1/operations/...` for summary, error logs,
    raw context, config versions, rollbacks, webhook delivery lists, and
    webhook retries.
  - OpenAPI 3.1 Operations/Webhooks tags, route contracts, and schemas:
    `OperationsSummary`, `OperationErrorLog`, `ConfigVersion`,
    `WebhookDelivery`, `BackupStatus`, and `RedisHardeningInventory`.
  - Frontend admin operations dashboard gated to `module.key === "admin"` and
    `admin.operations.view`, with request IDs, gated/authorized raw context,
    config rollback readiness, webhook retry status, backup drill state, and
    Redis hardening risk indicators.
- Verification completed:
  - `cd backend && vendor\bin\phpunit tests\Operations tests\Webhooks tests\Contract\Operations tests\Security\RawLogPermissionTest.php`
    -> 16 tests, 142 assertions, passing.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=47`.
  - `cd backend && composer test:coverage` -> 386 tests, 2588 assertions,
    Classes/Methods/Lines all 100%.
  - `cd frontend && pnpm test -- operations` -> 3 test files, 26 tests,
    passing.
  - `cd frontend && pnpm test:coverage` -> 33 test files, 225 tests,
    statements/branches/functions/lines all 100%.
  - `cd frontend && pnpm build` -> SDK build, TypeScript build, and Vite
    production build passed.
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

## Task 29: Support Tickets And Feature Flags

- Status: completed in current implementation slice.
- Coordination notes:
  - Backend coverage and integration tests were delegated to Copernicus
    (`gpt-5.5`, `xhigh`); it completed Task 29 backend tests without changing
    production code during its final pass.
  - Frontend contract work was delegated to Gauss (`gpt-5.5`, `xhigh`), then
    stopped after it reported a conflicting `key/name/entity_id` feature-flag
    interpretation. PM integration took over the frontend contract alignment.
  - Final PM pass used backend domain/OpenAPI as source of truth and corrected
    the frontend support client so it no longer requires non-contract
    `requester`, `escalated`, or `linked_entity.label` fields, and creates
    tickets with `organization_id`, `created_by_user_id`, `description`,
    `linked_entity`, and `attachments`.
- Verification completed:
  - `cd backend && vendor\bin\phpunit tests\Support tests\FeatureFlags tests\SupportFeatureFlagsRouteContractTest.php tests\Contract\SupportFeatureFlagsOpenApiContractTest.php tests\SupportFeatureFlagsPermissionTest.php`
    -> 13 tests, 124 assertions, passing.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=54`.
  - `cd backend && composer test:coverage` -> 404 tests, 2836 assertions,
    Classes/Methods/Lines all 100%.
  - `cd frontend && pnpm test -- support` -> 3 test files, 27 tests, passing.
  - `cd frontend && pnpm test -- feature-flags` -> 1 test file, 21 tests,
    passing.
  - `cd frontend && pnpm test -- SupportFeatureFlagsPanel` -> 1 test file,
    3 tests, passing.
  - `cd frontend && pnpm test:coverage` -> 37 test files, 273 tests,
    statements/branches/functions/lines all 100%.
  - `cd frontend && pnpm build` -> SDK build, TypeScript build, and Vite
    production build passed.
- Repo/scope: frontend/backend
- Module/files area: backend support ticket domain/services/actions/OpenAPI,
  feature flag domain/services/actions/evaluation/OpenAPI; frontend admin
  operations panel for ticket queues and feature flag rollout/evaluation.
- Prerequisites: Task 08 RBAC; Task 10 audit foundation; Task 28 operations
  dashboard shell.
- Acceptance checks/commands:
  - `cd backend && vendor/bin/phpunit tests/Support tests/FeatureFlags tests/Contract/Support tests/Contract/FeatureFlags`
  - `cd backend && composer openapi:check`
  - `cd backend && composer test:coverage`
  - `cd frontend && pnpm test -- support`
  - `cd frontend && pnpm test -- feature-flags`
  - `cd frontend && pnpm test -- SupportFeatureFlagsPanel`
  - `cd frontend && pnpm test:coverage`
  - `cd frontend && pnpm build`
  - Manual check: organization users can only see their own tickets; support
    agents/admins can work assigned or urgent tickets; broad feature flag
    publishing requires platform publish permission and writes audit.
- Conflict boundaries / files not to touch: do not change core auth token
  issuance, ledger arithmetic, ad serving selection, archive partition formats,
  or existing operations raw-log behavior.

## Task 30: Sensitive Route Permission Hardening

- Status: backend route-permission hardening slice completed in current
  implementation pass; broader OAuth2 productionization and remaining
  placeholder infrastructure gaps are still open.
- Coordination notes:
  - Feynman (`gpt-5.5`, `xhigh`) completed the read-only sensitive route
    permission matrix and was closed after PM review.
  - Peirce (`gpt-5.5`, `xhigh`) completed a read-only review of the permission
    hardening test strategy. Its findings drove the method/path tuple route
    contract test and the platform-permission middleware semantics.
  - PM implementation owned the production route wiring to avoid conflicts in
    `backend/config/routes.php`.
- Implemented:
  - Added fine-grained `RequirePermissionMiddleware` coverage for billing
    withdrawals, campaigns, creative review, reports, archive, operations,
    support, and feature-flag routes.
  - Added `PermissionRequirement::forPlatform()` and platform permission
    handling. Super admins can access platform routes without organization
    scope; non-super-admin staff require an organization-scoped membership with
    the exact platform permission.
  - Added missing permission inventory entries for withdrawal revoke/proofs,
    webhook retry, feature-flag evaluation, and archive jobs/manifests/cold
    queries.
  - Updated OpenAPI security declarations so newly protected report, archive,
    operations, support, and feature-flag paths document BearerAuth.
  - Added `SensitiveRoutePermissionContractTest` to lock method/path-specific
    route permission mappings and inventory coverage.
- Verification completed:
  - `cd backend && vendor\bin\phpunit tests\RequirePermissionMiddlewareTest.php tests\SensitiveRoutePermissionContractTest.php tests\SupportFeatureFlagsPermissionTest.php tests\PublisherRouteContractTest.php`
    -> 15 tests, 125 assertions, passing.
  - `cd backend && vendor\bin\phpunit tests\Archive tests\Operations tests\SupportFeatureFlagsActionIntegrationTest.php tests\SupportFeatureFlagsRouteContractTest.php tests\Review\ReviewRouteIntegrationTest.php tests\Campaigns\CampaignRouteIntegrationTest.php`
    -> 35 tests, 356 assertions, passing.
  - `cd backend && vendor\bin\phpunit tests\Billing tests\Storage\WithdrawalProofTest.php tests\Reporting tests\Contract\Reports`
    -> 58 tests, 388 assertions, passing.
  - `cd backend && vendor\bin\phpunit tests\AppContainerTest.php tests\Contract`
    -> 15 tests, 157 assertions, passing.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=61`.
- Remaining work:
  - Add deeper real-AppFactory 403 integration tests per module where the test
    harness still manually registers routes.
  - Continue P0 work on production OAuth2, real ad serving/candidate selection,
    Redis-backed event buffering, production storage/AI providers, and Cron job
    implementations.

## Task 31: Frontend Shadcn-Like Visual Modernization Pass

- Status: frontend visual modernization slice completed in current
  implementation pass; remaining work exists for full route-level workflow
  completion, Fabric.js designer, E2E/visual regression automation, and
  production backend data wiring.
- Coordination notes:
  - Worker A / Kierkegaard (`gpt-5.5`, `xhigh`) owned tokens and primitives in
    `frontend/src/styles.css`, `frontend/src/components/ui/primitives.tsx`, and
    primitive tests. It completed and was closed after PM review.
  - Worker C / Aristotle (`gpt-5.5`, `xhigh`) owned dashboard/charts in
    `frontend/src/views/portal-dashboard.tsx` and
    `frontend/src/components/charts/**`. It completed and was closed after PM
    review.
  - PM integration completed visual QA, found mobile horizontal overflow in
    support/feature-flag tables, restarted the dev server to remove stale HMR
    state, and patched the mobile table layout.
- Implemented:
  - Converted global tokens and primitives toward the frontend design system:
    white canvas, black primary/active states, restrained borders, modern
    badges, cards, fields, tabs, skeletons, and table primitives.
  - Reduced dashboard/chart color noise by replacing saturated chart palettes
    and colorful status classes with neutral black/gray chart styling and
    functional badge variants.
  - Fixed mobile support/feature-flag table overflow so admin mobile no longer
    renders a narrow left column with large blank horizontal canvas.
- Verification completed:
  - `cd frontend && pnpm test -- src/components/ui src/lib` -> passed.
  - `cd frontend && pnpm test -- portal-dashboard charts reporting` -> passed.
  - `cd frontend && pnpm test -- src/components/operations src/components/ui src/views/portal-dashboard.test.tsx`
    -> 4 files, 23 tests, passing.
  - `cd frontend && pnpm build` -> SDK build, TypeScript build, and Vite build
    passed.
  - `cd frontend && pnpm test:coverage` -> 37 test files, 274 tests,
    statements/branches/functions/lines all 100%.
  - Browser visual QA captured:
    `vertoad-admin-current-desktop.png`,
    `vertoad-admin-current-mobile.png`,
    `vertoad-admin-mobile-responsive.png`.
- Remaining work:
  - Add automated Playwright/E2E and visual regression gates.
  - Complete full workflow screens beyond dashboard shells.
  - Implement the Fabric.js creative designer and production API data wiring.

### Task 31 Follow-up: Chart Color And Dashboard Warmth Correction

- Status: completed in current implementation pass.
- Coordination notes:
  - Wegener (`gpt-5.5`, `xhigh`) owned chart components and chart tests.
  - Noether (`gpt-5.5`, `xhigh`) owned dashboard surface structure,
    dashboard tests, and scoped dashboard CSS.
  - PM/controller first requested agent status/context before using diff, then
    integrated both workers and patched visual QA defects found in screenshots.
- Implemented:
  - Updated `docs/frontend-design-system.md` so the console remains restrained
    while charts must use low-saturation professional data colors instead of
    black/white grayscale.
  - Added chart data tokens for spend, revenue, CTR, risk, conversion, neutral,
    muted, and grid colors.
  - Updated ECharts option generation to resolve CSS variables to concrete
    colors before drawing canvas charts; this fixes browser rendering where
    raw `var(...)` values rendered as black.
  - Reworked dashboard reporting anatomy with a stronger reporting section,
    modern panel classes, softer dashboard rows, KPI rhythm improvements, and
    lighter operational chips.
  - Fixed mobile KPI layout at narrow widths so large metric values no longer
    clip in two-column cards.
- Verification completed:
  - `cd frontend && pnpm test -- charts` -> passed, 2 tests.
  - `cd frontend && pnpm test -- portal-dashboard charts` -> passed, 11 tests.
  - `cd frontend && pnpm test:coverage` -> passed, 37 test files / 275 tests,
    statements/branches/functions/lines all 100%.
  - `cd frontend && pnpm build` -> SDK build, TypeScript build, and Vite
    production build passed.
  - Browser visual QA captured:
    `vertoad-admin-modernized-desktop-colored.png`,
    `vertoad-admin-modernized-mobile-colored.png`.
- Remaining work:
  - Add first-class automated Playwright/E2E and visual regression tests instead
    of relying on manual screenshot inspection.
  - Continue route-level workflow completion and Fabric.js designer work.

## Task 32: Serving Candidate Repository Production Binding

- Status: completed in current implementation pass for the representable
  campaign/creative/review/slot candidate path. Advanced pacing, budget
  reservations, frequency caps, fraud/risk scoring, geo/device request context,
  and quality-weighted auctions remain future serving-engine work.
- Coordination notes:
  - Nash (`gpt-5.5`, `xhigh`) was used as a read-only explorer for the
    `EmptyAdCandidateRepository` production no-fill risk. It reported status
    and context before PM integration proceeded, and it did not modify files.
  - PM implementation owned the backend write scope to avoid conflicts in
    `backend/src/AppFactory.php`, `backend/src/Repository/Serving/**`, and
    `backend/tests/Serving/**`.
- Implemented:
  - Added `DatabaseAdCandidateRepository` for `eligibleCandidatesForSlot()`.
    It joins active campaigns to creative assets and approved creative reviews,
    enforces approved final review decisions, usable asset status, non-empty
    landing URLs, schedule windows, slot/site targeting, creative dimensions,
    bid ordering, and CPM/CPC cost mapping.
  - Rebound `AdCandidateRepositoryInterface` in `AppFactory` from the no-fill
    `EmptyAdCandidateRepository` to the DB-backed repository.
  - Added container coverage asserting production DI resolves
    `AdCandidateRepositoryInterface` to `DatabaseAdCandidateRepository`.
  - Replaced the previous "empty repo exposes missing integration" test with
    SQLite-backed serving candidate tests covering eligible candidates,
    bid-ordering, CPC/CPM costs, schedule/status/review/landing/targeting/size
    exclusions, null size requests, invalid targeting payload fallback, and the
    remaining explicit no-fill test double.
- Verification completed:
  - `cd backend && vendor\bin\phpunit tests\Serving\ServingRepositoryTest.php tests\Serving\AdServingServiceTest.php tests\Serving\ServingRouteIntegrationTest.php tests\AppContainerTest.php`
    -> 24 tests, 201 assertions, passing.
  - `cd backend && vendor\bin\phpunit tests\Serving\ServingRepositoryTest.php tests\AppContainerTest.php`
    -> 9 tests, 72 assertions, passing.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=61`.
  - `cd backend && composer test:coverage` -> 424 tests, 3147 assertions,
    Classes/Methods/Lines all 100%.

## Task 33: Redis-Backed Application Rate Limits

- Status: completed in current implementation pass.
- Coordination notes:
  - Pasteur (`gpt-5.5`, `xhigh`) completed a read-only backend production
    binding audit. It confirmed rate limiting was still a production risk while
    identifying database-backed serving decisions/events as the next larger P0.
  - PM implementation kept this slice narrowly scoped to Redis-backed rate
    limit storage and AppFactory binding so it could be finished and fully
    verified before the larger serving-event persistence work.
- Implemented:
  - Added `RedisRateLimitStore` implementing `RateLimitStoreInterface` with
    Redis `INCR`, first-hit `EXPIRE`, configured host/port/password/database,
    and global key prefix namespaced under `rate-limit:`.
  - Rebound `RateLimitStoreInterface` in `AppFactory` to use
    `RedisRateLimitStore` when the Redis extension is available, with
    `InMemoryRateLimitStore` retained only as local/no-extension fallback.
  - Added container coverage locking the Redis-vs-fallback binding and Redis
    store tests covering window keys, TTL, invalid windows, configured
    connection settings, and missing Redis extension behavior.
- Verification completed:
  - `cd backend && vendor\bin\phpunit tests\Security\RedisRateLimitStoreTest.php tests\Security\RedisRateLimitStoreNoExtensionTest.php tests\Security\RateLimitTest.php tests\AppContainerTest.php`
    -> 13 tests, 93 assertions, passing.
  - `cd backend && vendor\bin\phpunit tests\Security\RateLimitTest.php tests\Security\RedisRateLimitStoreTest.php tests\Cron\CronLockStoreTest.php tests\AppContainerTest.php`
    -> 17 tests, 103 assertions, passing.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=61`.
  - `cd backend && composer test:coverage` -> 428 tests, 3161 assertions,
    Classes/Methods/Lines all 100%.
- Remaining work:
  - Implement Pasteur's recommended database-backed serving decision/event
    persistence slice so serve, track, click, cron billing, attribution, and
    reporting survive process boundaries.

## Task 34: Publisher SDK Hosted Script Contract

- Status: completed in current implementation pass.
- Coordination notes:
  - Boyle (`gpt-5.5`, `xhigh`) completed a read-only frontend/SDK contract
    audit. It identified the hosted publisher snippet as a P0 contract break:
    publishers queued `window.VertoAD.push(...)`, while the SDK replaced the
    global without consuming that queue.
  - PM implementation kept the write scope limited to the SDK, publisher
    readiness snippet generation, SDK docs, and focused tests so the slice
    could be verified before the larger workflow/API wiring work continues.
- Implemented:
  - Added hosted-script `push(config)` support that maps publisher snippets to
    `createVertoAdSlot()` and exposes a frozen browser global API.
  - Consumed pre-load queued `window.VertoAD = window.VertoAD || []` configs
    after SDK initialization, preserving the expected async snippet contract.
  - Made hosted slot containers optional by defaulting to the CSS-escaped
    `slotId` selector, with explicit fallback coverage for browsers without
    `CSS.escape`.
  - Aligned the SDK default serve endpoint with OpenAPI by using
    `/api/v1/ads/serve`, while keeping `servePath` configurable.
  - Added hosted config support for `lazyLoad`, fixed `size`, responsive
    dimensions, optional domain metadata, and explicit container overrides.
  - Updated publisher-readiness snippet generation and frontend SDK docs to
    describe the queued hosted-script integration accurately.
- Verification completed:
  - `cd frontend && pnpm test -- packages/sdk/src/index.test.ts src/modules/publisher-readiness.test.ts`
    -> 37 tests, passing.
  - `cd frontend && pnpm --filter @vertoad/sdk typecheck` -> passed.
  - `cd frontend && pnpm test -- packages/sdk/src/index.test.ts`
    -> 26 tests, passing.
  - `cd frontend && pnpm test:coverage` -> 37 test files / 280 tests,
    statements/branches/functions/lines all 100%.
  - `cd frontend && pnpm build` -> SDK build, TypeScript build, and Vite
    production build passed.
- Remaining work:
  - Implement Pasteur's database-backed serving decision/event persistence
    recommendation and continue route-level workflow completion.

## Task 35: Database-Backed Serving Decisions, Events, Cron Buffer, And Reports

- Status: completed in current implementation pass for the hot serving
  decision/event persistence path.
- Coordination notes:
  - Bacon (`gpt-5.5`, `xhigh`) completed a read-only backend serving audit and
    confirmed production still used in-memory decision/event repositories,
    in-memory cron buffer, and in-memory report aggregation.
  - Bernoulli (`gpt-5.5`, `xhigh`) completed a read-only contract/test audit
    and confirmed the existing public serving/reporting OpenAPI contract did
    not need to change if request/response fields and error codes stayed
    stable.
  - Both explorers were asked for context/status before PM integration
    proceeded. They did not modify files.
- Implemented:
  - Added `DatabaseAdDecisionRepository` so serve decisions survive process
    boundaries and later track/click calls can resolve the original decision.
  - Added `DatabaseAdEventRepository`, implementing both
    `AdEventRepositoryInterface` and `ServingEventBufferInterface`, so
    impression/click idempotency, valid-impression gating, repeat-click window
    checks, cron leasing, and acknowledgements are backed by database state.
  - `acknowledge()` now marks `processed_at` instead of deleting events, so
    cron billing can avoid re-consuming events while reporting retains valid
    event history.
  - Added `DatabaseReportAggregateRepository` to aggregate valid serving events
    from the database with advertiser/publisher organization filters, day/hour
    granularity, date ranges, and campaign/site/slot filters.
  - Rebound `AppFactory` production DI from in-memory serving/reporting
    repositories to the new DB-backed repositories.
  - Added migration `20260608120000_create_serving_persistence_tables.php`
    for `ad_serving_decisions` and `ad_serving_events` with indexes for
    decision lookup, event idempotency, cron leasing, and reporting filters.
  - Added DB repository tests covering cross-instance persistence, duplicate
    event inserts, serving guard queries, cron lease/ack behavior, processed
    event report retention, publisher-side reporting, hour granularity, and
    invalid cron batch sizes.
  - Extended container tests to lock the production DB-backed bindings.
- Verification completed:
  - `cd backend && vendor\bin\phpunit tests\Serving\DatabaseServingPersistenceRepositoryTest.php`
    -> 5 tests, 43 assertions, passing.
  - `cd backend && vendor\bin\phpunit tests\Serving\DatabaseServingPersistenceRepositoryTest.php tests\Serving\ServingRepositoryTest.php tests\Serving\AdServingServiceTest.php tests\Serving\ServingRouteIntegrationTest.php tests\Cron\EventConsumptionJobTest.php tests\Reporting\ReportAggregateRepositoryTest.php tests\Reporting\ReportServiceTest.php tests\Reporting\ReportDashboardActionTest.php tests\AppContainerTest.php`
    -> 52 tests, 365 assertions, passing.
  - `cd backend && composer test:coverage` -> 433 tests, 3211 assertions,
    Classes/Methods/Lines all 100%.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=61`.
- Remaining work:
  - Add first-class Redis queue implementation for the pre-MySQL event buffer
    if the production architecture must preserve Redis as the initial write
    path before database consumption.
  - Continue workflow completion, Fabric.js designer, and automated E2E/visual
    regression coverage.

## Task 36: Database-Backed Last-Click Attribution

- Status: completed in current implementation pass.
- Coordination notes:
  - Meitner (`gpt-5.5`, `xhigh`) completed a read-only attribution persistence
    audit and confirmed production still bound attribution to
    `InMemoryAttributionEventRepository` even after serving click events became
    DB-backed.
  - Sartre (`gpt-5.5`, `xhigh`) completed a read-only contract/test audit and
    confirmed the public conversion attribution API contract did not need to
    change if response fields, nullable attribution members, status codes, and
    `invalid_request` errors stayed stable.
  - Both explorers were read for context/status before PM integration finished,
    and neither modified files.
- Implemented:
  - Added `DatabaseAttributionEventRepository` implementing
    `AttributionEventRepositoryInterface`.
  - Last-click attribution now queries valid DB-backed serving click events via
    `ad_serving_events` joined to `ad_serving_decisions`, filtering by
    `viewer_id`, `event_type = click`, `valid = 1`, and attribution window,
    then ordering by click time and event id for deterministic latest-click
    selection.
  - Conversion idempotency now persists in `attribution_conversions` instead of
    an in-memory map.
  - Rebound `AttributionEventRepositoryInterface` in `AppFactory` to
    `DatabaseAttributionEventRepository`.
  - Added migration `20260608123000_create_attribution_conversion_tables.php`
    for `attribution_conversions` and an attribution click lookup index on
    `ad_serving_events`.
  - Changed `DatabaseAdDecisionRepository::save()` from delete+insert to
    insert-or-update so existing serving events are not lost through MySQL
    foreign-key cascades when a decision is saved again.
  - Added DB attribution tests for cross-instance last-click lookup, invalid
    click exclusion, attribution-window rejection, conversion idempotency,
    compatibility click seeding, and service-level attribution from persisted
    serving clicks without in-memory seed state.
  - Extended container tests to lock the DB-backed attribution binding.
- Verification completed:
  - `cd backend && vendor\bin\phpunit tests\Attribution\DatabaseAttributionEventRepositoryTest.php`
    -> 4 tests, 21 assertions, passing before the service integration test was
    added.
  - `cd backend && vendor\bin\phpunit tests\Attribution\DatabaseAttributionEventRepositoryTest.php tests\Attribution\AttributionServiceTest.php tests\Attribution\AttributionRouteIntegrationTest.php tests\Serving\DatabaseServingPersistenceRepositoryTest.php tests\AppContainerTest.php tests\Contract\Attribution\AttributionOpenApiContractTest.php`
    -> 24 tests, 183 assertions, passing.
  - `cd backend && composer test:coverage` -> 439 tests, 3244 assertions,
    Classes/Methods/Lines all 100%.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=61`.
- Remaining work:
  - Add first-class Redis queue implementation for the pre-MySQL event buffer
    if the production architecture must preserve Redis as the initial write
    path before database consumption.
  - Continue workflow completion, Fabric.js designer, and automated E2E/visual
    regression coverage.

## Task 37: shadcn-Style Chart Color And Visual Baseline Correction

- Status: completed in current implementation pass.
- Coordination notes:
  - Linnaeus (`gpt-5.5`, `xhigh`) completed a read-only frontend modernization
    audit and identified the remaining legacy B2B feel as coming from card
    mosaics, equal-weight shadows, uppercase micro-labels, nested subtle
    panels, and chart helpers still using neutral UI tokens.
  - Epicurus (`gpt-5.5`, `xhigh`) completed a read-only ECharts color audit and
    confirmed chart series were colored, but tooltip, axis, legend, donut
    separators, labels, and shadows still leaned on black/gray app-chrome
    tokens.
  - Both subagents were read through their returned context before PM
    integration. Neither modified files.
- Implemented:
  - Updated `docs/frontend-design-system.md` to clarify that the black/white
    visual rule applies to application chrome, while charts and data signals
    must use professional color.
  - Added shadcn-compatible `--chart-1` through `--chart-5` tokens, semantic
    business aliases, and chart-specific axis, label, tooltip, separator, and
    shadow tokens.
  - Changed `TrendChart` and `MixChart` to resolve CSS custom properties,
    including `var(--chart-*)` aliases, before passing colors to ECharts.
  - Moved chart tooltip, legend, axis, pie separator, label line, and hover
    shadow away from raw foreground/border/muted/surface tokens.
  - Reduced the default Card shadow, removed the two-column first KPI span, and
    added restrained data-color accents to reporting panels, KPI icons, and
    report-dimension entries.
  - Flattened workflow inner panels and removed decorative uppercase treatment
    from workflow labels.
- Verification completed:
  - `cd frontend && pnpm test -- src/components/charts/charts.test.tsx`
    -> 2 tests, passing.
  - `cd frontend && pnpm test:coverage` -> 37 test files / 280 tests,
    statements/branches/functions/lines all 100%.
  - `cd frontend && pnpm build` -> SDK build, TypeScript build, and Vite
    production build passed.
- Remaining work:
  - Continue broader workflow-level shadcn component refactors for campaign and
    publisher setup screens.

## Task 38: Campaign Workflow shadcn Primitive Migration

- Status: completed in current implementation pass for the campaign readiness
  workflow slice.
- Coordination notes:
  - Descartes (`gpt-5.5`, `xhigh`) completed a read-only publisher workflow
    audit and recommended keeping publisher method/preset cards stable while a
    later slice migrates publisher section tabs and input fields.
  - Avicenna (`gpt-5.5`, `xhigh`) completed a read-only campaign workflow
    audit and confirmed the safe slice was limited to campaign Tabs,
    Field/Input controls, and optional ToggleGroup semantics.
  - Both agents were read through their returned context before integration.
    Neither modified files.
- Implemented:
  - Added `ToggleGroup` and `ToggleGroupItem` primitives with pressed state,
    `data-state`, and change callbacks.
  - Migrated `CampaignReadinessPanel` section switching from hand-written
    `role="tab"` buttons to the local `Tabs`, `TabsList`, `TabsTrigger`, and
    `TabsPanel` primitives.
  - Migrated campaign numeric fields from raw `label > input` markup to
    `Field`, `FieldLabel`, and `Input`, preserving accessible labels, min
    values, and numeric sanitization behavior.
  - Migrated the campaign billing model selector to `ToggleGroup` while keeping
    CPM/CPC behavior and launch readiness calculations stable.
  - Extended styles so `ToggleGroup` shares the restrained segmented-control
    treatment without disrupting existing publisher controls.
  - Added primitive-level and campaign-level tests for Tabs, Field/Input, and
    ToggleGroup accessibility contracts.
- Verification completed:
  - `cd frontend && pnpm test -- src/components/campaign/CampaignReadinessPanel.test.tsx src/components/ui/primitives.test.tsx`
    -> 2 test files / 13 tests, passing.
  - `cd frontend && pnpm test:coverage` -> 37 test files / 282 tests,
    statements/branches/functions/lines all 100%.
  - `cd frontend && pnpm build` -> SDK build, TypeScript build, and Vite
    production build passed.
- Remaining work:
  - Implement the publisher workflow primitive migration in a follow-up slice.

## Task 39: Publisher Workflow shadcn Migration And Visible i18n Hardening

- Status: completed in current implementation pass for the publisher workflow
  primitive slice and visible console/support i18n cleanup.
- Coordination notes:
  - PM reread `goal.md` before this slice, with focus on React + Vite +
    shadcn/ui Modern SaaS Ad Console, publisher verification/slot/SDK workflow,
    ECharts reporting, frontend testing, and the still-open Redis-first event
    buffer requirement.
  - Popper (`gpt-5.5`, `xhigh`) returned the backend Redis-first serving event
    buffer audit and confirmed the current production binding remains DB-first;
    this result was read before backend delegation continued.
  - Fermat (`gpt-5.5`, `xhigh`) was dispatched as a backend worker for the
    Redis-first serving event buffer implementation. Its work is isolated to
    backend files and remains a separate integration track.
- Implemented:
  - Migrated `PublisherSiteSetupPanel` section switching from hand-written tab
    buttons to local `Tabs`, `TabsList`, `TabsTrigger`, and `TabsPanel`
    primitives.
  - Migrated publisher domain/token and custom slot dimensions to `Field`,
    `FieldLabel`, and `Input`, preserving labels, min values, and SDK snippet
    behavior.
  - Migrated publisher size mode selection to `ToggleGroup` /
    `ToggleGroupItem`, while keeping verification method and preset cards as
    domain-specific card buttons.
  - Replaced the publisher readiness check cards with a shadcn-style table and
    localized the status column through shared dictionary copy.
  - Added dictionary coverage for App shell labels, account actions, mobile
    drawer labels, workspace navigation aria labels, and the admin
    support/feature-flag panel.
  - Wired `SupportFeatureFlagsPanel` to i18n for section labels, totals, table
    headers, empty owner/attachment text, note counts, and nullable rollout
    windows, while preserving backend ticket/flag data as returned.
  - Updated App restricted and shell tests so localized labels are the contract
    instead of hard-coded English.
- Verification completed:
  - `cd frontend && pnpm test -- src/components/publisher/PublisherSiteSetupPanel.test.tsx src/components/operations/SupportFeatureFlagsPanel.test.tsx src/App.test.tsx src/i18n/i18n.test.tsx`
    -> 4 test files / 23 tests, passing.
  - `cd frontend && pnpm test -- src/i18n/i18n.test.tsx src/components/operations/SupportFeatureFlagsPanel.test.tsx`
    -> 2 test files / 12 tests, passing after nullable rollout-window type
    hardening.
  - `cd frontend && pnpm build` -> SDK build, TypeScript build, and Vite
    production build passed.
  - `cd frontend && pnpm test:coverage` -> 37 test files / 283 tests,
    statements/branches/functions/lines all 100%.
- Remaining work:
  - Continue scanning remaining visible frontend components for hard-coded
    shell copy, especially operations/auth/organization surfaces that still
    predate the fuller i18n pass.
  - Integrate and verify the Redis-first serving event buffer backend slice.
  - Add automated Playwright/E2E and visual regression gates for the modernized
    shadcn console flows.

## Task 40: Redis-First Event Buffer Verification And Next Parallel Slices

- Status: backend Redis-first event buffer verified in the PM thread; frontend
  Fabric designer and Redis integration-risk hardening remain in parallel
  subagent execution.
- Coordination notes:
  - PM reread `goal.md` before this slice, with focus on Redis event buffering,
    protected Cron APIs, OpenAPI 3.1 contract accuracy, frontend i18n,
    Fabric.js creative designer, ECharts/shadcn Modern SaaS visuals, and the
    100% unit coverage gate.
  - Fermat (`gpt-5.5`, `xhigh`) returned its backend Redis-first serving event
    buffer implementation context. The result was read directly before any
    integration decision; the agent was not killed based on diff-only signals.
  - Completed agents with read results were closed only after their context was
    captured, freeing capacity for new parallel workers.
  - Einstein (`gpt-5.5`, `xhigh`) was dispatched for the frontend Fabric.js
    creative designer, visible i18n, and modern shadcn visual slice.
  - Ampere (`gpt-5.5`, `xhigh`) was dispatched for Redis 8.8 integration
    harness/documentation and production risk hardening. Both workers were told
    they are not alone in the worktree and must not revert other edits.
- Verified in PM thread:
  - `cd backend && composer test:coverage` -> 454 tests / 3290 assertions,
    Classes 100.00%, Methods 100.00%, Lines 100.00%.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=61`.
  - `cd frontend && pnpm test:coverage` -> 37 test files / 283 tests,
    statements/branches/functions/lines all 100%.
  - `cd frontend && pnpm build` -> SDK build, TypeScript build, and Vite
    production build passed.
- Current tracking:
  - Einstein has created
    `frontend/src/components/creative/CreativeDesignerPanel.test.tsx`; the
    component implementation had not landed at the time of this PM update, so
    the agent was nudged with context instead of being stopped.
  - Ampere had not yet landed a visible file change at the time of this PM
    update; it was nudged to prefer a skip-by-default real Redis integration
    harness when no Redis 8.8 service is available.
- Remaining work:
  - Integrate the creative designer slice and re-run frontend coverage/build.
  - Integrate Redis integration harness/docs and re-run backend coverage plus
    OpenAPI contract checks.
  - Add visual/E2E gates for key advertiser, publisher, admin, SDK, and auth
    flows after the designer route is present.

## Task 41: User Redis Connection And Predis Production Fallback

- Status: completed in PM thread.
- Coordination notes:
  - PM reread `goal.md` before the slice and again before final verification,
    with focus on Redis 8.8 event buffering, app Redis rate limits, Cron locks,
    production no-fallback behavior, OpenAPI accuracy, frontend i18n, and 100%
    coverage gates.
  - Poincare (`gpt-5.5`, `xhigh`) was dispatched as a read-only sidecar to
    inspect the Redis fallback and docs risk. Its context was read before final
    hardening; it was not judged from diff alone.
- Implemented:
  - Connected the backend to the user-provided Redis endpoint through
    gitignored `backend/.env`; no Redis secret was added to tracked files.
  - Added `predis/predis` as a project dependency so Windows/PHP runtimes
    without the native `redis` extension can still use Redis.
  - Added `RedisClientInterface`, native phpredis and Predis adapters, a Redis
    client factory, and tests covering driver selection, command wrapping,
    AUTH/SELECT pipeline behavior, and missing-extension error paths.
  - Updated serving event buffering, Cron locks, and rate limits to use the
    shared Redis client abstraction.
  - Enforced that production/staging serving events, Cron locks, and rate
    limits do not silently fall back to memory when Redis credentials are
    missing.
  - Added `REDIS_DRIVER=auto` to configuration and deployment docs.
- Verification completed:
  - Real Redis smoke using the gitignored local `.env` -> `PredisRedisClient`,
    `exists=yes`, `value=ok`.
  - `cd backend && composer test:coverage` -> 470 tests / 3340 assertions,
    Classes 100.00%, Methods 100.00%, Lines 100.00%.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=61`.
  - `cd frontend && pnpm test:coverage` -> 39 test files / 298 tests,
    statements/branches/functions/lines all 100%.
  - `cd frontend && pnpm test:smoke` -> 1 file / 10 tests, passing.
  - `cd frontend && pnpm build` -> SDK build, TypeScript build, and Vite
    production build passed.
- Remaining risk:
  - The provided Redis password is shorter than the 32+ character strong
    password required by `goal.md` for password-only public Redis. The real
    Redis integration harness remains intentionally strict about strong
    passwords.
  - Continue expanding real-browser visual coverage across advertiser,
    publisher, auth, SDK, and operations workflows.

## Task 42: Real Browser Visual Smoke Gate

- Status: completed and expanded in PM thread.
- Implemented:
  - Added Playwright as a frontend dev dependency.
  - Added `frontend/scripts/visual-browser-smoke.ts`, which starts Vite preview
    from the production build, opens Chromium in desktop and mobile viewports,
    checks that the app shell is nonblank, ECharts canvases render with real
    dimensions, chart tokens are colorful rather than grayscale-only, the page
    has no horizontal overflow, and the locale switch interaction updates
    visible i18n copy.
  - Expanded the real browser gate across admin operations, publisher site/slot
    setup, publisher withdrawals, advertiser campaigns, auth login, advertiser
    billing, publisher support tickets, advertiser webhooks, and the Fabric
    designer mouse/touch interaction paths.
  - Added campaign workflow browser coverage for CPC budget-risk handling,
    CPM-ready submission, draft save, AI pre-review submission, and review-tab
    rendering against mocked Campaign API envelopes.
  - Tightened the campaign billing-model field row to a grid layout so the
    shadcn-style toggle group stays inside its panel and remains pointer
    clickable in production Chromium.
  - Added `frontend/scripts/sdk-embed-browser-smoke.ts` plus
    `pnpm test:visual:sdk` to validate the hosted SDK bundle in a mock
    publisher page, including queued script loading, sandbox iframe attributes,
    first-party `viewer_id` reuse, callbacks, fallback placeholder behavior,
    mobile rendering, and horizontal overflow.
  - Added `pnpm test:visual:browser` to run build plus the browser gate.
  - Screenshots are written under
    `frontend/node_modules/.tmp/visual-browser-smoke` and
    `frontend/node_modules/.tmp/sdk-embed-browser-smoke` so visual artifacts do
    not enter the repository.
- Verification completed:
  - `cd frontend && pnpm test:visual:browser` -> SDK build, TypeScript build,
    Vite production build, and all desktop/mobile Chromium workflow checks
    passed.
  - `cd frontend && pnpm test:visual:sdk` -> SDK build, desktop hosted embed,
    reload viewer reuse, fallback placeholder, and mobile hosted embed passed.
  - `cd frontend && pnpm typecheck` -> passed.
  - `cd frontend && pnpm test:coverage` -> 51 test files / 520 tests,
    statements/branches/functions/lines all 100%.
- Remaining work:
  - No known Task 42 browser-gate gap remains; keep adding route-specific real
    browser checks as new goal slices land.

## Task 43: Creative Template And Design Version Slice

- Status: completed in PM thread for the backend contract, frontend API client,
  and Creative Designer template/version workflow.
- Coordination notes:
  - PM reread `goal.md` and the Creative Template/Design Version design/plan
    before implementation and again before verification.
  - Russell was used for the first frontend RED test pass, then paused and its
    context was read before integration; it did not modify production code or
    commit.
  - Dirac and Popper returned read-only backend/frontend gap audits. Their
    contexts were read before PM integration and they were not judged from
    diff-only signals.
  - Copernicus was dispatched as a read-only final review sidecar for contract,
    permission, i18n, and test-risk review.
- Implemented:
  - Added `creative_templates`, `creative_designs`, and
    `creative_design_versions` persistence with platform/organization template
    scoping, organization-owned designs, and append-only design versions.
  - Added creative domain records, repositories, `CreativeDesignService`,
    route actions, DI bindings, route registrations, and
    `CreativeTemplateWritePermissionMiddleware`.
  - Added permission inventory and seed entries for
    `creative.template.read.own`, `creative.template.write.own`,
    `creative.template.manage.platform`, `creative.design.read.own`, and
    `creative.design.write.own`.
  - Added OpenAPI 3.1 paths and schemas for listing/creating templates,
    creating designs, listing versions, and appending versions. OpenAPI contract
    tests cover operation IDs, schemas, security, permissions, path/query
    parameters, and implemented route coverage.
  - Hardened organization scoping: create-design and create-version reject
    request/context mismatches, cross-organization version access returns
    `404 not_found`, and platform template creation relies on permission
    middleware rather than a hard-coded super-admin gate.
  - Made combined template listing stable with platform templates first and
    organization templates afterward, then same-scope newest-first ordering.
  - Added `frontend/src/api/creative.ts` with typed request/response validators,
    nullable field handling, envelope error handling, and OpenAPI sampling.
  - Updated `CreativeDesignerPanel` with `Layers / Templates / Versions` tabs,
    template loading/application through the Fabric adapter, design creation,
    version append, backend history rendering, local autosave separation, and
    localized missing-session/missing-organization guards.
  - Extended `zh-CN` and `en-US` dictionaries and tests for the new Creative
    Designer strings.
- Verification completed before this backlog update:
  - `cd backend && vendor\bin\phpunit tests\Creative tests\Contract\CreativeOpenApiContractTest.php tests\PermissionInventoryTest.php tests\AppContainerTest.php`
    -> 55 tests, 509 assertions, passing.
  - `cd backend && vendor\bin\phpunit tests\Creative\DatabaseCreativeRepositoryTest.php`
    -> 2 tests, 16 assertions, passing after the template ordering contract was
    tightened.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=97`.
  - `cd frontend && pnpm test -- src\components\creative\CreativeDesignerPanel.test.tsx src\i18n\i18n.test.tsx`
    -> 2 test files / 32 tests, passing.
  - `cd frontend && pnpm test -- src\api\creative.test.ts src\api\openapi-contract.test.ts`
    -> 2 test files / 15 tests, passing.
  - `cd frontend && pnpm typecheck` -> passed.
  - `cd backend && composer test:coverage` -> 1254 tests, 9322 assertions,
    Classes/Methods/Lines all 100%.
  - `cd backend && composer test` -> 1254 tests, 9322 assertions, passing.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=97`.
  - `cd frontend && pnpm typecheck` -> passed.
  - `cd frontend && pnpm build` -> SDK build, TypeScript build, and Vite
    production build passed; Vite reported only the existing chunk-size
    warning.
  - `cd frontend && pnpm test:coverage` -> 56 test files / 840 tests,
    statements/branches/functions/lines all 100%.
  - `cd frontend && pnpm test:visual:browser` -> production preview Chromium
    workflow checks passed for admin, publisher, advertiser, auth, operations,
    and desktop/mobile/touch Creative Designer flows.
- Remaining work:
  - Continue broader Phase 4 campaign launch/review/video coverage after this
    foundational Creative Designer persistence flow.

## Task 44: Serving Click Frequency Cap Hardening

- Status: completed in PM thread for backend serving candidate hydration,
  in-memory/Redis frequency stores, serve-time policy enforcement, and valid
  click counter recording.
- Coordination notes:
  - PM reread `goal.md` before this slice, with focus on the required
    campaign + slot + `viewer_id` hourly/daily impression and click frequency
    caps.
  - Pasteur was dispatched as a backend read-only audit sidecar but returned a
    model-capacity error before producing findings; it was closed without
    judging progress from diffs.
  - Herschel returned the backend serving frequency-cap gap audit and confirmed
    that click cap fields, separate click counters, and click-flow recording
    were missing. The PM thread read that context before implementation.
  - Bacon was dispatched as a scoped backend worker for production code only.
    PM reviewed the resulting diff and reran verification independently before
    documenting completion.
  - Raman returned a frontend read-only audit showing that the next high-value
    frontend gap is campaign launch/review/video creative closure; no frontend
    files were modified in this task.
- Implemented:
  - Added `hourlyClickCap` and `dailyClickCap` to serving candidates.
  - Hydrated `hourly_click_cap` and `daily_click_cap` from
    `campaign_serving_frequency_caps` in `DatabaseAdCandidateRepository`.
  - Extended the serving frequency-cap store contract with click counting and
    valid-click recording.
  - Isolated serve/impression and click counters in both memory and Redis
    frequency-cap stores so one event type cannot consume the other type's
    limit.
  - Updated `DefaultAdSelectionPolicy` to check hourly/daily impression caps
    and hourly/daily click caps during candidate selection.
  - Updated `AdServingService::recordClick()` to record click frequency usage
    only after a click is accepted; missing impressions, repeat clicks,
    duplicate replays, unsafe landing URLs, and wrong viewer/decision outcomes
    do not increment click caps.
  - Updated `goal.md` with the current serving frequency-cap contract and the
    decision that click caps affect subsequent serve selection rather than
    introducing a new click redirect response shape.
- Verification completed:
  - `cd backend && vendor\bin\phpunit tests\Serving\AdServingServiceTest.php tests\Serving\RedisServingFrequencyCapStoreTest.php tests\Serving\ServingRepositoryTest.php`
    -> 44 tests, 232 assertions, passing.
  - `cd backend && vendor\bin\phpunit tests\Contract\OpenApiResponseSmokeTest.php --filter Click`
    -> 1 test, 10 assertions, passing.
  - `cd backend && composer test:coverage` -> 1257 tests, 9347 assertions,
    Classes/Methods/Lines all 100%.
  - `cd backend && composer test` -> 1257 tests, 9347 assertions, passing.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=97`.
- Remaining work:
  - Continue Phase 4 campaign launch/review/video creative closure on the
    frontend, using Raman's audit as starting context.
  - Add load/concurrency validation for serve/track/click frequency-cap Redis
    behavior when the broader performance test phase begins.

## Task 45: Campaign Review Launch Frontend Closure

- Status: completed in PM thread for advertiser campaign submit, review
  refresh, manual activation, pause, i18n, and visual smoke coverage.
- Coordination notes:
  - PM reread `goal.md` before this slice and corrected the lifecycle contract:
    Campaign serving status is `draft | active | paused | archived`; creative
    review status and `final_decision` belong to the Review API.
  - Feynman returned a read-only frontend gap audit showing the existing panel
    stopped at `ai_reviewing` and did not call `createReviewsApi()`.
  - McClintock updated `frontend/src/api/campaigns.ts` so the typed Campaign
    client rejects review-only status drift; PM independently reran the
    campaigns API test.
  - Maxwell implemented the campaign panel review lifecycle and test coverage;
    PM reviewed the diff and removed temporary dictionary-key fallbacks after
    completing the i18n dictionary branch.
  - Pascal updated `frontend/scripts/visual-browser-smoke.ts` so visual mocks
    use Review API state rather than review-only Campaign statuses. PM fixed
    the remaining script-local Fabric JSON typing issue and reran the visual
    browser smoke independently.
  - Tesla was dispatched as a final read-only reviewer but failed with an
    external `INSUFFICIENT_BALANCE` 403 before producing findings; PM did not
    treat that as a completed review result and continued with direct diff and
    verification.
- Implemented:
  - `CampaignStatus` now only accepts `draft`, `active`, `paused`, and
    `archived`; API tests reject `ai_reviewing`, `needs_human`, `approved`, and
    `rejected` in campaign payloads.
  - `CampaignReadinessPanel` saves/updates campaign drafts, starts AI review
    through `reviews.startAiReview()`, refreshes status through
    `reviews.getReviewStatus()`, enables activation only for approved reviews,
    supports pause for active campaigns, clears stale review state when draft
    inputs change, and keeps new labels/buttons/statuses localized.
  - `zh-CN` and `en-US` dictionaries now contain campaign serving statuses,
    review stages, review refresh states, activation states, and refresh /
    activate / pause labels.
  - `frontend/scripts/visual-browser-smoke.ts` now mocks
    `POST /api/v1/reviews/assets/{asset_id}/ai-review`,
    `GET /api/v1/reviews/{review_id}`, active campaign PATCH, and paused
    campaign PATCH without returning review-only campaign statuses.
  - Campaign panel tests cover approved, rejected, pending review, refresh
    failure, activation failure, pause failure, and stale-review invalidation;
    redundant unreachable branch logic was removed from the component instead
    of bypassing coverage.
  - `goal.md` now records the Campaign-vs-Review status separation to prevent
    future contract drift.
- Verification completed:
  - `cd frontend && pnpm test -- src/components/campaign/CampaignReadinessPanel.test.tsx src/i18n/i18n.test.tsx`
    -> 2 test files / 29 tests, passing.
  - `cd frontend && pnpm test -- src/api/campaigns.test.ts src/api/reviews.test.ts`
    -> 2 test files / 36 tests, passing.
  - `cd frontend && pnpm typecheck` -> passed.
  - `cd frontend && pnpm test:coverage` -> 56 test files / 855 tests,
    statements/branches/functions/lines all 100%.
  - `cd frontend && pnpm test:visual:browser` -> SDK build, TypeScript build,
    Vite production build, and Chromium desktop/mobile/touch visual workflows
    passed for admin, publisher, advertiser, auth, operations, advertiser
    campaign review launch, and Creative Designer flows. Vite reported only
    the existing chunk-size warning.
- Remaining work:
  - Continue broader goal slices beyond this frontend campaign closure,
    including deeper backend campaign review/activation integration and future
    video creative acceptance coverage.

## Task 46: Backend Contract Hardening And Video Telemetry

- Status: completed in backend commit `3dfdfde` for campaign status guardrails,
  video playback telemetry, IP geo provider policy hardening, and request-id
  correlation follow-ups.
- Coordination notes:
  - PM reread `goal.md` before this slice and focused on three active
    contracts: Campaign status separation, async IP geo middleware, and
    serving video playback telemetry.
  - Cicero returned a read-only Campaign/Review status audit. Lorentz was
    dispatched as a backend worker and completed the database CHECK,
    review-only status rejection tests, and Campaign OpenAPI enum test.
  - Curie returned a request-id/log correlation audit. McClintock was
    dispatched for the independent AuditLogService request-id precedence and
    audit OpenAPI parameter gap.
  - Carver returned an IP geo async middleware audit. Banach was dispatched for
    IP geo policy/TTL/header-secret/OpenAPI alignment without touching serving
    video telemetry.
  - The PM thread implemented serving video playback telemetry directly with
    TDD because it touches the shared serving event path and needed tight
    integration across HTTP, repositories, billing, Cron, and OpenAPI.
- Implemented in PM thread:
  - Added non-billable video playback event handling to `/api/v1/ads/track`
    through `event_type`, with default `impression` behavior preserved.
  - Added `AdServingService::trackVideoEvent()` with supported events
    `video_start`, `video_25`, `video_50`, `video_75`, `video_complete`,
    `video_mute`, and `video_pause`.
  - Extended in-memory, Redis, and database serving event repositories with
    `recordVideoEvent()`, storing cost `0`, null viewability fields, and the
    same request correlation fields as impression/click events.
  - Updated billing so non-`impression`/`click` serving events are skipped with
    `non_billable_event`; Cron persists and acknowledges video telemetry
    without debiting advertisers or crediting publishers.
  - Updated OpenAPI `AdTrackRequest` with explicit impression/video `oneOf`
    branches and added a Serving contract test for the event enum and required
    viewability behavior.
- Final verification:
  - `cd backend && vendor\bin\phpunit tests\Serving\ServingRouteIntegrationTest.php tests\Serving\AdServingServiceTest.php tests\Serving\ServingRepositoryTest.php tests\Serving\DatabaseServingPersistenceRepositoryTest.php tests\Serving\RedisAdEventRepositoryTest.php`
    -> 89 tests, 555 assertions, passing.
  - `cd backend && vendor\bin\phpunit tests\Billing\AdEventBillingTest.php tests\Cron\EventConsumptionJobTest.php`
    -> 30 tests, 194 assertions, passing.
  - `cd backend && vendor\bin\phpunit tests\Campaigns tests\Contract\CampaignOpenApiContractTest.php tests\Contract\ServingOpenApiContractTest.php`
    -> 22 tests, 154 assertions, passing.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=97`.
  - `cd backend && composer test` -> 1274 tests, 9476 assertions, passing.
  - `cd backend && composer test:coverage` -> 1274 tests, 9476 assertions,
    coverage gate passed at 100.00% classes, 100.00% methods, and 100.00%
    lines.
- Remaining work:
  - Continue unresolved larger log-correlation gaps, especially durable system
    logs and first-class risk decision logs, in a separate slice.

## Task 47: Durable IP Geo Canonical Store

- Status: completed in PM thread for MySQL-backed IP geo canonical records,
  lookup queue persistence, request-id indexing, and AppFactory adapter
  selection.
- Coordination notes:
  - PM reread `goal.md` before this slice, with focus on asynchronous IP geo,
    canonical geo store, request correlation, and Cron resolution.
  - Kierkegaard was used as a read-only sidecar for DB repository integration
    points. Its context was explicitly read before implementation and then the
    agent was closed.
  - The PM thread implemented the repository, migration, factory wiring, and
    docs directly with TDD because the queue, canonical store, Cron lease
    semantics, and operations correlation all share the same persistence
    contract.
- Implemented:
  - Added `DatabaseIpGeoRepository` implementing `IpGeoRepositoryInterface` with
    durable `findResolved`, `ensureQueued`, `searchLookups`, `leasePending`,
    `markResolved`, and `markFailed` behavior.
  - Added MySQL migration for `ip_geo_records`, `ip_geo_lookup_tasks`, and
    `ip_geo_lookup_request_ids`.
  - Added canonical record freshness through
    `serving.geo_provider.cache_ttl_seconds`; expired or missing records are
    queued for async refresh and never block serving.
  - Added processing leases with visibility-timeout recovery so stalled
    `ip-geo-resolve` Cron attempts are re-queued.
  - Indexed all lookup request IDs in a separate association table so operations
    request-correlation queries can match either the primary `request_id` or
    any merged request ID.
  - Updated AppFactory so production defaults to the database adapter, explicit
    `IP_GEO_REPOSITORY=redis` retains the Redis adapter, and local/testing can
    use memory fallback when no adapter is configured.
  - Updated `goal.md`, architecture/deployment docs, and OpenAPI descriptions
    to state that the canonical IP geo store is MySQL-backed by default.
- Verification completed before this backlog update:
  - `cd backend && vendor\bin\phpunit tests\Serving\DatabaseIpGeoRepositoryTest.php tests\Serving\IpGeoSchemaMigrationTest.php`
    -> 7 tests, 55 assertions, passing.
  - `cd backend && vendor\bin\phpunit tests\AppFactoryIpGeoTest.php`
    -> 9 tests, 20 assertions, passing.
- Remaining work:
  - Durable system-log and first-class risk-decision persistence are continued
    in Task 48.

## Task 48: Durable Operation Correlation Logs

- Status: completed in PM thread for MySQL-backed system-log and risk-decision
  correlation persistence.
- Coordination notes:
  - PM reread `goal.md` before this slice, with focus on request ID stability,
    operations correlation search, serving risk decisions, and system/error log
    propagation.
  - Galileo handled the OpenAPI-only contract update as a delegated worker with
    an exclusive docs/test scope. PM reviewed the diff and reran verification
    independently before this backlog update.
  - Gibbs was dispatched as a read-only final reviewer for the current diff and
    no model override was specified; PM kept working on docs and verification
    while the review ran.
  - Gibbs reported three issues before commit: `OperationSystemLogEntry`
    responses exposed an undocumented `raw_context` key, secondary system/risk
    log writes could break the error/serving/click hot path, and repeat-click
    risk logs used serve-time IP/UA rather than the click request context. PM
    reproduced each issue with failing tests before fixing them.
- Implemented:
  - Added `operation_system_logs` and `operation_risk_decision_logs` migrations
    plus domain records, repository interfaces, database repositories, and
    in-memory repositories.
  - Updated `OperationErrorCaptureService` to persist a durable system-log
    snapshot when an error is captured, preserving the original `request_id`,
    endpoint, method, source, IP, redacted context, and raw context.
  - Updated `OperationRequestCorrelationService` to read system and risk
    entries from durable repositories when present, with the previous derived
    entries retained only as a fallback for legacy/in-memory construction.
  - Updated `AdServingService` to append first-class risk-decision logs for
    serve-time high-risk rejection and repeat-click invalidation.
  - Hardened secondary log persistence as best-effort so system/risk log
    repository failures do not change API error handling, serve no-fill
    decisions, or repeat-click rejection behavior.
  - Updated click handling so repeat-click risk decisions and click events can
    use the current `ServingRequestContext` from `IpGeoMiddleware` while
    retaining the existing `recordClick(..., requestId)` service API shape.
  - Extended `ServingRequestContext`, `IpGeoMiddleware`, `ServeAction`, and
    `ServeFrameAction` so serving decisions and follow-up risk records retain
    endpoint and HTTP method metadata; `ClickAction` now forwards that context
    into click recording.
  - Wired database system/risk log repositories through `AppFactory` into error
    capture, serving, and operations correlation services.
  - Updated Operations OpenAPI schemas and contract tests so
    `OperationSystemLogEntry` and `OperationRiskDecisionLogEntry` expose the
    durable fields used by the admin correlation surface.
- Verification completed before this backlog update:
  - RED before fixes:
    `cd backend && vendor\bin\phpunit tests\Operations\OperationRequestCorrelationServiceTest.php tests\Operations\OperationErrorCaptureServiceTest.php tests\Serving\AdServingServiceTest.php`
    -> failed with the expected undocumented `raw_context`, secondary log
    exception propagation, and click-context mismatch regressions.
  - `cd backend && vendor\bin\phpunit tests\Operations\OperationRequestCorrelationServiceTest.php tests\Operations\OperationErrorCaptureServiceTest.php tests\Serving\AdServingServiceTest.php`
    -> 63 tests, 303 assertions, passing.
  - `cd backend && vendor\bin\phpunit tests\Contract\Operations\OperationsOpenApiContractTest.php tests\AppContainerTest.php tests\Serving\ServingRouteIntegrationTest.php`
    -> 55 tests, 526 assertions, passing.
  - `cd backend && vendor\bin\phpunit tests\Operations\OperationCorrelationLogRepositoryTest.php`
    -> 5 tests, 53 assertions, passing.
  - `cd backend && composer test` -> 1312 tests, 9744 assertions, passing.
  - `cd backend && composer test:coverage` -> 1312 tests, 9747 assertions,
    Classes/Methods/Lines all 100%.
  - `cd backend && composer openapi:check` -> passed,
    `documented_routes=97`.
  - `git diff --check` from the parent repo -> passed.
  - `git -C backend diff --check` -> passed with only CRLF working-copy
    normalization warnings.
- Remaining work:
  - Build the admin frontend correlation timeline/filter UX on top of these
    durable Operations API entries.
  - Continue broader webhook-delivery and risk-feature log families as their
    backend modules become first-class persisted surfaces.
