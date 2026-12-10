import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Canonical JSON for tracked project files (spec §3.2), byte-exact
/// frozen here so Phase 6 digest pinning can reuse the same rules with
/// a second implementation (item 16).
///
/// ## Frozen canonical form (byte-exact)
///
/// The canonical encoding of a value is defined as follows; a Fase 6
/// verifier MUST reproduce these bytes exactly:
///
/// 1. **Map keys** are sorted lexicographically by **Unicode code
///    point** (not UTF-16 code unit): e.g. U+FFFF sorts before U+10000,
///    which UTF-16 code-unit order would reverse. List order is
///    preserved as-is.
/// 2. **Indentation** is two spaces per level, LF (`\n`) line endings,
///    no BOM, no trailing spaces on any line. An empty map encodes as
///    `{}` and an empty list as `[]` on one line (no inner newline).
/// 3. **Strings** encode raw UTF-8 for every scalar except: `"` →
///    `\"`, `\` → `\\`, U+0008 → `\b`, U+000C → `\f`, LF → `\n`,
///    CR → `\r`, TAB → `\t`, and any other code point below U+0020 →
///    `\u00xx` (lowercase hex). Non-ASCII scalars — including astral
///    characters — are emitted raw, never `\uXXXX`-escaped. Strings
///    containing an **unpaired surrogate** are rejected (item 12):
///    they have no UTF-8 encoding and must never silently collide with
///    U+FFFD.
/// 4. **Numbers**: integers (64-bit) serialize in plain decimal.
///    Doubles serialize as Dart's `double.toString()` shortest
///    round-trip form, with `-0.0` preserved distinctly from `0.0`
///    (Dart emits `-0.0` for negative zero). Non-finite doubles
///    (`Infinity`, `-Infinity`, `NaN` — reachable via JSON `1e999`)
///    serialize as the bare tokens `Infinity`, `-Infinity`, `NaN`
///    (item 11) so fingerprints stay total and deterministic rather
///    than throwing [JsonUnsupportedObjectError].
/// 5. **`null`**, `true`, `false` serialize as the JSON literals.
///
/// The fingerprint is SHA-256 hex over the UTF-8 canonical encoding of
/// the *parsed* value — never over raw bytes — so CRLF checkouts and
/// raw key order cannot make guards flaky (spec §3.2, criterion 7).
///
/// Cross-implementation test vectors (item 16) live in
/// `canonical_json_security_test.dart`: astral keys, big ints, -0.0,
/// near-non-finite exponents, empty containers, raw non-ASCII.

/// Maximum container nesting the canonicalizer will walk (item 13).
/// Deeper input is a named [FormatException], never a stack overflow.
const int canonicalMaxDepth = 256;

/// Returns a deep copy of [value] with every map's keys sorted by code
/// point, rejecting non-String keys (item 14), unpaired surrogates
/// (item 12), and input deeper than [canonicalMaxDepth] (item 13).
Object? canonicalizeJsonValue(Object? value, {int depth = 0}) {
  if (depth > canonicalMaxDepth) {
    throw const FormatException('JSON nesting exceeds canonical depth limit');
  }
  if (value is Map) {
    final entries = <MapEntry<String, Object?>>[];
    final seen = <String>{};
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String) {
        // Item 14: never coerce via toString() — {1:'a','1':'b'} must
        // throw instead of silently discarding an entry.
        throw ArgumentError.value(
          key,
          'key',
          'canonical JSON map keys must be strings',
        );
      }
      _requireWellFormedString(key);
      if (!seen.add(key)) {
        throw FormatException('duplicate canonical key: $key');
      }
      entries.add(MapEntry(key, entry.value));
    }
    entries.sort((a, b) => _compareCodePoints(a.key, b.key));
    return <String, dynamic>{
      for (final entry in entries)
        entry.key: canonicalizeJsonValue(entry.value, depth: depth + 1),
    };
  }
  if (value is List) {
    return <dynamic>[
      for (final item in value) canonicalizeJsonValue(item, depth: depth + 1),
    ];
  }
  if (value is String) {
    _requireWellFormedString(value);
  }
  return value;
}

/// Lexicographic comparison by Unicode code point (item 16): decodes
/// surrogate pairs so astral characters compare by scalar value, not
/// by their leading surrogate code unit.
int _compareCodePoints(String a, String b) {
  final aPoints = a.runes.toList(growable: false);
  final bPoints = b.runes.toList(growable: false);
  final shared = aPoints.length < bPoints.length
      ? aPoints.length
      : bPoints.length;
  for (var i = 0; i < shared; i++) {
    if (aPoints[i] != bPoints[i]) return aPoints[i].compareTo(bPoints[i]);
  }
  return aPoints.length.compareTo(bPoints.length);
}

/// Whether [value] contains an unpaired surrogate (item 12): such a
/// string has no UTF-8 encoding and must never silently collide with
/// U+FFFD. Exported for the strict parser, which applies the same
/// well-formedness rule at parse time (item 12 surface).
bool hasUnpairedSurrogate(String value) {
  final units = value.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      if (i + 1 >= units.length ||
          units[i + 1] < 0xDC00 ||
          units[i + 1] > 0xDFFF) {
        return true;
      }
      i++;
    } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
      return true;
    }
  }
  return false;
}

/// Whether [value] contains a non-finite double at any depth (items
/// 11/17): `Infinity`/`NaN` have no JSON representation, so `jsonEncode`
/// throws [JsonUnsupportedObjectError] on them — validate BEFORE any
/// probe encode.
bool hasNonFiniteNumber(Object? value, {int depth = 0}) {
  if (value is double && !value.isFinite) return true;
  if (depth > canonicalMaxDepth) return false;
  if (value is Map) {
    return value.values.any((v) => hasNonFiniteNumber(v, depth: depth + 1));
  }
  if (value is List) {
    return value.any((v) => hasNonFiniteNumber(v, depth: depth + 1));
  }
  return false;
}

/// Rejects strings containing unpaired surrogates (item 12): they
/// cannot be encoded to UTF-8 losslessly, and `utf8.encode` would
/// silently map them to U+FFFD, colliding fingerprints.
void _requireWellFormedString(String value) {
  final units = value.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      if (i + 1 >= units.length ||
          units[i + 1] < 0xDC00 ||
          units[i + 1] > 0xDFFF) {
        throw const FormatException(
          'string contains an unpaired high surrogate',
        );
      }
      i++;
    } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
      throw const FormatException('string contains an unpaired low surrogate');
    }
  }
}

/// Encodes [value] canonically: code-point-sorted keys, indent 2, LF
/// only, with the frozen escape/number rules above. Total over every
/// JSON-representable value plus non-finite doubles (bare tokens);
/// throws [FormatException] on unpaired surrogates and excessive
/// depth, [ArgumentError] on non-String map keys.
String canonicalJsonEncode(Object? value) {
  final canonical = canonicalizeJsonValue(value);
  final buffer = StringBuffer();
  _writeCanonical(buffer, canonical, 0);
  return buffer.toString();
}

void _writeCanonical(StringBuffer buffer, Object? value, int depth) {
  if (value == null) {
    buffer.write('null');
    return;
  }
  if (value is bool) {
    buffer.write(value ? 'true' : 'false');
    return;
  }
  if (value is int) {
    buffer.write(value.toString());
    return;
  }
  if (value is double) {
    // Item 11: non-finite doubles become bare tokens (the same tokens
    // sibling implementations emit), keeping the encoder total.
    if (value.isNaN) {
      buffer.write('NaN');
    } else if (value.isInfinite) {
      buffer.write(value > 0 ? 'Infinity' : '-Infinity');
    } else {
      buffer.write(value.toString());
    }
    return;
  }
  if (value is String) {
    _writeCanonicalString(buffer, value);
    return;
  }
  if (value is List) {
    if (value.isEmpty) {
      buffer.write('[]');
      return;
    }
    buffer.write('[\n');
    for (var i = 0; i < value.length; i++) {
      buffer.write('  ' * (depth + 1));
      _writeCanonical(buffer, value[i], depth + 1);
      if (i < value.length - 1) buffer.write(',');
      buffer.write('\n');
    }
    buffer.write('  ' * depth);
    buffer.write(']');
    return;
  }
  if (value is Map<String, dynamic>) {
    if (value.isEmpty) {
      buffer.write('{}');
      return;
    }
    buffer.write('{\n');
    final entries = value.entries.toList(growable: false);
    for (var i = 0; i < entries.length; i++) {
      buffer.write('  ' * (depth + 1));
      _writeCanonicalString(buffer, entries[i].key);
      buffer.write(': ');
      _writeCanonical(buffer, entries[i].value, depth + 1);
      if (i < entries.length - 1) buffer.write(',');
      buffer.write('\n');
    }
    buffer.write('  ' * depth);
    buffer.write('}');
    return;
  }
  throw ArgumentError.value(
    value,
    'value',
    'unsupported type for canonical JSON: ${value.runtimeType}',
  );
}

/// Writes [value] with the frozen escape table (see class doc, rule 3).
void _writeCanonicalString(StringBuffer buffer, String value) {
  buffer.write('"');
  for (final rune in value.runes) {
    switch (rune) {
      case 0x22: // "
        buffer.write(r'\"');
      case 0x5C: // \
        buffer.write(r'\\');
      case 0x08:
        buffer.write(r'\b');
      case 0x0C:
        buffer.write(r'\f');
      case 0x0A:
        buffer.write(r'\n');
      case 0x0D:
        buffer.write(r'\r');
      case 0x09:
        buffer.write(r'\t');
      default:
        if (rune < 0x20) {
          buffer.write('\\u${rune.toRadixString(16).padLeft(4, '0')}');
        } else {
          buffer.writeCharCode(rune);
        }
    }
  }
  buffer.write('"');
}

/// Decodes [source] (any JSON whitespace, CRLF included) for parsing.
///
/// Strict path for tracked files (item 15): a duplicate-key-aware
/// pre-scan rejects any object that repeats a key at any depth with a
/// [FormatException] *before* `jsonDecode` collapses it last-wins.
/// Input nested deeper than [canonicalMaxDepth] is likewise rejected
/// by name (item 13) instead of overflowing the decoder stack.
Object? canonicalJsonDecode(String source) {
  _rejectDuplicateKeys(source);
  return jsonDecode(source);
}

/// SHA-256 hex fingerprint of the canonical encoding of [value].
String canonicalFingerprint(Object? value) {
  final bytes = utf8.encode(canonicalJsonEncode(value));
  return sha256.convert(bytes).toString();
}

/// Lightweight JSON scanner verifying (a) no duplicate keys in any
/// object at any depth and (b) container depth stays within
/// [canonicalMaxDepth]. Runs before [jsonDecode] so hostile nesting
/// (100k `[`) is a named rejection, not a crash (items 13/15).
void _rejectDuplicateKeys(String source) {
  var index = 0;
  final length = source.length;

  void skipWhitespace() {
    while (index < length) {
      final unit = source.codeUnitAt(index);
      if (unit == 0x20 || unit == 0x09 || unit == 0x0A || unit == 0x0D) {
        index++;
      } else {
        break;
      }
    }
  }

  // Reads a JSON string starting at the opening quote; returns the raw
  // (still-escaped) body with escapes preserved for duplicate compare.
  // Duplicate detection compares the decoded key via _decodeJsonString.
  String readStringToken() {
    // Assumes source[index] == '"'.
    final start = index;
    index++;
    while (index < length) {
      final unit = source.codeUnitAt(index);
      if (unit == 0x5C) {
        index += 2;
        continue;
      }
      if (unit == 0x22) {
        index++;
        return source.substring(start + 1, index - 1);
      }
      index++;
    }
    throw const FormatException('unterminated JSON string');
  }

  String decodeKey(String rawBody) {
    try {
      return jsonDecode('"$rawBody"') as String;
    } on FormatException {
      // Malformed escape: let jsonDecode report it; treat the raw body
      // as the key for duplicate purposes.
      return rawBody;
    }
  }

  void scanValue(int depth) {
    if (depth > canonicalMaxDepth) {
      throw const FormatException('JSON nesting exceeds canonical depth limit');
    }
    skipWhitespace();
    if (index >= length) return;
    final unit = source.codeUnitAt(index);
    if (unit == 0x7B) {
      // {
      index++;
      final keys = <String>{};
      skipWhitespace();
      if (index < length && source.codeUnitAt(index) == 0x7D) {
        index++;
        return;
      }
      while (index < length) {
        skipWhitespace();
        if (index >= length || source.codeUnitAt(index) != 0x22) {
          throw const FormatException('expected object key string');
        }
        final key = decodeKey(readStringToken());
        if (!keys.add(key)) {
          throw FormatException('duplicate JSON key');
        }
        skipWhitespace();
        if (index >= length || source.codeUnitAt(index) != 0x3A) {
          throw const FormatException('expected colon after object key');
        }
        index++;
        scanValue(depth + 1);
        skipWhitespace();
        if (index < length && source.codeUnitAt(index) == 0x2C) {
          index++;
          continue;
        }
        if (index < length && source.codeUnitAt(index) == 0x7D) {
          index++;
          return;
        }
        throw const FormatException('expected comma or closing brace');
      }
      return;
    }
    if (unit == 0x5B) {
      // [
      index++;
      skipWhitespace();
      if (index < length && source.codeUnitAt(index) == 0x5D) {
        index++;
        return;
      }
      while (index < length) {
        scanValue(depth + 1);
        skipWhitespace();
        if (index < length && source.codeUnitAt(index) == 0x2C) {
          index++;
          continue;
        }
        if (index < length && source.codeUnitAt(index) == 0x5D) {
          index++;
          return;
        }
        throw const FormatException('expected comma or closing bracket');
      }
      return;
    }
    if (unit == 0x22) {
      readStringToken();
      return;
    }
    // Literal/number: consume until a structural delimiter.
    while (index < length) {
      final c = source.codeUnitAt(index);
      if (c == 0x2C ||
          c == 0x5D ||
          c == 0x7D ||
          c == 0x20 ||
          c == 0x09 ||
          c == 0x0A ||
          c == 0x0D) {
        break;
      }
      index++;
    }
  }

  scanValue(0);
}
