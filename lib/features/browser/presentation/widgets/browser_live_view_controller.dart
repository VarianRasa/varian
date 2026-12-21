import 'package:flutter/foundation.dart';

/// Shared imperative handle implemented by both native Windows Chromium WebView2
/// and the live CDP Chrome Bridge stream, and stubbed cleanly on plain web iframe.
class BrowserLiveController {
  Future<void> Function()? _back;
  Future<void> Function()? _forward;
  Future<void> Function()? _reload;
  Future<void> Function()? _stop;
  Future<void> Function(String url)? _loadUrl;
  Future<List<String>> Function()? _extractImages;
  Future<Uint8List?> Function()? _captureScreenshot;

  bool canGoBack = false;
  bool canGoForward = false;
  bool supportsNativeNavigation = false;
  bool supportsImageGrab = false;
  bool supportsScreenshot = false;

  void attach({
    Future<void> Function()? back,
    Future<void> Function()? forward,
    Future<void> Function()? reload,
    Future<void> Function()? stop,
    Future<void> Function(String url)? loadUrl,
    Future<List<String>> Function()? extractImages,
    Future<Uint8List?> Function()? captureScreenshot,
  }) {
    _back = back;
    _forward = forward;
    _reload = reload;
    _stop = stop;
    _loadUrl = loadUrl;
    _extractImages = extractImages;
    _captureScreenshot = captureScreenshot;
    supportsNativeNavigation = back != null && forward != null;
    supportsImageGrab = extractImages != null;
    supportsScreenshot = captureScreenshot != null;
  }

  void detach() {
    _back = null;
    _forward = null;
    _reload = null;
    _stop = null;
    _loadUrl = null;
    _extractImages = null;
    _captureScreenshot = null;
    canGoBack = false;
    canGoForward = false;
    supportsNativeNavigation = false;
    supportsImageGrab = false;
    supportsScreenshot = false;
  }

  Future<void> goBack() async => _back?.call();
  Future<void> goForward() async => _forward?.call();
  Future<void> reload() async => _reload?.call();
  Future<void> stop() async => _stop?.call();
  Future<void> loadUrl(String url) async => _loadUrl?.call(url);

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

  Future<Uint8List?> captureScreenshot() async {
    final fn = _captureScreenshot;
    if (fn == null) return null;
    try {
      return await fn();
    } catch (e) {
      debugPrint('[BrowserLiveController] captureScreenshot failed: $e');
      return null;
    }
  }
}
