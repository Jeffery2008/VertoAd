# VertoAD Frontend Design System

This document is the source of truth for the VertoAD console redesign. Every
frontend worker must read this file before editing React UI, CSS, component
primitives, workflow screens, charts, or test snapshots.

## Reference Direction

The target style is the supplied UtiCensor console screenshots: a modern,
minimal, shadcn/ui-like operations console with white canvas, black active
states, crisp typography, calm spacing, restrained component chrome, and
professional data color where the user is reading charts or risk/status
signals.

The current VertoAD frontend must move away from legacy B2B dashboard habits:
busy status strips, colorful KPI palettes, nested panels, heavy dashboard
widgets, decorative badges, tinted surfaces, every-panel shadows, and visual
noise that competes with the workflow.

The product should feel like a premium ad-tech operations console: elegant,
quiet, exact, and built for repeated daily use.

## Visual Thesis

VertoAD uses a white, black, neutral, and low-saturation data-color system. The
application chrome stays restrained, but charts and data signals must not be
reduced to black-and-white. The interface should look modern because of spacing,
hierarchy, alignment, typography, component anatomy, state discipline, and
carefully chosen data color rather than decoration.

Core traits:

- White page background with no tinted app wrapper.
- Fixed left sidebar with a clean brand block and bottom user account area.
- Thin light-gray borders.
- Black active navigation item with white icon/text.
- Large confident page title in the content area.
- Short muted page subtitle.
- Sparse metric cards: label, icon, number, optional tiny trend.
- Black primary buttons.
- White outline secondary buttons.
- Light segmented tabs.
- Clean tables and list rows.
- Minimal badges.
- Limited, consistent Lucide icon use.
- Data visualizations use the chart palette below. The black/white rule applies
  to application chrome, not to ECharts series, legend markers, risk states, or
  trend comparison.

## Hard Bans

These patterns are not allowed in the redesigned console:

- Blue, purple, teal, orange, or rainbow dashboard themes used as page chrome.
  Professional chart colors are allowed and required where they improve data
  comprehension.
- Gradient backgrounds, gradient cards, glow effects, decorative blobs, or
  marketing-style hero sections.
- Global status badge strips above metrics.
- Nested cards inside cards.
- Every panel floating with the same shadow weight.
- Card mosaics where a table or list is the natural information shape.
- Oversized command search bars as primary topbar furniture on every screen.
- Uppercase micro-labels used as decoration. Use sentence case labels unless
  the text is a real acronym or technical token.
- Pill-heavy UI unless the control is an actual segmented tab/filter.
- Colored primary buttons.
- Saturated alert panels for normal operational states.
- Browser-default typography in buttons, tabs, inputs, selects, table cells, or
  sidebar rows.
- Invented visible copy that explains the UI instead of letting the workflow
  carry itself.

## Design Tokens

All refactor work should converge on these CSS tokens. Add new tokens only when
there is a documented semantic need.

```css
:root {
  --background: #ffffff;
  --foreground: #0a0a0a;
  --muted: #737373;
  --muted-foreground: #666666;
  --surface: #ffffff;
  --surface-subtle: #f7f7f7;
  --border: #e5e5e5;
  --border-strong: #d4d4d4;
  --primary: #111111;
  --primary-foreground: #ffffff;
  --success: #009a3e;
  --warning: #a16207;
  --danger: #dc2626;
  --ring: rgba(17, 17, 17, 0.14);
  --shadow-sm: 0 1px 2px rgba(10, 10, 10, 0.06);
  --shadow-card: 0 1px 2px rgba(10, 10, 10, 0.05), 0 10px 24px rgba(10, 10, 10, 0.06);
  --radius-control: 8px;
  --radius-card: 12px;
}
```

Semantic color rules:

- `--primary` is the only default action color.
- `--success`, `--warning`, and `--danger` are for status, trends, validation,
  and risk signals only.
- Charts must use a restrained professional palette with enough contrast between
  series. Do not make all chart series black, gray, or border-colored.
- Do not introduce brand gradients.

### Data Visualization Palette

Charts are operational instruments, so color is functional. Use this palette
before inventing new colors:

```css
:root {
  --chart-spend: #4f46e5;
  --chart-revenue: #059669;
  --chart-ctr: #d97706;
  --chart-risk: #e11d48;
  --chart-conversion: #7c3aed;
  --chart-neutral: #64748b;
  --chart-muted: #cbd5e1;
  --chart-grid: #eef2f7;
}
```

Rules:

- Spend, cost, and budget series use `--chart-spend`.
- Revenue, earnings, paid, approved, and positive growth use `--chart-revenue`.
- CTR, rate, attention, and warning-adjacent performance use `--chart-ctr`.
- Risk, invalid traffic, failed delivery, and errors use `--chart-risk`.
- Conversions, attribution, and funnel depth use `--chart-conversion`.
- Comparisons, baselines, and inactive dimensions use `--chart-neutral`.
- Pie/donut charts may use 4-6 data colors from the palette, with muted
  secondary slices. They must never be all grayscale.
- Bars should feel crisp and modern: rounded tops, modest width, no neon fills.
- Lines should be smooth but not decorative; use 2-3px strokes with small,
  stable symbols.
- Tooltips use dark neutral backgrounds with clear white text.
- Axes and gridlines stay quiet, using `--chart-grid` and muted labels.
- ECharts options must receive resolved CSS color values from `getComputedStyle`
  instead of raw `var(...)` strings so canvas/SVG rendering is deterministic.
- Chart tests must assert that series colors are not reduced to foreground,
  border, or grayscale tokens.

## Typography

Preferred stack:

```css
Inter, Geist, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont,
"Segoe UI", sans-serif
```

Type scale:

- App header route title: 22-26px, 700.
- Page title: 38-44px desktop, 30-34px tablet, 26-30px mobile, 760-800.
- Page subtitle: 15-17px, muted, 1.45 line-height.
- Section title: 20-24px, 700-760.
- Panel title: 18-20px, 700.
- Metric number: 34-38px, 760-800.
- Sidebar item: 16-18px, 500-650.
- Body/table text: 14-16px.
- Caption/meta: 12-13px.

Rules:

- Letter spacing is `0` except rare compact metadata.
- Page titles should be visually strong like the reference screenshots.
- Controls must have explicit font size, weight, and line-height.
- Long Chinese and English strings must wrap cleanly without overlapping.

## Layout System

### App Shell

Desktop shell:

- Sidebar width: `300px` to `328px`.
- Sidebar position: fixed left, full height.
- Sidebar background: white.
- Sidebar border: 1px solid `--border`.
- Header height: `76px` to `84px`.
- Header background: white.
- Header border-bottom: 1px solid `--border`.
- Main content padding: `32px`.
- Main content max width: nearly full available width; no centered narrow
  marketing wrapper.

Mobile shell:

- Sidebar collapses to a compact top rail or drawer.
- Primary content starts immediately after header.
- Page padding: `16px` to `20px`.
- Tables use responsive row cards only below tablet widths.

### Header

The header should resemble the reference: simple route title on the left and
one compact menu/action cluster on the right.

Rules:

- Avoid a universal command search as dominant furniture.
- Put search/filter controls inside the page panel where the workflow needs
  them.
- Environment, locale, role switch, and notifications may exist, but they must
  be visually quiet and not dominate the header.

### Page Header

Each screen starts with:

- Content title.
- One short subtitle.
- Primary action aligned to the right when present.

Do not add decorative badges or status strips above the title.

### Metrics

Metric cards follow the reference:

- Four columns on desktop.
- Each metric card keeps the same grid width unless the page is an intentional
  executive overview. Avoid one metric spanning two columns by default.
- White card.
- Thin border.
- Soft card shadow.
- Top row: label left, icon right.
- Number below.
- Optional trend/meta text, small and muted.
- No colored card backgrounds.
- No progress bars unless the metric is explicitly about progress.

### Panels

Use panels for major workflow surfaces:

- White background.
- 1px gray border.
- 12px radius.
- Soft shadow only when needed to separate from the white canvas. Most workflow
  panels should be border-first and flatter than KPI cards.
- Header inside panel: title + muted description.
- Toolbar inside panel when it belongs to that panel.

Do not put a panel inside another panel.

### Tables And Lists

Operational data defaults to tables or rows.

Tables:

- Header row with muted labels.
- Generous row height.
- Subtle dividers.
- No zebra striping.
- Actions in compact icon buttons or outline buttons.
- Status badges small and subdued.

Lists:

- Use row cards only when each item has a primary title plus supporting
  metadata.
- Keep row background white. Use borders and spacing rather than colored blocks.

### Tabs And Filters

Tabs:

- Light gray segmented container.
- Active tab white with subtle shadow, or black only when it matches the page
  hierarchy.
- No saturated pill tabs.

Filters:

- Live inside the panel they filter.
- Inputs/selects use white background and subtle border.
- Clear/reset actions use outline buttons with icons.

## Component Contract

### Sidebar

Required anatomy:

- Brand area with VertoAD mark and text.
- Primary nav list.
- Optional secondary nav list only if the role needs it.
- Bottom account block with avatar initial, display name, role, Profile, Logout.

Visual rules:

- Active nav item: black background, white icon/text, 8px radius.
- Inactive nav item: muted gray text, Lucide icon, no border.
- Sidebar nav spacing should match the reference: calm vertical rhythm, not
  cramped chips.
- Brand mark should be shield-like or compact geometric, not a colored tile
  unless the design spec changes.

### Buttons

Variants:

- Primary: black fill, white text, 8px radius, 38-44px height.
- Secondary/outline: white fill, gray border, black text.
- Ghost: transparent, only for low-emphasis inline actions.
- Destructive: red only for destructive confirmation.
- Icon: square, stable dimensions, tooltip or accessible label.

Rules:

- Primary action per page should be obvious and usually black.
- Buttons must use icons for common actions when a Lucide icon exists.
- Button text must not overflow.

### Cards

Allowed uses:

- KPI metrics.
- One major panel around a table/list/form/chart.
- Dialogs.
- Repeated list items where rows need separate boundaries.

Disallowed:

- Decorative cards.
- Nested cards.
- Card grids used to hide poor information architecture.

### Badges

Status mapping:

- Active/approved/paid: black badge.
- Pending/reviewing/invited: gray or very light warning badge.
- Blocked/rejected/failed: light red badge.
- Positive numeric trend: green text or very light green badge.

Badges should be small and functional.

### Forms

Use shadcn-like Field, Label, Input, Select, Switch, Dialog, Alert composition.

Rules:

- Labels close to inputs.
- Validation near the field.
- Dialog actions aligned right.
- Turnstile surfaces are quiet and compact.
- No large colorful validation panels unless the whole workflow is blocked.

### Charts

Charts must be restrained:

- Neutral axes.
- Minimal gridlines.
- One or two series colors.
- No rainbow palettes.
- Chart legends and labels match console typography.

## Screen Templates

### Admin

Admin screens prioritize auditability:

- Top metrics for review backlog, risk, billing, errors.
- Primary panels for queues, logs, config versions, and operational health.
- Tables for users, organizations, audit events, errors, withdrawals, and
  recharge batches.

Avoid decorative operational feature chips.

### Advertiser

Advertiser screens prioritize campaign readiness:

- Balance/spend metrics.
- Campaign table.
- Creative review table.
- Budget controls.
- OAuth/API client list.
- Webhook status.

Spend and budget should use restrained black/green/red semantics.

### Publisher

Publisher screens prioritize integration:

- Site verification status.
- Slot table.
- SDK snippet panel.
- Revenue and withdrawal metrics.
- Integration health list.

Code snippets use a dark code block inside a white panel, not multiple nested
cards.

### Auth

Auth screens:

- White background.
- Compact centered or left-aligned panel.
- Black primary action.
- Minimal copy.
- Optional MFA/Turnstile flows use the same form language.

## Refactor Plan For Subagents

Subagents must use `gpt-5.5` with reasoning effort `xhigh` when spawned for this
frontend redesign. Each worker gets a disjoint write scope and must not revert
other workers' edits.

Workers must include in their final report:

- Files changed.
- Tests run and results.
- Visual changes made.
- Any intentional deviation from this document.
- Remaining risks.

### Worker A: Tokens And Primitives

Scope:

- `frontend/src/styles.css`
- `frontend/src/components/ui/**`
- Primitive/component tests only.

Objective:

- Convert CSS variables, buttons, cards, badges, tables, tabs, forms, and
  generic panel primitives to this contract.
- Remove global color noise and outdated B2B dashboard styling.

Verification:

- `pnpm test -- src/components/ui`
- `pnpm test -- src/lib`
- `pnpm build`

### Worker B: App Shell And Navigation

Scope:

- `frontend/src/App.tsx`
- `frontend/src/data/console.ts`
- `frontend/src/modules/portals.ts`
- App shell/navigation tests.

Objective:

- Rebuild shell toward the reference: clean fixed sidebar, simple header,
  black active nav, bottom account block, no dominant search bar.
- Keep portal/role/locale behavior intact.

Verification:

- `pnpm test -- App`
- `pnpm test -- permissions`
- `pnpm build`

### Worker C: Dashboard And Workflow Panels

Scope:

- `frontend/src/views/portal-dashboard.tsx`
- `frontend/src/components/charts/**`
- dashboard tests.

Objective:

- Remove status-strip noise.
- Restyle KPIs, chart panels, work queues, health panels, and tables to match
  the reference density and hierarchy.

Verification:

- `pnpm test -- portal-dashboard`
- `pnpm build`

### Worker D: Feature Panels

Scope:

- `frontend/src/components/billing/**`
- `frontend/src/components/campaign/**`
- `frontend/src/components/organization/**`
- `frontend/src/components/publisher/**`
- `frontend/src/components/auth/**`
- `frontend/src/components/security/**`
- related tests.

Objective:

- Restyle feature-specific forms, lists, billing, publisher setup, organization
  members, auth, and Turnstile surfaces to the same shadcn-like language.
- Preserve behavior and accessibility.

Verification:

- `pnpm test -- billing`
- `pnpm test -- campaign`
- `pnpm test -- organization`
- `pnpm test -- publisher`
- `pnpm test -- auth`
- `pnpm test -- turnstile`
- `pnpm build`

### Worker E: Visual QA

Scope:

- Read-only unless asked to patch focused visual defects after other workers
  land.

Objective:

- Run the app.
- Capture desktop and mobile screenshots.
- Compare against this document and the supplied reference screenshots.
- Report concrete defects: shell, spacing, typography, palette, component
  density, mobile wrapping, and overlap.

Verification:

- `pnpm test`
- `pnpm test:coverage`
- `pnpm build`
- Browser screenshot review at desktop and mobile widths.

## Agent Management Rule

When a subagent runs long, the PM/controller must not infer failure, completion,
or bad intent only from git diff, timestamps, or partial artifacts.

Required process:

1. Send the agent a status request through the agent channel.
2. Ask for current context, blockers, files touched, and whether it is still
   actively working.
3. Wait for a response when possible.
4. Only then decide whether to continue waiting, redirect, integrate, or close.

Git state is evidence, but agent context is also evidence. Integration decisions
must consider both.

## Acceptance Checklist

A frontend redesign task is not complete unless:

- The UI visibly follows the reference style: white canvas, black active states,
  modern shadcn-like controls, and low-noise operations density.
- No page reads as a legacy enterprise dashboard.
- The sidebar/header/page header/KPI/panel/table anatomy matches this document.
- No hard-banned patterns remain in touched screens.
- New and changed code is covered by tests.
- `pnpm test`, `pnpm test:coverage`, and `pnpm build` pass before final
  completion claims.
- Desktop and mobile screenshots are checked for overlap, wrapping, spacing,
  and hierarchy.
- Intentional deviations are documented in the worker report and accepted by
  the PM/controller.
