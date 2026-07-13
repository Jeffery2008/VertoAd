# Isolated Linux Test Infrastructure

This stack is for integration and acceptance rehearsals on a disposable Linux
test server. It does not publish the application or replace any host database,
web server, or control-panel configuration.

## Network isolation

- MySQL 8.4 listens only on host `127.0.0.1:13306`.
- Redis 8.8.0 listens only on host `127.0.0.1:16379`.
- Remote test clients must use an authenticated SSH tunnel.
- No service in this stack binds a public interface.

## Runtime secrets

Create `/opt/vertoad-test/.env` outside the Git checkout with mode `0600`:

```text
MYSQL_ROOT_PASSWORD=<random-secret>
MYSQL_PASSWORD=<different-random-secret>
REDIS_PASSWORD=<random-secret-at-least-32-characters>
```

Do not commit this file or print it in command output. The Redis default user is
password protected, and its ACL explicitly denies `FLUSHALL`, `FLUSHDB`, and
`CONFIG`. Tests must use unique keys and explicit cleanup rather than destructive
database-wide commands. The commands remain registered so `ACL DRYRUN` can
produce authoritative denial evidence without executing them.

## Start and verify

```sh
cd /opt/vertoad-test
docker-compose --env-file .env -f compose.infrastructure.yml up -d
docker-compose --env-file .env -f compose.infrastructure.yml ps
./verify-infrastructure.sh
```

Run MySQL and Redis readiness checks before any acceptance runner. Keep existing
host services untouched. The verification script checks both health states,
authenticated data round trips, Redis TTL and ACL policy, Redis process
privileges, and loopback-only port bindings without printing runtime secrets.

## Host MySQL for the staging application

The disposable Docker database above remains the target for destructive test
runs. When the Linux test server also hosts a staging application, initialize
its host-installed MySQL 8.4 instance separately:

```sh
sudo ./bootstrap-host-mysql.sh
```

For non-interactive automation, set `MYSQL_ROOT_PASSWORD_FILE` to a root-owned
mode-`0600` temporary file and delete that file immediately after the command.
Do not pass the root password as a command-line argument or persist it in the
VertoAD runtime environment.

The script prompts for the MySQL root password without echoing it, creates the
`vertoad_staging` database and a non-root `vertoad_app` account, and stores the
generated application connection fragment at `/opt/vertoad-runtime/mysql.env`
with mode `0600`. It also limits the classic and X Protocol listeners to
loopback and enables trusted function creators so the non-root migration user
can install VertoAD's audited stored routines while binary logging is enabled.
Re-running the script reuses the existing application password and therefore
does not silently invalidate a deployed backend.

## Immutable staging backend

The files below implement a separate staging backend container. They do not
replace the isolated MySQL/Redis rehearsal stack above and they do not modify
the host web server or database configuration:

- `Dockerfile` builds the backend with the pinned PHP `8.4.22` Apache image,
  Apache `2.4`, the runtime PHP extensions, FFmpeg, MySQL client tools, and a
  checksum-pinned DuckDB CLI.
- `compose.staging.yml` runs one backend service with Linux host networking.
  Apache listens only on host loopback `127.0.0.1:18080`; there is no Docker
  `ports` mapping, and the stack does not publish MySQL or Redis.
- `build.sh` builds and checks an image. `migrate.sh` runs Phinx from that
  image. `health.sh` checks the real `GET /api/v1/health` route and validates
  its API envelope without printing the response body. `deploy.sh` performs a
  health-gated replacement and keeps an atomic state record plus a Compose
  snapshot for rollback.
- `verify.sh` checks shell syntax and deployment contracts, and validates the
  Compose model when Docker Compose is available.

The build context is assembled explicitly from the backend runtime directories;
it excludes tests, `.git`, dependency caches, and secret-like files. The image
records both the parent and backend revisions. Migration and deployment reject
an image whose PHP/Apache/port labels, PHP extensions, Apache syntax, or secret
file scan do not match the staging contract.

The host requires Docker Engine, Docker Compose v2, Bash, Git, `curl`,
`iproute2` (for `ss`), `flock`, standard GNU core utilities, and either `jq` or
Python 3 for strict health-response JSON validation. Run the deployment scripts
as root so they can validate the root-owned secret file and prepare the
restricted runtime directories.

The base image and Composer builder image are pinned by digest in the
Dockerfile. The build also pins the DuckDB release by SHA-256. Deployments
accept exactly two immutable reference forms: a registry reference containing
an `@sha256:<digest>` suffix, or a full local Docker image ID in
`sha256:<64 lowercase hex>` form. A local image ID must already exist in the
host Docker Engine and is never pulled; a registry digest is always pulled
before use. Mutable tags are rejected by `migrate.sh` and `deploy.sh`.

### Runtime secret mount

The complete application environment file must live outside the Git checkout.
Its containing directory is mounted read-only at `/run/secrets`; the file is
available there as `/run/secrets/vertoad.env`, and the container receives only
the non-secret pointer:

```text
VERTOAD_ENV_FILE=/run/secrets/vertoad.env
```

On the Debian host, use a root-owned file readable by the Apache `www-data`
group (numeric gid `33`):

```sh
install -d -o root -g 33 -m 0770 /opt/vertoad-runtime/secrets
install -o root -g 33 -m 0640 /path/to/generated/vertoad.env \
  /opt/vertoad-runtime/secrets/vertoad.env
install -d -o root -g 33 -m 0770 /opt/vertoad-runtime/storage
```

The scripts reject env files inside the checkout, symlinks, unexpected mode,
or unexpected ownership. The dedicated secret directory must contain only
`vertoad.env`; this keeps the directory bind equivalent in exposure to a
single-file mount. The scripts also enforce `root:www-data` (`0:33`) and mode
`0770` on the storage directory so Apache can write runtime state without
making it world-accessible. They never source the secret file in the host
shell, pass it to Compose as `--env-file`, put its values in image build
arguments, or print its contents. OAuth key paths in that file must point at
the mounted runtime storage directory (for example
`storage/oauth/private.key`) so the application can read them without adding
keys to the image.

The ordinary staging service intentionally cannot run the first-time installer:
its secret directory is mounted read-only. Use the audited
`bootstrap-installer.sh start`/`finalize` flow for the one-time `/install`
bootstrap; it temporarily overlays `compose.installer.yml` to make only the
external secret directory writable, normalizes the atomically generated env to
`root:www-data 0640`, stops the installer, and switches through the normal
read-only deploy path. `bootstrap-installer.sh stop` abandons an unfinished
installer without changing the database. Routine migrations use `migrate.sh`
and never require making the secret mount writable.

Deployment state defaults to `/opt/vertoad-deploy-state`, deliberately separate
from the env directory and application storage so locking and atomic state
writes cannot change the permissions required by either mounted path. Override
it with `--runtime-dir` only when the supplied path is a separate root-owned
directory outside the checkout.

### Build and deploy

Run these commands from the Git checkout. `build.sh` writes build progress and
metadata to stderr and writes only the immutable local image ID to stdout, so
command substitution produces a value that can be passed directly to
`migrate.sh` and `deploy.sh`. No secret is part of the image reference.

```sh
cd /path/to/VertoAD
deployments/test-server/verify.sh
IMAGE_REF="$(deployments/test-server/build.sh)"
export VERTOAD_ENV_PATH=/opt/vertoad-runtime/secrets/vertoad.env
export VERTOAD_STORAGE_PATH=/opt/vertoad-runtime/storage
```

For a fresh environment only, start the loopback installer, complete
`http://127.0.0.1:18080/install`, and finalize into the normal read-only
deployment:

```sh
deployments/test-server/bootstrap-installer.sh start \
  --image "$IMAGE_REF" \
  --env-file "$VERTOAD_ENV_PATH" \
  --storage-dir "$VERTOAD_STORAGE_PATH"
deployments/test-server/bootstrap-installer.sh finalize
```

For routine releases after installation:

```sh
deployments/test-server/migrate.sh \
  --image "$IMAGE_REF" \
  --env-file "$VERTOAD_ENV_PATH" \
  --storage-dir "$VERTOAD_STORAGE_PATH"

deployments/test-server/deploy.sh \
  --image "$IMAGE_REF" \
  --env-file "$VERTOAD_ENV_PATH" \
  --storage-dir "$VERTOAD_STORAGE_PATH"

deployments/test-server/health.sh
```

For a registry-backed release, push the image and replace `IMAGE_REF` with the
resolved digest reference, for example
`registry.example/vertoad/backend@sha256:<64 lowercase hex>`. Do not pass the
mutable build tag printed in the build metadata.

`deploy.sh` runs the migration before replacing the container so a migration
failure leaves the currently running container untouched. The replacement
state is written with a temporary file and atomic `mv`; if the new container
does not pass the route and loopback health gate, the previous image and state
are restored using the previous release's Compose snapshot when available.
Schema changes are deliberately not auto-rolled back: inspect and handle a
failed migration separately before retrying a release.

To restore the previous recorded image after a successful deployment:

```sh
deployments/test-server/deploy.sh --rollback
```

The container uses a read-only root filesystem, `no-new-privileges`, dropped
capabilities, bounded PID/memory settings, and tmpfs mounts for Apache runtime
files and temporary data. Only the dedicated external environment directory
and the external application storage directory are mounted; the application
source and vendor tree remain part of the immutable image.
