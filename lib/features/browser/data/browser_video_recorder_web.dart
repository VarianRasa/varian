import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;
import 'browser_video_recorder_interface.dart';

BrowserVideoRecorder createBrowserVideoRecorder() => _WebBrowserVideoRecorder();

/// Records live browser frames directly into a real playable `.webm` video
/// using the browser's built-in `HTMLCanvasElement.captureStream` + `MediaRecorder`
/// (zero extra packages required).
class _WebBrowserVideoRecorder implements BrowserVideoRecorder {
  web.CanvasRenderingContext2D? _ctx;
  web.MediaRecorder? _recorder;
  final List<web.Blob> _chunks = [];
  Completer<BrowserRecordingResult?>? _stopCompleter;
  DateTime? _startedAt;
  bool _recording = false;
  int _width = 640;
  int _height = 480;
  Uint8List? _firstFrameBytes;
  bool _drawing = false;

  @override
  bool get isRecording => _recording;

  @override
  void start({required int width, required int height}) {
    if (_recording) return;
    _width = width.clamp(160, 1920);
    _height = height.clamp(120, 1280);
    _chunks.clear();
    _firstFrameBytes = null;

    final canvas = web.HTMLCanvasElement()
      ..width = _width
      ..height = _height;
    final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
    if (ctx == null) return;
    ctx.fillStyle = '#ffffff'.toJS;
    ctx.fillRect(0, 0, _width, _height);

    final stream = canvas.captureStream(12);
    final mime = web.MediaRecorder.isTypeSupported('video/webm;codecs=vp9')
        ? 'video/webm;codecs=vp9'
        : 'video/webm';
    final recorder = web.MediaRecorder(
      stream,
      web.MediaRecorderOptions(mimeType: mime),
    );

    recorder.ondataavailable = (web.Event evt) {
      final blobEvt = evt as web.BlobEvent;
      final data = blobEvt.data;
      if (data.size > 0) _chunks.add(data);
    }.toJS;

    recorder.onstop = (web.Event _) {
      final completer = _stopCompleter;
      if (completer == null || completer.isCompleted) return;
      if (_chunks.isEmpty) {
        completer.complete(null);
        return;
      }
      final blob = web.Blob(
        _chunks.toJS,
        web.BlobPropertyBag(type: 'video/webm'),
      );
      final blobUrl = web.URL.createObjectURL(blob);
      final durationMs = _startedAt == null
          ? 0
          : DateTime.now().difference(_startedAt!).inMilliseconds;
      final poster = _firstFrameBytes == null
          ? null
          : 'data:image/jpeg;base64,${base64Encode(_firstFrameBytes!)}';
      completer.complete(
        BrowserRecordingResult(
          videoUrl: blobUrl,
          bytes: Uint8List(0),
          mimeType: 'video/webm',
          durationMs: durationMs,
          width: _width,
          height: _height,
          posterDataUrl: poster,
        ),
      );
    }.toJS;

    _ctx = ctx;
    _recorder = recorder;
    _startedAt = DateTime.now();
    _recording = true;
    recorder.start(250);
  }

  @override
  void addFrame(Uint8List frameBytes) {
    if (!_recording || _drawing || _ctx == null || frameBytes.isEmpty) return;
    _firstFrameBytes ??= frameBytes;
    _drawing = true;
    final blob = web.Blob(
      [frameBytes.toJS].toJS,
      web.BlobPropertyBag(type: 'image/jpeg'),
    );
    final url = web.URL.createObjectURL(blob);
    final img = web.HTMLImageElement();
    img.onLoad.first.then((_) {
      try {
        _ctx?.drawImage(img, 0, 0, _width.toDouble(), _height.toDouble());
      } catch (_) {}
      web.URL.revokeObjectURL(url);
      _drawing = false;
    });
    img.onError.first.then((_) {
      web.URL.revokeObjectURL(url);
      _drawing = false;
    });
    img.src = url;
  }

  @override
  Future<BrowserRecordingResult?> stop() async {
    if (!_recording || _recorder == null) return null;
    _recording = false;
    final completer = Completer<BrowserRecordingResult?>();
    _stopCompleter = completer;
    try {
      _recorder!.stop();
    } catch (_) {
      return null;
    }
    return completer.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () => null,
    );
  }

  @override
  void dispose() {
    if (_recording) {
      try {
        _recorder?.stop();
      } catch (_) {}
    }
    _recording = false;
    _recorder = null;
    _ctx = null;
    _chunks.clear();
  }
}
