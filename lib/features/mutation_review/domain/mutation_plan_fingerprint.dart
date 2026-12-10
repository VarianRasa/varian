import 'dart:convert';

import '../../../domain/models/node.dart';

/// Fingerprint used exclusively by the generic mutation-plan path.
///
/// Deliberately separate from the AI executor's `_fingerprint()` (master
/// spec §3.6): the AI fingerprint hashes identity/geometry only and is
/// persisted on transaction entries, so "fixing" it would silently change
/// the meaning of stored previews. This plan fingerprint additionally
/// hashes the node's persistence JSON — payload included — so style-only
/// edits (fontSize, color, fontWeight, ...) are detected as basis changes
/// instead of slipping through the guard.
///
/// The string is a canonical JSON encoding, not a cryptographic hash: it
/// only needs to be deterministic and comparable for equality checks, like
/// the string fingerprint the AI path already uses.
abstract final class MutationPlanFingerprints {
  /// Fingerprint of one node: canonical [CanvasNode.toPersistenceJson].
  ///
  /// Canonical JSON sorts map keys at every level, so key insertion order
  /// never changes the result, while any value change (payload included)
  /// does.
  static String canvasNode(CanvasNode node) =>
      canonicalJson(node.toPersistenceJson());

  /// Fingerprint of the node list, in list order.
  static String canvasNodes(List<CanvasNode> nodes) =>
      nodes.map(canvasNode).join('||');

  /// Canonical JSON encoding with recursively sorted object keys.
  ///
  /// Numbers, strings, booleans, nulls and lists encode exactly like
  /// [jsonEncode]; only map key order is normalized away.
  static String canonicalJson(Object? value) {
    final buffer = StringBuffer();

    void encode(Object? current) {
      switch (current) {
        case Map<dynamic, dynamic> map:
          final keys = map.keys.map((key) => key.toString()).toList()..sort();
          buffer.write('{');
          for (var index = 0; index < keys.length; index++) {
            if (index > 0) buffer.write(',');
            buffer
              ..write(jsonEncode(keys[index]))
              ..write(':');
            encode(map[keys[index]]);
          }
          buffer.write('}');
        case List<dynamic> list:
          buffer.write('[');
          for (var index = 0; index < list.length; index++) {
            if (index > 0) buffer.write(',');
            encode(list[index]);
          }
          buffer.write(']');
        default:
          buffer.write(jsonEncode(current));
      }
    }

    encode(value);
    return buffer.toString();
  }
}
