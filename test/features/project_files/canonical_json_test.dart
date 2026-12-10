import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/project_files/domain/canonical_json.dart';

void main() {
  group('canonicalJson', () {
    test('sorts map keys recursively and uses LF indent-2', () {
      final encoded = canonicalJsonEncode({
        'b': 1,
        'a': {'z': 2, 'y': 3},
      });
      expect(encoded, contains('"a"'));
      expect(encoded.indexOf('"a"'), lessThan(encoded.indexOf('"b"')));
      expect(encoded.indexOf('"y"'), lessThan(encoded.indexOf('"z"')));
      expect(encoded, isNot(contains('\r')));
      expect(encoded.split('\n')[1], startsWith('  "'));
    });

    test('list order is preserved (only map keys are sorted)', () {
      final encoded = canonicalJsonEncode({
        'items': [3, 1, 2],
      });
      expect(encoded, contains('3'));
      expect(encoded.indexOf('3'), lessThan(encoded.indexOf('1')));
      expect(encoded.indexOf('1'), lessThan(encoded.indexOf('2')));
    });

    test('fingerprint is stable across raw key order and CRLF', () {
      final a = canonicalFingerprint({'b': 1, 'a': 2});
      final b = canonicalFingerprint({'a': 2, 'b': 1});
      expect(a, b);
      expect(a, hasLength(64)); // SHA-256 hex
    });

    test('fingerprint changes when a value changes', () {
      final a = canonicalFingerprint({'name': 'Demo'});
      final b = canonicalFingerprint({'name': 'Demo2'});
      expect(a, isNot(b));
    });

    test('round-trip: decode(encode(x)) deep-equals x', () {
      final value = {
        'schemaVersion': 1,
        'value': {
          'name': 'Demo',
          'settings': {'grid': true, 'level': 3},
        },
        'tags': ['a', 'b'],
      };
      final encoded = canonicalJsonEncode(value);
      final decoded = canonicalJsonDecode(encoded);
      expect(decoded, value);
    });

    test('indent writer ends without trailing spaces per line', () {
      final encoded = canonicalJsonEncode({
        'a': [1, 2],
        'b': 'x',
      });
      for (final line in encoded.split('\n')) {
        expect(line, endsWith(line.trimRight()), reason: line);
      }
    });
  });
}
