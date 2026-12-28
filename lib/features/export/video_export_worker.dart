import 'dart:typed_data';

import 'package:meta/meta.dart';

import 'video_export_worker_stub.dart'
    if (dart.library.js_interop) 'video_export_worker_web.dart'
    if (dart.library.io) 'video_export_worker_io.dart'
    as platform_worker;

/// Output container and codec format supported by [VideoExportWorker].
enum VideoExportFormat {
  mp4('MP4 (H.264)', 'mp4', 'video/mp4'),
  webm('WebM (VP9)', 'webm', 'video/webm');

  final String label;
  final String extension;
  final String mimeType;

  const VideoExportFormat(this.label, this.extension, this.mimeType);
}

/// Clamps [value] to a positive even dimension compatible with `yuv420p`.
///
/// For example, `641` becomes `640` and `361` becomes `360`. Values below
/// [min] clamp upward to the smallest even integer `>= min` (at least `2`).
int clampEvenDimension(int value, {int min = 2}) {
  final minEven = min <= 2 ? 2 : (min.isEven ? min : min + 1);
  if (value <= minEven) return minEven;
  return value & ~1;
}

/// Probed video export capability on the current platform/runtime.
@immutable
class VideoExportCapability {
  final Set<VideoExportFormat> supportedFormats;
  final String? encoderVersion;
  final String? resolvedExecutable;
  final String reason;
  final String? recommendedFallback;

  const VideoExportCapability({
    required this.supportedFormats,
    required this.reason,
    this.encoderVersion,
    this.resolvedExecutable,
    this.recommendedFallback,
  });

  bool get isAvailable => supportedFormats.isNotEmpty;

  bool supports(VideoExportFormat format) => supportedFormats.contains(format);

  Map<String, dynamic> toJson() => {
    'supportedFormats': [for (final format in supportedFormats) format.name],
    'isAvailable': isAvailable,
    if (encoderVersion != null) 'encoderVersion': encoderVersion,
    if (resolvedExecutable != null) 'resolvedExecutable': resolvedExecutable,
    'reason': reason,
    if (recommendedFallback != null) 'recommendedFallback': recommendedFallback,
  };
}

/// Request payload describing a frame-by-frame video export job.
class VideoExportRequest {
  final int width;
  final int height;
  final int fps;
  final int frameCount;
  final VideoExportFormat format;
  final Future<Uint8List> Function(int frameIndex) renderFramePng;
  final Uint8List? audioBytes;
  final String? audioMimeType;
  final String? configuredFfmpegPath;
  final void Function(double progress, String stage)? onProgress;
  final bool Function()? isCancelled;

  const VideoExportRequest({
    required this.width,
    required this.height,
    required this.fps,
    required this.frameCount,
    required this.format,
    required this.renderFramePng,
    this.audioBytes,
    this.audioMimeType,
    this.configuredFfmpegPath,
    this.onProgress,
    this.isCancelled,
  });

  int get evenWidth => clampEvenDimension(width);

  int get evenHeight => clampEvenDimension(height);

  int get durationMs =>
      fps > 0 && frameCount > 0 ? ((frameCount / fps) * 1000).round() : 0;
}

/// Structured outcome produced by [VideoExportWorker.exportVideo].
@immutable
class VideoExportResult {
  final Uint8List? bytes;
  final String mimeType;
  final String extension;
  final int frameCount;
  final int durationMs;
  final bool cancelled;
  final bool unavailable;
  final String? errorMessage;
  final String? recommendedFallback;

  const VideoExportResult({
    required this.mimeType,
    required this.extension,
    required this.frameCount,
    required this.durationMs,
    this.bytes,
    this.cancelled = false,
    this.unavailable = false,
    this.errorMessage,
    this.recommendedFallback,
  });

  factory VideoExportResult.success({
    required Uint8List bytes,
    required VideoExportFormat format,
    required int frameCount,
    required int durationMs,
  }) => VideoExportResult(
    bytes: bytes,
    mimeType: format.mimeType,
    extension: format.extension,
    frameCount: frameCount,
    durationMs: durationMs,
  );

  factory VideoExportResult.cancelled({
    required VideoExportFormat format,
    int frameCount = 0,
    int durationMs = 0,
  }) => VideoExportResult(
    mimeType: format.mimeType,
    extension: format.extension,
    frameCount: frameCount,
    durationMs: durationMs,
    cancelled: true,
    errorMessage: 'Video export was cancelled.',
  );

  factory VideoExportResult.unavailable({
    required VideoExportFormat format,
    required String errorMessage,
    String recommendedFallback = 'gif',
  }) => VideoExportResult(
    mimeType: format.mimeType,
    extension: format.extension,
    frameCount: 0,
    durationMs: 0,
    unavailable: true,
    errorMessage: errorMessage,
    recommendedFallback: recommendedFallback,
  );

  factory VideoExportResult.failure({
    required VideoExportFormat format,
    required String errorMessage,
    int frameCount = 0,
    int durationMs = 0,
    String? recommendedFallback,
  }) => VideoExportResult(
    mimeType: format.mimeType,
    extension: format.extension,
    frameCount: frameCount,
    durationMs: durationMs,
    errorMessage: errorMessage,
    recommendedFallback: recommendedFallback,
  );

  bool get isSuccess =>
      !cancelled &&
      !unavailable &&
      errorMessage == null &&
      bytes != null &&
      bytes!.isNotEmpty;
}

/// Shared cross-studio video export worker contract.
abstract class VideoExportWorker {
  const VideoExportWorker();

  Future<VideoExportCapability> probeCapability({String? configuredFfmpegPath});

  Future<VideoExportResult> exportVideo(VideoExportRequest request);
}

/// Returns the platform-appropriate [VideoExportWorker] implementation.
VideoExportWorker createPlatformVideoExportWorker({
  String? configuredFfmpegPath,
}) => platform_worker.createPlatformVideoExportWorker(
  configuredFfmpegPath: configuredFfmpegPath,
);
