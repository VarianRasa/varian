import 'package:flutter/foundation.dart';

/// Shared imperative handle implemented by the native Windows Chromium WebView2
/// browser surface and stubbed cleanly on web/non-Windows platforms.
class BrowserLiveController {
  Future<void> Function()? _back;
  Future<void> Function()? _forward;
  Future<void> Function()? _reload;
  Future<void> Function()? _stop;
  Future<void> Function(String url)? _loadUrl;
  Future<List<String>> Function()? _extractImages;

  bool canGoBack = false;
  bool canGoForward = false;
  bool supportsNativeNavigation = false;
  bool supportsImageGrab = false;

  void attach({
    Future<void> Function()? back,
    Future<void> Function()? forward,
    Future<void> Function()? reload,
    Future<void> Function()? stop,
    Future<void> Function(String url)? loadUrl,
    Future<List<String>> Function()? extractImages,
  }) {
    _back = back;
    _forward = forward;
    _reload = reload;
    _stop = stop;
    _loadUrl = loadUrl;
    _extractImages = extractImages;
    supportsNativeNavigation = back != null && forward != null;
    supportsImageGrab = extractImages != null;
  }

  void detach() {
    _back = null;
    _forward = null;
    _reload = null;
    _stop = null;
    _loadUrl = null;
    _extractImages = null;
    canGoBack = false;
    canGoForward = false;
    supportsNativeNavigation = false;
    supportsImageGrab = false;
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
}
