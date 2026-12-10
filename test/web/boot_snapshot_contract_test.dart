import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contract tests for the Fase 5 Jalur C boot snapshot: a generic static
/// shell shown immediately on web while Flutter boots, hidden on the
/// first frame. It must stay generic (no private/user data), small
/// (≤ 8 KB inline), light/dark aware, and motion-safe.
void main() {
  final index = File('web/index.html').readAsStringSync();
  final shellJs = File('web/app_shell.js').readAsStringSync();
  final lowerIndex = index.toLowerCase();

  test('index.html carries the generic boot snapshot element', () {
    expect(index, contains('id="varian-boot-snapshot"'));
    expect(index, contains('aria-hidden="true"'));
    expect(index, contains('Varian'));
  });

  test('boot snapshot is generic: no user data, no secrets, no scripts', () {
    expect(lowerIndex, isNot(contains('supabase')));
    expect(lowerIndex, isNot(contains('api_key')));
    expect(lowerIndex, isNot(contains('token=')));
    expect(lowerIndex, isNot(contains('password')));
    expect(lowerIndex, isNot(contains('<script src="http')));
  });

  test(
    'boot snapshot adapts to light preference and honors reduced motion',
    () {
      expect(index, contains('@media (prefers-color-scheme: light)'));
      expect(index, contains('@media (prefers-reduced-motion: reduce)'));
    },
  );

  test('inline boot snapshot stays within the 8 KB budget', () {
    // The whole inline <style> in <head> carries the snapshot rules;
    // that is the inline payload the 8 KB budget applies to.
    final styleStart = index.indexOf('<style>');
    final styleEnd = index.indexOf('</style>');
    expect(styleStart, greaterThanOrEqualTo(0));
    expect(styleEnd, greaterThan(styleStart));
    final inline = index.substring(styleStart, styleEnd);
    expect(
      inline.length,
      lessThanOrEqualTo(8 * 1024),
      reason: 'inline boot snapshot CSS must be ≤ 8 KB',
    );
  });

  test('app_shell.js hides the snapshot on flutter-first-frame', () {
    expect(shellJs, contains('varian-boot-snapshot'));
    expect(shellJs, contains('flutter-first-frame'));
    expect(shellJs, contains('hideBootSnapshot'));
    // Reuses the existing hidePublicShell pattern rather than inventing
    // a second mechanism.
    expect(shellJs, contains('aria-hidden'));
  });

  test('flutter still boots immediately on every host', () {
    expect(shellJs, contains('shouldBootFlutterImmediately'));
    expect(shellJs, contains('bootFlutterApp()'));
  });
}
