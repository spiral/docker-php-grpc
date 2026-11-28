# syntax=docker/dockerfile:1

# The workflow passes the PHP image of each minor by digest: Alpine up to PHP 8.5, Debian trixie from PHP 8.6.
ARG PHP_IMAGE=docker.io/library/php:8.5-cli-alpine

FROM ${PHP_IMAGE} AS runtime

# Renovate updates the versions marked with a "renovate:" comment.
# renovate: datasource=custom.pecl depName=grpc
ARG GRPC_VERSION=1.85.4
# renovate: datasource=custom.pecl depName=protobuf
ARG PROTOBUF_VERSION=5.36.2

LABEL org.opencontainers.image.title="PHP gRPC" \
      org.opencontainers.image.description="PHP CLI with the grpc and protobuf extensions" \
      org.opencontainers.image.source="https://github.com/spiral/docker-php-grpc" \
      org.opencontainers.image.licenses="MIT"

ENV TZ=UTC

# The installer stays in the image, so derived images can add extensions with one command.
COPY --from=ghcr.io/mlocati/php-extension-installer:2.13.4 /usr/bin/install-php-extensions /usr/local/bin/

# install-php-extensions removes the build dependencies it adds and keeps the runtime libraries.
# It skips the extensions the base image already has: mbstring is built in up to PHP 8.5 and missing in 8.6.
RUN set -eux; \
    if command -v apk > /dev/null; then \
        apk add --no-cache bash icu-data-full openssh-client; \
    else \
        apt-get update; \
        apt-get install -y --no-install-recommends openssh-client; \
        rm -rf /var/lib/apt/lists/*; \
    fi; \
    set -- "grpc-${GRPC_VERSION}" "protobuf-${PROTOBUF_VERSION}"; \
    case "$PHP_VERSION" in \
        # PHP 8.6 removed the XtOffsetOf() and zval_dtor() aliases that grpc 1.85 and protobuf 5.36 still call,
        # so the PECL sources are patched and installed from a directory. CFLAGS does not reach the grpc build.
        # Drop this once grpc/grpc#43991 and the protobuf fix from main are released.
        8.6.*) \
            for pkg in "$@"; do \
                curl -fsSL --retry 3 "https://pecl.php.net/get/$pkg.tgz" | tar -xz -C /tmp; \
                mv /tmp/package.xml "/tmp/$pkg/"; \
                grep -rlE '\b(XtOffsetOf|zval_dtor)\(' "/tmp/$pkg" \
                    | xargs -r sed -i -E 's/\bXtOffsetOf\(/offsetof(/g; s/\bzval_dtor\(/zval_ptr_dtor_nogc(/g'; \
                # pecl checks the md5sum of every file listed in package.xml, and the patched files no longer match.
                sed -i -E 's/ md5sum="[0-9a-f]+"//' "/tmp/$pkg/package.xml"; \
            done; \
            set -- "/tmp/grpc-${GRPC_VERSION}" "/tmp/protobuf-${PROTOBUF_VERSION}"; \
            ;; \
    esac; \
    install-php-extensions \
        "$@" \
        intl \
        mbstring \
        opcache \
        pcntl \
        sockets \
        zip; \
    rm -rf /tmp/grpc-* /tmp/protobuf-*; \
    mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"; \
    for ext in grpc protobuf intl mbstring pcntl sockets zip 'Zend OPcache'; do \
        php -m | grep -qixF "$ext"; \
    done

FROM runtime AS debug

# renovate: datasource=custom.pecl depName=xdebug
ARG XDEBUG_VERSION=3.5.3
# The PECL releases of Xdebug stop at PHP 8.5; PHP 8.6 builds the 3.6 pre-release from GitHub.
ARG XDEBUG_PHP86_REF=3.6.0alpha1

RUN set -eux; \
    case "$PHP_VERSION" in \
        8.6.*) install-php-extensions "xdebug/xdebug@${XDEBUG_PHP86_REF}" ;; \
        *) install-php-extensions "xdebug-${XDEBUG_VERSION}" ;; \
    esac; \
    php -m | grep -qixF xdebug
