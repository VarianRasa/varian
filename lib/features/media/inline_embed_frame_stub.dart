import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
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

  @override
  void didUpdateWidget(covariant InlineEmbedFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      final controller = _controller;
      if (controller != null) {
        setState(() => _loading = true);
        unawaited(controller.loadRequest(Uri.parse(widget.url)));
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
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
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
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    if (InlineEmbedFrame._usesWindowsWebView) {
      return InlineWindowsWebViewWidget(
        url: widget.url,
        onLoaded: widget.onLoaded,
      );
    }
    final controller = _controller;
    if (controller == null) {
      return InlineWebsitePreviewWidget(
        url: widget.url,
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
