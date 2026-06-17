# Campaign Review Launch Frontend Design

## Goal

Close the advertiser campaign launch loop in the frontend using the existing backend contracts: a campaign can be saved, submitted for review, show the human review result, and then be manually activated or paused by the advertiser.

## Backend Contract

The backend already exposes the required primitives:

- `POST /api/v1/campaigns` creates the campaign draft.
- `PATCH /api/v1/campaigns/{campaign_id}` updates campaign planning fields and status.
- `GET /api/v1/reviews/{review_id}` returns AI and human decision metadata.
- `POST /api/v1/reviews/{review_id}/approve` and `/reject` record the human decision.

The backend does not automatically transition a campaign after a human review decision. A campaign can only be activated by PATCHing `status: "active"`, and the backend rejects that activation unless the linked creative asset has an approved review and campaign budget caps exist. The frontend must therefore present approval as an eligibility signal, not as automatic activation.

## User Flow

Advertiser campaign panel:

1. The advertiser completes readiness checks and saves a draft.
2. The advertiser submits the campaign for review. The UI stores the returned campaign state and moves to the review tab.
3. The review tab shows campaign status, review decision state, and the next available action.
4. When a review id is available, the advertiser can refresh review status through `GET /api/v1/reviews/{review_id}`.
5. If the review is approved, the advertiser can activate the campaign with `PATCH status=active`.
6. If the campaign is active, the advertiser can pause it with `PATCH status=paused`.
7. If the review is rejected, activation remains disabled and the rejection reason is shown.

Administrator review queue:

1. Admins continue to approve or reject queued creative reviews.
2. After a decision, the panel keeps the existing row removal behavior and shows a localized decision notice.
3. The advertiser panel remains responsible for refreshing its own review status and activating the campaign.

## UI Rules

- Keep the existing shadcn-like local primitives: `Card`, `Tabs`, `Badge`, `Button`, `FieldGroup`, `Table`.
- Do not introduce hardcoded user-facing TSX strings.
- Status text must be localized in `zh-CN` and `en-US`.
- The review tab should be a compact modern workflow surface, not another dense table.
- Do not pretend activation is automatic after admin approval.

## Data Model

`CampaignReadinessPanel` keeps local state for:

- `campaign`: latest `CampaignData`.
- `reviewId`: optional numeric review id, injectable for tests and future route state.
- `review`: latest `CreativeReviewData` from the review API.
- `reviewState`: status for refresh calls.
- `activationState`: status for activation and pause calls.

The current hardcoded `creativeAssetId: 10` remains as a demo fixture for this narrow panel until the creative library has a selectable asset picker. This slice must label it as a fixture in copy and keep the API request shape centralized in `buildCampaignRequest()` so the future picker replaces one field instead of duplicating request construction.

## Testing

Targeted tests must cover:

- Refreshing review status and rendering approved/rejected states.
- Activating only after an approved review.
- Pausing an active campaign.
- Missing session and missing organization guards for review refresh and activation.
- i18n parity for every new dictionary key.
- Visual smoke mocks for `approved`, `rejected`, `active`, and `paused` campaign states.

Verification for this slice:

- `cd frontend && pnpm test -- src/components/campaign/CampaignReadinessPanel.test.tsx src/i18n/i18n.test.tsx`
- `cd frontend && pnpm test -- src/api/campaigns.test.ts src/api/reviews.test.ts`
- `cd frontend && pnpm typecheck`
- `cd frontend && pnpm test:coverage`
- `cd frontend && pnpm test:visual:browser`
