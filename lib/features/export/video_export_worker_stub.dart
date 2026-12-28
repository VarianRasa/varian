import 'video_export_worker.dart';

class StubVideoExportWorker extends VideoExportWorker {
  const StubVideoExportWorker();

  static const _unavailableReason =
      'Video export is unavailable on this platform. Export GIF or PNG ZIP instead.';

  @override
  Future<VideoExportCapability> probeCapability({
    String? configuredFfmpegPath,
  }) async => const VideoExportCapability(
    supportedFormats: <VideoExportFormat>{},
    reason: _unavailableReason,
    recommendedFallback: 'gif',
  );

  @override
  Future<VideoExportResult> exportVideo(VideoExportRequest request) async =>
      VideoExportResult.unavailable(
        format: request.format,
        errorMessage: _unavailableReason,
        recommendedFallback: 'gif',
      );
}

VideoExportWorker createPlatformVideoExportWorker({
  String? configuredFfmpegPath,
}) => const StubVideoExportWorker();
