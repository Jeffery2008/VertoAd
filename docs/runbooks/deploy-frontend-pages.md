# Deploy Frontend to Cloudflare Pages

Frontend deployments are branch-driven from the standalone
`Jeffery2008/vertoad-frontend` repository. Cloudflare Pages owns the deploy
step through its Git integration; GitHub Actions validates the same commit and
does not upload a second copy with Wrangler.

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

For the staging Pages project, connect repository `Jeffery2008/vertoad-frontend`
and set production branch to `dev`. Set the build command to the two commands
above, set the output directory to `dist`, and configure the staging API base
URL as `https://vertoad-staging-api.carbontrackapp.com`. The Pages project must
deploy the repository's `dev` branch directly; do not configure a GitHub Action
with `wrangler pages deploy` for the same project.

The repository workflow at `.github/workflows/pages-dev.yml` is intentionally a
validation gate. It runs frozen install, typecheck, all unit/component tests,
and the production build, then checks `dist/index.html`. Cloudflare Pages is
the only deployment writer for the branch.

The validation job checks out `vertoad-frontend` and `vertoad-backend` as
sibling directories. It installs the backend's production Composer dependencies
because the frontend OpenAPI contract gate parses `backend/docs/openapi.yaml`
with the same Symfony YAML parser used by the backend. Keep both `dev` branches
contract-compatible; never skip the contract suite merely because the frontend
repository can build without PHP.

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
- Cloudflare's documented Turnstile test keys may be used only for staging
  verification. Production must use an isolated real widget and secret.
- Configure Pages with the Vite build variables consumed by the SPA, including
  `VITE_API_BASE_URL`, `VITE_TURNSTILE_SITE_KEY`, `VITE_OAUTH_CLIENT_ID`,
  `VITE_OAUTH_REDIRECT_URI`, and `VITE_OAUTH_SCOPES`. The client ID is the
  secretless public SPA client created by `/install`; never place an OAuth
  client secret in Pages or browser runtime configuration.
- Publisher snippets receive their public domains from the backend deployment's
  `SDK_PUBLIC_BASE_URL` and `ADS_PUBLIC_BASE_URL`. These are origin/base values;
  do not set the retired `SDK_URL` or `ADS_URL` keys, and do not include
  `/vertoad-sdk.js` in `SDK_PUBLIC_BASE_URL`.

## Runtime Configuration

`frontend/public/runtime-config.js` is loaded before the SPA bundle and allows
one immutable build artifact to be promoted between environments. Deployment
automation may replace that file in `dist` after `pnpm build` with an object in
this exact shape:

```javascript
globalThis.__VERTOAD_RUNTIME_CONFIG__ = Object.freeze({
  apiBaseUrl: "https://api.example.com",
  turnstileSiteKey: "0x4AAAA...",
  oauthClientId: "vertoad-spa-public-client",
  oauthRedirectUri: "https://console.example.com/oauth/callback",
  oauthScopes: [
    "campaign.read.own",
    "campaign.write.own",
    "report.read.own"
  ]
});
```

Runtime keys take precedence over the matching `VITE_*` build variables. Omit
a key to use its build-time fallback; do not set it to an empty string. The
redirect URI must use the Pages origin exactly, must be registered on the
installer-created public client, and must not contain credentials or a URL
fragment. `oauthScopes` must be a JSON array of permission codes granted to
that public client. No browser configuration may contain `client_secret`,
Redis, database, S3, webhook, Cron, or application encryption secrets.

Keep `_headers` configured so `/runtime-config.js` is not cached. After every
deployment, inspect the served file and complete an Authorization Code + S256
PKCE login, refresh rotation, organization switch, and logout smoke test.
Changing a Pages build variable does not alter an already published bundle;
trigger and verify a new deployment after every environment-variable change.
