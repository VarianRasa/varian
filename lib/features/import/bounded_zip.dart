import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Hard limits for untrusted ZIP containers (image bundles, PPTX, project
/// archives). [ZipDecoder.decodeBytes] reads the central directory first
/// and exposes each entry's declared uncompressed size without
/// decompressing, so these limits are enforced before any entry content
/// is inflated. Reading [ArchiveFile.content] afterwards stays bounded
/// because the declared size was already checked and entries whose actual
/// inflated length differs are rejected by callers via [file.size].
abstract final class BoundedZip {
  static const int maxEntries = 2048;
  static const int maxEntryBytes = 64 * 1024 * 1024;
  static const int maxTotalBytes = 256 * 1024 * 1024;

  /// Decodes [bytes] and validates entry count and declared sizes.
  /// Throws a [FormatException] when any limit is exceeded; callers turn
  /// that into an import error without touching entry content.
  static Archive decode(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    var total = 0;
    var count = 0;
    for (final file in archive.files) {
      count += 1;
      if (count > maxEntries) {
        throw const FormatException('ZIP contains too many entries.');
      }
      if (file.size < 0 || file.size > maxEntryBytes) {
        throw FormatException(
          'ZIP entry ${file.name} exceeds the maximum entry size.',
        );
      }
      total += file.size;
      if (total > maxTotalBytes) {
        throw const FormatException(
          'ZIP expands beyond the maximum total size.',
        );
      }
    }
    return archive;
  }

  /// Reads [file] content and verifies the inflated length matches the
  /// declared size checked by [decode]. Returns null on mismatch so
  /// callers can skip or reject the entry without trusting its bytes.
  static Uint8List? readEntry(ArchiveFile file) {
    final bytes = file.content;
    if (bytes.length != file.size) return null;
    return Uint8List.fromList(bytes);
  }
}
