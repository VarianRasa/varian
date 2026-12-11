import 'dart:convert';

import '../features/project_files/domain/strict_project_file_parser.dart';

/// Bounded persisted boot snapshot (Stacki Jalur C): after the first
/// REAL Flutter frame, the app writes a small text summary of the
/// last-validated surface (title, subtitle, a few row lines) into
/// `localStorage['varian-boot-snapshot-v1']`. `web/index.html` hydrates
/// the static snapshot from it BEFORE `app_shell.js` boots Flutter, so
/// a returning user sees their actual workspace identity during boot
/// instead of a generic spinner — while a first visit (or any
/// malformed/oversized payload) keeps the generic static copy.
///
/// Bounds mirror the hydrator in index.html exactly: title ≤ 120
/// chars, subtitle ≤ 200, at most 8 rows of ≤ 200 chars. Text is
/// PLAIN only: the hydrator assigns via `textContent`, so markup can
/// never be injected; secret-shaped text is additionally refused here
/// by name (the shared [projectFileKeyHasSecretMotif] scan) so the
/// persisted copy can never become a credential leak channel.
abstract final class BootSnapshotWriter {
  static const String storageKey = 'varian-boot-snapshot-v1';
  static const int maxTitleLength = 120;
  static const int maxSubtitleLength = 200;
  static const int maxRows = 8;
  static const int maxRowLength = 200;

  /// Validates and serializes one snapshot payload, or returns null
  /// with a named reason in [rejection] when the payload is refused.
  /// Refusal is data: the caller simply keeps the previous persisted
  /// copy.
  static BootSnapshotEncodeResult encode({
    required String title,
    required String subtitle,
    List<String> rows = const [],
  }) {
    String? refusal;
    if (title.length > maxTitleLength) {
      refusal = 'titleTooLong';
    } else if (subtitle.length > maxSubtitleLength) {
      refusal = 'subtitleTooLong';
    } else if (rows.length > maxRows) {
      refusal = 'tooManyRows';
    } else if (rows.any((row) => row.length > maxRowLength)) {
      refusal = 'rowTooLong';
    } else if (projectFileKeyHasSecretMotif(title) ||
        projectFileKeyHasSecretMotif(subtitle) ||
        rows.any(projectFileKeyHasSecretMotif)) {
      refusal = 'secretMotif';
    }
    if (refusal != null) {
      return BootSnapshotEncodeResult.refused(refusal);
    }
    return BootSnapshotEncodeResult.ok(
      jsonEncode({'title': title, 'subtitle': subtitle, 'rows': rows}),
    );
  }
}

/// Result of [BootSnapshotWriter.encode]: either the bounded JSON
/// payload, or a named refusal reason.
class BootSnapshotEncodeResult {
  final String? payload;
  final String? refusal;

  const BootSnapshotEncodeResult._(this.payload, this.refusal);

  factory BootSnapshotEncodeResult.ok(String payload) =>
      BootSnapshotEncodeResult._(payload, null);

  factory BootSnapshotEncodeResult.refused(String reason) =>
      BootSnapshotEncodeResult._(null, reason);

  bool get accepted => payload != null;
}
