import 'dart:async';
import 'dart:ui' show Rect;
import 'package:flutter/foundation.dart';

class BrowserSnapshotResult {
  final Uint8List bytes;
  final int width;
  final int height;
  final bool fullPage;

  const BrowserSnapshotResult({
    required this.bytes,
    required this.width,
    required this.height,
    this.fullPage = false,
  });
}

/// Shared imperative handle implemented by both native Windows/Android/iOS
/// WebViews and the live CDP Chrome Bridge stream.
class BrowserLiveController {
  Future<void> Function()? _back;
  Future<void> Function()? _forward;
  Future<void> Function()? _reload;
  Future<void> Function()? _stop;
  Future<void> Function(String url)? _loadUrl;
  Future<void> Function(String html, {String? baseUrl})? _loadHtml;
  Future<List<String>> Function()? _extractImages;
  Future<Uint8List?> Function({Rect? clip})? _captureScreenshot;
  Future<BrowserSnapshotResult?> Function()? _captureFullPage;

  final StreamController<Uint8List> _frameCtrl =
      StreamController<Uint8List>.broadcast();
  Uint8List? _lastFrame;

  bool canGoBack = false;
  bool canGoForward = false;
  bool supportsNativeNavigation = false;
  bool supportsImageGrab = false;
  bool supportsScreenshot = false;
  bool supportsFullPage = false;

  Stream<Uint8List> get frameStream => _frameCtrl.stream;
  Uint8List? get lastFrame => _lastFrame;

  void pushFrame(Uint8List bytes) {
    if (bytes.isEmpty) return;
    _lastFrame = bytes;
    if (!_frameCtrl.isClosed) {
      _frameCtrl.add(bytes);
    }
  }

  void attach({
    Future<void> Function()? back,
    Future<void> Function()? forward,
    Future<void> Function()? reload,
    Future<void> Function()? stop,
    Future<void> Function(String url)? loadUrl,
    Future<void> Function(String html, {String? baseUrl})? loadHtml,
    Future<List<String>> Function()? extractImages,
    Future<Uint8List?> Function({Rect? clip})? captureScreenshot,
    Future<BrowserSnapshotResult?> Function()? captureFullPage,
  }) {
    _back = back;
    _forward = forward;
    _reload = reload;
    _stop = stop;
    _loadUrl = loadUrl;
    _loadHtml = loadHtml;
    _extractImages = extractImages;
    _captureScreenshot = captureScreenshot;
    _captureFullPage = captureFullPage;
    supportsNativeNavigation = back != null && forward != null;
    supportsImageGrab = extractImages != null;
    supportsScreenshot = captureScreenshot != null;
    supportsFullPage = captureFullPage != null;
  }

  void detach() {
    _back = null;
    _forward = null;
    _reload = null;
    _stop = null;
    _loadUrl = null;
    _loadHtml = null;
    _extractImages = null;
    _captureScreenshot = null;
    _captureFullPage = null;
    _lastFrame = null;
    canGoBack = false;
    canGoForward = false;
    supportsNativeNavigation = false;
    supportsImageGrab = false;
    supportsScreenshot = false;
    supportsFullPage = false;
  }

  Future<void> goBack() async => _back?.call();
  Future<void> goForward() async => _forward?.call();
  Future<void> reload() async => _reload?.call();
  Future<void> stop() async => _stop?.call();
  Future<void> loadUrl(String url) async => _loadUrl?.call(url);

  /// Loads raw [html] into the attached browser surface. Uses the dedicated
  /// HTML loader when attached, otherwise encodes a UTF-8 `data:text/html`
  /// payload and forwards it to [loadUrl].
  Future<void> loadHtml(String html, {String? baseUrl}) async {
    final customLoader = _loadHtml;
    if (customLoader != null) {
      await customLoader(html, baseUrl: baseUrl);
      return;
    }
    final dataUri = 'data:text/html;charset=utf-8,${Uri.encodeComponent(html)}';
    await loadUrl(dataUri);
  }

  Future<List<String>> extractPageImages() async {
    final fn = _extractImages;
    if (fn == null) return const [];
    try {
      return await fn();
    } catch (e) {
      debugPrint('[BrowserLiveController] extractPageImages failed: $e');
      return const [];
    }
  }

  Future<Uint8List?> captureScreenshot({Rect? clip}) async {
    final fn = _captureScreenshot;
    if (fn == null) return null;
    try {
      return await fn(clip: clip);
    } catch (e) {
      debugPrint('[BrowserLiveController] captureScreenshot failed: $e');
      return null;
    }
  }

  Future<BrowserSnapshotResult?> captureFullPageScreenshot() async {
    final fn = _captureFullPage;
    if (fn != null) {
      try {
        return await fn();
      } catch (e) {
        debugPrint('[BrowserLiveController] captureFullPage failed: $e');
      }
    }
    final fallback = await captureScreenshot();
    if (fallback == null) return null;
    return BrowserSnapshotResult(
      bytes: fallback,
      width: 0,
      height: 0,
      fullPage: false,
    );
  }
}
