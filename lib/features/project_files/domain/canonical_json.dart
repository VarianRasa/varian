import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Canonical JSON for tracked project files (spec §3.2, frozen here so
/// Phase 6 digest pinning can reuse the same rules).
///
/// Rules: map keys sorted lexicographically (recursively), list order
/// preserved, 2-space indent, LF line endings, no BOM, no trailing
/// spaces. The fingerprint is SHA-256 hex over the UTF-8 canonical
/// encoding of the *parsed* value — never over raw bytes — so CRLF
/// checkouts and raw key order cannot make guards flaky (spec §3.2,
/// criterion 7).

/// Returns a deep copy of [value] with every map's keys sorted.
Object? canonicalizeJsonValue(Object? value) {
  if (value is Map) {
    final entries = value.entries.toList()
      ..sort((a, b) => a.key.toString().compareTo(b.key.toString()));
    return <String, dynamic>{
      for (final entry in entries)
        entry.key.toString(): canonicalizeJsonValue(entry.value),
    };
  }
  if (value is List) {
    return <dynamic>[for (final item in value) canonicalizeJsonValue(item)];
  }
  return value;
}

/// Encodes [value] canonically: sorted keys, indent 2, LF only.
String canonicalJsonEncode(Object? value) {
  final canonical = canonicalizeJsonValue(value);
  final encoded = const JsonEncoder.withIndent('  ').convert(canonical);
  return encoded.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
}

/// Decodes [source] (any JSON whitespace, CRLF included) for parsing.
Object? canonicalJsonDecode(String source) => jsonDecode(source);

/// SHA-256 hex fingerprint of the canonical encoding of [value].
String canonicalFingerprint(Object? value) {
  final bytes = utf8.encode(canonicalJsonEncode(value));
  return sha256.convert(bytes).toString();
}
