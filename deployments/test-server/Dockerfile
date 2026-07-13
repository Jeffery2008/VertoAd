# syntax=docker/dockerfile:1.7

ARG PHP_BASE_IMAGE=php:8.4.22-apache-bookworm@sha256:7d9373f20aa7863bfca89603d20c3f04be44595606dd82df0e94a3fffadf4b2a
ARG COMPOSER_IMAGE=composer:2.10.1@sha256:7725eb4545c438629ae8bde3ef0bb9a5038ef566126ad878442a69007242d267

FROM ${PHP_BASE_IMAGE} AS runtime

ARG DUCKDB_VERSION=1.5.4
ARG DUCKDB_SHA256=1f2fa724fb054b3dbe1a9cbd13de5b76997d850e7087ec762ba88db04e0180cf

WORKDIR /var/www/html

RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        default-mysql-client \
        ffmpeg \
        libcurl4-openssl-dev \
        libfreetype6-dev \
        libicu-dev \
        libjpeg62-turbo-dev \
        libonig-dev \
        libpng-dev \
        libwebp-dev \
        libzip-dev \
        unzip; \
    docker-php-ext-configure gd \
        --with-freetype \
        --with-jpeg \
        --with-webp; \
    docker-php-ext-install -j"$(nproc)" \
        bcmath \
        curl \
        exif \
        gd \
        intl \
        mbstring \
        opcache \
        pdo_mysql \
        sockets \
        zip; \
    docker-php-ext-enable opcache; \
    apt-mark manual \
        ca-certificates \
        curl \
        default-mysql-client \
        ffmpeg \
        libcurl4 \
        libfreetype6 \
        libicu72 \
        libjpeg62-turbo \
        libonig5 \
        libpng16-16 \
        libwebp7 \
        libzip4 \
        unzip; \
    apt-get purge -y --auto-remove \
        libcurl4-openssl-dev \
        libfreetype6-dev \
        libicu-dev \
        libjpeg62-turbo-dev \
        libonig-dev \
        libpng-dev \
        libwebp-dev \
        libzip-dev; \
    rm -rf /var/lib/apt/lists/*

RUN set -eux; \
    temporary="$(mktemp -d)"; \
    trap 'rm -rf "$temporary"' EXIT; \
    curl --fail --location --retry 3 --silent --show-error \
        "https://github.com/duckdb/duckdb/releases/download/v${DUCKDB_VERSION}/duckdb_cli-linux-amd64.zip" \
        --output "$temporary/duckdb.zip"; \
    printf '%s  %s\n' "$DUCKDB_SHA256" "$temporary/duckdb.zip" | sha256sum -c -; \
    unzip -q "$temporary/duckdb.zip" -d "$temporary/extracted"; \
    install -D -m 0755 "$temporary/extracted/duckdb" /usr/local/bin/duckdb; \
    /usr/local/bin/duckdb --version | grep -F "v${DUCKDB_VERSION}" >/dev/null

RUN set -eux; \
    php -r 'exit(PHP_VERSION === "8.4.22" ? 0 : 1);'; \
    php -d opcache.enable_cli=1 -r '$required = ["bcmath", "curl", "exif", "gd", "intl", "mbstring", "opcache", "pdo_mysql", "sockets", "zip"]; foreach ($required as $extension) { $loaded = extension_loaded($extension === "opcache" ? "Zend OPcache" : $extension); if (!$loaded) { fwrite(STDERR, $extension . PHP_EOL); exit(1); } }'; \
    apache2ctl -v | grep -E 'Apache/2\.4\.' >/dev/null; \
    ffmpeg -version >/dev/null; \
    mysqldump --version >/dev/null

FROM ${COMPOSER_IMAGE} AS composer

RUN set -eux; \
    composer --version --no-ansi | grep -F 'Composer version 2.10.1' >/dev/null

FROM runtime AS vendor

COPY --from=composer /usr/bin/composer /usr/local/bin/composer

COPY backend/composer.json backend/composer.lock ./

RUN set -eux; \
    COMPOSER_ALLOW_SUPERUSER=1 composer install \
        --no-dev \
        --classmap-authoritative \
        --no-interaction \
        --no-progress \
        --prefer-dist \
        --no-ansi

COPY backend/config ./config
COPY backend/db ./db
COPY backend/public ./public
COPY backend/src ./src
COPY backend/phinx.php ./phinx.php

RUN set -eux; \
    COMPOSER_ALLOW_SUPERUSER=1 composer dump-autoload \
        --no-dev \
        --classmap-authoritative \
        --no-interaction \
        --no-ansi; \
    COMPOSER_ALLOW_SUPERUSER=1 composer check-platform-reqs --no-dev; \
    test ! -e .env; \
    test ! -e .env.example; \
    test ! -e .env.test-server; \
    secret_file="$(find /var/www/html -xdev \( -name '.env' -o -name '.env.*' -o -name '*.pem' -o -name '*.key' \) -print -quit)"; \
    test -z "$secret_file"

FROM runtime AS app

ARG APACHE_PORT=18080

ENV APP_ENV=staging \
    VERTOAD_HTTP_PORT=${APACHE_PORT}

COPY --from=vendor --chown=www-data:www-data /var/www/html /var/www/html
COPY php-production.ini /usr/local/etc/php/conf.d/99-vertoad-production.ini
COPY apache-vhost.conf /etc/apache2/sites-available/vertoad.conf

RUN set -eux; \
    test "${APACHE_PORT}" -ge 1024; \
    test "${APACHE_PORT}" -le 65535; \
    test "${APACHE_PORT}" = 18080; \
    sed -i "s/__VERTOAD_HTTP_PORT__/${APACHE_PORT}/g" /etc/apache2/sites-available/vertoad.conf; \
    printf 'Listen 127.0.0.1:%s\n' "${APACHE_PORT}" >/etc/apache2/ports.conf; \
    a2dissite 000-default; \
    a2ensite vertoad; \
    a2enmod headers rewrite setenvif; \
    sed -ri 's/^ServerTokens .*/ServerTokens Prod/' /etc/apache2/conf-available/security.conf; \
    sed -ri 's/^ServerSignature .*/ServerSignature Off/' /etc/apache2/conf-available/security.conf; \
    printf '\nServerName 127.0.0.1\nTraceEnable Off\n' >>/etc/apache2/apache2.conf; \
    install -d -o www-data -g www-data -m 0700 /var/www/html/storage; \
    install -d -o www-data -g www-data -m 0700 /var/www/html/storage/oauth; \
    test ! -e /var/www/html/.env; \
    test ! -e /var/www/html/.env.example; \
    test ! -e /var/www/html/.env.test-server; \
    test ! -x /usr/local/bin/composer; \
    secret_file="$(find /var/www/html -xdev \( -name '.env' -o -name '.env.*' -o -name '*.pem' -o -name '*.key' \) -print -quit)"; \
    test -z "$secret_file"; \
    apache2ctl -t

EXPOSE 18080

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
    CMD curl --fail --silent --show-error --max-time 4 \
        http://127.0.0.1:${VERTOAD_HTTP_PORT}/api/v1/health >/dev/null 2>&1

LABEL org.opencontainers.image.title="VertoAD staging backend" \
      org.opencontainers.image.description="Immutable PHP 8.4.22 Apache backend runtime" \
      org.opencontainers.image.vendor="VertoAD" \
      org.opencontainers.image.base.name="php:8.4.22-apache-bookworm" \
      org.vertoad.runtime.php="8.4.22" \
      org.vertoad.runtime.apache="2.4" \
      org.vertoad.runtime.http-port="18080"

CMD ["apache2-foreground"]
