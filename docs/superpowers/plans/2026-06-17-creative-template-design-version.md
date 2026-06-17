# Creative Template And Design Version Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the full Creative Template + Design Version slice across backend contracts and frontend designer UX.

**Architecture:** Backend owns canonical template/design/version persistence and audit events. Frontend owns typed API validation and a template/version workflow embedded in the existing Fabric designer without changing the existing upload/review path.

**Tech Stack:** Slim 4, Doctrine DBAL, Phinx, PHPUnit, OpenAPI 3.1, React, Vite, Vitest, Fabric.js, local shadcn-like primitives.

---

## Task 1: Backend Data Model And Service

**Files:**
- Create: `backend/db/migrations/20260617100000_create_creative_template_design_tables.php`
- Create: `backend/src/Domain/Creative/CreativeTemplate.php`
- Create: `backend/src/Domain/Creative/CreativeDesign.php`
- Create: `backend/src/Domain/Creative/CreativeDesignVersion.php`
- Create: `backend/src/Repository/Creative/CreativeTemplateRepositoryInterface.php`
- Create: `backend/src/Repository/Creative/CreativeDesignRepositoryInterface.php`
- Create: `backend/src/Repository/Creative/DatabaseCreativeTemplateRepository.php`
- Create: `backend/src/Repository/Creative/DatabaseCreativeDesignRepository.php`
- Create: `backend/src/Service/Creative/CreativeDesignService.php`
- Test: `backend/tests/Creative/CreativeDesignServiceTest.php`
- Test: `backend/tests/Creative/DatabaseCreativeRepositoryTest.php`

- [x] Write failing repository tests for template persistence, listing platform plus organization templates, design creation, and version append ordering.
- [x] Run `cd backend && vendor\bin\phpunit tests\Creative\DatabaseCreativeRepositoryTest.php` and confirm the tests fail because classes/tables do not exist.
- [x] Implement the migration, domain records, repositories, JSON hydration, and transactional version append.
- [x] Run `cd backend && vendor\bin\phpunit tests\Creative\DatabaseCreativeRepositoryTest.php` and confirm it passes.
- [x] Write failing service tests for validation, cross-organization hiding, audit events, and version-number increments.
- [x] Run `cd backend && vendor\bin\phpunit tests\Creative\CreativeDesignServiceTest.php` and confirm the tests fail for missing service behavior.
- [x] Implement `CreativeDesignService`.
- [x] Re-run the two Creative test files and confirm they pass.

## Task 2: Backend Routes, Permissions, And OpenAPI

**Files:**
- Create: `backend/src/Http/Action/Creative/ListCreativeTemplatesAction.php`
- Create: `backend/src/Http/Action/Creative/CreateCreativeTemplateAction.php`
- Create: `backend/src/Http/Action/Creative/CreateCreativeDesignAction.php`
- Create: `backend/src/Http/Action/Creative/ListCreativeDesignVersionsAction.php`
- Create: `backend/src/Http/Action/Creative/CreateCreativeDesignVersionAction.php`
- Modify: `backend/config/routes.php`
- Modify: `backend/src/AppFactory.php`
- Modify: `backend/src/Service/PermissionInventory.php`
- Modify: `backend/docs/openapi.yaml`
- Modify: `backend/README.md`
- Test: `backend/tests/Creative/CreativeActionIntegrationTest.php`
- Test: `backend/tests/Creative/CreativeRouteContractTest.php`
- Test: `backend/tests/Contract/CreativeOpenApiContractTest.php`
- Test: `backend/tests/PermissionInventoryTest.php`
- Test: `backend/tests/AppContainerTest.php`

- [x] Write failing route integration tests for all five endpoints, success envelopes, validation envelopes, request IDs, and audit events.
- [x] Run the new route tests and confirm they fail because routes/actions are missing.
- [x] Implement actions and route registrations using existing auth/permission middleware patterns.
- [x] Add permission inventory entries for creative template/design read/write/manage.
- [x] Wire repositories and service in `AppFactory`.
- [x] Add OpenAPI paths and schemas for templates, designs, versions, requests, and default errors.
- [x] Run targeted backend tests: `cd backend && vendor\bin\phpunit tests\Creative tests\Contract\CreativeOpenApiContractTest.php tests\PermissionInventoryTest.php tests\AppContainerTest.php`.
- [x] Run `cd backend && composer openapi:check`.

## Task 3: Frontend Creative API Client

**Files:**
- Create: `frontend/src/api/creative.ts`
- Create: `frontend/src/api/creative.test.ts`
- Modify: `frontend/src/api/openapi-contract.test.ts` if route inventory requires it.

- [x] Write failing Vitest tests for list templates, create design, list versions, save version, envelope errors, and invalid backend payloads.
- [x] Run `cd frontend && pnpm test -- src/api/creative.test.ts` and confirm it fails.
- [x] Implement `createCreativeApi` with typed requests/responses and validators.
- [x] Re-run `cd frontend && pnpm test -- src/api/creative.test.ts` and confirm it passes.

## Task 4: Frontend Designer Templates And Versions

**Files:**
- Modify: `frontend/src/components/creative/CreativeDesignerPanel.tsx`
- Modify: `frontend/src/components/creative/CreativeDesignerPanel.test.tsx`
- Modify: `frontend/src/i18n/dictionaries.ts`
- Modify: `frontend/src/i18n/i18n.test.tsx`
- Modify: `frontend/src/styles.css`
- Modify: `frontend/src/views/portal-dashboard.tsx` only if API injection requires it.

- [x] Write failing component tests for template loading, applying a template, save-version calls, version history rendering, and missing session/organization guards.
- [x] Run `cd frontend && pnpm test -- src/components/creative/CreativeDesignerPanel.test.tsx` and confirm it fails.
- [x] Implement the Creative Designer right-rail workflow using existing primitives and restrained Modern SaaS styling.
- [x] Add localized `zh-CN` and `en-US` dictionary keys and parity tests.
- [x] Re-run component and i18n tests.

## Task 5: Documentation, Full Verification, And Commit

**Files:**
- Modify: `goal.md`
- Modify: `docs/implementation-roadmap.md`
- Modify: `docs/subagent-backlog.md`
- Modify: parent submodule pointers after backend/frontend commits.

- [x] Update `goal.md` to mark the implemented creative template/design/version behavior as the current contract.
- [x] Update roadmap/backlog notes with implementation status and verification commands.
- [x] Run `cd backend && composer test:coverage`.
- [x] Run `cd backend && composer test`.
- [x] Run `cd backend && composer openapi:check`.
- [x] Run `cd frontend && pnpm test:coverage`.
- [x] Run `cd frontend && pnpm typecheck`.
- [x] Run `cd frontend && pnpm build`.
- [x] Commit backend changes.
- [x] Commit frontend changes.
- [x] Commit parent docs and submodule pointers.
