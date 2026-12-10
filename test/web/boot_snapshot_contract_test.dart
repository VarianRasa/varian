import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contract tests for the Fase 5 Jalur C boot snapshot: a generic static
/// shell shown immediately on web while Flutter boots, hidden on the
/// first frame. It must stay generic (no private/user data), small
/// (≤ 8 KB inline), light/dark aware, and motion-safe.
void main() {
  final index = File('web/index.html').readAsStringSync();
  final shellJs = File('web/app_shell.js').readAsStringSync();

  // Region-scoped extraction (Fase 5 terminal item 6): assertions target
  // the snapshot element itself — from its opening tag to its closing
  // tag — not substrings anywhere in the file, so innocent markup
  // elsewhere cannot mask a hostile snapshot and vice versa.
  String regionOf(String html) {
    final start = html.indexOf('id="varian-boot-snapshot"');
    if (start < 0) throw StateError('snapshot div must exist');
    final tagStart = html.lastIndexOf('<', start);
    final end = html.indexOf('</div>', start);
    if (end <= tagStart) throw StateError('snapshot region is not closed');
    return html.substring(tagStart, end + '</div>'.length);
  }

  test('index.html carries the generic boot snapshot element', () {
    final region = regionOf(index);
    // aria-hidden and the title text must be on the snapshot div itself,
    // not merely present somewhere else in the file.
    expect(region, contains('aria-hidden="true"'));
    expect(region, contains('Varian'));
  });

  test('boot snapshot is generic: no user data, no secrets, no scripts', () {
    final lowerRegion = regionOf(index).toLowerCase();
    // Expanded denylist, case-insensitive, scoped to the region.
    for (final token in const [
      'supabase',
      'apikey',
      'api-key',
      'api_key',
      'secret',
      'authorization',
      'bearer',
      'access_token',
      'passwd',
      'pwd',
      'password',
      'token=',
    ]) {
      expect(
        lowerRegion,
        isNot(contains(token)),
        reason: 'boot snapshot region must not contain "$token"',
      );
    }
    // No executable/embedding elements, handler attributes, javascript:
    // URIs, or remote src/href inside the snapshot region. Attribute
    // patterns tolerate whitespace and quote variation.
    for (final tag in const ['<script', '<iframe', '<embed', '<object']) {
      expect(
        lowerRegion,
        isNot(contains(tag)),
        reason: 'boot snapshot region must not contain $tag',
      );
    }
    expect(RegExp(r'\son[a-z]+\s*=').hasMatch(regionOf(index)), isFalse);
    expect(lowerRegion, isNot(contains('javascript:')));
    expect(
      RegExp(
        r'''\b(?:src|href)\s*=\s*['"]?\s*(?:https?:)?//''',
        caseSensitive: false,
      ).hasMatch(regionOf(index)),
      isFalse,
    );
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
