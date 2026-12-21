import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/media/inline_embed_frame.dart';
import 'package:webview_flutter/webview_flutter.dart' as wf;
import 'package:webview_flutter_windows/webview_flutter_windows.dart';
import 'browser_live_view_controller.dart';

const String _kGrabImagesJs = r'''
(function() {
  var out = [];
  var seen = {};
  var imgs = document.querySelectorAll('img');
  for (var i = 0; i < imgs.length && out.length < 24; i++) {
    var el = imgs[i];
    var src = el.currentSrc || el.src || '';
    if (!src || src.indexOf('http') !== 0) continue;
    if (el.naturalWidth > 0 && el.naturalWidth < 120) continue;
    if (el.naturalHeight > 0 && el.naturalHeight < 120) continue;
    if (seen[src]) continue;
    seen[src] = true;
    out.push(src);
  }
  return JSON.stringify(out);
})();
''';

/// Native embedded Chromium/WebView browser surface:
/// - **Windows desktop**: Chromium Edge WebView2 with persistent profile
///   (`browser_profile`) for Google sign-in, Pinterest, cookies, and storage.
/// - **Android APK / iOS**: real native Chromium/WKWebView via
///   `webview_flutter` with full Back/Forward/Reload, URL/title sync, JS image
///   grabber, and visual snapshot capture.
class BrowserLiveView extends StatefulWidget {
  final String url;
  final BrowserLiveController controller;
  final void Function({String? url, String? title})? onMetaChanged;
  final ValueChanged<bool>? onLoadingChanged;
  final VoidCallback? onHistoryChanged;

  const BrowserLiveView({
    super.key,
    required this.url,
    required this.controller,
    this.onMetaChanged,
    this.onLoadingChanged,
    this.onHistoryChanged,
  });

  static bool get isNativeChromium =>
      Platform.isWindows || Platform.isAndroid || Platform.isIOS;

  @override
  State<BrowserLiveView> createState() => _BrowserLiveViewState();
}

class _BrowserLiveViewState extends State<BrowserLiveView> {
  final GlobalKey _snapKey = GlobalKey();
  WebviewController? _wvWindows;
  wf.WebViewController? _wvMobile;
  final List<StreamSubscription<dynamic>> _subs = [];
  bool _initialized = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows) {
      unawaited(_initWindowsWebView());
    } else if (Platform.isAndroid || Platform.isIOS) {
      unawaited(_initMobileWebView());
    }
  }

  @override
  void didUpdateWidget(covariant BrowserLiveView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_initialized || oldWidget.url == widget.url) return;
    final safe = tryNormalizeLinkUrl(widget.url);
    if (safe == null) return;
    if (Platform.isWindows && _wvWindows != null) {
      unawaited(_wvWindows!.loadUrl(safe.toString()));
    } else if ((Platform.isAndroid || Platform.isIOS) && _wvMobile != null) {
      unawaited(_wvMobile!.loadRequest(safe));
    }
  }

  Future<Uint8List?> _captureBoundarySnapshot({Rect? clip}) async {
    try {
      final ctx = _snapKey.currentContext;
      if (ctx == null) return null;
      final ro = ctx.findRenderObject();
      if (ro is! RenderRepaintBoundary) return null;
      const ratio = 1.5;
      final uiImg = await ro.toImage(pixelRatio: ratio);
      final data = await uiImg.toByteData(format: ui.ImageByteFormat.png);
      final rawBytes = data?.buffer.asUint8List();
      if (rawBytes == null || clip == null) return rawBytes;
      final decoded = img.decodePng(rawBytes);
      if (decoded == null) return rawBytes;
      final x = (clip.left * ratio).round().clamp(0, decoded.width - 1);
      final y = (clip.top * ratio).round().clamp(0, decoded.height - 1);
      final w = (clip.width * ratio).round().clamp(1, decoded.width - x);
      final h = (clip.height * ratio).round().clamp(1, decoded.height - y);
      final cropped = img.copyCrop(decoded, x: x, y: y, width: w, height: h);
      return Uint8List.fromList(img.encodePng(cropped));
    } catch (_) {
      return null;
    }
  }

  List<String> _parseImagesPayload(dynamic raw) {
    if (raw == null) return const [];
    dynamic decoded = raw;
    try {
      if (decoded is String) {
        decoded = jsonDecode(decoded);
        if (decoded is String) {
          decoded = jsonDecode(decoded);
        }
      }
      if (decoded is List) {
        return decoded
            .map((e) => e.toString())
            .where((u) => tryNormalizeLinkUrl(u) != null)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<void> _initWindowsWebView() async {
    final wv = WebviewController();
    _wvWindows = wv;
    try {
      final supportDir = await getApplicationSupportDirectory();
      final profilePath = path.join(supportDir.path, 'browser_profile');
      try {
        await WebviewController.initializeEnvironment(
          userDataPath: profilePath,
        );
      } catch (_) {
        // Already initialized in this process.
      }
      await wv.initialize();
      if (!mounted) {
        await wv.dispose();
        return;
      }

      _subs.addAll([
        wv.url.listen((u) {
          if (mounted && u.isNotEmpty) {
            widget.onMetaChanged?.call(url: u);
          }
        }),
        wv.title.listen((t) {
          if (mounted && t.isNotEmpty) {
            widget.onMetaChanged?.call(title: t);
          }
        }),
        wv.loadingState.listen((s) {
          if (!mounted) return;
          widget.onLoadingChanged?.call(s == LoadingState.loading);
        }),
        wv.historyChanged.listen((h) {
          if (!mounted) return;
          widget.controller.canGoBack = h.canGoBack;
          widget.controller.canGoForward = h.canGoForward;
          widget.onHistoryChanged?.call();
        }),
      ]);

      try {
        await wv.setPopupWindowPolicy(WebviewPopupWindowPolicy.sameWindow);
        await wv.setDefaultContextMenusEnabled(true);
        await wv.setBackgroundColor(Colors.white);
      } catch (_) {}

      widget.controller.attach(
        back: wv.goBack,
        forward: wv.goForward,
        reload: wv.reload,
        stop: wv.stop,
        loadUrl: (url) async {
          final safe = tryNormalizeLinkUrl(url)?.toString();
          if (safe != null) await wv.loadUrl(safe);
        },
        extractImages: () async =>
            _parseImagesPayload(await wv.executeScript(_kGrabImagesJs)),
        captureScreenshot: _captureBoundarySnapshot,
      );

      final safe = tryNormalizeLinkUrl(widget.url)?.toString();
      if (safe != null) {
        await wv.loadUrl(safe);
      }
      if (mounted) {
        setState(() => _initialized = true);
      }
    } on MissingPluginException {
      if (mounted) setState(() => _failed = true);
    } on PlatformException {
      if (mounted) setState(() => _failed = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _initMobileWebView() async {
    try {
      final ctrl = wf.WebViewController()
        ..setJavaScriptMode(wf.JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.white);

      Future<void> syncHistory() async {
        final back = await ctrl.canGoBack();
        final fwd = await ctrl.canGoForward();
        final title = await ctrl.getTitle();
        if (!mounted) return;
        widget.controller.canGoBack = back;
        widget.controller.canGoForward = fwd;
        if (title != null && title.isNotEmpty) {
          widget.onMetaChanged?.call(title: title);
        }
        widget.onHistoryChanged?.call();
      }

      ctrl.setNavigationDelegate(
        wf.NavigationDelegate(
          onPageStarted: (url) {
            if (!mounted) return;
            widget.onLoadingChanged?.call(true);
            if (url.isNotEmpty) widget.onMetaChanged?.call(url: url);
          },
          onPageFinished: (url) {
            if (!mounted) return;
            widget.onLoadingChanged?.call(false);
            if (url.isNotEmpty) widget.onMetaChanged?.call(url: url);
            unawaited(syncHistory());
          },
          onUrlChange: (change) {
            if (!mounted) return;
            if (change.url != null && change.url!.isNotEmpty) {
              widget.onMetaChanged?.call(url: change.url);
            }
          },
        ),
      );

      _wvMobile = ctrl;
      widget.controller.attach(
        back: () async {
          if (await ctrl.canGoBack()) {
            await ctrl.goBack();
            await syncHistory();
          }
        },
        forward: () async {
          if (await ctrl.canGoForward()) {
            await ctrl.goForward();
            await syncHistory();
          }
        },
        reload: ctrl.reload,
        stop: () async {},
        loadUrl: (url) async {
          final safe = tryNormalizeLinkUrl(url);
          if (safe != null) await ctrl.loadRequest(safe);
        },
        extractImages: () async => _parseImagesPayload(
          await ctrl.runJavaScriptReturningResult(_kGrabImagesJs),
        ),
        captureScreenshot: _captureBoundarySnapshot,
      );

      final safe = tryNormalizeLinkUrl(widget.url);
      if (safe != null) {
        await ctrl.loadRequest(safe);
      }
      if (mounted) {
        setState(() => _initialized = true);
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    widget.controller.detach();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    final wv = _wvWindows;
    if (wv != null) {
      unawaited(wv.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!BrowserLiveView.isNativeChromium || _failed) {
      return InlineEmbedFrame(url: widget.url);
    }
    if (!_initialized) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }

    if (Platform.isWindows && _wvWindows != null) {
      return RepaintBoundary(
        key: _snapKey,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) {
              GestureBinding.instance.pointerSignalResolver.register(
                event,
                (_) {},
              );
            }
          },
          child: Webview(
            _wvWindows!,
            permissionRequested: (url, kind, isUserInitiated) {
              if (kind == WebviewPermissionKind.clipboardRead &&
                  isUserInitiated) {
                return WebviewPermissionDecision.allow;
              }
              return WebviewPermissionDecision.deny;
            },
          ),
        ),
      );
    }

    if ((Platform.isAndroid || Platform.isIOS) && _wvMobile != null) {
      return RepaintBoundary(
        key: _snapKey,
        child: wf.WebViewWidget(controller: _wvMobile!),
      );
    }

    return InlineEmbedFrame(url: widget.url);
  }
}
