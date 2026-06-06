# VertoAD

VertoAD is a fixed-brand advertising network and ad delivery platform. The
product target is defined in `goal.md`; agent operating rules are defined in
`AGENT.md`.

## Repository Shape

This parent repository owns documentation, deployment notes, environment
orchestration, and cross-repository scripts.

- `frontend`: React + Vite console, hosted SDK package, developer docs.
- `backend`: Slim 4 API, OAuth2, ad serving, accounting, migrations, jobs.
- `docs`: architecture and operations documentation.
- `deployments`: local/staging/prod orchestration templates.
- `scripts`: workspace-level helper scripts.

The intended Git topology is a parent repository with `frontend` and `backend`
as Git submodules. If Git is available locally, initialize it with:

```powershell
git init -b dev
git -C frontend init -b dev
git -C backend init -b dev
git submodule absorbgitdirs
```

Remote URLs should replace the local placeholders in `.gitmodules` once the
three repositories exist on the Git host.

## Runtime Targets

- Frontend: Node.js + pnpm, React, Vite, shadcn/ui-oriented structure, ECharts.
- Backend: PHP 8.4.22, Slim 4, Doctrine DBAL, Phinx, MySQL 8, Redis 8.8.0.
- Object storage: S3-compatible API, initially Cloudflare R2.
- Deploy flow: `dev` to staging, PR merge to `main` for production.

## First Checks

```powershell
powershell -ExecutionPolicy Bypass -File scripts/verify-workspace.ps1
```

