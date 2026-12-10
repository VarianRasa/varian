import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Security regression tests for Fase 5 boot-snapshot item 6: the denied
/// content checks must be scoped to the boot-snapshot element region and
/// must parse attributes tolerantly instead of matching substrings over
/// the whole file.

String _region(String html) {
  final start = html.indexOf('id="varian-boot-snapshot"');
  if (start < 0) throw StateError('snapshot div must exist');
  final tagStart = html.lastIndexOf('<', start);
  final end = html.indexOf('</div>', start);
  if (end <= tagStart) throw StateError('snapshot region is not closed');
  return html.substring(tagStart, end + '</div>'.length);
}

void main() {
  final index = File('web/index.html').readAsStringSync();
  final region = _region(index);
  final lowerRegion = region.toLowerCase();

  test('snapshot div itself carries aria-hidden and the title text', () {
    expect(region, contains('aria-hidden="true"'));
    expect(region, contains('Varian'));
  });

  test('no executable or embedding elements inside the snapshot region', () {
    for (final tag in const ['<script', '<iframe', '<embed', '<object']) {
      expect(
        lowerRegion,
        isNot(contains(tag)),
        reason: 'boot snapshot region must not contain $tag',
      );
    }
  });

  test('no event-handler attributes inside the snapshot region', () {
    final handler = RegExp(r'\son[a-z]+\s*=', caseSensitive: false);
    expect(handler.hasMatch(region), isFalse);
  });

  test('no javascript: URIs and no remote src/href inside the region', () {
    expect(lowerRegion, isNot(contains('javascript:')));
    final remote = RegExp(
      r'''\b(?:src|href)\s*=\s*['"]?\s*(?:https?:)?//''',
      caseSensitive: false,
    );
    expect(remote.hasMatch(region), isFalse);
  });

  test('expanded secret denylist is absent from the region (any case)', () {
    for (final token in const [
      'apikey',
      'api-key',
      'api_key',
      'secret',
      'authorization',
      'bearer',
      'access_token',
      'passwd',
      'pwd',
      'supabase',
      'password',
      'token=',
    ]) {
      expect(
        lowerRegion,
        isNot(contains(token)),
        reason: 'boot snapshot region must not contain "$token"',
      );
    }
  });

  test('media query contract stays scoped to the head CSS', () {
    expect(index, contains('@media (prefers-color-scheme: light)'));
    expect(index, contains('@media (prefers-reduced-motion: reduce)'));
  });
}
