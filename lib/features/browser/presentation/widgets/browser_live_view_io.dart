import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/media/inline_embed_frame.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';
import 'browser_live_view_controller.dart';

/// Native browser surface: on Windows desktop runs real Chromium Edge WebView2
/// with a persistent profile directory so Google sign-in, Pinterest logins,
/// cookies, and storage persist across restarts.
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

  static bool get isNativeChromium => Platform.isWindows;

  @override
  State<BrowserLiveView> createState() => _BrowserLiveViewState();
}

class _BrowserLiveViewState extends State<BrowserLiveView> {
  WebviewController? _wv;
  final List<StreamSubscription<dynamic>> _subs = [];
  bool _initialized = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows) {
      unawaited(_initWindowsWebView());
    }
  }

  @override
  void didUpdateWidget(covariant BrowserLiveView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (Platform.isWindows &&
        _initialized &&
        oldWidget.url != widget.url &&
        _wv != null) {
      final safe = tryNormalizeLinkUrl(widget.url)?.toString();
      if (safe != null) {
        unawaited(_wv!.loadUrl(safe));
      }
    }
  }

  Future<void> _initWindowsWebView() async {
    final wv = WebviewController();
    _wv = wv;
    try {
      // Persistent Chromium user-data directory for Google Login & cookies.
      final supportDir = await getApplicationSupportDirectory();
      final profilePath = path.join(supportDir.path, 'browser_profile');
      try {
        await WebviewController.initializeEnvironment(
          userDataPath: profilePath,
        );
      } catch (_) {
        // Already initialized for this process.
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
        extractImages: () => _extractImages(wv),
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

  Future<List<String>> _extractImages(WebviewController wv) async {
    const js = r'''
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
    final raw = await wv.executeScript(js);
    if (raw == null) return const [];
    dynamic decoded = raw;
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
    return const [];
  }

  @override
  void dispose() {
    widget.controller.detach();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    final wv = _wv;
    if (wv != null) {
      unawaited(wv.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isWindows || _failed) {
      return InlineEmbedFrame(url: widget.url);
    }
    final wv = _wv;
    if (!_initialized || wv == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerSignal: (event) {
        if (event is PointerScrollEvent) {
          GestureBinding.instance.pointerSignalResolver.register(event, (_) {});
        }
      },
      child: Webview(
        wv,
        permissionRequested: (url, kind, isUserInitiated) {
          if (kind == WebviewPermissionKind.clipboardRead && isUserInitiated) {
            return WebviewPermissionDecision.allow;
          }
          return WebviewPermissionDecision.deny;
        },
      ),
    );
  }
}
