# Campaign Review Launch Frontend Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the advertiser campaign panel use the real review API lifecycle and expose manual campaign activation/pause after human approval.

**Architecture:** Keep the existing React panel and local shadcn-like primitives. Split campaign lifecycle state between `CampaignData.status` for serving state and `CreativeReviewData.status/finalDecision` for review state; use `createReviewsApi()` for AI review and status refresh.

**Tech Stack:** React 18, Vite, TypeScript, Vitest, Testing Library, local shadcn-like primitives, existing Campaign and Review API clients.

---

## Task 1: Contract Types

**Files:**
- Modify: `frontend/src/api/campaigns.ts`
- Modify: `frontend/src/api/campaigns.test.ts`

- [x] Remove review-only statuses from `CampaignStatus`; keep `draft`, `active`, `paused`, and `archived`.
- [x] Add tests that reject backend campaign payloads with `ai_reviewing`, `needs_human`, `approved`, or `rejected`.
- [x] Keep OpenAPI sampling on existing `POST /campaigns`, `GET /campaigns/{id}`, and `PATCH /campaigns/{id}`.

## Task 2: Campaign Panel Review Lifecycle

**Files:**
- Modify: `frontend/src/components/campaign/CampaignReadinessPanel.tsx`
- Modify: `frontend/src/components/campaign/CampaignReadinessPanel.test.tsx`
- Modify: `frontend/src/i18n/dictionaries.ts`
- Modify: `frontend/src/i18n/i18n.test.tsx`

- [x] Inject a `reviewApi` alongside `campaignApi`.
- [x] Submit review by saving a draft if needed, then calling `startAiReview()` for the campaign creative asset.
- [x] Refresh review state with `getReviewStatus()` when a review id exists.
- [x] Enable campaign activation only when the review final decision is `approved`.
- [x] Enable campaign pause only when the campaign is `active`.
- [x] Show rejected review reason and disable activation.
- [x] Localize every new label, status, and button.

## Task 3: Visual Smoke

**Files:**
- Modify: `frontend/scripts/visual-browser-smoke.ts`

- [x] Keep campaign fixtures on real campaign statuses only.
- [x] Add review detail fixture for `GET /api/v1/reviews/{review_id}`.
- [x] Exercise submit review, refresh review, activate, and pause in the advertiser campaign workflow.

## Task 4: Documentation

**Files:**
- Modify: `goal.md`
- Modify: `docs/subagent-backlog.md`

- [x] Record that campaign serving status and creative review status are separate frontend concepts.
- [x] Record verification evidence after tests pass.

## Verification

- [x] `cd frontend && pnpm test -- src/components/campaign/CampaignReadinessPanel.test.tsx src/i18n/i18n.test.tsx`
- [x] `cd frontend && pnpm test -- src/api/campaigns.test.ts src/api/reviews.test.ts`
- [x] `cd frontend && pnpm typecheck`
- [x] `cd frontend && pnpm test:coverage`
- [x] `cd frontend && pnpm test:visual:browser`
