import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:url_launcher/url_launcher.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/browser/data/browser_state_service.dart';
import 'package:varian/features/browser/presentation/widgets/browser_live_view_controller.dart';
import 'package:varian/features/browser/presentation/widgets/chromium_stream_view.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/media/embed_url_service.dart';
import 'package:varian/features/media/inline_embed_frame.dart';
import 'package:varian/features/media/inline_youtube_desktop_player.dart';

/// Interactive canvas Browser card (`NodeType.embed` / [EmbedPayload]).
/// Supports inline search/URL entry directly on the card, YouTube playback,
/// live Chromium streaming when connected to the Chrome Engine Bridge,
/// native Windows Chromium Edge WebView2, and two-way sync with the right-rail
/// Built-in Browser panel.
class InlineEmbedCardWidget extends StatefulWidget {
  final EmbedPayload payload;
  final bool readOnly;
  final VoidCallback onSelect;
  final ValueChanged<String> onSubmitUrl;
  final VoidCallback onOpenViewer;
  final String? chromeEngineUrl;
  final String? chromeEngineToken;
  final ValueChanged<String>? onOpenInSideBrowser;

  const InlineEmbedCardWidget({
    super.key,
    required this.payload,
    this.readOnly = false,
    required this.onSelect,
    required this.onSubmitUrl,
    required this.onOpenViewer,
    this.chromeEngineUrl,
    this.chromeEngineToken,
    this.onOpenInSideBrowser,
  });

  @override
  State<InlineEmbedCardWidget> createState() => _InlineEmbedCardWidgetState();
}

class _InlineEmbedCardWidgetState extends State<InlineEmbedCardWidget> {
  final TextEditingController _urlController = TextEditingController();
  final BrowserLiveController _chromeCtrl = BrowserLiveController();
  bool _liveActive = false;
  bool _editingUrl = false;
  String? _urlError;

  @override
  void initState() {
    super.initState();
    _urlController.text = widget.payload.url;
    if (widget.chromeEngineUrl != null &&
        widget.payload.url.trim().isNotEmpty) {
      _liveActive = true;
    }
  }

  @override
  void didUpdateWidget(covariant InlineEmbedCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.payload.url != widget.payload.url) {
      _liveActive =
          widget.chromeEngineUrl != null &&
          widget.payload.url.trim().isNotEmpty;
      if (!_editingUrl) {
        _urlController.text = widget.payload.url;
      }
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  void _startEditing() {
    widget.onSelect();
    setState(() {
      _editingUrl = true;
      _urlError = null;
      _urlController.text = widget.payload.url;
    });
  }

  void _submitInlineUrl() {
    final raw = _urlController.text.trim();
    if (raw.isEmpty) {
      setState(() => _urlError = 'Search Google or enter a URL');
      return;
    }
    final resolved = resolveBrowserInput(raw, BrowserSearchEngine.google);
    if (resolved == null || resolved == kBrowserNewTabUrl) {
      setState(() => _urlError = 'Enter a valid http(s) URL or search query');
      return;
    }
    setState(() {
      _editingUrl = false;
      _urlError = null;
    });
    widget.onSubmitUrl(resolved);
  }

  Widget _buildInlineUrlEditor(AppTokens tokens) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      color: tokens.panelElevated,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: UiTextField(
                  key: const ValueKey('inline-embed-url-field'),
                  controller: _urlController,
                  hint: 'Search Google, pinterest.com, or paste URL',
                  autofocus: true,
                  onSubmitted: (_) => _submitInlineUrl(),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              UiButton(
                key: const ValueKey('inline-embed-url-save'),
                size: UiButtonSize.sm,
                variant: UiButtonVariant.primary,
                onPressed: _submitInlineUrl,
                child: const Text('Save'),
              ),
              const SizedBox(width: AppSpacing.xxs),
              UiIconButton(
                icon: LucideIcons.x,
                tooltip: 'Cancel',
                size: UiButtonSize.sm,
                onPressed: () => setState(() {
                  _editingUrl = false;
                  _urlError = null;
                }),
              ),
            ],
          ),
          if (_urlError != null) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              _urlError!,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: tokens.danger),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final rawUrl = widget.payload.url.trim();
    if (rawUrl.isEmpty) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder),
        ),
        child: _editingUrl
            ? Center(child: _buildInlineUrlEditor(tokens))
            : LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxHeight < 120 ||
                      constraints.maxWidth < 160) {
                    return Center(
                      child: Icon(
                        LucideIcons.globe,
                        size: math.max(
                          12.0,
                          math.min(
                            24.0,
                            constraints.biggest.shortestSide * 0.6,
                          ),
                        ),
                        color: tokens.accent,
                      ),
                    );
                  }
                  final showQuickSites =
                      !widget.readOnly &&
                      constraints.maxHeight >= 200 &&
                      constraints.maxWidth >= 240;
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.globe,
                            size: 28,
                            color: tokens.accent,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Browser',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: tokens.text,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.xxs),
                          Text(
                            'Search Google, open Pinterest/Figma, or paste any URL',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tokens.textMuted),
                          ),
                          if (!widget.readOnly) ...[
                            const SizedBox(height: AppSpacing.sm),
                            UiButton(
                              size: UiButtonSize.sm,
                              variant: UiButtonVariant.primary,
                              onPressed: _startEditing,
                              child: const Text('Paste URL'),
                            ),
                          ],
                          if (showQuickSites) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              alignment: WrapAlignment.center,
                              children: [
                                for (final link in kBrowserQuickLinks.take(4))
                                  InkWell(
                                    onTap: () => widget.onSubmitUrl(link.url),
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.pill,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: tokens.panelElevated,
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.pill,
                                        ),
                                      ),
                                      child: Text(
                                        link.title,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: tokens.text,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
      );
    }

    final isChromeUrl = isChromeInternalUrl(rawUrl);
    EmbedUrlInfo? info;
    if (!isChromeUrl) {
      try {
        info = parseEmbedUrl(rawUrl);
      } catch (_) {
        info = null;
      }
    }
    final providerLabel = isChromeUrl
        ? 'Chrome'
        : (info?.providerLabel ?? widget.payload.provider);
    final storedThumbnail = tryNormalizeLinkUrl(widget.payload.thumbnailUrl);
    final thumbnail =
        (storedThumbnail ?? tryNormalizeLinkUrl(info?.thumbnailUrl))
            ?.toString();
    final launchUrlStr = isChromeUrl
        ? rawUrl
        : (info?.launchUrl.toString() ??
              tryNormalizeLinkUrl(rawUrl)?.toString());
    final isYouTube = info?.provider == EmbedProvider.youtube;
    final youtubeId = isYouTube && info != null
        ? extractYouTubeVideoId(info.url)
        : null;
    final usesYouTubeDesktopPlayer =
        !kIsWeb &&
        youtubeId != null &&
        defaultTargetPlatform == TargetPlatform.linux;
    final useChromeStream = widget.chromeEngineUrl != null;
    final blockedInWebIframe =
        kIsWeb &&
        !useChromeStream &&
        (isChromeUrl || isLikelyFrameBlockedUrl(rawUrl));

    void triggerInlinePreview() {
      widget.onSelect();
      setState(() => _liveActive = !_liveActive);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.panel,
          border: Border.all(color: tokens.panelBorder),
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Column(
          children: [
            Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              decoration: BoxDecoration(
                color: tokens.panelElevated,
                border: Border(bottom: BorderSide(color: tokens.panelBorder)),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final showSecondary = constraints.maxWidth >= 200;
                  final showChromeNav =
                      useChromeStream &&
                      _liveActive &&
                      constraints.maxWidth >= 260;
                  return Row(
                    children: [
                      if (showChromeNav) ...[
                        UiIconButton(
                          icon: LucideIcons.chevronLeft,
                          tooltip: 'Back',
                          size: UiButtonSize.sm,
                          onPressed: () => unawaited(_chromeCtrl.goBack()),
                        ),
                        UiIconButton(
                          icon: LucideIcons.chevronRight,
                          tooltip: 'Forward',
                          size: UiButtonSize.sm,
                          onPressed: () => unawaited(_chromeCtrl.goForward()),
                        ),
                        UiIconButton(
                          icon: LucideIcons.refreshCw,
                          tooltip: 'Reload',
                          size: UiButtonSize.sm,
                          onPressed: () => unawaited(_chromeCtrl.reload()),
                        ),
                      ] else
                        Icon(
                          isYouTube
                              ? LucideIcons.circlePlay
                              : LucideIcons.globe,
                          size: 14,
                          color: tokens.accent,
                        ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          widget.payload.title?.trim().isNotEmpty == true
                              ? widget.payload.title!
                              : '$providerLabel · ${browserHostLabel(rawUrl)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: tokens.text,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      if (!widget.readOnly && showSecondary)
                        UiIconButton(
                          key: const ValueKey('inline-embed-edit-btn'),
                          icon: LucideIcons.search,
                          tooltip: 'Search or change URL',
                          size: UiButtonSize.sm,
                          onPressed: _startEditing,
                        ),
                      if (showSecondary && widget.onOpenInSideBrowser != null)
                        UiIconButton(
                          key: const ValueKey('inline-embed-side-browser-btn'),
                          icon: LucideIcons.panelRightOpen,
                          tooltip: 'Open in Side Browser',
                          size: UiButtonSize.sm,
                          onPressed: () => widget.onOpenInSideBrowser!(rawUrl),
                        ),
                      if (showSecondary)
                        UiIconButton(
                          icon: LucideIcons.copy,
                          tooltip: 'Copy link',
                          size: UiButtonSize.sm,
                          onPressed: () {
                            unawaited(
                              Clipboard.setData(ClipboardData(text: rawUrl)),
                            );
                            showUiToast(context, 'Link copied');
                          },
                        ),
                      if (constraints.maxWidth >= 120)
                        UiIconButton(
                          icon: _liveActive
                              ? LucideIcons.image
                              : LucideIcons.play,
                          tooltip: _liveActive ? 'Show card' : 'Live browser',
                          size: UiButtonSize.sm,
                          onPressed: triggerInlinePreview,
                        ),
                      if (showSecondary && launchUrlStr != null && !isChromeUrl)
                        UiIconButton(
                          icon: LucideIcons.externalLink,
                          tooltip: 'Open in Chrome',
                          size: UiButtonSize.sm,
                          onPressed: () {
                            final uri = tryNormalizeLinkUrl(launchUrlStr);
                            if (uri != null) unawaited(launchUrlExternal(uri));
                          },
                        ),
                    ],
                  );
                },
              ),
            ),
            if (_editingUrl) _buildInlineUrlEditor(tokens),
            Expanded(
              child: _liveActive
                  ? (launchUrlStr == null
                        ? const Center(child: Text('Invalid browser URL'))
                        : useChromeStream
                        ? ChromiumStreamView(
                            engineHttpUrl: widget.chromeEngineUrl!,
                            engineAuthToken: widget.chromeEngineToken,
                            url: launchUrlStr,
                            controller: _chromeCtrl,
                            onMetaChanged: ({url, title}) {
                              if (url != null &&
                                  url.isNotEmpty &&
                                  url != rawUrl) {
                                widget.onSubmitUrl(url);
                              }
                            },
                          )
                        : blockedInWebIframe
                        ? Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.globe,
                                    size: 24,
                                    color: tokens.textMuted,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${browserHostLabel(rawUrl)} blocks web iframes',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: tokens.text,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Connect Chrome Engine in the right Browser panel for full live Chrome here, or open in Chrome.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: tokens.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    alignment: WrapAlignment.center,
                                    children: [
                                      if (widget.onOpenInSideBrowser != null)
                                        UiButton(
                                          size: UiButtonSize.sm,
                                          variant: UiButtonVariant.primary,
                                          onPressed: () =>
                                              widget.onOpenInSideBrowser!(
                                                rawUrl,
                                              ),
                                          child: const Text('Side Browser'),
                                        ),
                                      if (!isChromeUrl)
                                        UiButton(
                                          size: UiButtonSize.sm,
                                          onPressed: () {
                                            final uri = tryNormalizeLinkUrl(
                                              launchUrlStr,
                                            );
                                            if (uri != null) {
                                              unawaited(launchUrlExternal(uri));
                                            }
                                          },
                                          child: const Text('Open in Chrome'),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          )
                        : usesYouTubeDesktopPlayer
                        ? InlineYouTubeDesktopPlayer(
                            videoId: youtubeId,
                            originalUrl: rawUrl,
                          )
                        : InlineEmbedFrame(url: launchUrlStr))
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        if (thumbnail != null)
                          Image.network(
                            thumbnail,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                ColoredBox(color: tokens.canvas),
                          )
                        else
                          ColoredBox(color: tokens.canvas),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.12),
                                Colors.black.withValues(alpha: 0.55),
                              ],
                            ),
                          ),
                        ),
                        Center(
                          child: UiButton(
                            size: UiButtonSize.sm,
                            variant: UiButtonVariant.primary,
                            onPressed: triggerInlinePreview,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isYouTube
                                      ? LucideIcons.play
                                      : LucideIcons.globe,
                                  size: 14,
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Text(
                                  isYouTube ? 'Play YouTube' : 'Open Browser',
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> launchUrlExternal(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);
}
