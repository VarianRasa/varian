import 'package:flutter_test/flutter_test.dart';

import 'boot_snapshot_support.dart';

/// Security regression tests for the Fase 5 boot snapshot (wave 2,
/// security queue items 12–16).
///
/// The snapshot subtree is checked with an ALLOWLIST over the parsed
/// DOM — only div/p elements, only id/class/aria-hidden attributes, no
/// style, no URL-bearing attributes — instead of a bypassable tag/regex
/// denylist. Extraction requires exactly one `#varian-boot-snapshot`
/// element (decoys in comments/raw-text are stripped first, item 15),
/// and whole-file guards (item 13) plus entity-decoded secret scans
/// (item 14) run alongside the region checks.
void main() {
  final index = readIndexHtml();
  final snapshot = extractBootSnapshot(index);

  test('exactly one snapshot element; aria-hidden is its own attribute', () {
    expect(snapshot.root.attributes['id'], bootSnapshotId);
    expect(snapshot.root.attributes['aria-hidden'], 'true');
    expect(snapshot.text, contains('Varian'));
  });

  test('parsed subtree passes the div/p + id/class/aria-hidden allowlist', () {
    expect(snapshotAllowlistViolations(snapshot), isEmpty);
    for (final tag in [snapshot.root, ...snapshot.descendants]) {
      expect(['div', 'p'], contains(tag.name));
      for (final attr in tag.attributes.keys) {
        expect(
          ['id', 'class', 'aria-hidden'],
          contains(attr),
          reason: 'attribute "$attr" must not appear in the snapshot',
        );
        expect(urlBearingAttributes.contains(attr), isFalse);
      }
    }
  });

  test('hostile fixtures fail the allowlist (item 16)', () {
    const hostile = '''
<div id="varian-boot-snapshot" aria-hidden="true">
  <svg><math><style>.x{}</style></math></svg>
  <a href="javascript:alert(1)" formaction="https://evil.example">x</a>
  <img src=x onerror=alert(1)>
  <form action="data:text/html,hi"><input></form>
</div>''';
    final parsed = extractBootSnapshot(hostile);
    expect(snapshotAllowlistViolations(parsed), isNotEmpty);
  });

  test('whole-file: secret denylist and remote refs fail anywhere (13/14)', () {
    final decoded = decodeHtmlEntities(index);
    expect(containsSecretPattern(decoded), isFalse);
    expect(() => assertOnlyKnownSameOriginRefs(index), returnsNormally);

    // Entity-encoded key name and JWT-shaped value are caught even
    // though the raw bytes never contain the plain token.
    expect(
      containsSecretPattern(decodeHtmlEntities('zz api&#95;key zz')),
      isTrue,
    );
    expect(
      containsSecretPattern(
        'k eyJhbGciOiJIUzI1NiJ9'
        '.eyJpc3MiOiJzdXBhYmFzZSJ9.signaturepartxx',
      ),
      isTrue,
    );

    // A remote script reference anywhere in the file (outside the
    // snapshot) still fails the whole-file guard.
    expect(
      () => assertOnlyKnownSameOriginRefs(
        '$index<script src="https://cdn.example/evil.js"></script>',
      ),
      throwsStateError,
    );
  });

  test('media query contract stays scoped to the head CSS', () {
    expect(index, contains('@media (prefers-color-scheme: light)'));
    expect(index, contains('@media (prefers-reduced-motion: reduce)'));
  });
}
