import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contract tests for `web/_headers` so Cloudflare Pages matches the
/// Firebase Hosting security posture without blocking Flutter CanvasKit
/// or the boot scripts in `web/index.html`.
void main() {
  final headers = File(
    'web/_headers',
  ).readAsStringSync().replaceAll('\r\n', '\n');

  test('keeps core enforced security headers matching Firebase Hosting', () {
    expect(headers, contains('X-Content-Type-Options: nosniff'));
    expect(
      headers,
      contains('Referrer-Policy: strict-origin-when-cross-origin'),
    );
    expect(
      headers,
      contains(
        'Strict-Transport-Security: max-age=31536000; includeSubDomains',
      ),
    );
    expect(headers, contains('Cross-Origin-Opener-Policy: same-origin'));
    expect(headers, contains('Cross-Origin-Resource-Policy: same-origin'));
    expect(headers, contains('X-Permitted-Cross-Domain-Policies: none'));
    expect(
      headers,
      contains(
        'Permissions-Policy: camera=(self), microphone=(self), geolocation=()',
      ),
    );
    expect(headers, contains('X-Frame-Options: DENY'));
  });

  test(
    'does not enforce a CSP that blocks CanvasKit or inline boot scripts',
    () {
      expect(
        RegExp(
          r'^\s*Content-Security-Policy:',
          multiLine: true,
        ).hasMatch(headers),
        isFalse,
        reason:
            'Firebase Hosting uses Content-Security-Policy-Report-Only; an '
            'enforced CSP without gstatic.com and inline script hashes/nonces '
            'bricks both varian.pages.dev and plus-varian.pages.dev.',
      );
      expect(headers, contains('Content-Security-Policy-Report-Only:'));
      expect(headers, contains('https://www.gstatic.com'));
      expect(headers, contains('https://cdn.jsdelivr.net'));
      expect(headers, contains("'wasm-unsafe-eval'"));
      expect(headers, contains('https://varian.pages.dev'));
      expect(headers, contains('https://plus-varian.pages.dev'));
    },
  );

  test('disables caching on entrypoint shell and wasm/js bundles', () {
    for (final path in const [
      '/index.html',
      '/app_shell.js',
      '/flutter_bootstrap.js',
      '/main.dart.js',
      '/main.dart.wasm',
      '/',
    ]) {
      expect(headers, contains('$path\n'));
    }
    expect(
      headers,
      contains('Cache-Control: no-cache, no-store, must-revalidate'),
    );
  });
}
