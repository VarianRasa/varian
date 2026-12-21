import 'dart:typed_data';

class BrowserRecordingResult {
  final String? videoUrl;
  final Uint8List bytes;
  final String mimeType;
  final int durationMs;
  final int width;
  final int height;
  final String? posterDataUrl;

  const BrowserRecordingResult({
    required this.videoUrl,
    required this.bytes,
    required this.mimeType,
    required this.durationMs,
    required this.width,
    required this.height,
    this.posterDataUrl,
  });
}

abstract class BrowserVideoRecorder {
  bool get isRecording;
  void start({required int width, required int height});
  void addFrame(Uint8List frameBytes);
  Future<BrowserRecordingResult?> stop();
  void dispose();
}
