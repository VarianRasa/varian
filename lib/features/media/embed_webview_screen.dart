import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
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

  @override
  void initState() {
    super.initState();
    if (_hasEmbeddedWebView) {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(AppTheme.canvasDarkBg)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) => setState(() => _loading = true),
            onPageFinished: (_) => setState(() => _loading = false),
            onWebResourceError: (_) => setState(() => _loading = false),
          ),
        )
        ..loadRequest(Uri.parse(widget.url));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return UiPageScaffold(
      title: Text(
        widget.title.toUpperCase(),
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
      leading: UiIconButton(
        icon: Icons.arrow_back,
        onPressed: () => Navigator.of(context).maybePop(),
        tooltip: 'Back',
      ),
      actions: [
        if (_controller != null) ...[
          UiIconButton(
            icon: Icons.arrow_back,
            onPressed: () => _controller!.goBack(),
            tooltip: 'Back in page',
          ),
          UiIconButton(
            icon: Icons.arrow_forward,
            onPressed: () => _controller!.goForward(),
            tooltip: 'Forward in page',
          ),
          UiIconButton(
            icon: Icons.refresh,
            onPressed: () => _controller!.reload(),
            tooltip: 'Reload page',
          ),
        ],
        UiIconButton(
          icon: Icons.open_in_new,
          onPressed: () => launchUrl(Uri.parse(widget.url)),
          tooltip: 'Open in new browser tab',
        ),
      ],
      child: !_hasEmbeddedWebView
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.language, size: 64, color: tokens.accent),
                    const SizedBox(height: 16),
                    Text(
                      widget.title,
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.url,
                      style: TextStyle(color: tokens.textMuted, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    UiButton(
                      onPressed: () => launchUrl(Uri.parse(widget.url)),
                      prefix: const Icon(Icons.open_in_new, size: 16),
                      child: const Text('OPEN EXTERNAL LINK'),
                    ),
                  ],
                ),
              ),
            )
          : Stack(
              children: [
                if (_controller != null)
                  WebViewWidget(controller: _controller!),
                if (_loading) const Center(child: FCircularProgress()),
              ],
            ),
    );
  }
}
