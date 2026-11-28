<?php

// Runs inside a freshly built image before it is published: php tests/smoke.php <nts|zts>.
// php.ini-production disables assert(), so failures are collected by hand.

declare(strict_types=1);

$failures = [];
$check = static function (string $name, callable $test) use (&$failures): void {
    try {
        $result = $test();
    } catch (Throwable $e) {
        $result = $e::class . ': ' . $e->getMessage();
    }
    if ($result === true) {
        echo "ok   $name\n";
        return;
    }
    $failures[] = $name;
    echo "FAIL $name", is_string($result) ? " - $result" : '', "\n";
};

$flavor = $argv[1] ?? '';

$check('flavor matches the base image', static fn() => match ($flavor) {
    // PHP_ZTS is an int up to PHP 8.3 and a bool since 8.4.
    'nts' => !PHP_ZTS,
    'zts' => (bool) PHP_ZTS,
    default => "unknown flavor '$flavor'",
});

$check('php.ini-production is active', static fn() =>
    str_ends_with((string) php_ini_loaded_file(), '/php.ini') && ini_get('display_errors') !== '1');

foreach (['grpc', 'protobuf', 'intl', 'mbstring', 'Zend OPcache', 'pcntl', 'sockets', 'zip'] as $extension) {
    $check("extension $extension", static fn() => extension_loaded($extension));
}

$check('grpc channel', static function (): bool {
    $channel = new Grpc\Channel('localhost:50051', ['credentials' => Grpc\ChannelCredentials::createInsecure()]);
    $target = $channel->getTarget();
    $channel->close();
    return str_contains($target, 'localhost:50051');
});

$check('grpc call to an unreachable server fails with a status', static function (): bool|string {
    $channel = new Grpc\Channel('127.0.0.1:1', ['credentials' => Grpc\ChannelCredentials::createInsecure()]);
    $deadline = Grpc\Timeval::now()->add(new Grpc\Timeval(2_000_000));
    $call = new Grpc\Call($channel, '/smoke.Service/Method', $deadline);
    $event = $call->startBatch([
        Grpc\OP_SEND_INITIAL_METADATA => [],
        Grpc\OP_SEND_MESSAGE => ['message' => ''],
        Grpc\OP_SEND_CLOSE_FROM_CLIENT => true,
        Grpc\OP_RECV_STATUS_ON_CLIENT => true,
    ]);
    $channel->close();
    $code = $event->status->code ?? null;
    return in_array($code, [Grpc\STATUS_UNAVAILABLE, Grpc\STATUS_DEADLINE_EXCEEDED], true) ?: "status code $code";
});

$check('protobuf binary and JSON round trip', static function (): bool {
    $timestamp = new Google\Protobuf\Timestamp();
    $timestamp->setSeconds(1_700_000_000);
    $timestamp->setNanos(5);
    $decoded = new Google\Protobuf\Timestamp();
    $decoded->mergeFromString($timestamp->serializeToString());
    return $decoded->getSeconds() === 1_700_000_000
        && $decoded->getNanos() === 5
        && $timestamp->serializeToJsonString() === '"2023-11-14T22:13:20.000000005Z"';
});

// Alpine's ICU package carries only the English locales; icu-data-full adds the rest.
$check('intl with full ICU data', static fn() =>
    (new NumberFormatter('de_DE', NumberFormatter::DECIMAL))->format(1234.5) === '1.234,5');

$check('pcntl', static fn() => function_exists('pcntl_fork'));

if ($failures !== []) {
    echo "\n", count($failures), " check(s) failed\n";
    exit(1);
}
