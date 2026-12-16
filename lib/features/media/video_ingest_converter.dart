import 'dart:typed_data';

import 'package:varian/features/ai/data/video_artifact_store_types.dart';
import 'package:varian/features/ai/data/video_media_validation.dart';

import 'data/media_video_proxy_transcoder.dart';
import 'data/platform_media_video_proxy_transcoder.dart';

/// Outcome of preparing dropped/picked video bytes for the MP4-only video
/// artifact store.
class VideoIngestConversion {
  /// Bytes safe to hand to the video artifact store, or null when the input
  /// cannot be stored as playable MP4 (caller falls back to a file card).
  final Uint8List? bytes;

  /// True when [bytes] were produced by transcoding a non-MP4 container.
  final bool converted;

  const VideoIngestConversion({required this.bytes, required this.converted});
}

/// True when [bytes] carry a WebM/Matroska (EBML) or AVI (RIFF) container
/// header that libmpv/ffmpeg can decode but the MP4 artifact store rejects.
bool isTranscodableVideoBytes(Uint8List bytes) =>
    _isEbmlBytes(bytes) || _isAviBytes(bytes);

bool _isEbmlBytes(Uint8List bytes) =>
    bytes.length >= 4 &&
    bytes[0] == 0x1A &&
    bytes[1] == 0x45 &&
    bytes[2] == 0xDF &&
    bytes[3] == 0xA3;

bool _isAviBytes(Uint8List bytes) =>
    bytes.length >= 12 &&
    bytes[0] == 0x52 && // R
    bytes[1] == 0x49 && // I
    bytes[2] == 0x46 && // F
    bytes[3] == 0x46 && // F
    bytes[8] == 0x41 && // A
    bytes[9] == 0x56 && // V
    bytes[10] == 0x49 && // I
    bytes[11] == 0x20; // space

String _mimeTypeForFileName(String fileName) {
  final lower = fileName.trim().toLowerCase();
  if (lower.endsWith('.mkv')) return 'video/x-matroska';
  if (lower.endsWith('.avi')) return 'video/x-msvideo';
  if (lower.endsWith('.mov')) return 'video/quicktime';
  return 'video/webm';
}

/// Returns [bytes] unchanged when they are valid MP4. Transcodable
/// containers (WebM/MKV/AVI) are converted to MP4 through the platform
/// ffmpeg transcoder so the owned video artifact store can persist them.
/// Returns null bytes when conversion is unavailable (e.g. web) or the
/// payload is not a recognized video container.
Future<VideoIngestConversion> convertVideoBytesForIngest(
  Uint8List bytes, {
  required String fileName,
  MediaVideoProxyTranscoder? transcoder,
}) async {
  if (isValidMp4Bytes(bytes)) {
    return VideoIngestConversion(bytes: bytes, converted: false);
  }
  if (!isTranscodableVideoBytes(bytes)) {
    return const VideoIngestConversion(bytes: null, converted: false);
  }
  try {
    final result =
        await (transcoder ?? const PlatformMediaVideoProxyTranscoder())
            .transcode(
              sourceKey: fileName,
              sourceBytes: bytes,
              sourceMimeType: _mimeTypeForFileName(fileName),
              sourceFileName: fileName,
              formatHint: null,
              outputFormat: 'mp4',
              clips: const [],
            );
    final convertedBytes = result.bytes;
    if (result.isAvailable &&
        convertedBytes != null &&
        convertedBytes.length <= maxVideoArtifactBytes &&
        isValidMp4Bytes(convertedBytes)) {
      return VideoIngestConversion(bytes: convertedBytes, converted: true);
    }
  } catch (_) {
    // Encoder failures must never break ingest; the caller stores a file.
  }
  return const VideoIngestConversion(bytes: null, converted: false);
}
