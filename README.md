# PHP with gRPC

[![Docker](https://github.com/spiral/docker-php-grpc/actions/workflows/docker.yml/badge.svg?branch=ghcr)](https://github.com/spiral/docker-php-grpc/actions/workflows/docker.yml?query=branch%3Aghcr)
[![License](https://img.shields.io/github/license/spiral/docker-php-grpc)](LICENSE)

[![8.2](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fspiral%2Fdocker-php-grpc%2Fbadges%2F8.2.json)](https://github.com/orgs/spiral/packages/container/package/php-grpc)
[![8.3](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fspiral%2Fdocker-php-grpc%2Fbadges%2F8.3.json)](https://github.com/orgs/spiral/packages/container/package/php-grpc)
[![8.4](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fspiral%2Fdocker-php-grpc%2Fbadges%2F8.4.json)](https://github.com/orgs/spiral/packages/container/package/php-grpc)
[![8.5](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fspiral%2Fdocker-php-grpc%2Fbadges%2F8.5.json)](https://github.com/orgs/spiral/packages/container/package/php-grpc)
[![8.6](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fspiral%2Fdocker-php-grpc%2Fbadges%2F8.6.json)](https://github.com/orgs/spiral/packages/container/package/php-grpc)

Images based on the official PHP CLI images with the `grpc` and `protobuf` extensions,
built for `linux/amd64` and `linux/arm64`.

```dockerfile
FROM ghcr.io/spiral/php-grpc:8.5
```

## Tags

| Tag                                                  | Content                           |
|------------------------------------------------------|-----------------------------------|
| `8.5-nts`, `8.5.13-nts`, `8.5`, `8.5.13`             | NTS PHP with the extensions below |
| `8.5-zts`, `8.5.13-zts`                              | ZTS PHP with the extensions below |
| `8.5-nts-debug`, `8.5-debug`, `8.5-zts-debug`, …     | the same plus Xdebug              |

Tags without a flavor are aliases of the NTS tags.

## Base images

Starting with PHP 8.6, the images are based on Debian trixie instead of Alpine.
The glibc memory allocator serves the multithreaded gRPC core and ZTS builds better than the musl one.
Images that extend PHP 8.6 install packages with `apt-get` instead of `apk`.

| PHP           | Base image                                                                  |
|---------------|-----------------------------------------------------------------------------|
| 8.2 – 8.5     | official `php:<minor>-cli-alpine`, `php:<minor>-zts-alpine`                 |
| 8.6 and newer | `ghcr.io/rapira-rs/php:<minor>-trixie-nts`, `ghcr.io/rapira-rs/php:<minor>-trixie-zts` |

From PHP 8.6 the base is [rapira-rs/php](https://github.com/rapira-rs/docker): a build of the official Dockerfile with explicit NTS and ZTS tags.

On PHP 8.6 the images use Xdebug 3.6 pre-releases until Xdebug 3.6 is published on PECL.

## Updates

- An hourly job rebuilds an image when its official PHP base image changes:
  a new PHP patch release or an OS update. The `<minor>` tags then move to the new build.
- A new PHP minor is added by hand; the hourly job warns when an official image for it appears.
- Renovate opens pull requests for new versions of grpc, protobuf, Xdebug,
  install-php-extensions and the GitHub Actions, and merges them when the build passes.
- Each image passes [a smoke test](tests/smoke.php) on both platforms before it is published:
  the extensions load, a gRPC call returns a status, protobuf round-trips a message.
- A daily [Trivy](https://trivy.dev) scan reports fixable vulnerabilities of the published images
  to the repository's code scanning alerts.

## Extensions

Added on top of the base image: `grpc`, `protobuf`, `intl`, `mbstring`, `opcache`, `pcntl`, `sockets`, `zip`.
The PHP 8.6 base image does not ship `mbstring`, so it is installed there; older minors have it built in.
Extensions built into the official image (`ctype`, `curl`, `dom`, `openssl`, `sodium` and others) are available too.

`php.ini-production` is the active `php.ini`. Bash and the OpenSSH client are installed.

To add more extensions, use the bundled
[install-php-extensions](https://github.com/mlocati/docker-php-extension-installer):

```dockerfile
FROM ghcr.io/spiral/php-grpc:8.5
RUN install-php-extensions bcmath pdo_pgsql
```

## Building locally

```bash
docker build --build-arg PHP_IMAGE=php:8.4-cli-alpine -t php-grpc:8.4 .
docker build --build-arg PHP_IMAGE=php:8.4-cli-alpine --target debug -t php-grpc:8.4-debug .
docker build --build-arg PHP_IMAGE=php:8.4-zts-alpine -t php-grpc:8.4-zts .
```
