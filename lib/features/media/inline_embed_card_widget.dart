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
import 'package:varian/features/link_card/domain/link_url_policy.dart';
import 'package:varian/features/media/embed_url_service.dart';
import 'package:varian/features/media/inline_embed_frame.dart';
import 'package:varian/features/media/inline_youtube_desktop_player.dart';

/// Interactive canvas card for [EmbedPayload] supporting YouTube playback,
/// live website iframes/WebViews, thumbnail previews, and inline URL editing
/// directly on the card without modal popups.
class InlineEmbedCardWidget extends StatefulWidget {
  final EmbedPayload payload;
  final bool readOnly;
  final VoidCallback onSelect;
  final ValueChanged<String> onSubmitUrl;
  final VoidCallback onOpenViewer;

  const InlineEmbedCardWidget({
    super.key,
    required this.payload,
    this.readOnly = false,
    required this.onSelect,
    required this.onSubmitUrl,
    required this.onOpenViewer,
  });

  @override
  State<InlineEmbedCardWidget> createState() => _InlineEmbedCardWidgetState();
}

class _InlineEmbedCardWidgetState extends State<InlineEmbedCardWidget> {
  final TextEditingController _urlController = TextEditingController();
  bool _liveActive = false;
  bool _editingUrl = false;
  String? _urlError;

  @override
  void initState() {
    super.initState();
    _urlController.text = widget.payload.url;
  }

  @override
  void didUpdateWidget(covariant InlineEmbedCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.payload.url != widget.payload.url) {
      _liveActive = false;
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
      setState(() => _urlError = 'Enter a YouTube or website URL');
      return;
    }
    try {
      parseEmbedUrl(raw);
      setState(() {
        _editingUrl = false;
        _urlError = null;
      });
      widget.onSubmitUrl(raw);
    } catch (_) {
      setState(() => _urlError = 'Enter a valid http(s) URL');
    }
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
                  hint: 'https://youtube.com/watch?v=... or website',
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
                            'YouTube / Website Embed',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: tokens.text,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.xxs),
                          Text(
                            'Paste a YouTube or website link directly on card',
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
                        ],
                      ),
                    ),
                  );
                },
              ),
      );
    }

    EmbedUrlInfo? info;
    try {
      info = parseEmbedUrl(rawUrl);
    } catch (_) {
      info = null;
    }
    final providerLabel = info?.providerLabel ?? widget.payload.provider;
    // Stored thumbnails are collaborator-controlled: only normalized
    // public http(s) values may auto-load. The provider-derived
    // thumbnail (YouTube) is already normalized by parseEmbedUrl.
    final storedThumbnail = tryNormalizeLinkUrl(widget.payload.thumbnailUrl);
    final thumbnail =
        (storedThumbnail ?? tryNormalizeLinkUrl(info?.thumbnailUrl))
            ?.toString();
    // No raw fallback: an unparsable stored URL yields no launch target.
    final launchUrl =
        info?.launchUrl.toString() ?? tryNormalizeLinkUrl(rawUrl)?.toString();
    final isYouTube = info?.provider == EmbedProvider.youtube;
    final youtubeId = isYouTube && info != null
        ? extractYouTubeVideoId(info.url)
        : null;
    final usesYouTubeDesktopPlayer =
        !kIsWeb &&
        youtubeId != null &&
        defaultTargetPlatform == TargetPlatform.linux;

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
                  return Row(
                    children: [
                      Icon(
                        isYouTube ? LucideIcons.circlePlay : LucideIcons.globe,
                        size: 14,
                        color: tokens.accent,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          widget.payload.title?.trim().isNotEmpty == true
                              ? widget.payload.title!
                              : '$providerLabel · $rawUrl',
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
                          icon: LucideIcons.pencil,
                          tooltip: 'Edit URL',
                          size: UiButtonSize.sm,
                          onPressed: _startEditing,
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
                          tooltip: _liveActive ? 'Show card' : 'Live preview',
                          size: UiButtonSize.sm,
                          onPressed: triggerInlinePreview,
                        ),
                      if (showSecondary && launchUrl != null)
                        UiIconButton(
                          icon: LucideIcons.externalLink,
                          tooltip: 'Open in browser',
                          size: UiButtonSize.sm,
                          onPressed: () {
                            final uri = tryNormalizeLinkUrl(launchUrl);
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
                  ? (launchUrl == null
                        ? const Center(child: Text('Invalid embed URL'))
                        : usesYouTubeDesktopPlayer
                        ? InlineYouTubeDesktopPlayer(
                            videoId: youtubeId,
                            originalUrl: rawUrl,
                          )
                        : InlineEmbedFrame(url: launchUrl))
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
                                  isYouTube
                                      ? 'Play YouTube'
                                      : 'Preview Website',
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
