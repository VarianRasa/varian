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
  ///
  /// Framing-denial limit (item 3): an iframe `load` event fires even
  /// when the target refuses framing (e.g. `X-Frame-Options: DENY`
  /// renders a blank page), and an `error` event does not fire for
  /// HTTP-level rejections — so host-side framing denial cannot be
  /// detected from iframe events. Invalid URLs are rejected before
  /// any iframe exists (below); a framed-but-blank page stays silent,
  /// matching browser semantics.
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
  Uri? _targetUri;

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

  /// Sibling parity with the stub frame (item 3): when the stored URL
  /// fails policy, no iframe is registered/rendered at all (never an
  /// empty `src`) — the same 'Invalid embed URL' fallback center text
  /// is shown and the named failure is reported post-frame (item 4:
  /// never synchronously from lifecycle).
  void _registerView() {
    _targetUri = tryNormalizeLinkUrl(widget.url);
    if (_targetUri == null) {
      _reportInvalidUrlPostFrame();
      return;
    }
    _viewType = 'varian-embed-iframe-${_nextViewId++}';
    final targetUrl = _targetUri!.toString();
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      final iframe = web.HTMLIFrameElement()
        ..src = targetUrl
        ..referrerPolicy = 'strict-origin-when-cross-origin'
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
      // Async DOM events report immediately (not lifecycle-deferred).
      iframe.onError.listen((_) {
        widget.onFailure?.call(
          PreviewFailure(
            kind: PreviewFailureKind.fetchFailed,
            message: 'Unable to load embedded website.',
            url: redactedPreviewUrl(targetUrl),
          ),
        );
      });
      return iframe;
    });
  }

  void _reportInvalidUrlPostFrame() {
    final rawUrl = widget.url;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onFailure?.call(
        PreviewFailure(
          kind: PreviewFailureKind.invalidUrl,
          message: 'Invalid embed URL',
          url: redactedPreviewUrl(rawUrl),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_targetUri == null) {
      // Same visible fallback text as the stub frame (item 3).
      return const Center(child: Text('Invalid embed URL'));
    }
    return HtmlElementView(key: ValueKey(_viewType), viewType: _viewType);
  }
}
