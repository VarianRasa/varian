import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/media/inline_website_preview_widget.dart';
import 'package:varian/features/media/inline_windows_webview_widget.dart';
import 'package:webview_flutter/webview_flutter.dart';

class InlineEmbedFrame extends StatefulWidget {
  final String url;
  final VoidCallback? onLoaded;

  const InlineEmbedFrame({super.key, required this.url, this.onLoaded});

  /// Live inline preview is supported on all platforms: native WebView2 on
  /// Windows, native WebView on Android/iOS/macOS, and in-card reader on Linux.
  static bool get isSupportedOnCurrentPlatform => true;

  static bool get _usesWindowsWebView =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static bool get _usesNativeWebView =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  State<InlineEmbedFrame> createState() => _InlineEmbedFrameState();
}

class _InlineEmbedFrameState extends State<InlineEmbedFrame> {
  WebViewController? _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  Uri? get _safeUri => tryNormalizeLinkUrl(widget.url);

  @override
  void didUpdateWidget(covariant InlineEmbedFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      final controller = _controller;
      final uri = _safeUri;
      if (controller != null) {
        if (uri == null) {
          setState(() => _loading = false);
          return;
        }
        setState(() => _loading = true);
        unawaited(controller.loadRequest(uri));
      } else {
        _initController();
      }
    }
  }

  void _initController() {
    if (!InlineEmbedFrame._usesNativeWebView ||
        WebViewPlatform.instance == null) {
      return;
    }
    final uri = _safeUri;
    if (uri == null) return;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            return tryNormalizeLinkUrl(request.url) != null
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
            widget.onLoaded?.call();
          },
          onWebResourceError: (_) {
            if (mounted) setState(() => _loading = false);
          },
        ),
      )
      ..loadRequest(uri);
  }

  @override
  Widget build(BuildContext context) {
    final safeUri = _safeUri;
    if (safeUri == null) {
      return const Center(child: Text('Invalid embed URL'));
    }
    if (InlineEmbedFrame._usesWindowsWebView) {
      return InlineWindowsWebViewWidget(
        url: safeUri.toString(),
        onLoaded: widget.onLoaded,
      );
    }
    final controller = _controller;
    if (controller == null) {
      return InlineWebsitePreviewWidget(
        url: safeUri.toString(),
        onLoaded: widget.onLoaded,
      );
    }

    return Stack(
      children: [
        WebViewWidget(controller: controller),
        if (_loading)
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: UiLinearProgressIndicator(),
          ),
      ],
    );
  }
}
