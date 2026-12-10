import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/media/embed_url_service.dart';
import 'package:varian/features/media/inline_embed_frame.dart';
import 'package:webview_flutter/webview_flutter.dart';

class EmbedWebviewScreen extends StatefulWidget {
  final String url;
  final String title;

  const EmbedWebviewScreen({super.key, required this.url, required this.title});

  @override
  State<EmbedWebviewScreen> createState() => _EmbedWebviewScreenState();
}

class _EmbedWebviewScreenState extends State<EmbedWebviewScreen> {
  WebViewController? _controller;
  bool _loading = true;

  bool get _hasEmbeddedWebView =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  /// Embed launch URL, or null when the stored URL does not normalize.
  /// Stored collaborator URLs must never fall back to the raw string:
  /// an unparsable value is shown as invalid instead of being loaded.
  String? get _resolvedLaunchUrl {
    try {
      return parseEmbedUrl(widget.url).launchUrl.toString();
    } catch (_) {
      return null;
    }
  }

  Uri? get _safeInitialUri => tryNormalizeLinkUrl(widget.url);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final backgroundColor = context.appTokens.canvas;
    final existingController = _controller;
    if (existingController != null) {
      unawaited(existingController.setBackgroundColor(backgroundColor));
      return;
    }
    final initialUri = _safeInitialUri;
    if (!_hasEmbeddedWebView || initialUri == null) return;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(backgroundColor)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            // Stored page content may link anywhere; only allow
            // navigations to normalized public http(s) destinations.
            return tryNormalizeLinkUrl(request.url) != null
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageStarted: (_) => setState(() => _loading = true),
          onPageFinished: (_) => setState(() => _loading = false),
          onWebResourceError: (_) => setState(() => _loading = false),
        ),
      )
      ..loadRequest(initialUri);
  }

  @override
  Widget build(BuildContext context) {
    return UiPageScaffold(
      title: Text(
        widget.title.toUpperCase(),
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
      ),
      leading: UiIconButton(
        icon: LucideIcons.chevronLeft,
        onPressed: () => Navigator.of(context).maybePop(),
        tooltip: 'Back',
      ),
      actions: [
        if (_controller != null) ...[
          UiIconButton(
            icon: LucideIcons.chevronLeft,
            onPressed: () => _controller!.goBack(),
            tooltip: 'Back in page',
          ),
          UiIconButton(
            icon: LucideIcons.chevronRight,
            onPressed: () => _controller!.goForward(),
            tooltip: 'Forward in page',
          ),
          UiIconButton(
            icon: LucideIcons.refreshCw,
            onPressed: () => _controller!.reload(),
            tooltip: 'Reload page',
          ),
        ],
        if (_resolvedLaunchUrl != null)
          UiIconButton(
            icon: LucideIcons.externalLink,
            onPressed: () => launchUrl(Uri.parse(_resolvedLaunchUrl!)),
            tooltip: 'Open in new browser tab',
          ),
      ],
      child: kIsWeb || !_hasEmbeddedWebView
          ? (_resolvedLaunchUrl == null
                ? const Center(child: Text('Invalid embed URL'))
                : InlineEmbedFrame(url: _resolvedLaunchUrl!))
          : Stack(
              children: [
                if (_controller != null)
                  WebViewWidget(controller: _controller!),
                if (_loading)
                  const Center(
                    child: UiProgressIndicator(
                      semanticsLabel: 'Loading embedded page',
                    ),
                  ),
              ],
            ),
    );
  }
}
