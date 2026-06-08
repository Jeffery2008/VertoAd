# Frontend Shadcn Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Refactor the VertoAD frontend into a modern, elegant, shadcn/ui-like operations console matching `docs/frontend-design-system.md` and the supplied UtiCensor reference screenshots.

**Architecture:** Keep the existing React + Vite app and current mocked workflow behavior. Refactor visual language through shared CSS tokens, reusable primitives, app shell structure, dashboard composition, and feature panel styling without changing backend contracts.

**Tech Stack:** React 18, Vite, TypeScript, Vitest, Testing Library, Lucide, ECharts, CSS modules via global `src/styles.css`.

---

## Global Worker Rules

- Use `gpt-5.5` with reasoning effort `xhigh`.
- Read `goal.md`, `AGENT.md`, `docs/frontend-design-system.md`, and this plan before editing.
- Do not revert or overwrite edits from other workers.
- Keep write scopes disjoint. If a needed edit is outside scope, report it instead of touching it.
- Preserve existing behavior, route hashes, permission gating, i18n, and component tests unless this plan explicitly says otherwise.
- New visual code must follow `docs/frontend-design-system.md`.
- Final reports must list files changed, tests run, visual changes, deviations, and risks.

## Task 1: Tokens And UI Primitives

**Owner:** Worker A

**Files:**
- Modify: `frontend/src/styles.css`
- Modify: `frontend/src/components/ui/button.tsx`
- Modify: `frontend/src/components/ui/primitives.tsx`
- Modify: `frontend/src/components/ui/primitives.test.tsx`
- Modify: `frontend/src/lib/utils.test.ts` only if class composition behavior changes

- [ ] **Step 1: Audit existing primitive class names**

Record every shared primitive class currently used by app shell and feature
screens: `btn`, `card`, `badge`, `table`, `table-head`, `table-cell`, and any
panel/helper classes in `styles.css`.

- [ ] **Step 2: Write or update primitive tests before behavior changes**

Tests must prove Button variants, sizes, default type, forwarded class names,
Card structure, Badge variants, and Table cell class composition still render
correctly.

Run:

```powershell
cd frontend
pnpm test -- src/components/ui
```

Expected before implementation: failing test only if the test names a new class
or variant required by the redesign.

- [ ] **Step 3: Implement design tokens**

Update `:root` in `frontend/src/styles.css` to match
`docs/frontend-design-system.md` exactly for:

- background/foreground
- muted text
- surface colors
- border colors
- primary colors
- semantic success/warning/danger
- ring
- shadows
- radii

- [ ] **Step 4: Restyle primitive classes**

Implement shadcn-like primitive anatomy:

- `.btn`: explicit font size, weight, line-height, radius, height, focus ring.
- `.btn-primary`: black background, white text.
- `.btn-outline` and `.btn-secondary`: white background, gray border.
- `.btn-ghost`: transparent low-emphasis action.
- `.btn-icon`: stable square size.
- `.card`: white, 1px border, 12px radius, soft shadow only where useful.
- `.badge`: small, subdued, semantic variants.
- `.table`: clean dividers, no colorful chrome.

- [ ] **Step 5: Verify primitive tests and build**

Run:

```powershell
cd frontend
pnpm test -- src/components/ui
pnpm build
```

Expected: all pass.

## Task 2: App Shell And Navigation

**Owner:** Worker B

**Files:**
- Modify: `frontend/src/App.tsx`
- Modify: `frontend/src/App.test.tsx`
- Modify: `frontend/src/App.restricted.test.tsx`
- Modify: `frontend/src/data/console.ts` only for navigation labels/order needed by the shell
- Modify: `frontend/src/modules/portals.ts` only for route/nav metadata needed by the shell

- [ ] **Step 1: Add shell behavior tests first**

Tests must prove:

- Sidebar exposes VertoAD brand.
- Active portal navigation uses `aria-current`.
- Restricted roles cannot activate unauthorized portals.
- Locale and role switchers remain accessible.
- Auth route still renders `AuthScreen`.

Run:

```powershell
cd frontend
pnpm test -- App
```

Expected before implementation: existing tests pass or new visual/structure test
fails because the redesigned shell anatomy is not present.

- [ ] **Step 2: Simplify header**

Refactor the header toward the reference:

- route title left
- compact right menu/action cluster
- no dominant global command search
- environment/locale/role controls remain quiet

- [ ] **Step 3: Rebuild sidebar anatomy**

Use:

- top brand block
- nav items with Lucide icons
- black active item
- bottom account block
- Profile and Logout rows

Keep permission gating and portal switching behavior intact.

- [ ] **Step 4: Verify shell tests and build**

Run:

```powershell
cd frontend
pnpm test -- App
pnpm test -- permissions
pnpm build
```

Expected: all pass.

## Task 3: Dashboard Composition

**Owner:** Worker C

**Files:**
- Modify: `frontend/src/views/portal-dashboard.tsx`
- Modify: `frontend/src/views/portal-dashboard.test.tsx`
- Modify: `frontend/src/components/charts/TrendChart.tsx`
- Modify: `frontend/src/components/charts/MixChart.tsx`
- Modify: chart tests only if added

- [ ] **Step 1: Write dashboard structure tests first**

Tests must prove:

- No global status strip is rendered.
- KPI cards render sparse metric anatomy.
- Page title and subtitle remain visible.
- Main table remains accessible for admin.
- Permission-gated panels still hide/show correctly.

Run:

```powershell
cd frontend
pnpm test -- portal-dashboard
```

Expected before implementation: the no-status-strip test fails if the current
status strip is still present.

- [ ] **Step 2: Remove visual noise**

Remove global status badges and decorative operational feature chips from the
primary dashboard flow. Preserve important status information inside relevant
panels or tables only.

- [ ] **Step 3: Restyle dashboard sections**

Use the documented anatomy:

- page header
- KPI grid
- one or two major panels per row
- tables/lists for operational work
- subdued badges
- restrained charts

- [ ] **Step 4: Verify dashboard tests and build**

Run:

```powershell
cd frontend
pnpm test -- portal-dashboard
pnpm build
```

Expected: all pass.

## Task 4: Feature Panel Redesign

**Owner:** Worker D

**Files:**
- Modify: `frontend/src/components/billing/BillingPanel.tsx`
- Modify: `frontend/src/components/billing/BillingPanel.test.tsx`
- Modify: `frontend/src/components/campaign/CampaignReadinessPanel.tsx`
- Modify: `frontend/src/components/campaign/CampaignReadinessPanel.test.tsx`
- Modify: `frontend/src/components/organization/OrganizationMembersPanel.tsx`
- Modify: `frontend/src/components/organization/OrganizationMembersPanel.test.tsx`
- Modify: `frontend/src/components/publisher/PublisherSiteSetupPanel.tsx`
- Modify: `frontend/src/components/publisher/PublisherSiteSetupPanel.test.tsx`
- Modify: `frontend/src/components/auth/AuthForms.tsx`
- Modify: `frontend/src/components/auth/AuthForms.test.tsx`
- Modify: `frontend/src/components/security/TurnstileChallenge.tsx`
- Modify: `frontend/src/components/security/TurnstileChallenge.test.tsx`

- [ ] **Step 1: Preserve behavior tests**

Run existing feature tests to establish baseline:

```powershell
cd frontend
pnpm test -- billing
pnpm test -- campaign
pnpm test -- organization
pnpm test -- publisher
pnpm test -- auth
pnpm test -- turnstile
```

Expected: tests pass before refactor. If a baseline test fails, report it before
editing.

- [ ] **Step 2: Add visual-anatomy assertions where useful**

Tests should assert accessible labels and role structure, not brittle pixel
details. Add checks for:

- panel heading exists
- forms keep labels
- destructive/primary actions remain identifiable
- SDK code block remains copyable/readable
- Turnstile state remains accessible

- [ ] **Step 3: Restyle feature panels**

Apply the design system:

- white panels
- clean form rows
- subdued alerts
- black primary actions
- outline secondary actions
- table/list-first layouts
- no nested card feel

- [ ] **Step 4: Verify feature tests and build**

Run:

```powershell
cd frontend
pnpm test -- billing
pnpm test -- campaign
pnpm test -- organization
pnpm test -- publisher
pnpm test -- auth
pnpm test -- turnstile
pnpm build
```

Expected: all pass.

## Task 5: Integrated Visual QA

**Owner:** PM/controller or Worker E

**Files:**
- Modify only focused defects after all workers report.

- [ ] **Step 1: Run full verification**

Run:

```powershell
cd frontend
pnpm test
pnpm test:coverage
pnpm build
```

Expected: all pass, coverage gate satisfies the project standard.

- [ ] **Step 2: Start local dev server**

Run:

```powershell
cd frontend
pnpm dev -- --host 127.0.0.1
```

- [ ] **Step 3: Capture screenshots**

Capture desktop and mobile views for:

- admin dashboard
- advertiser dashboard
- publisher dashboard
- auth screen

- [ ] **Step 4: Compare against the design system**

Check:

- white canvas
- fixed/sidebar anatomy
- black active nav
- page title scale
- KPI card anatomy
- panel/table cleanliness
- badge restraint
- mobile no overlap
- no hard-banned visual patterns

- [ ] **Step 5: Patch focused defects**

Only patch defects that are visible, bounded, and within the redesign scope.

- [ ] **Step 6: Final verification**

Re-run:

```powershell
cd frontend
pnpm test
pnpm test:coverage
pnpm build
```

Expected: all pass before claiming the frontend redesign slice is complete.
