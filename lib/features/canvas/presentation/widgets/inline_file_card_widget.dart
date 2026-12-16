import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'file_preview/document_preview_parser.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/file_preview_type.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/transient_file_source_resolver.dart';
import 'package:varian/features/media/image_ingest_converter.dart';

/// Interactive canvas card for [FilePayload] with inline scrollable PDF preview,
/// page navigation, and direct file/URL attachment right on the card.
class InlineFileCardWidget extends StatefulWidget {
  final FilePayload payload;
  final double nodeHeight;
  final TransientFileSourceResolver sourceResolver;
  final bool readOnly;
  final VoidCallback onSelect;
  final VoidCallback onOpenFullPreview;
  final VoidCallback onPickFile;
  final ValueChanged<String> onSubmitUrl;
  final ValueChanged<bool>? onToggleInlinePreview;
  final ValueChanged<bool>? onTogglePin;
  final bool isFullPreview;
  final Widget? fullPreviewChild;
  final VoidCallback? onCloseFullPreview;

  const InlineFileCardWidget({
    super.key,
    required this.payload,
    required this.nodeHeight,
    required this.sourceResolver,
    this.readOnly = false,
    required this.onSelect,
    required this.onOpenFullPreview,
    required this.onPickFile,
    required this.onSubmitUrl,
    this.onToggleInlinePreview,
    this.onTogglePin,
    this.isFullPreview = false,
    this.fullPreviewChild,
    this.onCloseFullPreview,
  });

  static bool hasFileSource(FilePayload payload) =>
      (payload.artifactReference?.trim().isNotEmpty ?? false) ||
      (payload.storagePath?.trim().isNotEmpty ?? false) ||
      (payload.localPath?.trim().isNotEmpty ?? false) ||
      (payload.base64Data?.trim().isNotEmpty ?? false) ||
      (payload.remoteUrl?.trim().isNotEmpty ?? false) ||
      (payload.assetId?.trim().isNotEmpty ?? false);

  @override
  State<InlineFileCardWidget> createState() => _InlineFileCardWidgetState();
}

class _InlineFileCardWidgetState extends State<InlineFileCardWidget> {
  final PdfViewerController _pdfController = PdfViewerController();
  final TextEditingController _urlController = TextEditingController();
  Uint8List? _pdfBytes;
  bool _loadingPdf = false;
  String? _pdfError;
  int _currentPage = 1;
  int _pageCount = 0;
  bool _editingUrl = false;

  bool get _isPdf => classifyFilePreview(widget.payload) == FilePreviewType.pdf;
  Future<Widget?>? _preview;

  Future<Widget?> _buildFileSample() async {
    final payload = widget.payload;
    final type = classifyFilePreview(payload);
    if (type != FilePreviewType.text &&
        type != FilePreviewType.document &&
        type != FilePreviewType.image &&
        type != FilePreviewType.html) {
      return null;
    }
    final bytes = await widget.sourceResolver.resolveBytes(
      payload,
      maxBytes: 8 * 1024 * 1024,
    );
    if (bytes == null || bytes.isEmpty) return null;
    if (type == FilePreviewType.image) {
      if (normalizedFileExtension(payload) == 'svg' && isSafeSvgBytes(bytes)) {
        return SvgPicture.memory(
          bytes,
          fit: BoxFit.contain,
          placeholderBuilder: (_) => const Icon(LucideIcons.file),
        );
      }
      return Image.memory(
        bytes,
        fit: BoxFit.contain,
        cacheWidth: 640,
        errorBuilder: (_, _, _) => const Icon(LucideIcons.file),
      );
    }
    final sample = type == FilePreviewType.document
        ? parseDocumentPreview(
            bytes,
            payload.fileExtension,
          ).sections.take(4).join('\n')
        : utf8.decode(
            Uint8List.sublistView(bytes, 0, math.min(bytes.length, 2048)),
            allowMalformed: true,
          );
    if (sample.trim().isEmpty) return null;
    return Align(
      alignment: Alignment.topLeft,
      child: Text(
        sample.substring(0, math.min(sample.length, 2048)),
        maxLines: 8,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, height: 1.45),
      ),
    );
  }

  bool get _hasSource => InlineFileCardWidget.hasFileSource(widget.payload);
  bool get _hasFullPreview =>
      widget.isFullPreview && widget.fullPreviewChild != null;
  bool get _showInlinePdf =>
      !_hasFullPreview &&
      _isPdf &&
      _hasSource &&
      (widget.payload.isPinned || widget.nodeHeight >= 180.0);

  @override
  void initState() {
    super.initState();
    if (_showInlinePdf) {
      unawaited(_loadPdfBytes());
    }
  }

  @override
  void didUpdateWidget(covariant InlineFileCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sourceChanged =
        oldWidget.payload.artifactReference !=
            widget.payload.artifactReference ||
        oldWidget.payload.storagePath != widget.payload.storagePath ||
        oldWidget.payload.localPath != widget.payload.localPath ||
        oldWidget.payload.base64Data != widget.payload.base64Data ||
        oldWidget.payload.remoteUrl != widget.payload.remoteUrl ||
        oldWidget.payload.assetId != widget.payload.assetId;
    if (sourceChanged ||
        oldWidget.sourceResolver != widget.sourceResolver ||
        oldWidget.payload.fileExtension != widget.payload.fileExtension) {
      _preview = null;
      _pdfBytes = null;
      _pdfError = null;
      _pageCount = 0;
      _currentPage = 1;
    }
    if (_showInlinePdf &&
        _pdfBytes == null &&
        !_loadingPdf &&
        _pdfError == null) {
      unawaited(_loadPdfBytes());
    }
  }

  Future<void> _loadPdfBytes() async {
    setState(() {
      _loadingPdf = true;
      _pdfError = null;
    });
    try {
      final bytes = await widget.sourceResolver.resolveBytes(widget.payload);
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) {
        setState(() {
          _loadingPdf = false;
          _pdfError = 'Unable to load PDF bytes.';
        });
        return;
      }
      setState(() {
        _pdfBytes = bytes;
        _loadingPdf = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingPdf = false;
        _pdfError = 'Failed to load PDF preview.';
      });
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  void _handlePickFile() {
    if (widget.readOnly) return;
    widget.onSelect();
    widget.onPickFile();
  }

  void _startEditingUrl() {
    widget.onSelect();
    setState(() {
      _editingUrl = true;
      _urlController.text = widget.payload.remoteUrl ?? '';
    });
  }

  void _submitInlineUrl() {
    if (widget.readOnly) return;
    final raw = _urlController.text.trim();
    if (raw.isEmpty) return;
    widget.onSelect();
    if (_editingUrl) {
      setState(() => _editingUrl = false);
    }
    widget.onSubmitUrl(raw);
  }

  Widget _buildInlineUrlBar(AppTokens tokens) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs,
      ),
      color: tokens.panelElevated,
      child: Row(
        children: [
          Expanded(
            child: UiTextField(
              key: const ValueKey('inline-file-url-field'),
              controller: _urlController,
              hint: 'https://example.com/file.pdf',
              autofocus: true,
              onSubmitted: (_) => _submitInlineUrl(),
            ),
          ),
          const SizedBox(width: AppSpacing.xxs),
          UiButton(
            key: const ValueKey('inline-file-url-save'),
            size: UiButtonSize.sm,
            variant: UiButtonVariant.primary,
            onPressed: _submitInlineUrl,
            child: const Text('Save'),
          ),
          UiIconButton(
            icon: LucideIcons.x,
            tooltip: 'Cancel',
            size: UiButtonSize.sm,
            onPressed: () => setState(() => _editingUrl = false),
          ),
        ],
      ),
    );
  }

  Widget _buildUniversalEmptyCard(
    BuildContext context,
    AppTokens tokens,
    BoxConstraints constraints,
  ) {
    final tight = constraints.maxHeight < 152;
    final gap = tight ? AppSpacing.xs : AppSpacing.sm;
    final verticalPad = tight ? AppSpacing.xs : AppSpacing.md;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: verticalPad,
      ),
      child: Center(
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.xs),
                    decoration: BoxDecoration(
                      color: tokens.accentSoft,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    child: Icon(
                      LucideIcons.fileText,
                      size: AppIconSize.regular,
                      color: tokens.accent,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Media, File & Link',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge?.copyWith(
                            color: tokens.text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Foto, Video, Audio, 3D GLB, PDF/Doc, atau URL',
                          maxLines: tight ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.textMuted,
                            fontSize: AppTypography.compactMetadataSize,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: gap),
              UiButton(
                key: const ValueKey('universal-card-upload-file'),
                size: UiButtonSize.sm,
                variant: UiButtonVariant.primary,
                mainAxisSize: MainAxisSize.max,
                prefix: const Icon(
                  LucideIcons.upload,
                  size: AppIconSize.compact,
                ),
                onPressed: widget.readOnly ? null : _handlePickFile,
                child: const Text('Upload File'),
              ),
              SizedBox(height: gap),
              Row(
                children: [
                  Expanded(
                    child: UiTextField(
                      key: const ValueKey('universal-card-url-input'),
                      controller: _urlController,
                      hint: 'Paste link (YouTube, web, media, file)...',
                      enabled: !widget.readOnly,
                      readOnly: widget.readOnly,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.done,
                      onSubmitted: widget.readOnly
                          ? null
                          : (_) => _submitInlineUrl(),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  UiIconButton(
                    key: const ValueKey('universal-card-url-submit'),
                    icon: LucideIcons.arrowRight,
                    tooltip: 'Attach link',
                    variant: UiButtonVariant.secondary,
                    size: UiButtonSize.sm,
                    onPressed: widget.readOnly ? null : _submitInlineUrl,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactEmptyCard(
    BuildContext context,
    AppTokens tokens,
    FilePayload payload,
    BoxConstraints constraints,
  ) {
    final compact = constraints.maxWidth < 185;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: Row(
        children: [
          Icon(LucideIcons.fileText, size: 18, color: tokens.accent),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              payload.fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: tokens.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (!widget.readOnly) ...[
            if (!compact) ...[
              UiButton(
                size: UiButtonSize.sm,
                variant: UiButtonVariant.primary,
                onPressed: _handlePickFile,
                child: const Text('Pick File'),
              ),
              const SizedBox(width: AppSpacing.xxs),
            ] else
              UiIconButton(
                icon: LucideIcons.upload,
                tooltip: 'Pick File',
                size: UiButtonSize.sm,
                onPressed: _handlePickFile,
              ),
            if (constraints.maxWidth >= 140)
              UiIconButton(
                icon: LucideIcons.link,
                tooltip: 'Paste File URL',
                size: UiButtonSize.sm,
                onPressed: _startEditingUrl,
              ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final payload = widget.payload;

    if (!_hasSource) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(
            color: payload.isPinned ? tokens.accent : tokens.panelBorder,
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final effectiveHeight = widget.nodeHeight > 0
                ? math.min(constraints.maxHeight, widget.nodeHeight)
                : constraints.maxHeight;
            final useUniversal =
                effectiveHeight >= 120 && constraints.maxWidth >= 200;
            if (useUniversal) {
              return _buildUniversalEmptyCard(context, tokens, constraints);
            }
            if (_editingUrl) {
              return Center(child: _buildInlineUrlBar(tokens));
            }
            return _buildCompactEmptyCard(
              context,
              tokens,
              payload,
              constraints,
            );
          },
        ),
      );
    }

    final header = Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: (_showInlinePdf || _hasFullPreview)
            ? Border(bottom: BorderSide(color: tokens.panelBorder))
            : null,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showSecondaryActions = constraints.maxWidth >= 200;
          final showInlineToggle =
              !_hasFullPreview &&
              _isPdf &&
              widget.onToggleInlinePreview != null &&
              !payload.isPinned &&
              constraints.maxWidth >= 145;
          return Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: _isPdf ? tokens.danger : tokens.accent,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                ),
                child: Text(
                  payload.fileExtension.isEmpty
                      ? 'FILE'
                      : payload.fileExtension.toUpperCase(),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 10,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      payload.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      _showInlinePdf && _pageCount > 0
                          ? '${payload.fileSizeText} · Page $_currentPage/$_pageCount'
                          : payload.fileSizeText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.textMuted,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              if (!widget.readOnly && showSecondaryActions)
                UiIconButton(
                  icon: LucideIcons.link,
                  tooltip: 'Set File URL',
                  size: UiButtonSize.sm,
                  onPressed: _startEditingUrl,
                ),
              if (payload.remoteUrl?.trim().isNotEmpty == true &&
                  showSecondaryActions)
                UiIconButton(
                  icon: LucideIcons.copy,
                  tooltip: 'Copy File URL',
                  size: UiButtonSize.sm,
                  onPressed: () {
                    unawaited(
                      Clipboard.setData(
                        ClipboardData(text: payload.remoteUrl!),
                      ),
                    );
                    showUiToast(context, 'File URL copied');
                  },
                ),
              if (showInlineToggle)
                UiIconButton(
                  icon: _showInlinePdf
                      ? LucideIcons.minimize2
                      : LucideIcons.fileText,
                  tooltip: _showInlinePdf
                      ? 'Collapse PDF'
                      : 'Inline PDF Preview',
                  size: UiButtonSize.sm,
                  onPressed: () {
                    widget.onSelect();
                    widget.onToggleInlinePreview!(!_showInlinePdf);
                  },
                ),
              if (!widget.readOnly &&
                  widget.onTogglePin != null &&
                  constraints.maxWidth >= 145)
                UiIconButton(
                  key: const ValueKey('file-card-pin-button'),
                  icon: LucideIcons.pin,
                  tooltip: payload.isPinned
                      ? 'Unpin File Card'
                      : 'Pin File Card (Always Open & Fixed)',
                  size: UiButtonSize.sm,
                  selected: payload.isPinned,
                  onPressed: () {
                    widget.onSelect();
                    widget.onTogglePin!(!payload.isPinned);
                  },
                ),
              if (constraints.maxWidth >= 110)
                UiIconButton(
                  key: const ValueKey('file-card-full-preview-button'),
                  icon: _hasFullPreview
                      ? LucideIcons.minimize2
                      : LucideIcons.maximize2,
                  tooltip: _hasFullPreview
                      ? 'Exit Full Preview'
                      : 'Open Full Preview',
                  size: UiButtonSize.sm,
                  selected: _hasFullPreview,
                  onPressed: () {
                    widget.onSelect();
                    if (_hasFullPreview) {
                      (widget.onCloseFullPreview ?? widget.onOpenFullPreview)();
                    } else {
                      widget.onOpenFullPreview();
                    }
                  },
                ),
            ],
          );
        },
      ),
    );

    if (_hasFullPreview) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: payload.isPinned ? tokens.accent : tokens.panelBorder,
            ),
          ),
          child: Column(
            children: [
              header,
              if (_editingUrl) _buildInlineUrlBar(tokens),
              Expanded(child: widget.fullPreviewChild!),
            ],
          ),
        ),
      );
    }

    if (!_showInlinePdf) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: payload.isPinned ? tokens.accent : tokens.panelBorder,
            ),
          ),
          child: _editingUrl
              ? _buildInlineUrlBar(tokens)
              : LayoutBuilder(
                  builder: (context, box) {
                    if (!box.hasBoundedHeight ||
                        box.maxHeight < 108 ||
                        !_hasSource ||
                        _isPdf) {
                      return header;
                    }
                    return Column(
                      children: [
                        header,
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: widget.onSelect,
                            onDoubleTap: widget.onOpenFullPreview,
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              child: FutureBuilder<Widget?>(
                                future: _preview ??= _buildFileSample(),
                                builder: (context, snapshot) =>
                                    snapshot.data ??
                                    Center(
                                      child: Icon(switch (classifyFilePreview(
                                        payload,
                                      )) {
                                        FilePreviewType.video =>
                                          LucideIcons.video,
                                        FilePreviewType.audio =>
                                          LucideIcons.music,
                                        FilePreviewType.document =>
                                          LucideIcons.fileText,
                                        _ => LucideIcons.file,
                                      }, color: tokens.textMuted),
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(
            color: payload.isPinned ? tokens.accent : tokens.panelBorder,
          ),
        ),
        child: Column(
          children: [
            header,
            if (_editingUrl) _buildInlineUrlBar(tokens),
            Expanded(child: _buildPdfBody(tokens)),
          ],
        ),
      ),
    );
  }

  Widget _buildPdfBody(AppTokens tokens) {
    if (_loadingPdf) {
      return const Center(
        child: UiProgressIndicator(semanticsLabel: 'Loading PDF preview'),
      );
    }
    if (_pdfError != null || _pdfBytes == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.fileWarning, size: 24, color: tokens.warning),
              const SizedBox(height: AppSpacing.xs),
              Text(
                _pdfError ?? 'PDF preview unavailable',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
              ),
              const SizedBox(height: AppSpacing.xs),
              UiButton(
                size: UiButtonSize.sm,
                variant: UiButtonVariant.outline,
                onPressed: widget.onOpenFullPreview,
                child: const Text('Open Viewer'),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        PdfViewer.data(
          _pdfBytes!,
          sourceName: widget.payload.fileName,
          controller: _pdfController,
          params: PdfViewerParams(
            backgroundColor: tokens.canvas,
            onViewerReady: (document, controller) {
              if (!mounted) return;
              setState(() {
                _pageCount = document.pages.length;
                _currentPage = controller.pageNumber ?? 1;
              });
            },
            onPageChanged: (pageNumber) {
              if (!mounted || pageNumber == null) return;
              setState(() => _currentPage = pageNumber);
            },
          ),
        ),
        if (_pageCount > 1)
          Positioned(
            right: AppSpacing.xs,
            bottom: AppSpacing.xs,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.panelElevated.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(color: tokens.panelBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  UiIconButton(
                    icon: LucideIcons.chevronUp,
                    tooltip: 'Previous Page',
                    size: UiButtonSize.sm,
                    onPressed: _currentPage > 1
                        ? () => unawaited(
                            _pdfController.goToPage(
                              pageNumber: _currentPage - 1,
                            ),
                          )
                        : null,
                  ),
                  Text(
                    '$_currentPage/$_pageCount',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  UiIconButton(
                    icon: LucideIcons.chevronDown,
                    tooltip: 'Next Page',
                    size: UiButtonSize.sm,
                    onPressed: _currentPage < _pageCount
                        ? () => unawaited(
                            _pdfController.goToPage(
                              pageNumber: _currentPage + 1,
                            ),
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
