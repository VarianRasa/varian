import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'boot_snapshot_support.dart';

/// Contract tests for the Fase 5 Jalur C boot snapshot: a generic static
/// shell shown immediately on web while Flutter boots, hidden on the
/// first frame. It must stay generic (no private/user data), small
/// (≤ 8 KB inline), light/dark aware, and motion-safe.
///
/// Wave 2 (security queue items 12–16): the snapshot element is located
/// by real parsing (exactly one `#varian-boot-snapshot`, comments and
/// raw-text stripped first, subtree extracted to its MATCHING close).
/// Checks run on the PARSED subtree with an allowlist (only div/p, only
/// id/class/aria-hidden), plus restored whole-file guards: secret
/// denylist anywhere in index.html and only known same-origin assets.
void main() {
  final index = readIndexHtml();
  final shellJs = File('web/app_shell.js').readAsStringSync();
  final snapshot = extractBootSnapshot(index);

  test('index.html carries exactly one generic boot snapshot element', () {
    // aria-hidden must be an attribute of the snapshot element ITSELF...
    expect(snapshot.root.attributes['aria-hidden'], 'true');
    // ...and the title text lives inside it.
    expect(snapshot.text, contains('Varian'));
    expect(snapshotAllowlistViolations(snapshot), isEmpty);
  });

  test('boot snapshot is generic: no secrets anywhere in index.html', () {
    // Whole-file (item 13) AND parsed-snapshot (item 14/16) scans over
    // entity-decoded text, so encoding tricks cannot dodge them.
    final decodedWhole = decodeHtmlEntities(index);
    expect(
      containsSecretPattern(decodedWhole),
      isFalse,
      reason: 'index.html must not contain secret-shaped text',
    );
    final decodedSnapshot = decodeHtmlEntities(
      '${snapshot.markup} ${snapshot.text}',
    );
    expect(containsSecretPattern(decodedSnapshot), isFalse);
    // Allowlist, not denylist: any extra tag/attribute fails.
    expect(snapshotAllowlistViolations(snapshot), isEmpty);
    for (final tag in snapshot.descendants) {
      for (final attr in tag.attributes.keys) {
        expect(
          urlBearingAttributes.contains(attr),
          isFalse,
          reason: 'URL-bearing attribute "$attr" in snapshot subtree',
        );
      }
    }
  });

  test('index.html references only known same-origin assets (item 13)', () {
    assertOnlyKnownSameOriginRefs(index);
  });

  test('boot snapshot text is exactly the known static copy (item 14)', () {
    // Strongest guard: the parsed text must equal the expected static
    // copy — any added text (secret or otherwise) fails.
    final normalized = snapshot.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    expect(normalized, 'Varian Memuat kanvas…');
  });

  test('decoys, nested closes, and entity tricks cannot fool extraction', () {
    // Duplicate id (one real, one in a comment) + nested divs + an
    // uppercase close: extraction must find the single real element and
    // its full subtree, and the allowlist must stay clean only for the
    // known-good shape.
    const fixture = '''
<div id="varian-boot-snapshot" aria-hidden="true"><!-- <div id="varian-boot-snapshot"> decoy -->
<div class="boot-panel"><p class="boot-title">Varian</p><div><div></div></DIV></div>
</div>''';
    final parsed = extractBootSnapshot(fixture);
    expect(parsed.root.attributes['aria-hidden'], 'true');
    expect(parsed.text, contains('Varian'));
    expect(snapshotAllowlistViolations(parsed), isEmpty);

    // A second REAL element with the id must fail loudly (item 15).
    expect(
      () => extractBootSnapshot(
        '$fixture<div id="varian-boot-snapshot" aria-hidden="true"></div>',
      ),
      throwsStateError,
    );

    // Entity-encoded secret key names are caught after decoding (item 14).
    expect(containsSecretPattern(decodeHtmlEntities('api&#95;key')), isTrue);
    expect(
      containsSecretPattern(
        'k: eyJhbGciOiJIUzI1NiJ9'
        '.eyJzdWIiOiIxIn0.signaturepart',
      ),
      isTrue,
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

  test('apex hosts disable the boot splash before paint and in shell', () {
    expect(index, contains('html.no-boot-splash #varian-boot-snapshot'));
    expect(
      index,
      contains(
        "if (host === 'varian.web.app' || host === 'varian-app.pages.dev')",
      ),
    );
    expect(index, contains("classList.add('no-boot-splash')"));
    expect(shellJs, contains('shouldHideBootSplashForHost'));
    expect(shellJs, contains('removeBootSnapshotNow'));
    expect(
      shellJs,
      contains("host === 'varian.web.app' || host === 'varian-app.pages.dev'"),
    );
  });

  test(
    'plus exhibit host sizes the 3d splash logo down to buffer dimensions',
    () {
      expect(index, contains('html.is-exhibit .boot-3d-slot'));
      expect(index, contains('width: 48px;'));
      expect(index, contains('height: 48px;'));
      expect(shellJs, contains('isExhibitBuffer'));
      expect(shellJs, contains('uBuffer'));
      expect(shellJs, contains('vec3(0.0,0.09,3.65)'));
    },
  );
}
