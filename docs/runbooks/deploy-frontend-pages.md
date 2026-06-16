# Deploy Frontend to Cloudflare Pages

Frontend deployments are branch-driven through the `frontend` submodule.

## Branch Flow

- `dev` deploys staging.
- `main` deploys production.
- Production changes must arrive through a reviewed PR into `main`.

## Build Settings

Cloudflare Pages should use:

```powershell
pnpm install --frozen-lockfile
pnpm build
```

Output directory:

```text
dist
```

## Local Verification Before Push

```powershell
cd frontend
pnpm install --frozen-lockfile
pnpm build
```

Expected evidence:

- `pnpm build` exits 0.
- `dist` exists.
- Preview deployment loads the SPA.
- SDK asset URLs point at the expected staging or production domain.

## Environment Notes

- Keep staging and production Pages projects or environments separate.
- Do not reuse production API, OAuth, Turnstile, or asset variables in staging.
- Frontend Pages variables should point at the matching backend domains:
  `API_URL`, `ADS_URL`, `SDK_URL`, and `ASSETS_URL`.
