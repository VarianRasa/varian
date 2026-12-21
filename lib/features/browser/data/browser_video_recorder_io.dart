import 'dart:convert';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'browser_video_recorder_interface.dart';

BrowserVideoRecorder createBrowserVideoRecorder() => _IoBrowserVideoRecorder();

/// Native/test recorder that encodes captured browser frames into an animated
/// GIF using `package:image` (zero external video encoder binaries required).
class _IoBrowserVideoRecorder implements BrowserVideoRecorder {
  final List<Uint8List> _frames = [];
  DateTime? _startedAt;
  bool _recording = false;
  int _width = 640;
  int _height = 480;

  @override
  bool get isRecording => _recording;

  @override
  void start({required int width, required int height}) {
    _frames.clear();
    _width = width;
    _height = height;
    _startedAt = DateTime.now();
    _recording = true;
  }

  @override
  void addFrame(Uint8List frameBytes) {
    if (!_recording || frameBytes.isEmpty) return;
    // Cap buffered frames to keep memory bounded on desktop/mobile.
    if (_frames.length >= 60) return;
    _frames.add(frameBytes);
  }

  @override
  Future<BrowserRecordingResult?> stop() async {
    if (!_recording) return null;
    _recording = false;
    if (_frames.isEmpty) return null;
    final durationMs = _startedAt == null
        ? 0
        : DateTime.now().difference(_startedAt!).inMilliseconds;
    final encoder = img.GifEncoder(repeat: 0);
    Uint8List? posterBytes;
    int outW = _width;
    int outH = _height;
    for (final raw in _frames) {
      final decoded = img.decodeImage(raw);
      if (decoded == null) continue;
      posterBytes ??= raw;
      outW = decoded.width;
      outH = decoded.height;
      encoder.addFrame(decoded, duration: 25);
    }
    final gifBytes = encoder.finish();
    if (gifBytes == null || gifBytes.isEmpty) return null;
    return BrowserRecordingResult(
      videoUrl: null,
      bytes: gifBytes,
      mimeType: 'image/gif',
      durationMs: durationMs,
      width: outW,
      height: outH,
      posterDataUrl: posterBytes == null
          ? null
          : 'data:image/png;base64,${base64Encode(posterBytes)}',
    );
  }

  @override
  void dispose() {
    _recording = false;
    _frames.clear();
  }
}
