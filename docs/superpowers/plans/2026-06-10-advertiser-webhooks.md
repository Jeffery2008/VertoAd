# Advertiser Webhooks Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add production-grade advertiser organization Webhook endpoint self-service configuration that matches `goal.md`, OpenAPI, frontend i18n, and visual workflow requirements.

**Architecture:** Treat Webhook endpoints as first-class organization-scoped backend resources, using the existing `organization_id` query parameter pattern and `webhook.*.own` permissions. Store endpoint metadata, event subscriptions, a reversible encrypted signing secret, secret preview, status, and last test metadata in clean new tables; keep delivery attempts in durable organization/endpoint-linked delivery and attempt logs. Since the project is not live, prefer a clean schema over nullable compatibility columns.

**Tech Stack:** Slim 4, Doctrine DBAL, Phinx, PHPUnit, OpenAPI 3.1, React, Vite, Vitest, shadcn-style local primitives, i18n dictionaries, Playwright visual smoke.

---

### Task 1: Backend Webhook Endpoint Contract

**Files:**
- Create: `backend/src/Domain/Webhooks/WebhookEndpoint.php`
- Create: `backend/src/Repository/Webhooks/WebhookEndpointRepositoryInterface.php`
- Create: `backend/src/Repository/Webhooks/DatabaseWebhookEndpointRepository.php`
- Create: `backend/src/Service/Webhooks/WebhookEndpointSecretCipher.php`
- Create: `backend/src/Http/Action/Webhooks/WebhookEndpointSerializers.php`
- Create: `backend/src/Http/Action/Webhooks/ListWebhookEndpointsAction.php`
- Create: `backend/src/Http/Action/Webhooks/CreateWebhookEndpointAction.php`
- Create: `backend/src/Http/Action/Webhooks/UpdateWebhookEndpointAction.php`
- Create: `backend/src/Http/Action/Webhooks/RotateWebhookEndpointSecretAction.php`
- Create: `backend/src/Http/Action/Webhooks/TestWebhookEndpointAction.php`
- Create: `backend/src/Http/Action/Webhooks/ListWebhookDeliveriesAction.php`
- Modify: `backend/config/routes.php`
- Modify: `backend/src/AppFactory.php`
- Modify: `backend/src/Service/PermissionInventory.php`
- Create: `backend/tests/Webhooks/WebhookEndpointRepositoryTest.php`
- Create: `backend/tests/Webhooks/WebhookEndpointRouteIntegrationTest.php`

- [x] **Step 1: Write failing repository tests**

Cover storing, listing by organization, endpoint URL trimming, event normalization through `webhook_endpoint_events`, encrypted secret persistence, secret rotation, status updates, delivery listing, and last test metadata updates. Run:

```powershell
composer test -- tests/Webhooks/WebhookEndpointRepositoryTest.php
```

Expected before implementation: fail because the endpoint domain and repository classes do not exist.

- [x] **Step 2: Write failing route tests**

Cover:
- `GET /api/v1/webhooks/endpoints?organization_id=99`
- `POST /api/v1/webhooks/endpoints?organization_id=99`
- `PATCH /api/v1/webhooks/endpoints/{endpoint_id}?organization_id=99`
- `POST /api/v1/webhooks/endpoints/{endpoint_id}/rotate-secret?organization_id=99`
- `POST /api/v1/webhooks/endpoints/{endpoint_id}/test?organization_id=99`
- `GET /api/v1/webhooks/deliveries?organization_id=99&endpoint_id=wh_...`
- missing/invalid organization scope
- invalid endpoint URL, including non-HTTPS and localhost/private hosts
- empty event list
- cross-organization endpoint access returns not found
- plaintext secret only appears on create/rotate responses
- list/update responses expose only `secret_preview` and `secret_rotated_at`

Run:

```powershell
composer test -- tests/Webhooks/WebhookEndpointRouteIntegrationTest.php
```

Expected before implementation: fail because routes/classes do not exist.

- [x] **Step 3: Implement minimal backend code**

Use these response shapes:

```json
{
  "endpoint": {
    "id": 1,
    "endpoint_id": "whe_...",
    "organization_id": 99,
    "name": "Production billing receiver",
    "endpoint_url": "https://hooks.example/vertoad",
    "events": ["review.approved", "billing.points_changed"],
    "status": "active",
    "enabled": true,
    "secret_preview": "whsec_...Ab12",
    "secret_rotated_at": "2026-06-10T00:00:00+00:00",
    "created_at": "2026-06-10T00:00:00+00:00",
    "updated_at": "2026-06-10T00:00:00+00:00",
    "last_test_delivery_id": null,
    "last_test_status": null,
    "last_tested_at": null
  },
  "signing_secret": "whsec_..."
}
```

Do not expose `encrypted_signing_secret`. Use deterministic injectable secret generation in tests and random secrets in production. Store a reversible encrypted secret under the application key or equivalent backend cipher so delivery signing can use per-endpoint secrets.

- [x] **Step 4: Verify backend route tests pass**

Run:

```powershell
composer test -- tests/Webhooks/WebhookEndpointRepositoryTest.php tests/Webhooks/WebhookEndpointRouteIntegrationTest.php
```

Expected after implementation: all tests pass with no warnings.

### Task 2: Backend Schema, Delivery Attempts, OpenAPI, Docs

**Files:**
- Create: `backend/db/migrations/20260610010000_create_webhook_endpoint_tables.php`
- Modify: `backend/db/migrations/20260609010000_create_webhook_delivery_tables.php`
- Modify: `backend/src/Domain/Webhooks/WebhookDelivery.php`
- Create: `backend/src/Domain/Webhooks/WebhookDeliveryAttempt.php`
- Modify: `backend/src/Repository/Webhooks/WebhookDeliveryRepositoryInterface.php`
- Modify: `backend/src/Repository/Webhooks/DatabaseWebhookDeliveryRepository.php`
- Modify: `backend/src/Service/Webhooks/WebhookDeliveryJob.php`
- Modify: `backend/tests/Webhooks/DatabaseWebhookDeliveryRepositoryTest.php`
- Modify: `backend/docs/openapi.yaml`
- Create or modify: `backend/tests/Contract/WebhooksOpenApiContractTest.php`
- Modify: `backend/docs/README.md` if present, otherwise root/front developer docs only

- [x] **Step 1: Write failing migration/contract tests**

Assert `webhook_endpoints` includes:
- `id BIGINT UNSIGNED AUTO_INCREMENT`
- `endpoint_id VARCHAR(160) UNIQUE`
- `organization_id BIGINT UNSIGNED NOT NULL`
- `created_by_user_id BIGINT UNSIGNED NULL`
- `name VARCHAR(160) NOT NULL`
- `endpoint_url VARCHAR(2048) NOT NULL`
- `status VARCHAR(32) NOT NULL`
- `encrypted_signing_secret TEXT NOT NULL`
- `secret_preview VARCHAR(32) NOT NULL`
- `secret_rotated_at DATETIME(6) NOT NULL`
- `created_at DATETIME(6) NOT NULL`
- `updated_at DATETIME(6) NOT NULL`

Assert `webhook_endpoint_events` includes:
- `webhook_endpoint_id BIGINT UNSIGNED NOT NULL`
- `event_type VARCHAR(120) NOT NULL`
- unique pair `(webhook_endpoint_id, event_type)`

Assert `webhook_deliveries` is clean and organization-linked:
- `delivery_id VARCHAR(160) NOT NULL`
- `organization_id BIGINT UNSIGNED NOT NULL`
- `webhook_endpoint_id BIGINT UNSIGNED NOT NULL`
- `endpoint_url VARCHAR(2048) NOT NULL`
- `event_type VARCHAR(120) NOT NULL`
- `payload_json JSON NOT NULL`
- `status VARCHAR(32) NOT NULL`
- `retry_count INT UNSIGNED NOT NULL`
- `next_attempt_at DATETIME(6) NULL`
- `last_attempt_at DATETIME(6) NULL`
- `last_status_code INT UNSIGNED NULL`
- `last_error VARCHAR(255) NULL`
- `signature_header VARCHAR(255) NULL`
- `created_at DATETIME(6) NOT NULL`
- `delivered_at DATETIME(6) NULL`

Assert `webhook_delivery_attempts` includes:
- `id BIGINT UNSIGNED AUTO_INCREMENT`
- `delivery_id VARCHAR(160) NOT NULL`
- `attempt_number INT UNSIGNED NOT NULL`
- `status_code INT UNSIGNED NULL`
- `error VARCHAR(255) NULL`
- `signature_header VARCHAR(255) NULL`
- `attempted_at DATETIME(6) NOT NULL`
- `duration_ms INT UNSIGNED NULL`

- [x] **Step 2: Update OpenAPI before frontend implementation**

Add paths and schemas for endpoint list/create/update/rotate/test and advertiser delivery listing. Ensure every schema uses the global envelope model already expected by contract tests and uses `organization_id` query parameters.

- [x] **Step 3: Verify backend OpenAPI**

Run:

```powershell
composer run openapi:check
composer test -- tests/Contract/WebhooksOpenApiContractTest.php
```

Expected: contract check passes.

### Task 3: Frontend Webhook API Client

**Files:**
- Create: `frontend/src/api/advertiser-webhooks.ts`
- Create: `frontend/src/api/advertiser-webhooks.test.ts`

- [x] **Step 1: Write failing API client tests**

Cover list/create/update/rotate/test/deliveries URLs, authorization headers, request body mapping, snake_case to camelCase mapping, envelope error handling, and invalid backend responses.

Run:

```powershell
pnpm test -- src/api/advertiser-webhooks.test.ts
```

Expected before implementation: fail because `src/api/advertiser-webhooks.ts` does not exist.

- [x] **Step 2: Implement client**

Expose `createAdvertiserWebhooksApi()` with `listEndpoints`, `createEndpoint`, `updateEndpoint`, `rotateSecret`, `sendTest`, and `listDeliveries`. Keep validation strict like `campaigns.ts` and `billing.ts`.

- [x] **Step 3: Verify API tests pass**

Run:

```powershell
pnpm test -- src/api/advertiser-webhooks.test.ts
```

Expected: tests pass.

### Task 4: Frontend Advertiser Webhooks Panel

**Files:**
- Create: `frontend/src/components/webhooks/AdvertiserWebhooksPanel.tsx`
- Create: `frontend/src/components/webhooks/AdvertiserWebhooksPanel.test.tsx`
- Modify: `frontend/src/i18n/dictionaries.ts`

- [x] **Step 1: Write failing panel tests**

Cover missing session, loading existing endpoints, creating an endpoint, updating endpoint event selection, rotating secret, test delivery status, disabled invalid form, delivery log rendering, and localized labels from both `zh-CN` and `en-US`.

Run:

```powershell
pnpm test -- src/components/webhooks/AdvertiserWebhooksPanel.test.tsx
```

Expected before implementation: fail because the component does not exist.

- [x] **Step 2: Implement panel**

Use a restrained shadcn-style card/table/form layout:
- endpoint name and HTTPS URL inputs
- event checkboxes for review, points, campaign, conversion, withdrawal, OAuth client changes
- current endpoint list
- secret lifecycle notice
- rotate and send test buttons with icons
- status badges for active/paused/test result

No hardcoded production copy outside `dictionaries.ts`.

- [x] **Step 3: Verify panel tests pass**

Run:

```powershell
pnpm test -- src/components/webhooks/AdvertiserWebhooksPanel.test.tsx
```

Expected: tests pass.

### Task 5: Frontend Route Integration, i18n, Visual Smoke, Docs

**Files:**
- Modify: `frontend/src/views/portal-dashboard.tsx`
- Modify: `frontend/src/views/portal-dashboard.test.tsx`
- Modify: `frontend/src/i18n/i18n.test.tsx`
- Modify: `frontend/scripts/visual-browser-smoke.ts`
- Modify: `frontend/src/e2e-visual-smoke.test.tsx`
- Modify: `frontend/docs/README.md`

- [x] **Step 1: Write failing dashboard route tests**

Change the existing `advertiser.webhooks` expectation so the route renders only `AdvertiserWebhooksPanel` and hides creative/readiness/billing workflows. Also verify the panel is hidden when `advertiser.webhooks.manage` is absent.

Run:

```powershell
pnpm test -- src/views/portal-dashboard.test.tsx
```

Expected before route integration: fail because `advertiser.webhooks` still has no workflow panel.

- [x] **Step 2: Integrate route and visual smoke**

Render `AdvertiserWebhooksPanel` only for `activeRouteId === "advertiser.webhooks"` or the legacy route-less advertiser dashboard. Add browser smoke for `#/advertiser/webhooks` on desktop and mobile, checking that the panel is visible and cards/forms do not overflow.

- [x] **Step 3: Verify frontend**

Run:

```powershell
pnpm test -- src/views/portal-dashboard.test.tsx src/components/webhooks/AdvertiserWebhooksPanel.test.tsx src/api/advertiser-webhooks.test.ts
pnpm typecheck
pnpm test:visual:browser
```

Expected: all pass.

### Task 6: Full Verification and Commits

**Files:**
- Backend submodule commit
- Frontend submodule commit
- Root submodule pointer commit

- [x] **Step 1: Run backend verification**

```powershell
composer test
composer run openapi:check
composer run test:coverage
```

- [x] **Step 2: Run frontend verification**

```powershell
pnpm test
pnpm test:coverage
pnpm typecheck
pnpm build
pnpm test:visual:browser
```

- [x] **Step 3: Commit**

Commit backend, frontend, then root submodule pointer updates. Do not commit unrelated dirty files. Report exact commit SHAs and verification output summary.
