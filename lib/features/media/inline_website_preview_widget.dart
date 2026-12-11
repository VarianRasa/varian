import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:url_launcher/url_launcher.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/media/preview_failure.dart';
import 'package:varian/features/media/webpage_content_parser.dart';

/// Scrollable in-card mini-browser preview for websites on platforms without
/// an embedded native WebView (e.g. Windows/Linux desktop). Supports back
/// history, reload, hero metadata, readable page content, and in-card link
/// navigation.
class InlineWebsitePreviewWidget extends StatefulWidget {
  final String url;
  final http.Client? client;
  final VoidCallback? onLoaded;

  /// Optional sink for named failure states (phase 4A). The visible error
  /// text, Retry, and Open External behaviour are unchanged; this only
  /// lets hosts/tests observe *which* failure occurred.
  final ValueChanged<PreviewFailure>? onFailure;

  const InlineWebsitePreviewWidget({
    super.key,
    required this.url,
    this.client,
    this.onLoaded,
    this.onFailure,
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
  PreviewFailure? _failure;
  ParsedWebpageContent? _content;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _ownsClient = widget.client == null;
    _client = widget.client ?? http.Client();
    unawaited(_navigateTo(widget.url, pushHistory: true, fromLifecycle: true));
  }

  @override
  void didUpdateWidget(covariant InlineWebsitePreviewWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _history.clear();
      _historyIndex = -1;
      unawaited(
        _navigateTo(widget.url, pushHistory: true, fromLifecycle: true),
      );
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

  Future<void> _navigateTo(
    String rawUrl, {
    required bool pushHistory,
    bool fromLifecycle = false,
  }) async {
    final generation = ++_loadGeneration;
    Uri uri;
    try {
      uri = normalizeLinkUrl(rawUrl);
    } catch (error) {
      if (!mounted) return;
      final failure = PreviewFailure(
        kind: PreviewFailureKind.invalidUrl,
        message: error.toString(),
        url: redactedPreviewUrl(rawUrl),
      );
      setState(() {
        _loading = false;
        _failure = failure;
      });
      if (fromLifecycle) {
        // Item 4: initState/didUpdateWidget drove this navigation, so
        // the host report is deferred post-frame (guarded by mounted).
        // Async-event navigations keep the immediate report below.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && generation == _loadGeneration) {
            widget.onFailure?.call(failure);
          }
        });
      } else {
        widget.onFailure?.call(failure);
      }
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
        _failure = null;
      });
    }

    try {
      // Manual redirect handling: each hop is re-normalized so a public
      // URL cannot bounce the reader onto a private/localhost target,
      // and streamed bodies are capped instead of buffered unbounded.
      var current = uri;
      http.StreamedResponse? streamed;
      for (var hop = 0; hop <= 3; hop++) {
        final request = http.Request('GET', current)
          ..headers.addAll(const {
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
            'Accept':
                'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
          });
        streamed = await _client
            .send(request)
            .timeout(const Duration(seconds: 12));
        if (!mounted || generation != _loadGeneration) return;
        final status = streamed.statusCode;
        final isRedirect =
            status == 301 ||
            status == 302 ||
            status == 303 ||
            status == 307 ||
            status == 308;
        if (!isRedirect) break;
        final location = streamed.headers['location'];
        final next = location == null
            ? null
            : tryNormalizeLinkUrl(current.resolve(location).toString());
        if (next == null || hop == 3) {
          final failure = PreviewFailure(
            kind: PreviewFailureKind.blockedRedirect,
            message:
                'Redirect to an unsupported address while loading ${current.host}',
            url: redactedPreviewUrl(current.toString()),
          );
          setState(() {
            _loading = false;
            _failure = failure;
          });
          widget.onFailure?.call(failure);
          return;
        }
        current = next;
        streamed = null;
      }
      final response = streamed;
      if (response == null) return;
      if (!mounted || generation != _loadGeneration) return;
      if (response.statusCode < 200 || response.statusCode >= 400) {
        final failure = PreviewFailure(
          kind: PreviewFailureKind.httpStatus,
          message: 'HTTP ${response.statusCode} while loading ${current.host}',
          httpStatus: response.statusCode,
          url: redactedPreviewUrl(current.toString()),
        );
        setState(() {
          _loading = false;
          _failure = failure;
        });
        widget.onFailure?.call(failure);
        return;
      }
      final bytes = await _readCapped(response);
      if (bytes == null) {
        if (!mounted || generation != _loadGeneration) return;
        final failure = PreviewFailure(
          kind: PreviewFailureKind.tooLarge,
          message: 'Webpage preview is too large for ${current.host}.',
          url: redactedPreviewUrl(current.toString()),
        );
        setState(() {
          _loading = false;
          _failure = failure;
        });
        widget.onFailure?.call(failure);
        return;
      }
      final body = utf8.decode(bytes, allowMalformed: true);
      final parsed = parseWebpageContent(html: body, finalUri: current);
      setState(() {
        _content = parsed;
        _loading = false;
      });
      widget.onLoaded?.call();
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      final failure = PreviewFailure(
        kind: PreviewFailureKind.fetchFailed,
        message: 'Unable to fetch webpage preview for ${uri.host}.',
        url: redactedPreviewUrl(uri.toString()),
      );
      setState(() {
        _loading = false;
        _failure = failure;
      });
      widget.onFailure?.call(failure);
    }
  }

  static const int _maxPreviewBytes = 2 * 1024 * 1024;

  Future<List<int>?> _readCapped(http.StreamedResponse response) async {
    final buffer = <int>[];
    await for (final chunk in response.stream) {
      buffer.addAll(chunk);
      if (buffer.length > _maxPreviewBytes) return null;
    }
    return buffer;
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

    final failure = _failure;
    if (failure != null && _content == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.globe, size: 24, color: tokens.warning),
              const SizedBox(height: AppSpacing.xs),
              Text(
                failure.message,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Retry is shown for retryable kinds and for
                  // blockedRedirect (parity with the pre-4A UI, where the
                  // button was always present). A plain invalid URL has
                  // no meaningful retry — the same input fails again —
                  // so it is hidden there; Open External stays.
                  // outOfStep is also hidden here: re-navigating cannot
                  // re-sync the preview counters — recovery is a
                  // preview restart (named on the failure), and the
                  // honest action left is Open External.
                  if (failure.kind != PreviewFailureKind.invalidUrl &&
                      !failure.kind.requiresRestart) ...[
                    UiButton(
                      size: UiButtonSize.sm,
                      variant: UiButtonVariant.outline,
                      onPressed: () => unawaited(
                        _navigateTo(_currentUrl, pushHistory: false),
                      ),
                      child: const Text('Retry'),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  const SizedBox(width: AppSpacing.xs),
                  UiButton(
                    size: UiButtonSize.sm,
                    variant: UiButtonVariant.primary,
                    onPressed: () {
                      final uri = tryNormalizeLinkUrl(_currentUrl);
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
    // og:image / favicon URLs come from the fetched page itself; only
    // normalized public targets auto-load.
    final safeImageUri = tryNormalizeLinkUrl(meta.imageUri?.toString());
    final safeFaviconUri = tryNormalizeLinkUrl(meta.faviconUri?.toString());
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.sm),
      children: [
        if (safeImageUri != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: Image.network(
              safeImageUri.toString(),
              height: 120,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        Row(
          children: [
            if (safeFaviconUri != null) ...[
              Image.network(
                safeFaviconUri.toString(),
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
