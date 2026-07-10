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
- Configure Pages with the Vite variables consumed by the SPA, including
  `VITE_API_BASE_URL` and `VITE_TURNSTILE_SITE_KEY`.
- Publisher snippets receive their public domains from the backend deployment's
  `SDK_PUBLIC_BASE_URL` and `ADS_PUBLIC_BASE_URL`. These are origin/base values;
  do not set the retired `SDK_URL` or `ADS_URL` keys, and do not include
  `/vertoad-sdk.js` in `SDK_PUBLIC_BASE_URL`.
