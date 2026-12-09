import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mix/mix.dart';

import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../data/link_preview_service.dart';
import '../domain/link_url_policy.dart';
import '../../media/inline_audio_card_widget.dart';
import '../../media/inline_embed_frame.dart';
import '../../media/inline_video_card_widget.dart';
import '../../media/video_player_screen.dart';

class LinkCardWidget extends StatefulWidget {
  final CanvasNode node;
  final bool selected;
  final ValueChanged<String> onSubmitUrl;
  final VoidCallback onRefresh;
  final VoidCallback onOpenInApp;
  final VoidCallback onOpenExternal;
  final ValueChanged<Offset>? onDragDelta;
  final ValueChanged<Offset>? onSecondaryTap;
  final ValueChanged<bool>? onToggleLoop;
  final ValueChanged<String>? onSubmitDescription;
  final VoidCallback? onOpenVideoPlayer;
  final VoidCallback? onDownloadVideo;

  const LinkCardWidget({
    super.key,
    required this.node,
    required this.selected,
    required this.onSubmitUrl,
    required this.onRefresh,
    required this.onOpenInApp,
    required this.onOpenExternal,
    this.onDragDelta,
    this.onSecondaryTap,
    this.onToggleLoop,
    this.onSubmitDescription,
    this.onOpenVideoPlayer,
    this.onDownloadVideo,
  });

  @override
  State<LinkCardWidget> createState() => _LinkCardWidgetState();
}

class _LinkCardWidgetState extends State<LinkCardWidget> {
  late final TextEditingController _controller;
  late final TextEditingController _descriptionController;
  late final FocusNode _focusNode;
  late final FocusNode _descriptionFocusNode;
  late final FocusNode _cardFocusNode;
  late final FocusNode _urlFocusNode;
  bool _editing = false;
  bool _editingDescription = false;
  bool _livePreview = false;
  bool _hideInfoBar = false;
  String? _error;

  LinkPayload get _payload => widget.node.payload as LinkPayload;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _payload.url);
    _descriptionController = TextEditingController(
      text: _payload.description ?? '',
    );
    _focusNode = FocusNode();
    _descriptionFocusNode = FocusNode(debugLabel: 'Edit link description');
    _descriptionFocusNode.addListener(_handleDescriptionFocusChange);
    _cardFocusNode = FocusNode(debugLabel: 'Link card');
    _urlFocusNode = FocusNode(debugLabel: 'Edit link URL');
  }

  @override
  void didUpdateWidget(covariant LinkCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && _controller.text != _payload.url) {
      _controller.text = _payload.url;
      _livePreview = false;
    }
    final nextDescription = _payload.description ?? '';
    if (!_editingDescription &&
        _descriptionController.text != nextDescription) {
      _descriptionController.text = nextDescription;
    }
    if (!widget.selected && _editingDescription) {
      _editingDescription = false;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _descriptionFocusNode.removeListener(_handleDescriptionFocusChange);
    _descriptionController.dispose();
    _focusNode.dispose();
    _descriptionFocusNode.dispose();
    _cardFocusNode.dispose();
    _urlFocusNode.dispose();
    super.dispose();
  }

  void _handleDescriptionFocusChange() {
    if (!_descriptionFocusNode.hasFocus && _editingDescription) {
      _submitDescription();
    }
  }

  void _startEditingDescription() {
    if (!widget.selected || widget.onSubmitDescription == null) return;
    setState(() {
      _editingDescription = true;
      _descriptionController.text = _payload.description ?? '';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _descriptionFocusNode.requestFocus();
      _descriptionController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _descriptionController.text.length,
      );
    });
  }

  void _submitDescription() {
    if (!_editingDescription) return;
    final next = _descriptionController.text.trim();
    setState(() => _editingDescription = false);
    if (next != (_payload.description ?? '').trim()) {
      widget.onSubmitDescription?.call(next);
    }
  }

  void _cancelDescription() {
    setState(() {
      _editingDescription = false;
      _descriptionController.text = _payload.description ?? '';
    });
  }

  void _startEditing() {
    if (!widget.selected) return;
    setState(() {
      _editing = true;
      _error = null;
      _controller.text = _payload.url;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    });
  }

  void _submit() {
    try {
      final url = normalizeLinkUrl(_controller.text).toString();
      setState(() {
        _editing = false;
        _error = null;
      });
      widget.onSubmitUrl(url);
    } on LinkUrlValidationException catch (error) {
      setState(() => _error = error.message);
    }
  }

  void _cancel() {
    setState(() {
      _editing = false;
      _error = null;
      _controller.text = _payload.url;
    });
  }

  KeyEventResult _handleCardKeyEvent(FocusNode node, KeyEvent event) {
    if (node != _cardFocusNode ||
        !_cardFocusNode.hasPrimaryFocus ||
        event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.space) {
      widget.onOpenInApp();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _handleUrlKeyEvent(FocusNode node, KeyEvent event) {
    if (node == _urlFocusNode &&
        _urlFocusNode.hasPrimaryFocus &&
        event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.space)) {
      _startEditing();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compactHeight = constraints.maxHeight < 128;
        final contentPadding = compactHeight
            ? const EdgeInsets.all(AppSpacing.xxs)
            : const EdgeInsets.all(AppSpacing.sm + AppSpacing.xxs);
        final showImage =
            constraints.maxHeight >= 180 && constraints.maxWidth >= 260;
        final hideBar = _hideInfoBar && (showImage || _livePreview);
        return MixScope.inherit(
          colors: AppMixTokens.colors(tokens),
          child: Box(
            style: AppStyles.surface
                .color(tokens.panel)
                .borderRadius(
                  BorderRadiusGeometryMix.value(
                    BorderRadius.circular(tokens.panelRadius),
                  ),
                ),
            child: Focus(
              key: const Key('link-card-keyboard-focus'),
              focusNode: _cardFocusNode,
              onKeyEvent: _handleCardKeyEvent,
              child: Semantics(
                container: true,
                focusable: true,
                label: _payload.title.isNotEmpty ? _payload.title : 'Link card',
                hint: 'Press Enter or Space to open. Tab to the URL to edit.',
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(tokens.panelRadius),
                  child: GestureDetector(
                    onDoubleTap: (_editing || _editingDescription)
                        ? null
                        : widget.onOpenInApp,
                    onSecondaryTapUp: widget.onSecondaryTap == null
                        ? null
                        : (details) =>
                              widget.onSecondaryTap!(details.globalPosition),
                    onPanUpdate: widget.onDragDelta == null
                        ? null
                        : (details) => widget.onDragDelta!(details.delta),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: widget.selected
                              ? tokens.selection
                              : tokens.panelBorder,
                        ),
                        borderRadius: BorderRadius.circular(tokens.panelRadius),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_livePreview && _payload.url.isNotEmpty)
                                Expanded(
                                  child: InlineEmbedFrame(url: _payload.url),
                                )
                              else if (showImage)
                                Expanded(child: _image()),
                              if (!hideBar)
                                Padding(
                                  padding: contentPadding,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (compactHeight ||
                                          constraints.maxWidth < 210)
                                        Row(
                                          children: [
                                            SizedBox(
                                              width: AppControlSize
                                                  .minimumHitTarget,
                                              height: AppControlSize
                                                  .minimumHitTarget,
                                              child: Semantics(
                                                label: 'Link actions',
                                                button: true,
                                                child: UiMenuButton<String>(
                                                  buttonKey: const Key(
                                                    'link-card-compact-actions',
                                                  ),
                                                  tooltip: 'Link actions',
                                                  icon: LucideIcons.ellipsis,
                                                  onSelected: (action) {
                                                    if (action == 'refresh') {
                                                      widget.onRefresh();
                                                    } else {
                                                      widget.onOpenExternal();
                                                    }
                                                  },
                                                  items: [
                                                    UiMenuAction(
                                                      value: 'refresh',
                                                      label: 'Refresh preview',
                                                      icon:
                                                          LucideIcons.refreshCw,
                                                      enabled: _payload
                                                          .url
                                                          .isNotEmpty,
                                                    ),
                                                    UiMenuAction(
                                                      value: 'external',
                                                      label: 'Open in browser',
                                                      icon: LucideIcons
                                                          .externalLink,
                                                      enabled: _payload
                                                          .url
                                                          .isNotEmpty,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            const SizedBox(
                                              width: AppSpacing.xxs,
                                            ),
                                            Expanded(child: _url()),
                                          ],
                                        )
                                      else ...[
                                        Row(
                                          children: [
                                            _favicon(),
                                            const SizedBox(
                                              width: AppSpacing.sm,
                                            ),
                                            Expanded(child: _title()),
                                            UiIconButton(
                                              key: const Key(
                                                'link-card-live-preview',
                                              ),
                                              onPressed: _payload.url.isEmpty
                                                  ? null
                                                  : () => setState(
                                                      () => _livePreview =
                                                          !_livePreview,
                                                    ),
                                              tooltip: _livePreview
                                                  ? 'Show link card'
                                                  : 'Preview website inside card',
                                              icon: _livePreview
                                                  ? LucideIcons.image
                                                  : LucideIcons.globe,
                                              selected: _livePreview,
                                              size: UiButtonSize.lg,
                                            ),
                                            UiIconButton(
                                              key: const Key(
                                                'link-card-refresh',
                                              ),
                                              onPressed: _payload.url.isEmpty
                                                  ? null
                                                  : widget.onRefresh,
                                              tooltip: 'Refresh preview',
                                              icon: LucideIcons.refreshCw,
                                              size: UiButtonSize.lg,
                                            ),
                                            UiIconButton(
                                              key: const Key(
                                                'link-card-external',
                                              ),
                                              onPressed: _payload.url.isEmpty
                                                  ? null
                                                  : widget.onOpenExternal,
                                              tooltip: 'Open in browser',
                                              icon: LucideIcons.externalLink,
                                              size: UiButtonSize.lg,
                                            ),
                                            if (showImage || _livePreview)
                                              UiIconButton(
                                                key: const Key(
                                                  'link-card-hide-bar',
                                                ),
                                                onPressed: () => setState(
                                                  () => _hideInfoBar = true,
                                                ),
                                                tooltip: 'Hide info bar',
                                                icon: LucideIcons.eyeOff,
                                                size: UiButtonSize.lg,
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: AppSpacing.xs),
                                        _url(),
                                      ],
                                      if (constraints.maxHeight >= 150 &&
                                          (_editingDescription ||
                                              _payload
                                                      .description
                                                      ?.isNotEmpty ==
                                                  true ||
                                              (widget.selected &&
                                                  widget.onSubmitDescription !=
                                                      null))) ...[
                                        const SizedBox(
                                          height:
                                              AppSpacing.xs + AppSpacing.xxs,
                                        ),
                                        _buildDescription(tokens),
                                      ],
                                      if (_error != null)
                                        Text(
                                          _error!,
                                          maxLines: 2,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall!
                                              .copyWith(color: tokens.danger),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          if (hideBar)
                            Positioned(
                              right: AppSpacing.xs,
                              bottom: AppSpacing.xs,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: tokens.panelElevated.withValues(
                                    alpha: 0.9,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.control,
                                  ),
                                  border: Border.all(color: tokens.panelBorder),
                                ),
                                child: UiIconButton(
                                  key: const Key('link-card-show-bar'),
                                  onPressed: () =>
                                      setState(() => _hideInfoBar = false),
                                  tooltip: 'Show info bar',
                                  icon: LucideIcons.eye,
                                  size: UiButtonSize.sm,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDescription(AppTokens tokens) {
    if (_editingDescription) {
      return Focus(
        onKeyEvent: (_, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          if (event.logicalKey == LogicalKeyboardKey.escape) {
            _cancelDescription();
            return KeyEventResult.handled;
          }
          final isCtrlOrMeta =
              HardwareKeyboard.instance.isControlPressed ||
              HardwareKeyboard.instance.isMetaPressed;
          if (isCtrlOrMeta &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
            _submitDescription();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: UiTextField(
          key: const Key('link-card-description-editor'),
          controller: _descriptionController,
          focusNode: _descriptionFocusNode,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          minLines: 2,
          maxLines: 5,
          hint: 'Tambahkan deskripsi...',
        ),
      );
    }

    final description = _payload.description?.trim() ?? '';
    final canEdit = widget.selected && widget.onSubmitDescription != null;
    if (description.isEmpty) {
      return GestureDetector(
        key: const Key('link-card-description-placeholder'),
        behavior: HitTestBehavior.opaque,
        onTap: canEdit ? _startEditingDescription : null,
        child: Text(
          'Tambahkan deskripsi...',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall!.copyWith(
            color: tokens.textMuted.withValues(alpha: 0.7),
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    }

    return GestureDetector(
      key: const Key('link-card-description'),
      behavior: HitTestBehavior.opaque,
      onDoubleTap: canEdit ? _startEditingDescription : null,
      child: Tooltip(
        message: description,
        child: Text(
          description,
          maxLines: 5,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
        ),
      ),
    );
  }

  Widget _image() {
    final tokens = context.appTokens;
    if (_payload.previewStatus == LinkPreviewStatus.loading) {
      return ColoredBox(
        color: tokens.panelElevated,
        child: const Center(
          child: UiProgressIndicator(semanticsLabel: 'Loading link preview'),
        ),
      );
    }
    final url = _payload.url.trim();
    if (url.isNotEmpty) {
      if (isDirectVideoUrl(url) ||
          (_payload.mediaType == 'video' &&
              (_payload.imageUrl?.trim().isEmpty ?? true))) {
        return InlineVideoCardWidget(
          key: ValueKey('link-card-video-preview-${widget.node.id}-$url'),
          sourcePath: '',
          networkUrl: url,
          posterPath: _payload.imageUrl,
          caption: _payload.title.isNotEmpty ? _payload.title : null,
          loop: _payload.isLooping,
          selected: widget.selected,
          onLoopChanged: widget.onToggleLoop,
          onOpenPlayer:
              widget.onOpenVideoPlayer ??
              () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => VideoPlayerScreen(
                    sourcePath: '',
                    networkUrl: url,
                    caption: _payload.title.isNotEmpty ? _payload.title : null,
                    onDownload: widget.onDownloadVideo,
                  ),
                ),
              ),
          onDownload: widget.onDownloadVideo,
          onDragDelta: widget.onDragDelta,
        );
      }
      if (isDirectAudioUrl(url) || _payload.mediaType == 'audio') {
        final fallbackTitle = Uri.tryParse(url)?.pathSegments.lastOrNull;
        return InlineAudioCardWidget(
          key: ValueKey('link-card-audio-preview-${widget.node.id}-$url'),
          networkUrl: url,
          title: _payload.title.isNotEmpty
              ? _payload.title
              : (fallbackTitle?.isNotEmpty == true ? fallbackTitle! : 'Audio'),
          artist: _payload.siteName ?? '',
          description: _payload.description ?? '',
          durationText: '',
          looping: _payload.isLooping,
          onDragDelta: widget.onDragDelta,
        );
      }
      if (isDirectPdfUrl(url) || _payload.mediaType == 'pdf') {
        return InlineEmbedFrame(
          key: ValueKey('link-card-pdf-preview-${widget.node.id}-$url'),
          url: url,
        );
      }
    }
    final declaredImageUrl = _payload.imageUrl?.trim();
    final imageUrl = isDirectImageUrl(url)
        ? url
        : declaredImageUrl?.isNotEmpty == true
        ? declaredImageUrl
        : null;
    if (imageUrl != null) {
      // Collaborator-stored image URLs must normalize to a public
      // http(s) target before any automatic fetch; otherwise show the
      // fallback instead of issuing a request to a private host.
      final proxyUri = normalizeLinkPreviewAssetUri(imageUrl);
      final safeUri = proxyUri != null
          ? tryNormalizeLinkUrl(proxyUri.toString())
          : tryNormalizeLinkUrl(imageUrl);
      final resolved = safeUri ?? proxyUri;
      if (resolved != null) {
        return Image.network(
          resolved.toString(),
          fit: BoxFit.cover,
          webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
          errorBuilder: (_, _, _) => _imageFallback(),
        );
      }
    }
    return _imageFallback();
  }

  Widget _imageFallback() {
    final icon = switch (_payload.mediaType) {
      'video' => LucideIcons.film,
      'audio' => LucideIcons.music,
      'pdf' => LucideIcons.fileText,
      'image' => LucideIcons.image,
      'file' => LucideIcons.file,
      _ => LucideIcons.globe,
    };
    final tokens = context.appTokens;
    return ColoredBox(
      color: tokens.panelElevated,
      child: Center(child: Icon(icon, color: tokens.textMuted, size: 40)),
    );
  }

  Widget _favicon() {
    final favicon = tryNormalizeLinkUrl(_payload.faviconUrl);
    if (_payload.faviconUrl?.isNotEmpty == true && favicon != null) {
      return Image.network(
        favicon.toString(),
        width: 18,
        height: 18,
        errorBuilder: (_, _, _) => const Icon(LucideIcons.link, size: 18),
      );
    }
    return Icon(LucideIcons.link, color: context.appTokens.info, size: 18);
  }

  Widget _title() {
    final hostname = Uri.tryParse(_payload.url)?.host ?? '';
    final title = _payload.title.isNotEmpty
        ? _payload.title
        : _payload.siteName?.isNotEmpty == true
        ? _payload.siteName!
        : hostname.isNotEmpty
        ? hostname
        : 'Link Card';
    return Tooltip(
      message: title,
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelLarge!.copyWith(
          color: context.appTokens.text,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _url() {
    if (_editing) {
      return Focus(
        onKeyEvent: (_, event) {
          if (event.logicalKey == LogicalKeyboardKey.escape) {
            _cancel();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppControlSize.minimumHitTarget,
          ),
          child: UiTextField(
            key: const Key('link-card-url-editor'),
            controller: _controller,
            focusNode: _focusNode,
            onSubmitted: (_) => _submit(),
            textInputAction: TextInputAction.done,
            hint: 'https://example.com',
          ),
        ),
      );
    }
    final hostname = Uri.tryParse(_payload.url)?.host;
    final label = _payload.url.isEmpty
        ? 'Double-click untuk memasukkan URL'
        : hostname ?? _payload.url;
    return Focus(
      key: const Key('link-card-url-keyboard-focus'),
      focusNode: _urlFocusNode,
      canRequestFocus: widget.selected,
      skipTraversal: !widget.selected,
      onKeyEvent: _handleUrlKeyEvent,
      child: Semantics(
        button: true,
        enabled: widget.selected,
        label: 'Edit URL: $label',
        hint: 'Press Enter or Space to edit URL.',
        onTap: widget.selected ? _startEditing : null,
        child: GestureDetector(
          key: const Key('link-card-url'),
          behavior: HitTestBehavior.opaque,
          onDoubleTap: _startEditing,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppControlSize.minimumHitTarget,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Tooltip(
                message: _payload.url.isEmpty ? label : _payload.url,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall!.copyWith(
                    color: _payload.previewStatus == LinkPreviewStatus.error
                        ? context.appTokens.danger
                        : context.appTokens.textMuted,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
