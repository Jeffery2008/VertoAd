# Deploy Backend On Baota LAMP

This runbook deploys the backend to Debian through a Baota-managed Apache site
and PHP-FPM. The Git checkout is the site directory, while Apache's
`DocumentRoot` is its `public/` subdirectory.

## Site Contract

- Domain: `vertoad-staging-api.carbontrackapp.com`
- Site directory: `/www/wwwroot/vertoad-staging-api.carbontrackapp.com`
- Document root: `/www/wwwroot/vertoad-staging-api.carbontrackapp.com/public`
- Git remote: `https://github.com/Jeffery2008/vertoad-backend.git`
- Branch: `dev`
- PHP runtime: exact `8.4.22` FPM managed by `vertoad-php-fpm.service`
- Runtime env: `/opt/vertoad-runtime/secrets/vertoad.env`
- Persistent storage: `/opt/vertoad-runtime/storage`, linked as checkout
  `storage`

The checkout must never contain the runtime env, OAuth private key, database
backup, or object-storage credentials. Serving only `public/` prevents HTTP
access to Composer metadata, migrations, source, documentation, and tests.

## First-Time Setup

Create the site through Baota's Apache/PHP site manager with PHP family `84`,
the domain above, and the checkout as its site directory. Do not create a site
database or FTP account. Set the site run path to `/public`, then verify:

```bash
/www/server/apache/bin/httpd -t -f /www/server/apache/conf/httpd.conf
grep -E 'DocumentRoot|<Directory|SetHandler' \
  /www/server/panel/vhost/apache/vertoad-staging-api.carbontrackapp.com.conf
```

Initialize and pull the backend checkout. Do not use Baota's legacy Git sync
task: it copies only non-hidden files and builds shell commands from request
parameters.

```bash
site=/www/wwwroot/vertoad-staging-api.carbontrackapp.com
git -C "$site" init
git -C "$site" remote add origin \
  https://github.com/Jeffery2008/vertoad-backend.git
git -C "$site" fetch --prune origin dev
git -C "$site" switch -C dev --track origin/dev
```

Preserve only `.user.ini` and the `storage` symlink as untracked entries. The
external storage directory must be `root:www` mode `0770`.

## Cloudflare Origin TLS

Create a Cloudflare Origin Certificate for `*.carbontrackapp.com` and
`carbontrackapp.com` from a CSR whose private key is generated on the server.
Keep the key outside the checkout:

```bash
install -d -o root -g root -m 0700 /opt/vertoad-runtime/tls
openssl req -new -newkey rsa:2048 -nodes \
  -keyout /opt/vertoad-runtime/tls/vertoad-origin.key \
  -out /opt/vertoad-runtime/tls/vertoad-origin.csr \
  -subj '/CN=*.carbontrackapp.com/O=VertoAD Staging' \
  -addext 'subjectAltName=DNS:*.carbontrackapp.com,DNS:carbontrackapp.com'
chmod 0600 /opt/vertoad-runtime/tls/vertoad-origin.key
```

Install the returned public certificate as
`/opt/vertoad-runtime/tls/vertoad-origin.crt` with mode `0644`. Enable
`mod_ssl`, make Apache listen on 443 once, and add a `<VirtualHost *:443>`
for the same Baota site. The TLS vhost must keep the same `DocumentRoot`,
`<Directory>`, PHP-FPM `SetHandler`, authorization forwarding, and security
headers as the port 80 vhost, plus:

```apache
SSLEngine On
SSLProtocol all -SSLv2 -SSLv3 -TLSv1 -TLSv1.1
SSLCipherSuite HIGH:!aNULL:!MD5:!3DES
SSLHonorCipherOrder On
SSLCertificateFile "/opt/vertoad-runtime/tls/vertoad-origin.crt"
SSLCertificateKeyFile "/opt/vertoad-runtime/tls/vertoad-origin.key"
```

Cloudflare DNS must proxy the staging API record to the origin, and the zone SSL
mode must be `Full (strict)`. Verify the public path through Cloudflare, not
only a loopback origin request:

```bash
/www/server/apache/bin/httpd -t -f /www/server/apache/conf/httpd.conf
systemctl reload httpd
curl --fail --silent --show-error --dump-header - \
  https://vertoad-staging-api.carbontrackapp.com/api/v1/health
```

The response body `request_id` must equal the `X-Request-Id` header.

## Runtime And Installer

Inject `VERTOAD_ENV_FILE` into the PHP-FPM pool as an absolute path. The file
must be `root:www` mode `0640`; its directory must be `root:www` mode `0770`.
The initial file contains `APP_ENV=staging`, a high-entropy `INSTALL_TOKEN`, and
database values. The installer preserves existing keys, generates application,
OAuth, Cron, and Webhook secrets, clears `INSTALL_TOKEN`, and writes
`storage/install.lock`.

Run Composer and Phinx with the exact PHP binary used by FPM:

```bash
export VERTOAD_ENV_FILE=/opt/vertoad-runtime/secrets/vertoad.env
export PHINX_ENVIRONMENT=production
export PATH=/opt/vertoad-runtime/php-8.4.22/bin:$PATH
cd /www/wwwroot/vertoad-staging-api.carbontrackapp.com
/opt/vertoad-runtime/php-8.4.22/bin/php /usr/bin/composer install \
  --no-dev --classmap-authoritative --no-interaction --prefer-dist
/opt/vertoad-runtime/php-8.4.22/bin/php vendor/bin/phinx migrate \
  --environment=production --configuration=phinx.php
```

The web installer exists only while `storage/install.lock` is absent. A remote
installation requires HTTPS and the installer token. After installation, add
all Redis, Cloudflare, R2, archive, backup, Turnstile, and AI settings and run
the strict staging validator and health check. The installer atomically replaces
the external env file as the PHP-FPM user, so normalize it before enabling
traffic:

```bash
chown root:www /opt/vertoad-runtime/secrets/vertoad.env
chmod 0640 /opt/vertoad-runtime/secrets/vertoad.env
test -f /opt/vertoad-runtime/storage/install.lock
grep -Eq '^APP_INSTALLED=(true|"true")$' \
  /opt/vertoad-runtime/secrets/vertoad.env
grep -Eq '^INSTALL_TOKEN=(|"")$' \
  /opt/vertoad-runtime/secrets/vertoad.env
```

## Manual Update

```bash
set -Eeuo pipefail
site=/www/wwwroot/vertoad-staging-api.carbontrackapp.com
cd "$site"
git diff --quiet
git diff --cached --quiet
git switch dev
git pull --ff-only origin dev
export VERTOAD_ENV_FILE=/opt/vertoad-runtime/secrets/vertoad.env
export PHINX_ENVIRONMENT=production
export PATH=/opt/vertoad-runtime/php-8.4.22/bin:$PATH
/opt/vertoad-runtime/php-8.4.22/bin/php /usr/bin/composer install --no-dev --classmap-authoritative --no-interaction --prefer-dist
/opt/vertoad-runtime/php-8.4.22/bin/php vendor/bin/phinx migrate --environment=production --configuration=phinx.php
/opt/vertoad-runtime/php-8.4.22/bin/php scripts/openapi-check.php docs/openapi.yaml
systemctl reload vertoad-php-fpm.service
curl --fail --silent --show-error https://vertoad-staging-api.carbontrackapp.com/api/v1/health
```

The GitHub Actions workflow at `backend/.github/workflows/deploy-staging-baota.yml`
pins the pushed commit, refuses unexpected working-tree files, verifies PHP
8.4.22, migrates, validates OpenAPI, reloads FPM, and rolls the checkout back if
health fails. Database migrations are not automatically rolled back; fix
forward or use the documented migration recovery procedure.

## Verification

```bash
/opt/vertoad-runtime/php-8.4.22/bin/php -r 'echo PHP_VERSION, PHP_EOL;'
/opt/vertoad-runtime/php-8.4.22/sbin/php-fpm -t \
  --fpm-config /opt/vertoad-runtime/php-8.4.22/etc/php-fpm.conf
/www/server/apache/bin/httpd -t -f /www/server/apache/conf/httpd.conf
curl --fail --silent --show-error \
  https://vertoad-staging-api.carbontrackapp.com/api/v1/health
```

Inspect the API envelope and `X-Request-Id`; an Apache default page is not API
health evidence. Composer scripts invoke `php` through `PATH`, so keep the
compiled 8.4.22 `bin` directory first even when Composer itself is launched with
an absolute PHP path.
