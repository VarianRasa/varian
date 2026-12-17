import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:just_audio/just_audio.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/document_preview_parser.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/file_preview_type.dart';
import 'package:varian/features/export/data/export_file_saver.dart';
import 'package:varian/features/media/image_ingest_converter.dart';
import 'package:varian/features/notes/domain/workspace_note_attachments.dart';
import 'package:video_player/video_player.dart';

/// Inline attachment card & multi-format live preview for Notes embeds.
///
/// Supports images (PNG/JPEG/GIF/WebP/BMP/AVIF/SVG), PDFs, structured Office
/// documents, text/code/config files, audio, video, ZIP archives, 3D models,
/// and arbitrary binary files, alongside working per-embed settings.
class NoteAttachmentPreviewWidget extends StatefulWidget {
  const NoteAttachmentPreviewWidget({
    required this.attachment,
    required this.bytes,
    required this.isLoading,
    required this.hasLoadError,
    required this.settings,
    required this.onUpdateSettings,
    required this.onOpenFullPreview,
    required this.onDelete,
    this.onRetryLoad,
    super.key,
  });

  final WorkspaceNoteAttachment attachment;
  final Uint8List? bytes;
  final bool isLoading;
  final bool hasLoadError;
  final NoteAttachmentSettings settings;
  final ValueChanged<NoteAttachmentSettings> onUpdateSettings;
  final Future<void> Function() onOpenFullPreview;
  final Future<void> Function() onDelete;
  final VoidCallback? onRetryLoad;

  @override
  State<NoteAttachmentPreviewWidget> createState() =>
      _NoteAttachmentPreviewWidgetState();
}

class _NoteAttachmentPreviewWidgetState
    extends State<NoteAttachmentPreviewWidget> {
  String get _extension {
    final name = widget.attachment.originalName.trim();
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  FilePreviewType get _previewCategory {
    if (widget.attachment.type == WorkspaceNoteAttachmentType.pdf) {
      return FilePreviewType.pdf;
    }
    if (widget.attachment.type.isImage) {
      return FilePreviewType.image;
    }
    return classifyFilePreview(
      FilePayload(
        fileName: widget.attachment.originalName,
        fileExtension: _extension,
        fileSizeText: _formatBytes(widget.attachment.sizeBytes),
      ),
    );
  }

  double _maxWidthFor(NoteAttachmentPreviewSize size) => switch (size) {
    NoteAttachmentPreviewSize.compact => 340,
    NoteAttachmentPreviewSize.medium => 560,
    NoteAttachmentPreviewSize.full => double.infinity,
  };

  double _maxPreviewHeightFor(NoteAttachmentPreviewSize size) => switch (size) {
    NoteAttachmentPreviewSize.compact => 190,
    NoteAttachmentPreviewSize.medium => 300,
    NoteAttachmentPreviewSize.full => 440,
  };

  Alignment _alignmentFor(NoteAttachmentAlign align) => switch (align) {
    NoteAttachmentAlign.left => Alignment.centerLeft,
    NoteAttachmentAlign.center => Alignment.center,
    NoteAttachmentAlign.right => Alignment.centerRight,
  };

  IconData _iconForAttachment() => switch (_previewCategory) {
    FilePreviewType.image => shadcn.LucideIcons.image,
    FilePreviewType.pdf ||
    FilePreviewType.document => shadcn.LucideIcons.fileText,
    FilePreviewType.audio => shadcn.LucideIcons.music,
    FilePreviewType.video => shadcn.LucideIcons.video,
    FilePreviewType.text ||
    FilePreviewType.html => shadcn.LucideIcons.fileCode2,
    FilePreviewType.external => switch (_extension) {
      'zip' || 'rar' || '7z' || 'tar' || 'gz' => shadcn.LucideIcons.archive,
      'glb' || 'gltf' || 'obj' => shadcn.LucideIcons.box,
      _ => shadcn.LucideIcons.file,
    },
  };

  String _typeBadgeLabel() {
    if (_extension.isNotEmpty) return _extension.toUpperCase();
    return widget.attachment.effectiveMimeType.split('/').last.toUpperCase();
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _saveCopy() async {
    final bytes = widget.bytes;
    if (bytes == null || bytes.isEmpty) {
      if (mounted) {
        showUiToast(
          context,
          'Attachment bytes are still loading.',
          variant: UiToastVariant.warning,
        );
      }
      return;
    }
    try {
      final outcome = await ExportFileSaver().save(
        fileName: widget.attachment.originalName,
        bytes: bytes,
        mimeType: widget.attachment.effectiveMimeType,
        dialogTitle: 'Save attachment',
      );
      if (mounted && outcome == ExportSaveOutcome.saved) {
        showUiToast(context, 'Saved ${widget.attachment.originalName}.');
      }
    } catch (_) {
      if (mounted) {
        showUiToast(
          context,
          'Could not export attachment.',
          variant: UiToastVariant.error,
        );
      }
    }
  }

  Future<void> _openSettingsDialog() async {
    var draft = widget.settings;
    final captionController = TextEditingController(text: draft.caption);
    try {
      final applied = await showUiDialog<NoteAttachmentSettings>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setModalState) {
            final tokens = context.appTokens;
            return UiDialog(
              builder: (context, _) => SingleChildScrollView(
                padding: AppResponsive.dialogPadding(context),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppDialogHeader(
                      title: 'Attachment settings',
                      subtitle:
                          '${widget.attachment.originalName} (${_formatBytes(widget.attachment.sizeBytes)})',
                      icon: _iconForAttachment(),
                      onClose: () => Navigator.of(dialogContext).pop(),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Display mode',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: tokens.textMuted,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        for (final mode in NoteAttachmentDisplayMode.values)
                          UiButton(
                            key: ValueKey(
                              'attachment-setting-display-${mode.name}',
                            ),
                            variant: draft.displayMode == mode
                                ? UiButtonVariant.primary
                                : UiButtonVariant.outline,
                            size: UiButtonSize.sm,
                            onPressed: () => setModalState(
                              () => draft = draft.copyWith(displayMode: mode),
                            ),
                            child: Text(
                              mode == NoteAttachmentDisplayMode.preview
                                  ? 'Inline preview'
                                  : 'Compact card',
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Width',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: tokens.textMuted,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        for (final size in NoteAttachmentPreviewSize.values)
                          UiButton(
                            key: ValueKey(
                              'attachment-setting-size-${size.name}',
                            ),
                            variant: draft.previewSize == size
                                ? UiButtonVariant.primary
                                : UiButtonVariant.outline,
                            size: UiButtonSize.sm,
                            onPressed: () => setModalState(
                              () => draft = draft.copyWith(previewSize: size),
                            ),
                            child: Text(switch (size) {
                              NoteAttachmentPreviewSize.compact => 'Compact',
                              NoteAttachmentPreviewSize.medium => 'Medium',
                              NoteAttachmentPreviewSize.full => 'Full width',
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Alignment',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: tokens.textMuted,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        for (final align in NoteAttachmentAlign.values)
                          UiButton(
                            key: ValueKey(
                              'attachment-setting-align-${align.name}',
                            ),
                            variant: draft.align == align
                                ? UiButtonVariant.primary
                                : UiButtonVariant.outline,
                            size: UiButtonSize.sm,
                            onPressed: () => setModalState(
                              () => draft = draft.copyWith(align: align),
                            ),
                            child: Text(switch (align) {
                              NoteAttachmentAlign.left => 'Left',
                              NoteAttachmentAlign.center => 'Center',
                              NoteAttachmentAlign.right => 'Right',
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Caption',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: tokens.textMuted,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    UiTextField(
                      key: const ValueKey('attachment-setting-caption-field'),
                      controller: captionController,
                      hint: 'Add an optional caption…',
                      onChanged: (value) =>
                          draft = draft.copyWith(caption: value),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        UiButton(
                          variant: UiButtonVariant.outline,
                          size: UiButtonSize.sm,
                          prefix: const Icon(
                            shadcn.LucideIcons.maximize2,
                            size: 14,
                          ),
                          onPressed: () {
                            Navigator.of(dialogContext).pop();
                            unawaited(widget.onOpenFullPreview());
                          },
                          child: const Text('Open full preview'),
                        ),
                        UiButton(
                          variant: UiButtonVariant.outline,
                          size: UiButtonSize.sm,
                          prefix: const Icon(
                            shadcn.LucideIcons.download,
                            size: 14,
                          ),
                          onPressed: () => unawaited(_saveCopy()),
                          child: const Text('Save copy'),
                        ),
                        UiButton(
                          variant: UiButtonVariant.ghost,
                          size: UiButtonSize.sm,
                          onPressed: () {
                            captionController.clear();
                            setModalState(
                              () => draft = const NoteAttachmentSettings(),
                            );
                          },
                          child: const Text('Reset defaults'),
                        ),
                      ],
                    ),
                    const AppDivider(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                    ),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        UiButton(
                          variant: UiButtonVariant.destructive,
                          size: UiButtonSize.sm,
                          prefix: const Icon(
                            shadcn.LucideIcons.trash2,
                            size: 14,
                          ),
                          onPressed: () {
                            Navigator.of(dialogContext).pop();
                            unawaited(widget.onDelete());
                          },
                          child: const Text('Delete attachment'),
                        ),
                        Wrap(
                          spacing: AppSpacing.sm,
                          children: [
                            UiButton(
                              variant: UiButtonVariant.ghost,
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
                              child: const Text('Cancel'),
                            ),
                            UiButton(
                              key: const ValueKey(
                                'attachment-setting-apply-btn',
                              ),
                              onPressed: () => Navigator.of(dialogContext).pop(
                                draft.copyWith(caption: captionController.text),
                              ),
                              child: const Text('Apply'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
      if (applied != null && mounted) {
        widget.onUpdateSettings(applied);
      }
    } finally {
      captionController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final settings = widget.settings;
    final maxWidth = _maxWidthFor(settings.previewSize);
    final alignment = _alignmentFor(settings.align);
    final hasCaption = settings.caption.trim().isNotEmpty;

    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          key: ValueKey('note-attachment-${widget.attachment.id}'),
          margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(AppRadius.panel),
            border: Border.all(color: tokens.panelBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeaderBar(context, tokens),
              if (settings.displayMode == NoteAttachmentDisplayMode.preview)
                Container(
                  color: tokens.canvas,
                  child: _buildBodyPreview(context, tokens),
                ),
              if (hasCaption)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.panelElevated,
                    border: Border(top: BorderSide(color: tokens.panelBorder)),
                  ),
                  child: Text(
                    settings.caption.trim(),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderBar(BuildContext context, AppTokens tokens) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: widget.settings.displayMode == NoteAttachmentDisplayMode.preview
            ? Border(bottom: BorderSide(color: tokens.panelBorder))
            : null,
      ),
      child: Row(
        children: [
          Icon(_iconForAttachment(), size: 16, color: tokens.accent),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: InkWell(
              onTap: () => unawaited(widget.onOpenFullPreview()),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.attachment.originalName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    '${_typeBadgeLabel()} - ${_formatBytes(widget.attachment.sizeBytes)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
          UiIconButton(
            tooltip:
                widget.settings.displayMode == NoteAttachmentDisplayMode.preview
                ? 'Collapse to card'
                : 'Expand preview',
            size: UiButtonSize.sm,
            variant: UiButtonVariant.ghost,
            onPressed: () {
              final nextMode =
                  widget.settings.displayMode ==
                      NoteAttachmentDisplayMode.preview
                  ? NoteAttachmentDisplayMode.card
                  : NoteAttachmentDisplayMode.preview;
              widget.onUpdateSettings(
                widget.settings.copyWith(displayMode: nextMode),
              );
            },
            icon:
                widget.settings.displayMode == NoteAttachmentDisplayMode.preview
                ? shadcn.LucideIcons.minimize2
                : shadcn.LucideIcons.eye,
          ),
          UiIconButton(
            tooltip: 'Open preview',
            size: UiButtonSize.sm,
            variant: UiButtonVariant.ghost,
            onPressed: () => unawaited(widget.onOpenFullPreview()),
            icon: shadcn.LucideIcons.maximize2,
          ),
          UiIconButton(
            tooltip: 'Save file',
            size: UiButtonSize.sm,
            variant: UiButtonVariant.ghost,
            onPressed: widget.bytes == null
                ? null
                : () => unawaited(_saveCopy()),
            icon: shadcn.LucideIcons.download,
          ),
          UiIconButton(
            key: ValueKey('note-attachment-settings-${widget.attachment.id}'),
            tooltip: 'Attachment settings',
            size: UiButtonSize.sm,
            variant: UiButtonVariant.ghost,
            onPressed: () => unawaited(_openSettingsDialog()),
            icon: shadcn.LucideIcons.slidersHorizontal,
          ),
          UiIconButton(
            tooltip: 'Delete attachment',
            size: UiButtonSize.sm,
            variant: UiButtonVariant.ghost,
            onPressed: () => unawaited(widget.onDelete()),
            icon: shadcn.LucideIcons.trash2,
          ),
        ],
      ),
    );
  }

  Widget _buildBodyPreview(BuildContext context, AppTokens tokens) {
    final bytes = widget.bytes;
    if (bytes == null) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            if (widget.isLoading) ...[
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Loading attachment preview…',
                  style: TextStyle(color: tokens.textMuted, fontSize: 12.5),
                ),
              ),
            ] else ...[
              Icon(
                shadcn.LucideIcons.circleAlert,
                size: 16,
                color: tokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  widget.hasLoadError
                      ? 'Preview bytes unavailable right now.'
                      : 'Attachment ready to load.',
                  style: TextStyle(color: tokens.textMuted, fontSize: 12.5),
                ),
              ),
              if (widget.onRetryLoad != null)
                UiButton(
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  onPressed: widget.onRetryLoad,
                  child: const Text('Retry'),
                ),
            ],
          ],
        ),
      );
    }

    final maxHeight = _maxPreviewHeightFor(widget.settings.previewSize);
    return switch (_previewCategory) {
      FilePreviewType.image => _buildImagePreview(
        context,
        tokens,
        bytes,
        maxHeight,
      ),
      FilePreviewType.pdf => _InlinePdfPreview(
        attachment: widget.attachment,
        bytes: bytes,
        maxHeight: maxHeight,
        onOpenFullPreview: widget.onOpenFullPreview,
      ),
      FilePreviewType.text || FilePreviewType.html => _buildTextPreview(
        context,
        tokens,
        bytes,
        maxHeight,
      ),
      FilePreviewType.document => _buildDocumentPreview(
        context,
        tokens,
        bytes,
        maxHeight,
      ),
      FilePreviewType.audio => _InlineAudioPreview(
        attachment: widget.attachment,
        bytes: bytes,
      ),
      FilePreviewType.video => _InlineVideoPreview(
        attachment: widget.attachment,
        bytes: bytes,
        maxHeight: maxHeight,
        onOpenFullPreview: widget.onOpenFullPreview,
      ),
      FilePreviewType.external => _buildArchiveOrBinaryPreview(
        context,
        tokens,
        bytes,
        maxHeight,
      ),
    };
  }

  Widget _buildImagePreview(
    BuildContext context,
    AppTokens tokens,
    Uint8List bytes,
    double maxHeight,
  ) {
    final ext = _extension;
    final isSvg = ext == 'svg' && isSafeSvgBytes(bytes);
    if (ext == 'svg' && !isSvg) {
      return _buildBinaryInspector(context, tokens, bytes);
    }
    return InkWell(
      onTap: () => unawaited(widget.onOpenFullPreview()),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Center(
            child: isSvg
                ? SvgPicture.memory(
                    bytes,
                    fit: BoxFit.contain,
                    placeholderBuilder: (_) => Text(
                      'SVG preview unavailable.',
                      style: TextStyle(color: tokens.textMuted),
                    ),
                  )
                : Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) =>
                        const Text('Image attachment is invalid.'),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextPreview(
    BuildContext context,
    AppTokens tokens,
    Uint8List bytes,
    double maxHeight,
  ) {
    final maxChars = widget.settings.expandedPreview ? 16000 : 2800;
    final sliceLen = math.min(bytes.length, 32768);
    final decoded = utf8.decode(
      Uint8List.sublistView(bytes, 0, sliceLen),
      allowMalformed: true,
    );
    final preview = decoded.length > maxChars
        ? '${decoded.substring(0, maxChars)}\n…'
        : decoded;
    final lines = const LineSplitter().convert(preview);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: SelectableText(
              preview.isEmpty ? '(Empty file)' : preview,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12.5,
                height: 1.45,
                color: tokens.text,
              ),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: tokens.panelBorder)),
          ),
          child: Row(
            children: [
              Text(
                '${lines.length} shown lines',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.textMuted,
                  fontSize: 11,
                ),
              ),
              const Spacer(),
              UiButton(
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                onPressed: () {
                  unawaited(Clipboard.setData(ClipboardData(text: decoded)));
                  showUiToast(context, 'Copied text preview.');
                },
                child: const Text('Copy'),
              ),
              UiButton(
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                onPressed: () => widget.onUpdateSettings(
                  widget.settings.copyWith(
                    expandedPreview: !widget.settings.expandedPreview,
                  ),
                ),
                child: Text(
                  widget.settings.expandedPreview ? 'Show less' : 'Show more',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDocumentPreview(
    BuildContext context,
    AppTokens tokens,
    Uint8List bytes,
    double maxHeight,
  ) {
    final parsed = parseDocumentPreview(bytes, _extension);
    final sections = parsed.sections
        .take(widget.settings.expandedPreview ? 24 : 6)
        .toList(growable: false);
    if (sections.isEmpty) {
      return _buildBinaryInspector(context, tokens, bytes);
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final section in sections) ...[
              Text(
                section,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.text,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildArchiveOrBinaryPreview(
    BuildContext context,
    AppTokens tokens,
    Uint8List bytes,
    double maxHeight,
  ) {
    if (_extension == 'zip') {
      try {
        final archive = ZipDecoder().decodeBytes(bytes);
        final files = archive.files
            .take(widget.settings.expandedPreview ? 30 : 8)
            .toList(growable: false);
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${archive.files.length} archive entries',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                for (final entry in files)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Icon(
                          entry.isFile
                              ? shadcn.LucideIcons.file
                              : shadcn.LucideIcons.folder,
                          size: 13,
                          color: tokens.textMuted,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            entry.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: tokens.text,
                            ),
                          ),
                        ),
                        if (entry.isFile)
                          Text(
                            _formatBytes(entry.size),
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      } catch (_) {
        // Fall through to binary metadata inspector on malformed zip.
      }
    }
    return _buildBinaryInspector(context, tokens, bytes);
  }

  Widget _buildBinaryInspector(
    BuildContext context,
    AppTokens tokens,
    Uint8List bytes,
  ) {
    final hexLen = math.min(bytes.length, 32);
    final hexPreview = bytes
        .sublist(0, hexLen)
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
    final shortSha = widget.attachment.sha256.length >= 12
        ? widget.attachment.sha256.substring(0, 12)
        : widget.attachment.sha256;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'MIME: ${widget.attachment.effectiveMimeType} - SHA-256: $shortSha…',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          ),
          const SizedBox(height: AppSpacing.xs),
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: tokens.panelBorder),
            ),
            child: Text(
              hexPreview.isEmpty ? '(Empty payload)' : hexPreview,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                color: tokens.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlinePdfPreview extends StatefulWidget {
  const _InlinePdfPreview({
    required this.attachment,
    required this.bytes,
    required this.maxHeight,
    required this.onOpenFullPreview,
  });

  final WorkspaceNoteAttachment attachment;
  final Uint8List bytes;
  final double maxHeight;
  final Future<void> Function() onOpenFullPreview;

  @override
  State<_InlinePdfPreview> createState() => _InlinePdfPreviewState();
}

class _InlinePdfPreviewState extends State<_InlinePdfPreview> {
  final PdfViewerController _controller = PdfViewerController();
  int _pageCount = 0;
  int _pageNumber = 1;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return SizedBox(
      height: widget.maxHeight,
      child: Stack(
        children: [
          PdfViewer.data(
            widget.bytes,
            sourceName: widget.attachment.originalName,
            controller: _controller,
            params: PdfViewerParams(
              onDocumentChanged: (document) {
                if (!mounted) return;
                setState(() => _pageCount = document?.pages.length ?? 0);
              },
              onPageChanged: (page) {
                if (!mounted || page == null) return;
                setState(() => _pageNumber = page);
              },
              loadingBannerBuilder: (_, _, _) => Center(
                child: Text(
                  'Rendering PDF preview…',
                  style: TextStyle(color: tokens.textMuted, fontSize: 12),
                ),
              ),
              errorBannerBuilder: (_, _, _, _) => Center(
                child: UiButton(
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  onPressed: () => unawaited(widget.onOpenFullPreview()),
                  child: const Text('Open PDF viewer'),
                ),
              ),
            ),
          ),
          if (_pageCount > 0)
            Positioned(
              right: AppSpacing.sm,
              bottom: AppSpacing.sm,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: tokens.panel.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(color: tokens.panelBorder),
                ),
                child: Text(
                  'Page $_pageNumber / $_pageCount',
                  style: TextStyle(color: tokens.text, fontSize: 11),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _InlineAudioPreview extends StatefulWidget {
  const _InlineAudioPreview({required this.attachment, required this.bytes});

  final WorkspaceNoteAttachment attachment;
  final Uint8List bytes;

  @override
  State<_InlineAudioPreview> createState() => _InlineAudioPreviewState();
}

class _InlineAudioPreviewState extends State<_InlineAudioPreview> {
  AudioPlayer? _player;
  bool _playing = false;
  bool _unavailable = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _initAudio();
  }

  Future<void> _initAudio() async {
    try {
      final player = AudioPlayer();
      _player = player;
      player.playerStateStream.listen((state) {
        if (!mounted) return;
        setState(() => _playing = state.playing);
      });
      player.positionStream.listen((pos) {
        if (!mounted) return;
        setState(() => _position = pos);
      });
      player.durationStream.listen((dur) {
        if (!mounted || dur == null) return;
        setState(() => _duration = dur);
      });
      await player.setAudioSource(
        AudioSource.uri(
          Uri.dataFromBytes(
            widget.bytes,
            mimeType: widget.attachment.effectiveMimeType,
          ),
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _unavailable = true);
    }
  }

  @override
  void dispose() {
    unawaited(_player?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    if (_unavailable) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Text(
          'Audio file (${widget.attachment.effectiveMimeType}) - open full player or save copy.',
          style: TextStyle(color: tokens.textMuted, fontSize: 12.5),
        ),
      );
    }
    final maxMs = math.max(1, _duration.inMilliseconds);
    final posMs = _position.inMilliseconds.clamp(0, maxMs);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          UiIconButton(
            tooltip: _playing ? 'Pause' : 'Play',
            icon: _playing ? shadcn.LucideIcons.pause : shadcn.LucideIcons.play,
            size: UiButtonSize.sm,
            onPressed: () {
              final player = _player;
              if (player == null) return;
              if (_playing) {
                unawaited(player.pause());
              } else {
                unawaited(player.play());
              }
            },
          ),
          Expanded(
            child: Slider(
              value: posMs.toDouble(),
              max: maxMs.toDouble(),
              onChanged: (v) =>
                  unawaited(_player?.seek(Duration(milliseconds: v.round()))),
            ),
          ),
          Text(
            '${_fmt(_position)} / ${_fmt(_duration)}',
            style: TextStyle(color: tokens.textMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  String _fmt(Duration d) {
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }
}

class _InlineVideoPreview extends StatefulWidget {
  const _InlineVideoPreview({
    required this.attachment,
    required this.bytes,
    required this.maxHeight,
    required this.onOpenFullPreview,
  });

  final WorkspaceNoteAttachment attachment;
  final Uint8List bytes;
  final double maxHeight;
  final Future<void> Function() onOpenFullPreview;

  @override
  State<_InlineVideoPreview> createState() => _InlineVideoPreviewState();
}

class _InlineVideoPreviewState extends State<_InlineVideoPreview> {
  VideoPlayerController? _controller;
  bool _initialized = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    try {
      final controller = VideoPlayerController.networkUrl(
        Uri.dataFromBytes(
          widget.bytes,
          mimeType: widget.attachment.effectiveMimeType,
        ),
      );
      _controller = controller;
      await controller.initialize();
      if (!mounted) return;
      setState(() => _initialized = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    unawaited(_controller?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    if (_failed || !_initialized || _controller == null) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Icon(shadcn.LucideIcons.video, size: 18, color: tokens.textMuted),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                _failed
                    ? 'Video preview is ready to play in the full player or save locally.'
                    : 'Preparing video preview…',
                style: TextStyle(color: tokens.textMuted, fontSize: 12.5),
              ),
            ),
            UiButton(
              variant: UiButtonVariant.outline,
              size: UiButtonSize.sm,
              onPressed: () => unawaited(widget.onOpenFullPreview()),
              child: const Text('Open player'),
            ),
          ],
        ),
      );
    }
    final controller = _controller!;
    final isPlaying = controller.value.isPlaying;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: Stack(
        alignment: Alignment.center,
        children: [
          AspectRatio(
            aspectRatio: controller.value.aspectRatio == 0
                ? 16 / 9
                : controller.value.aspectRatio,
            child: VideoPlayer(controller),
          ),
          UiIconButton(
            tooltip: isPlaying ? 'Pause video' : 'Play video',
            icon: isPlaying
                ? shadcn.LucideIcons.pause
                : shadcn.LucideIcons.play,
            onPressed: () {
              setState(() {
                if (isPlaying) {
                  unawaited(controller.pause());
                } else {
                  unawaited(controller.play());
                }
              });
            },
          ),
        ],
      ),
    );
  }
}
