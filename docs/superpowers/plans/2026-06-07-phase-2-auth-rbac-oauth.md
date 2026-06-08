# Phase 2 Auth RBAC OAuth Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement the production authentication, RBAC, OAuth2, Turnstile, rate-limit, audit, OpenAPI, and frontend permission-contract foundation required before billing, creative review, publisher inventory, ad serving, and reporting work can safely continue.

**Architecture:** Build on the existing Slim 4 backend, Doctrine DBAL repositories, Phinx schema, `RequestUserContext`, `TenantAccessService`, and `RequirePermissionMiddleware`. Keep auth token parsing, permission enforcement, audit emission, and HTTP actions separate so each unit is independently testable and contract-verified.

**Tech Stack:** PHP 8.4.22, Slim 4, Doctrine DBAL, league/oauth2-server, PHPUnit 12, OpenAPI 3.1, React 18, Vite, Vitest, TypeScript, pnpm.

---

## Current Baseline Evidence

- Backend tests pass now: `cd backend && composer test` produced `OK (74 tests, 295 assertions)`.
- Backend OpenAPI structural check passes now: `cd backend && composer openapi:check`.
- Backend coverage cannot be measured in this local PHP runtime because no coverage driver is enabled. `backend/scripts/coverage-gate.php` records this as an environment blocker and still runs PHPUnit.
- Frontend tests and coverage pass now: `cd frontend && pnpm test:coverage` produced 100% statements, branches, functions, and lines.
- Frontend production build passes now: `cd frontend && pnpm build`.
- Existing backend files to preserve and extend:
  - `backend/src/AppFactory.php`
  - `backend/config/routes.php`
  - `backend/src/Http/Auth/RequestUserContext.php`
  - `backend/src/Http/Middleware/RequirePermissionMiddleware.php`
  - `backend/src/Service/TenantAccessService.php`
  - `backend/src/Service/PermissionMatcher.php`
  - `backend/src/Repository/UserIdentityRepository.php`
  - `backend/src/Repository/OrganizationMembershipRepository.php`
  - `backend/db/migrations/20260606134000_create_core_schema.php`
  - `backend/docs/openapi.yaml`
- Existing parent-repo contracts to follow:
  - `goal.md`
  - `AGENT.md`
  - `docs/implementation-roadmap.md`
  - `docs/permission-security-matrix.md`
  - `docs/subagent-backlog.md`

## File Structure

Backend files to create or modify:

- Create `backend/src/Domain/Auth/PasswordResetToken.php`: immutable reset-token domain object.
- Create `backend/src/Domain/Auth/OAuthClient.php`: immutable OAuth client domain object.
- Create `backend/src/Domain/Auth/OAuthConsent.php`: immutable consent grant domain object.
- Create `backend/src/Domain/Auth/RateLimitDecision.php`: immutable rate-limit result object.
- Create `backend/src/Domain/Auth/TurnstileDecision.php`: immutable Turnstile verification result object.
- Create `backend/src/Http/Action/Auth/RegisterAction.php`: register first-party users.
- Create `backend/src/Http/Action/Auth/LoginAction.php`: password login and session/token bridge response.
- Create `backend/src/Http/Action/Auth/PasswordResetRequestAction.php`: create reset-token request.
- Create `backend/src/Http/Action/Auth/PasswordResetConfirmAction.php`: consume reset token and set a new password.
- Create `backend/src/Http/Action/Auth/MeAction.php`: return authenticated user, organization memberships, and permissions.
- Create `backend/src/Http/Action/Auth/LogoutAction.php`: revoke current first-party session bridge token.
- Create `backend/src/Http/Action/Permissions/PermissionInventoryAction.php`: expose permission metadata from `docs/permission-security-matrix.md` seed codes.
- Create `backend/src/Http/Action/OAuth/OAuthClientListAction.php`: list advertiser organization OAuth clients.
- Create `backend/src/Http/Action/OAuth/OAuthClientCreateAction.php`: create an OAuth client with one-time secret display.
- Create `backend/src/Http/Action/OAuth/OAuthClientRotateSecretAction.php`: rotate an OAuth client secret with audit.
- Create `backend/src/Http/Action/OAuth/OAuthTokenAction.php`: issue OAuth access tokens through `league/oauth2-server`.
- Create `backend/src/Http/Action/OAuth/OAuthAuthorizeAction.php`: authorization-code + PKCE authorization endpoint.
- Create `backend/src/Http/Action/OAuth/OAuthConsentAction.php`: record user consent for requested scopes.
- Create `backend/src/Http/Action/OAuth/OAuthRevokeAction.php`: revoke refresh/access tokens and client grants.
- Create `backend/src/Http/Auth/BearerTokenAuthenticator.php`: parse bearer tokens and attach `RequestUserContext`.
- Create `backend/src/Http/Middleware/AuthenticateRequestMiddleware.php`: authenticate protected API requests before permission middleware.
- Create `backend/src/Http/Middleware/RateLimitMiddleware.php`: apply endpoint/user/IP/client rate limits.
- Create `backend/src/Http/Middleware/TurnstileMiddleware.php`: require Turnstile token on high-risk routes.
- Create `backend/src/Repository/PasswordResetTokenRepositoryInterface.php` and implementation.
- Create `backend/src/Repository/OAuthClientRepositoryInterface.php` and implementation.
- Create `backend/src/Repository/OAuthTokenRepositoryInterface.php` and implementation.
- Create `backend/src/Repository/RateLimitRepositoryInterface.php` and Redis-backed implementation with in-memory test fake.
- Create `backend/src/Service/AuthService.php`: register/login/password-reset orchestration.
- Create `backend/src/Service/PasswordHasher.php`: password hashing and verification wrapper.
- Create `backend/src/Service/OAuthClientSecretHasher.php`: client secret generation/hash/verify.
- Create `backend/src/Service/OAuthServerFactory.php`: league/oauth2-server wiring.
- Create `backend/src/Service/TurnstileProviderInterface.php`: provider seam for Cloudflare Turnstile.
- Create `backend/src/Service/HttpTurnstileProvider.php`: production Turnstile provider.
- Create `backend/src/Service/RateLimitService.php`: deterministic rate-limit decisions.
- Create `backend/db/migrations/20260607090000_add_auth_oauth_security_tables.php`: password reset, OAuth, token, consent, and rate-limit support tables.
- Modify `backend/src/AppFactory.php`: register new repositories, services, actions, middleware.
- Modify `backend/config/routes.php`: add `/api/v1/auth/*`, `/api/v1/permissions`, `/api/v1/oauth/*` paths.
- Modify `backend/docs/openapi.yaml`: add all implemented auth, permission, OAuth, Turnstile, rate-limit, and standard-envelope schemas.
- Modify `backend/scripts/openapi-check.php`: ensure every implemented route has a matching OpenAPI path and operation ID.
- Modify `backend/phpunit.xml`: include new test suites if directory grouping is added.

Backend tests to create:

- Create `backend/tests/Auth/RegisterActionTest.php`.
- Create `backend/tests/Auth/LoginActionTest.php`.
- Create `backend/tests/Auth/PasswordResetTest.php`.
- Create `backend/tests/Auth/MeActionTest.php`.
- Create `backend/tests/Auth/BearerTokenAuthenticatorTest.php`.
- Create `backend/tests/Rbac/PermissionInventoryActionTest.php`.
- Create `backend/tests/Security/TenantIsolationTest.php`.
- Create `backend/tests/Security/TurnstileMiddlewareTest.php`.
- Create `backend/tests/Security/RateLimitMiddlewareTest.php`.
- Create `backend/tests/OAuth/OAuthClientServiceTest.php`.
- Create `backend/tests/OAuth/OAuthPkceTest.php`.
- Create `backend/tests/OAuth/RefreshTokenRotationTest.php`.
- Create `backend/tests/OAuth/TokenRevocationTest.php`.
- Create `backend/tests/Contract/OpenApiImplementedRoutesTest.php`.

Frontend files to create or modify:

- Create `frontend/src/api/envelope.ts`: typed `{ data, error, meta, request_id }` envelope helpers.
- Create `frontend/src/api/auth.ts`: typed auth API client using backend OpenAPI shapes.
- Create `frontend/src/api/oauth.ts`: typed OAuth client API wrapper.
- Create `frontend/src/modules/auth.ts`: auth form validation, password rules, Turnstile token state.
- Create `frontend/src/modules/oauth.ts`: OAuth client secret display, redirect URI validation, scope formatting.
- Create `frontend/src/components/auth/AuthForms.tsx`: login/register/reset UI with Turnstile slot.
- Create `frontend/src/components/oauth/OAuthClientPanel.tsx`: advertiser developer OAuth client workflow.
- Modify `frontend/src/modules/permissions.ts`: consume backend permission metadata shape without changing route codes.
- Modify `frontend/src/App.tsx`: wire auth state, permission metadata loading, and restricted route redirects.

Frontend tests to create or modify:

- Create `frontend/src/api/envelope.test.ts`.
- Create `frontend/src/api/auth.test.ts`.
- Create `frontend/src/api/oauth.test.ts`.
- Create `frontend/src/modules/auth.test.ts`.
- Create `frontend/src/modules/oauth.test.ts`.
- Create `frontend/src/components/auth/AuthForms.test.tsx`.
- Create `frontend/src/components/oauth/OAuthClientPanel.test.tsx`.
- Modify existing permission and app tests to verify backend permission metadata drives route gating.

Parent docs to create or modify:

- Create `docs/auth-rbac-oauth-contract.md`: human-readable contract for roles, endpoints, token lifetimes, and sensitive audit behavior.
- Modify `docs/subagent-backlog.md`: mark Phase 2 tasks as split into the task groups below after implementation starts.
- Modify `docs/permission-security-matrix.md`: update only if permission codes or role behavior change.

---

## Parallelization Plan

The work can use subagents after Task 1 completes:

- Worker A: backend auth/password reset actions and tests.
- Worker B: backend permission inventory, tenant isolation, and route enforcement tests.
- Worker C: backend OAuth client/token/PKCE/revocation work and tests.
- Worker D: Turnstile/rate-limit middleware and tests.
- Worker E: frontend auth/OAuth/permission metadata UI and tests.
- Worker F: OpenAPI and docs, but this worker must rebase on completed backend route names before final verification.

Serial dependencies:

- Task 1 must run first because DB tables and route/auth shape affect all workers.
- OpenAPI route-contract tests must run after every backend route task.
- Full backend and frontend verification must run after all workers merge.

---

## Task 1: Auth and OAuth Schema Contract

**Files:**
- Create: `backend/db/migrations/20260607090000_add_auth_oauth_security_tables.php`
- Create: `backend/tests/Auth/AuthSchemaMigrationTest.php`
- Modify: `backend/docs/openapi.yaml`
- Modify: `docs/auth-rbac-oauth-contract.md`

- [ ] **Step 1: Write failing migration test**

Create `backend/tests/Auth/AuthSchemaMigrationTest.php` with assertions that the schema contains these tables and columns after migrations run against the configured test database or schema fixture:

```php
public function testAuthOauthTablesExposeRequiredColumns(): void
{
    $schema = $this->connection->createSchemaManager();

    self::assertTrue($schema->tablesExist([
        'password_reset_tokens',
        'oauth_clients',
        'oauth_authorization_codes',
        'oauth_access_tokens',
        'oauth_refresh_tokens',
        'oauth_scopes',
        'oauth_client_scopes',
        'oauth_user_consents',
        'rate_limit_counters',
    ]));

    $oauthClients = $schema->listTableColumns('oauth_clients');
    foreach (['organization_id', 'client_identifier', 'secret_hash', 'redirect_uris_json', 'grant_types_json', 'revoked_at'] as $column) {
        self::assertArrayHasKey($column, $oauthClients);
    }
}
```

- [ ] **Step 2: Verify RED**

Run: `cd backend && vendor/bin/phpunit tests/Auth/AuthSchemaMigrationTest.php -v`

Expected: FAIL because the new tables do not exist.

- [ ] **Step 3: Implement migration**

Create the migration with forward-safe tables for reset tokens, OAuth clients, authorization codes, access tokens, refresh tokens, scopes, client scopes, user consents, and rate-limit counters. Add unique indexes on token identifiers and client identifiers. Add foreign keys to `users` and `organizations` where required.

- [ ] **Step 4: Verify GREEN**

Run: `cd backend && vendor/bin/phpunit tests/Auth/AuthSchemaMigrationTest.php -v`

Expected: PASS.

- [ ] **Step 5: Document schema behavior**

Create `docs/auth-rbac-oauth-contract.md` with:

- first-party SPA uses Authorization Code + PKCE;
- refresh tokens rotate and reuse is rejected;
- client secrets are displayed once and stored only as hashes;
- password reset tokens are single-use and expire;
- high-risk actions are protected by Turnstile and rate limits;
- sensitive actions emit audit logs.

---

## Task 2: Password Auth and Request Context

**Files:**
- Create: `backend/src/Service/AuthService.php`
- Create: `backend/src/Service/PasswordHasher.php`
- Create: `backend/src/Repository/PasswordResetTokenRepositoryInterface.php`
- Create: `backend/src/Repository/PasswordResetTokenRepository.php`
- Create: `backend/src/Http/Action/Auth/RegisterAction.php`
- Create: `backend/src/Http/Action/Auth/LoginAction.php`
- Create: `backend/src/Http/Action/Auth/LogoutAction.php`
- Create: `backend/src/Http/Action/Auth/PasswordResetRequestAction.php`
- Create: `backend/src/Http/Action/Auth/PasswordResetConfirmAction.php`
- Create: `backend/src/Http/Action/Auth/MeAction.php`
- Create: `backend/src/Http/Auth/BearerTokenAuthenticator.php`
- Create: `backend/src/Http/Middleware/AuthenticateRequestMiddleware.php`
- Modify: `backend/src/AppFactory.php`
- Modify: `backend/config/routes.php`
- Modify: `backend/docs/openapi.yaml`
- Test: `backend/tests/Auth/*.php`

- [ ] **Step 1: Write failing action tests**

Write tests proving:

- registration normalizes email and rejects duplicate email;
- login rejects inactive users and wrong passwords;
- successful login returns an envelope with user and token metadata;
- `/api/v1/auth/me` returns memberships and permission codes from `RequestUserContext`;
- password reset request never leaks whether an email exists;
- password reset confirm consumes a token once.

- [ ] **Step 2: Verify RED**

Run: `cd backend && vendor/bin/phpunit tests/Auth -v`

Expected: FAIL with missing classes or missing routes.

- [ ] **Step 3: Implement services and actions**

Use `password_hash(..., PASSWORD_DEFAULT)` and `password_verify`. Return standard API envelopes through existing middleware. Do not expose password hashes, reset-token hashes, or raw token values after creation.

- [ ] **Step 4: Register routes**

Add:

- `POST /api/v1/auth/register`
- `POST /api/v1/auth/login`
- `POST /api/v1/auth/logout`
- `POST /api/v1/auth/password-reset/request`
- `POST /api/v1/auth/password-reset/confirm`
- `GET /api/v1/auth/me`

- [ ] **Step 5: Verify GREEN**

Run:

- `cd backend && vendor/bin/phpunit tests/Auth -v`
- `cd backend && composer openapi:check`

Expected: both PASS.

---

## Task 3: Permission Inventory and Tenant Enforcement

**Files:**
- Create: `backend/src/Http/Action/Permissions/PermissionInventoryAction.php`
- Modify: `backend/src/Service/TenantAccessService.php`
- Modify: `backend/src/Http/Middleware/RequirePermissionMiddleware.php`
- Modify: `backend/config/routes.php`
- Modify: `backend/docs/openapi.yaml`
- Test: `backend/tests/Rbac/PermissionInventoryActionTest.php`
- Test: `backend/tests/Security/TenantIsolationTest.php`

- [ ] **Step 1: Write failing permission tests**

Tests must prove:

- `/api/v1/permissions` returns the seed permission codes from `docs/permission-security-matrix.md`;
- unauthenticated protected requests return `401 authentication_required`;
- authenticated users without organization scope return `400 organization_scope_required`;
- users from another organization receive `403`;
- platform permissions do not imply organization ownership unless explicitly granted.

- [ ] **Step 2: Verify RED**

Run: `cd backend && vendor/bin/phpunit tests/Rbac tests/Security/TenantIsolationTest.php -v`

Expected: FAIL before action/route wiring exists.

- [ ] **Step 3: Implement inventory action**

Return stable permission metadata fields:

- `code`
- `domain`
- `scope`
- `description`
- `sensitive`
- `audit_required`

- [ ] **Step 4: Harden middleware**

Ensure denied responses include:

- `code`
- `message`
- `required_permission`
- `request_id` through envelope middleware.

- [ ] **Step 5: Verify GREEN**

Run:

- `cd backend && vendor/bin/phpunit tests/Rbac tests/Security/TenantIsolationTest.php -v`
- `cd backend && composer openapi:check`

Expected: both PASS.

---

## Task 4: OAuth2 Clients, PKCE, Refresh Rotation, and Revocation

**Files:**
- Create: `backend/src/Domain/Auth/OAuthClient.php`
- Create: `backend/src/Repository/OAuthClientRepositoryInterface.php`
- Create: `backend/src/Repository/OAuthClientRepository.php`
- Create: `backend/src/Repository/OAuthTokenRepositoryInterface.php`
- Create: `backend/src/Repository/OAuthTokenRepository.php`
- Create: `backend/src/Service/OAuthClientSecretHasher.php`
- Create: `backend/src/Service/OAuthServerFactory.php`
- Create: `backend/src/Http/Action/OAuth/*.php`
- Modify: `backend/src/AppFactory.php`
- Modify: `backend/config/routes.php`
- Modify: `backend/docs/openapi.yaml`
- Test: `backend/tests/OAuth/*.php`

- [ ] **Step 1: Write failing OAuth tests**

Tests must prove:

- client creation returns plaintext secret once;
- only secret hash is persisted;
- redirect URIs must be exact HTTPS URLs except localhost development URIs;
- Authorization Code + PKCE rejects missing or mismatched verifier;
- Client Credentials grants only configured scopes;
- refresh token rotation revokes the old refresh token;
- refresh token reuse is rejected and audited;
- token revocation prevents future use.

- [ ] **Step 2: Verify RED**

Run: `cd backend && vendor/bin/phpunit tests/OAuth -v`

Expected: FAIL.

- [ ] **Step 3: Implement client and token services**

Use `league/oauth2-server` for grant handling. Keep repository adapters thin and deterministic. Use UTC timestamps. Never return stored secret hashes.

- [ ] **Step 4: Register routes**

Add:

- `GET /api/v1/oauth/clients`
- `POST /api/v1/oauth/clients`
- `POST /api/v1/oauth/clients/{client_id}/rotate-secret`
- `GET /api/v1/oauth/authorize`
- `POST /api/v1/oauth/consent`
- `POST /api/v1/oauth/token`
- `POST /api/v1/oauth/revoke`

- [ ] **Step 5: Verify GREEN**

Run:

- `cd backend && vendor/bin/phpunit tests/OAuth -v`
- `cd backend && composer openapi:check`

Expected: both PASS.

---

## Task 5: Turnstile, Rate Limits, and Sensitive Audit Events

**Files:**
- Create: `backend/src/Service/TurnstileProviderInterface.php`
- Create: `backend/src/Service/HttpTurnstileProvider.php`
- Create: `backend/src/Domain/Auth/TurnstileDecision.php`
- Create: `backend/src/Domain/Auth/RateLimitDecision.php`
- Create: `backend/src/Repository/RateLimitRepositoryInterface.php`
- Create: `backend/src/Service/RateLimitService.php`
- Create: `backend/src/Http/Middleware/TurnstileMiddleware.php`
- Create: `backend/src/Http/Middleware/RateLimitMiddleware.php`
- Modify: `backend/src/Service/AuditLogService.php`
- Modify: `backend/src/AppFactory.php`
- Modify: `backend/docs/openapi.yaml`
- Test: `backend/tests/Security/TurnstileMiddlewareTest.php`
- Test: `backend/tests/Security/RateLimitMiddlewareTest.php`
- Test: `backend/tests/Audit/AuthSecurityAuditTest.php`

- [ ] **Step 1: Write failing security tests**

Tests must prove:

- high-risk routes reject missing Turnstile token;
- provider failures return controlled envelope errors;
- rate limits can be keyed by IP, user, OAuth client, organization, and endpoint;
- rate-limit responses include retry metadata;
- sensitive auth/OAuth operations emit audit entries for success and controlled denial.

- [ ] **Step 2: Verify RED**

Run: `cd backend && vendor/bin/phpunit tests/Security tests/Audit/AuthSecurityAuditTest.php -v`

Expected: FAIL.

- [ ] **Step 3: Implement middleware and services**

Use a fake provider in tests and HTTP provider in production. Keep Redis-backed storage behind an interface so local tests remain deterministic.

- [ ] **Step 4: Wire high-risk routes**

Apply Turnstile and rate-limit middleware to:

- register;
- login;
- password reset request;
- OAuth authorization consent;
- OAuth client secret rotation;
- future recharge-key redemption route.

- [ ] **Step 5: Verify GREEN**

Run:

- `cd backend && vendor/bin/phpunit tests/Security tests/Audit/AuthSecurityAuditTest.php -v`
- `cd backend && composer openapi:check`

Expected: both PASS.

---

## Task 6: Frontend Auth, OAuth, and Permission Metadata Integration

**Files:**
- Create: `frontend/src/api/envelope.ts`
- Create: `frontend/src/api/auth.ts`
- Create: `frontend/src/api/oauth.ts`
- Create: `frontend/src/modules/auth.ts`
- Create: `frontend/src/modules/oauth.ts`
- Create: `frontend/src/components/auth/AuthForms.tsx`
- Create: `frontend/src/components/oauth/OAuthClientPanel.tsx`
- Modify: `frontend/src/modules/permissions.ts`
- Modify: `frontend/src/App.tsx`
- Test: `frontend/src/api/*.test.ts`
- Test: `frontend/src/modules/auth.test.ts`
- Test: `frontend/src/modules/oauth.test.ts`
- Test: `frontend/src/components/auth/AuthForms.test.tsx`
- Test: `frontend/src/components/oauth/OAuthClientPanel.test.tsx`

- [ ] **Step 1: Write failing frontend tests**

Tests must prove:

- envelope helpers distinguish success and error responses;
- auth validators reject weak passwords and invalid email;
- auth forms include a Turnstile token field for high-risk submissions;
- OAuth client form validates redirect URIs and scopes;
- OAuth client secret is displayed once in UI state;
- route gating uses backend permission metadata shape.

- [ ] **Step 2: Verify RED**

Run: `cd frontend && pnpm test -- auth oauth envelope permissions`

Expected: FAIL for missing modules/components.

- [ ] **Step 3: Implement frontend modules and components**

Use existing UI primitives, route permission inventory, and i18n provider patterns. Do not introduce a new state-management dependency.

- [ ] **Step 4: Verify GREEN**

Run:

- `cd frontend && pnpm test -- auth oauth envelope permissions`
- `cd frontend && pnpm test:coverage`
- `cd frontend && pnpm build`

Expected: all PASS, with coverage still at 100% statements, branches, functions, and lines.

---

## Task 7: OpenAPI Contract Gate

**Files:**
- Modify: `backend/scripts/openapi-check.php`
- Create: `backend/tests/Contract/OpenApiImplementedRoutesTest.php`
- Modify: `backend/docs/openapi.yaml`

- [ ] **Step 1: Write failing contract test**

Test must load `backend/config/routes.php` through the Slim app and assert every implemented `/api/v1/*` route has a matching OpenAPI path and method.

- [ ] **Step 2: Verify RED**

Run: `cd backend && vendor/bin/phpunit tests/Contract/OpenApiImplementedRoutesTest.php -v`

Expected: FAIL until OpenAPI is complete.

- [ ] **Step 3: Implement route-to-OpenAPI check**

Extend `backend/scripts/openapi-check.php` so it checks:

- OpenAPI version is 3.1.0;
- every implemented public route is documented;
- every operation has `operationId`, tags, success response, default error response, and security declaration;
- protected routes document required permission codes in the description or an extension field.

- [ ] **Step 4: Verify GREEN**

Run:

- `cd backend && vendor/bin/phpunit tests/Contract/OpenApiImplementedRoutesTest.php -v`
- `cd backend && composer openapi:check`

Expected: both PASS.

---

## Task 8: Full Verification Gate

**Files:**
- Modify only files required by failed checks.

- [ ] **Step 1: Run backend tests**

Run: `cd backend && composer test`

Expected: PASS.

- [ ] **Step 2: Run backend coverage gate**

Run: `cd backend && composer test:coverage`

Expected:

- PASS with 100% line coverage if Xdebug, PCOV, or phpdbg is enabled;
- otherwise explicit environment blocker plus PHPUnit PASS, matching the current `coverage-gate.php` behavior.

- [ ] **Step 3: Run backend OpenAPI check**

Run: `cd backend && composer openapi:check`

Expected: PASS.

- [ ] **Step 4: Run frontend coverage**

Run: `cd frontend && pnpm test:coverage`

Expected: PASS with 100% statements, branches, functions, and lines.

- [ ] **Step 5: Run frontend build**

Run: `cd frontend && pnpm build`

Expected: PASS.

- [ ] **Step 6: Run workspace verification**

Run: `powershell -ExecutionPolicy Bypass -File scripts/verify-workspace.ps1`

Expected: PASS or only documented environment prerequisites that do not hide code/test failures.

---

## Self-Review

Spec coverage:

- `goal.md` auth requirements are covered by Tasks 2, 4, and 5.
- `goal.md` RBAC and tenant isolation requirements are covered by Task 3.
- `goal.md` OpenAPI 3.1 requirement is covered by Task 7.
- `goal.md` frontend/backend coordination is covered by Task 6.
- `goal.md` 100% test coverage requirement is covered by Task 8.

No placeholders:

- This plan intentionally does not use TBD/TODO/fill-in markers.
- Future implementation workers must write the listed failing tests before production code.

Type and naming consistency:

- Route paths use `/api/v1`.
- Permission code rules remain aligned with `docs/permission-security-matrix.md`.
- Auth context remains `RequestUserContext` and is attached before `RequirePermissionMiddleware`.

