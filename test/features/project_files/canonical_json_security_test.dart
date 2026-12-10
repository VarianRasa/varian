import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/project_files/domain/canonical_json.dart';

void main() {
  group('canonical JSON security regression (items 11-16)', () {
    test('item11: 1e999 does not throw; non-finite -> bare sentinel', () {
      final decoded = canonicalJsonDecode('{"x":1e999}');
      expect(() => canonicalFingerprint(decoded), returnsNormally);
      expect(canonicalJsonEncode(decoded), contains('Infinity'));
    });

    test('item11: -1e999 -> -Infinity sentinel', () {
      final decoded = canonicalJsonDecode('{"x":-1e999}');
      expect(canonicalJsonEncode(decoded), contains('-Infinity'));
    });

    test('item11: direct double.infinity encodes as sentinel, no throw', () {
      expect(() => canonicalJsonEncode(double.infinity), returnsNormally);
      expect(canonicalJsonEncode(double.infinity), 'Infinity');
      expect(canonicalJsonEncode(double.negativeInfinity), '-Infinity');
      expect(canonicalJsonEncode(double.nan), 'NaN');
    });

    test('item12: lone surrogate never collides with U+FFFD (rejected)', () {
      // The pre-fix collision: utf8.encode mapped both to U+FFFD.
      // The fix rejects the unpaired surrogate outright (item 12),
      // so no fingerprint is ever produced for it — collision is
      // impossible by construction.
      expect(
        () => canonicalFingerprint('\ud800'),
        throwsA(isA<FormatException>()),
      );
      expect(canonicalFingerprint('�'), hasLength(64));
    });

    test('item12: unpaired surrogate is rejected by canonicalize', () {
      expect(
        () => canonicalizeJsonValue('\ud800'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => canonicalizeJsonValue({'a': '\udfff'}),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => canonicalizeJsonValue(['ok', '\udc00']),
        throwsA(isA<FormatException>()),
      );
    });

    test('item13: deeply nested JSON -> named rejection, not crash', () {
      final source = '${'[' * 100000}${']' * 100000}';
      expect(
        () => canonicalJsonDecode(source),
        throwsA(isA<FormatException>()),
      );
    });

    test('item13: canonicalizeJsonValue enforces max depth', () {
      Object? deep = 'leaf';
      for (var i = 0; i < 600; i++) {
        deep = [deep];
      }
      final nested = deep;
      expect(
        () => canonicalizeJsonValue(nested),
        throwsA(isA<FormatException>()),
      );
    });

    test('item14: non-String map keys throw (no silent coercion loss)', () {
      expect(
        () => canonicalizeJsonValue({1: 'a', '1': 'b'}),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => canonicalJsonEncode({1: 'a'}),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('item15: duplicate keys in decode -> FormatException', () {
      expect(
        () => canonicalJsonDecode('{"a":1,"a":2}'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => canonicalJsonDecode('{"a":{"b":1,"b":2}}'),
        throwsA(isA<FormatException>()),
      );
      // Distinct keys at different levels are fine.
      expect(canonicalJsonDecode('{"a":{"a":1}}'), {
        'a': {'a': 1},
      });
    });

    test('item16: astral-plane key sorts by code point (frozen vector)', () {
      // '￿' (U+FFFF) vs '𐀀' (U+10000): code-unit order puts the astral
      // surrogate pair (D800 DC00) before U+FFFF; code-point order puts
      // U+FFFF first. Frozen spec: code-point order.
      final encoded = canonicalJsonEncode({'𐀀': 1, '￿': 2});
      expect(encoded.indexOf('￿'), lessThan(encoded.indexOf('𐀀')));
    });

    test('item16: sort is code-point for BMP vs astral mixed keys', () {
      final encoded = canonicalJsonEncode({'z': 1, '😀': 2, 'a': 3});
      expect(encoded.indexOf('"a"'), lessThan(encoded.indexOf('"z"')));
      expect(encoded.indexOf('"z"'), lessThan(encoded.indexOf('😀')));
    });

    test('item16: big int beyond JS safe range is preserved exactly', () {
      final decoded = canonicalJsonDecode('{"n":9007199254740993}') as Map;
      expect(decoded['n'], 9007199254740993);
      expect(canonicalJsonEncode(decoded), contains('9007199254740993'));
    });

    test('item16: 64-bit max int preserved', () {
      final decoded = canonicalJsonDecode('{"n":9223372036854775807}') as Map;
      expect(canonicalJsonEncode(decoded), contains('9223372036854775807'));
    });

    test('item16: empty containers encode as {} and []', () {
      expect(canonicalJsonEncode(<String, dynamic>{}), '{}');
      expect(canonicalJsonEncode(<dynamic>[]), '[]');
      final encoded = canonicalJsonEncode({
        'emptyMap': <String, dynamic>{},
        'emptyList': <dynamic>[],
      });
      expect(encoded, contains('"emptyList": []'));
      expect(encoded, contains('"emptyMap": {}'));
    });

    test('item16: -0.0 serializes distinctly from 0.0 (frozen)', () {
      expect(canonicalJsonEncode(-0.0), isNot(canonicalJsonEncode(0.0)));
    });

    test('item16: non-ASCII strings encode raw (not \\u escaped)', () {
      final encoded = canonicalJsonEncode({'emoji': '😀'});
      expect(encoded, contains('😀'));
      expect(encoded, isNot(contains(r'\ud83d')));
    });

    test('item16: escape table frozen for control and quote chars', () {
      final encoded = canonicalJsonEncode({'s': 'a\nb\t"\\'});
      expect(encoded, contains(r'"a\nb\t\"\\"'));
    });
  });
}
