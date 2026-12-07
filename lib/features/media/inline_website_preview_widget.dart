import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:url_launcher/url_launcher.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/media/webpage_content_parser.dart';

/// Scrollable in-card mini-browser preview for websites on platforms without
/// an embedded native WebView (e.g. Windows/Linux desktop). Supports back
/// history, reload, hero metadata, readable page content, and in-card link
/// navigation.
class InlineWebsitePreviewWidget extends StatefulWidget {
  final String url;
  final http.Client? client;
  final VoidCallback? onLoaded;

  const InlineWebsitePreviewWidget({
    super.key,
    required this.url,
    this.client,
    this.onLoaded,
  });

  @override
  State<InlineWebsitePreviewWidget> createState() =>
      _InlineWebsitePreviewWidgetState();
}

class _InlineWebsitePreviewWidgetState
    extends State<InlineWebsitePreviewWidget> {
  late final http.Client _client;
  late final bool _ownsClient;
  final List<String> _history = [];
  int _historyIndex = -1;
  bool _loading = true;
  String? _error;
  ParsedWebpageContent? _content;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _ownsClient = widget.client == null;
    _client = widget.client ?? http.Client();
    unawaited(_navigateTo(widget.url, pushHistory: true));
  }

  @override
  void didUpdateWidget(covariant InlineWebsitePreviewWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _history.clear();
      _historyIndex = -1;
      unawaited(_navigateTo(widget.url, pushHistory: true));
    }
  }

  @override
  void dispose() {
    if (_ownsClient) _client.close();
    super.dispose();
  }

  String get _currentUrl =>
      (_historyIndex >= 0 && _historyIndex < _history.length)
      ? _history[_historyIndex]
      : widget.url;

  Future<void> _navigateTo(String rawUrl, {required bool pushHistory}) async {
    final generation = ++_loadGeneration;
    Uri uri;
    try {
      uri = normalizeLinkUrl(rawUrl);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
      return;
    }

    if (pushHistory) {
      if (_historyIndex < _history.length - 1) {
        _history.removeRange(_historyIndex + 1, _history.length);
      }
      _history.add(uri.toString());
      _historyIndex = _history.length - 1;
    }

    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final response = await _client
          .get(
            uri,
            headers: const {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
              'Accept':
                  'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
            },
          )
          .timeout(const Duration(seconds: 12));
      if (!mounted || generation != _loadGeneration) return;
      if (response.statusCode < 200 || response.statusCode >= 400) {
        setState(() {
          _loading = false;
          _error = 'HTTP ${response.statusCode} while loading ${uri.host}';
        });
        return;
      }
      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      final parsed = parseWebpageContent(html: body, finalUri: uri);
      setState(() {
        _content = parsed;
        _loading = false;
      });
      widget.onLoaded?.call();
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loading = false;
        _error = 'Unable to fetch webpage preview for ${uri.host}.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return ColoredBox(
      color: tokens.canvas,
      child: Column(
        children: [
          Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              border: Border(bottom: BorderSide(color: tokens.panelBorder)),
            ),
            child: Row(
              children: [
                UiIconButton(
                  icon: LucideIcons.chevronLeft,
                  tooltip: 'Back',
                  size: UiButtonSize.sm,
                  onPressed: _historyIndex > 0
                      ? () {
                          _historyIndex--;
                          unawaited(
                            _navigateTo(
                              _history[_historyIndex],
                              pushHistory: false,
                            ),
                          );
                        }
                      : null,
                ),
                UiIconButton(
                  icon: LucideIcons.refreshCw,
                  tooltip: 'Reload',
                  size: UiButtonSize.sm,
                  onPressed: () =>
                      unawaited(_navigateTo(_currentUrl, pushHistory: false)),
                ),
                const SizedBox(width: AppSpacing.xxs),
                Expanded(
                  child: Text(
                    _currentUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                  ),
                ),
              ],
            ),
          ),
          if (_loading) const UiLinearProgressIndicator(),
          Expanded(child: _buildBody(tokens)),
        ],
      ),
    );
  }

  Widget _buildBody(AppTokens tokens) {
    if (_loading && _content == null) {
      return Center(
        child: Text(
          'Loading website preview...',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
        ),
      );
    }

    if (_error != null && _content == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.globe, size: 24, color: tokens.warning),
              const SizedBox(height: AppSpacing.xs),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  UiButton(
                    size: UiButtonSize.sm,
                    variant: UiButtonVariant.outline,
                    onPressed: () =>
                        unawaited(_navigateTo(_currentUrl, pushHistory: false)),
                    child: const Text('Retry'),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  UiButton(
                    size: UiButtonSize.sm,
                    variant: UiButtonVariant.primary,
                    onPressed: () {
                      final uri = Uri.tryParse(_currentUrl);
                      if (uri != null) {
                        unawaited(
                          launchUrl(uri, mode: LaunchMode.externalApplication),
                        );
                      }
                    },
                    child: const Text('Open External'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final parsed = _content!;
    final meta = parsed.metadata;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.sm),
      children: [
        if (meta.imageUri != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: Image.network(
              meta.imageUri.toString(),
              height: 120,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        Row(
          children: [
            if (meta.faviconUri != null) ...[
              Image.network(
                meta.faviconUri.toString(),
                width: 14,
                height: 14,
                errorBuilder: (_, _, _) =>
                    Icon(LucideIcons.globe, size: 14, color: tokens.accent),
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
            Expanded(
              child: Text(
                meta.siteName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          meta.title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: tokens.text,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (meta.description != null &&
            meta.description!.trim().isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            meta.description!,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Divider(height: AppBorder.thin, color: tokens.panelBorder),
        const SizedBox(height: AppSpacing.sm),
        if (parsed.blocks.isEmpty)
          Text(
            'No readable text blocks found on this page.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          )
        else
          for (final block in parsed.blocks) _buildBlock(block, tokens),
      ],
    );
  }

  Widget _buildBlock(WebpageBlock block, AppTokens tokens) {
    switch (block.kind) {
      case WebpageBlockKind.heading:
        return Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs, bottom: 4),
          child: Text(
            block.text,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: tokens.text,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      case WebpageBlockKind.listItem:
        return Padding(
          padding: const EdgeInsets.only(left: AppSpacing.xs, bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('• ', style: TextStyle(color: tokens.accent)),
              Expanded(
                child: Text(
                  block.text,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tokens.text),
                ),
              ),
            ],
          ),
        );
      case WebpageBlockKind.code:
        return Container(
          margin: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
          padding: const EdgeInsets.all(AppSpacing.xs),
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: tokens.panelBorder),
          ),
          child: Text(
            block.text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: tokens.text,
              fontFamily: 'monospace',
            ),
          ),
        );
      case WebpageBlockKind.link:
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: InkWell(
            onTap: block.linkUri == null
                ? null
                : () => unawaited(
                    _navigateTo(block.linkUri.toString(), pushHistory: true),
                  ),
            child: Text(
              block.text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.accent,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        );
      case WebpageBlockKind.paragraph:
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: block.linkUri != null
              ? InkWell(
                  onTap: () => unawaited(
                    _navigateTo(block.linkUri.toString(), pushHistory: true),
                  ),
                  child: Text(
                    block.text,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: tokens.text),
                  ),
                )
              : Text(
                  block.text,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tokens.text),
                ),
        );
    }
  }
}
