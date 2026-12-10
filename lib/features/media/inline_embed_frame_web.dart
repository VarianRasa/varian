import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/media/preview_failure.dart';
import 'package:web/web.dart' as web;

class InlineEmbedFrame extends StatefulWidget {
  final String url;
  final VoidCallback? onLoaded;

  /// Optional sink for named failure states (phase 4A). Iframe load
  /// errors are reported here instead of failing silently; the sandbox
  /// attributes are unchanged.
  final ValueChanged<PreviewFailure>? onFailure;

  const InlineEmbedFrame({
    super.key,
    required this.url,
    this.onLoaded,
    this.onFailure,
  });

  static bool get isSupportedOnCurrentPlatform => true;

  @override
  State<InlineEmbedFrame> createState() => _InlineEmbedFrameState();
}

class _InlineEmbedFrameState extends State<InlineEmbedFrame> {
  static int _nextViewId = 0;
  late String _viewType;

  @override
  void initState() {
    super.initState();
    _registerView();
  }

  @override
  void didUpdateWidget(covariant InlineEmbedFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _registerView();
    }
  }

  void _registerView() {
    _viewType = 'varian-embed-iframe-${_nextViewId++}';
    final targetUrl = tryNormalizeLinkUrl(widget.url)?.toString() ?? '';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      final iframe = web.HTMLIFrameElement()
        ..src = targetUrl
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..allowFullscreen = true
        ..allow =
            'accelerometer; autoplay; encrypted-media; gyroscope; picture-in-picture; web-share';
      // Sandboxed embed: scripts/presentation/popups only, no
      // same-origin access, no top navigation, no clipboard write.
      // Stored collaborator URLs must not inherit app privileges.
      // `sandbox` is read-only (DOMTokenList) in package:web, so it is
      // set through the attribute.
      iframe.setAttribute(
        'sandbox',
        'allow-scripts allow-presentation allow-popups allow-popups-to-escape-sandbox',
      );
      iframe.onLoad.listen((_) => widget.onLoaded?.call());
      // Phase 4A: an iframe that cannot load used to fail silently.
      // Report it as a named failure (the empty-src case is an invalid
      // URL, already rejected by the URL policy before registration).
      iframe.onError.listen((_) {
        widget.onFailure?.call(
          PreviewFailure(
            kind: targetUrl.isEmpty
                ? PreviewFailureKind.invalidUrl
                : PreviewFailureKind.fetchFailed,
            message: targetUrl.isEmpty
                ? 'Invalid embed URL'
                : 'Unable to load embedded website.',
            url: targetUrl.isEmpty ? widget.url : targetUrl,
          ),
        );
      });
      return iframe;
    });
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(key: ValueKey(_viewType), viewType: _viewType);
  }
}
