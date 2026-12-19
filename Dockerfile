# syntax=docker/dockerfile:1

# The workflow passes the PHP image of each minor by digest: Alpine up to PHP 8.5, Debian trixie from PHP 8.6.
ARG PHP_IMAGE=docker.io/library/php:8.5-cli-alpine

# Build helpers, mounted into the RUN steps so they stay out of the image.
FROM scratch AS tools

# Downloads PECL packages to /tmp/<name>-<version> with package.xml next to the sources.
# pecl.php.net sometimes answers a redirect without a location under load, and pecl install does not retry.
COPY --chmod=755 <<'EOF' /pecl-fetch
#!/bin/sh
set -eu
for pkg in "$@"; do
    try=1
    until curl -fsSL "https://pecl.php.net/get/$pkg.tgz" -o "/tmp/$pkg.tgz" && tar -xzf "/tmp/$pkg.tgz" -C /tmp; do
        if [ "$try" -ge 5 ]; then
            echo "pecl-fetch: cannot download $pkg" >&2
            exit 1
        fi
        sleep $((try * 15))
        try=$((try + 1))
    done
    mv /tmp/package.xml "/tmp/$pkg/"
    rm "/tmp/$pkg.tgz"
done
EOF

# The PHP 8.6 image has no PEAR, and pecl.php.net's CDN may serve an empty install-pear-nozlib.phar with 200 OK.
# The checksum makes a bad download fail the build.
ADD --checksum=sha256:a71349da29f1a6e3f0792695b167e582375a93c70c0e9d35e7c4675697c5f039 \
    https://raw.githubusercontent.com/pear/pearweb_phars/v1.10.26/install-pear-nozlib.phar /install-pear.phar

FROM ${PHP_IMAGE} AS runtime

# Renovate updates the versions marked with a "renovate:" comment.
# renovate: datasource=custom.pecl depName=grpc
ARG GRPC_VERSION=1.86.1
# renovate: datasource=custom.pecl depName=protobuf
ARG PROTOBUF_VERSION=5.37.1

LABEL org.opencontainers.image.title="PHP gRPC" \
      org.opencontainers.image.description="PHP CLI with the grpc and protobuf extensions" \
      org.opencontainers.image.source="https://github.com/spiral/docker-php-grpc" \
      org.opencontainers.image.licenses="MIT"

ENV TZ=UTC

# The installer stays in the image, so derived images can add extensions with one command.
COPY --from=ghcr.io/mlocati/php-extension-installer:2.13.4 /usr/bin/install-php-extensions /usr/local/bin/

# install-php-extensions removes the build dependencies it adds and keeps the runtime libraries.
# It skips the extensions the base image already has: mbstring is built in up to PHP 8.5 and missing in 8.6.
RUN --mount=type=bind,from=tools,source=/pecl-fetch,target=/usr/local/bin/pecl-fetch \
    --mount=type=bind,from=tools,source=/install-pear.phar,target=/tmp/install-pear.phar \
    set -eux; \
    if command -v apk > /dev/null; then \
        apk add --no-cache bash icu-data-full openssh-client; \
    else \
        apt-get update; \
        apt-get install -y --no-install-recommends openssh-client; \
        rm -rf /var/lib/apt/lists/*; \
    fi; \
    # install-php-extensions would download the phar from pear.php.net; the same command runs on the pinned copy.
    if ! command -v pecl > /dev/null; then \
        php -n -dshort_open_tag=0 -dopen_basedir= -derror_reporting=1803 -dmemory_limit=-1 /tmp/install-pear.phar \
            -d "$(php-config --prefix)/lib/php" -b "$(php-config --prefix)/bin"; \
        pecl version; \
    fi; \
    pecl-fetch "grpc-${GRPC_VERSION}" "protobuf-${PROTOBUF_VERSION}"; \
    case "$PHP_VERSION" in \
        # PHP 8.6 removed the XtOffsetOf() and zval_dtor() aliases that grpc 1.85 and protobuf 5.36 still call.
        # CFLAGS does not reach the grpc build, so the sources are patched.
        # Drop this once grpc/grpc#43991 and the protobuf fix from main are released.
        8.6.*) \
            for pkg in "grpc-${GRPC_VERSION}" "protobuf-${PROTOBUF_VERSION}"; do \
                grep -rlE '\b(XtOffsetOf|zval_dtor)\(' "/tmp/$pkg" \
                    | xargs -r sed -i -E 's/\bXtOffsetOf\(/offsetof(/g; s/\bzval_dtor\(/zval_ptr_dtor_nogc(/g'; \
                # pecl checks the md5sum of every file listed in package.xml, and the patched files no longer match.
                sed -i -E 's/ md5sum="[0-9a-f]+"//' "/tmp/$pkg/package.xml"; \
            done; \
            ;; \
    esac; \
    install-php-extensions \
        "/tmp/grpc-${GRPC_VERSION}" \
        "/tmp/protobuf-${PROTOBUF_VERSION}" \
        intl \
        mbstring \
        opcache \
        pcntl \
        sockets \
        zip; \
    rm -rf "/tmp/grpc-${GRPC_VERSION}" "/tmp/protobuf-${PROTOBUF_VERSION}"; \
    mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"; \
    for ext in grpc protobuf intl mbstring pcntl sockets zip 'Zend OPcache'; do \
        php -m | grep -qixF "$ext"; \
    done

FROM runtime AS debug

# renovate: datasource=custom.pecl depName=xdebug
ARG XDEBUG_VERSION=3.5.3
# The PECL releases of Xdebug stop at PHP 8.5; PHP 8.6 builds the 3.6 pre-release from GitHub.
ARG XDEBUG_PHP86_REF=3.6.0alpha1

RUN --mount=type=bind,from=tools,source=/pecl-fetch,target=/usr/local/bin/pecl-fetch \
    set -eux; \
    case "$PHP_VERSION" in \
        8.6.*) install-php-extensions "xdebug/xdebug@${XDEBUG_PHP86_REF}" ;; \
        *) \
            pecl-fetch "xdebug-${XDEBUG_VERSION}"; \
            install-php-extensions "/tmp/xdebug-${XDEBUG_VERSION}"; \
            rm -rf "/tmp/xdebug-${XDEBUG_VERSION}"; \
            ;; \
    esac; \
    php -m | grep -qixF xdebug
