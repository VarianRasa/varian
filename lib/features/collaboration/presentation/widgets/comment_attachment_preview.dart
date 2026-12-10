import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/features/export/data/export_file_saver.dart';
import 'package:varian/features/link_card/domain/link_url_policy.dart';

bool isImageCommentAttachment(CommentAttachment attachment) {
  final mime = attachment.mimeType.trim().toLowerCase();
  if (mime.startsWith('image/')) return true;
  final lower = attachment.name.trim().toLowerCase();
  return lower.endsWith('.png') ||
      lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.webp') ||
      lower.endsWith('.gif') ||
      lower.endsWith('.bmp');
}

String _attachmentExtensionLabel(CommentAttachment attachment) {
  final name = attachment.name.trim();
  final dot = name.lastIndexOf('.');
  if (dot > 0 && dot < name.length - 1) {
    return name.substring(dot + 1).toUpperCase();
  }
  return 'FILE';
}

String _formatAttachmentSize(int bytes) {
  if (bytes <= 0) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

({IconData icon, Color color}) _documentIconForAttachment(
  CommentAttachment attachment,
) {
  final lower = attachment.name.trim().toLowerCase();
  final mime = attachment.mimeType.trim().toLowerCase();
  if (lower.endsWith('.pdf') || mime == 'application/pdf') {
    return (icon: shadcn.LucideIcons.fileText, color: const Color(0xFFEF4444));
  }
  if (lower.endsWith('.doc') ||
      lower.endsWith('.docx') ||
      lower.endsWith('.rtf') ||
      lower.endsWith('.odt')) {
    return (icon: shadcn.LucideIcons.fileText, color: const Color(0xFF3B82F6));
  }
  if (lower.endsWith('.xls') ||
      lower.endsWith('.xlsx') ||
      lower.endsWith('.csv')) {
    return (icon: shadcn.LucideIcons.table, color: const Color(0xFF10B981));
  }
  if (lower.endsWith('.ppt') || lower.endsWith('.pptx')) {
    return (
      icon: shadcn.LucideIcons.squarePlay,
      color: const Color(0xFFF97316),
    );
  }
  if (lower.endsWith('.zip') ||
      lower.endsWith('.rar') ||
      lower.endsWith('.7z') ||
      lower.endsWith('.tar') ||
      lower.endsWith('.gz')) {
    return (icon: shadcn.LucideIcons.folder, color: const Color(0xFFEAB308));
  }
  if (mime.startsWith('audio/') ||
      lower.endsWith('.mp3') ||
      lower.endsWith('.wav') ||
      lower.endsWith('.m4a')) {
    return (icon: shadcn.LucideIcons.fileText, color: const Color(0xFFA855F7));
  }
  if (mime.startsWith('video/') ||
      lower.endsWith('.mp4') ||
      lower.endsWith('.mov') ||
      lower.endsWith('.webm')) {
    return (icon: shadcn.LucideIcons.video, color: const Color(0xFF6366F1));
  }
  return (icon: shadcn.LucideIcons.file, color: const Color(0xFF64748B));
}

const int _maxCommentAttachmentBytes = 25 * 1024 * 1024;

Future<Uint8List?> loadCommentAttachmentBytes(
  CommentAttachment attachment,
) async {
  final rawUri = (attachment.uri ?? attachment.assetId)?.trim();
  if (rawUri == null || rawUri.isEmpty) return null;

  if (rawUri.startsWith('data:')) {
    try {
      final bytes = UriData.parse(rawUri).contentAsBytes();
      return bytes.length <= _maxCommentAttachmentBytes ? bytes : null;
    } catch (_) {
      return null;
    }
  }

  // Stored attachment URIs are collaborator-controlled: only normalized
  // public http(s) targets are fetched. Bare filesystem paths from a
  // persisted payload are never read — local files only flow through the
  // picker at attach time, which uploads or embeds bytes directly.
  final parsed = tryNormalizeLinkUrl(rawUri);
  if (parsed != null) {
    try {
      final response = await http
          .get(parsed)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response.bodyBytes.length <= _maxCommentAttachmentBytes
            ? response.bodyBytes
            : null;
      }
      return null;
    } catch (_) {
      return null;
    }
  }
  return null;
}

typedef CommentAttachmentDownloadCallback =
    Future<void> Function(CommentAttachment attachment);

Future<void> defaultDownloadCommentAttachment(
  BuildContext context,
  CommentAttachment attachment,
) async {
  final bytes = await loadCommentAttachmentBytes(attachment);
  if (!context.mounted) return;
  if (bytes == null || bytes.isEmpty) {
    showUiToast(
      context,
      'File "${attachment.name}" tidak tersedia untuk diunduh.',
      variant: UiToastVariant.error,
    );
    return;
  }
  try {
    final outcome = await ExportFileSaver().save(
      fileName: attachment.name,
      bytes: bytes,
      mimeType: attachment.mimeType,
      dialogTitle: 'Save ${attachment.name}',
    );
    if (!context.mounted) return;
    if (outcome == ExportSaveOutcome.saved) {
      showUiToast(
        context,
        'Berhasil menyimpan ${attachment.name}',
        variant: UiToastVariant.success,
      );
    }
  } catch (_) {
    if (!context.mounted) return;
    showUiToast(
      context,
      'Gagal menyimpan ${attachment.name}.',
      variant: UiToastVariant.error,
    );
  }
}

class CommentAttachmentList extends StatelessWidget {
  final List<CommentAttachment> attachments;
  final CommentAttachmentDownloadCallback? onDownload;

  const CommentAttachmentList({
    required this.attachments,
    this.onDownload,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    if (attachments.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < attachments.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.xs),
            if (isImageCommentAttachment(attachments[i]))
              _ImageAttachmentCard(
                attachment: attachments[i],
                onDownload: onDownload,
              )
            else
              _DocumentAttachmentCard(
                attachment: attachments[i],
                onDownload: onDownload,
              ),
          ],
        ],
      ),
    );
  }
}

class _ImageAttachmentCard extends StatefulWidget {
  final CommentAttachment attachment;
  final CommentAttachmentDownloadCallback? onDownload;

  const _ImageAttachmentCard({required this.attachment, this.onDownload});

  @override
  State<_ImageAttachmentCard> createState() => _ImageAttachmentCardState();
}

class _ImageAttachmentCardState extends State<_ImageAttachmentCard> {
  Future<Uint8List?>? _bytesFuture;
  bool _isDownloading = false;

  @override
  void initState() {
    super.initState();
    _bytesFuture = _resolveLocalOrDataBytes();
  }

  @override
  void didUpdateWidget(covariant _ImageAttachmentCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attachment.uri != widget.attachment.uri ||
        oldWidget.attachment.id != widget.attachment.id) {
      _bytesFuture = _resolveLocalOrDataBytes();
    }
  }

  Uri? get _networkUri => tryNormalizeLinkUrl(
    (widget.attachment.uri ?? widget.attachment.assetId)?.trim(),
  );

  bool get _isNetworkUrl => _networkUri != null;

  Future<Uint8List?>? _resolveLocalOrDataBytes() {
    if (_isNetworkUrl) return null;
    return loadCommentAttachmentBytes(widget.attachment);
  }

  Future<void> _download() async {
    if (_isDownloading) return;
    setState(() => _isDownloading = true);
    try {
      if (widget.onDownload != null) {
        await widget.onDownload!(widget.attachment);
      } else {
        await defaultDownloadCommentAttachment(context, widget.attachment);
      }
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  void _openLightbox(Widget preview) {
    final tokens = context.appTokens;
    showUiDialog<void>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: widget.attachment.name,
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 560),
        builder: (dialogContext, _) => Container(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.attachment.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(dialogContext).textTheme.labelMedium!
                          .copyWith(
                            color: tokens.text,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.arrowDownToLine,
                    tooltip: 'Download',
                    size: UiButtonSize.sm,
                    onPressed: _download,
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.x,
                    tooltip: 'Close',
                    size: UiButtonSize.sm,
                    onPressed: () => Navigator.of(dialogContext).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Flexible(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: InteractiveViewer(child: preview),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageWidget(AppTokens tokens, {BoxFit fit = BoxFit.cover}) {
    final networkUri = _networkUri;
    if (networkUri != null) {
      return Image.network(
        networkUri.toString(),
        fit: fit,
        errorBuilder: (_, _, _) => _fallbackPlaceholder(tokens),
      );
    }
    return FutureBuilder<Uint8List?>(
      future: _bytesFuture,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes != null && bytes.isNotEmpty) {
          return Image.memory(
            bytes,
            fit: fit,
            errorBuilder: (_, _, _) => _fallbackPlaceholder(tokens),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(
            child: shadcn.CircularProgressIndicator(
              size: 18,
              color: tokens.textMuted,
            ),
          );
        }
        return _fallbackPlaceholder(tokens);
      },
    );
  }

  Widget _fallbackPlaceholder(AppTokens tokens) => Container(
    color: tokens.panel,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(shadcn.LucideIcons.image, size: 22, color: tokens.textMuted),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Text(
              widget.attachment.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: AppTypography.metadataSize,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Container(
      key: ValueKey('comment-attachment-image-${widget.attachment.id}'),
      height: 132,
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          UiPressable(
            onTap: () =>
                _openLightbox(_buildImageWidget(tokens, fit: BoxFit.contain)),
            child: _buildImageWidget(tokens, fit: BoxFit.cover),
          ),
          Positioned(
            right: 6,
            bottom: 6,
            child: Tooltip(
              message: 'Download ${widget.attachment.name}',
              child: Material(
                color: Colors.black.withValues(alpha: 0.62),
                borderRadius: BorderRadius.circular(8),
                child: UiPressable(
                  key: ValueKey(
                    'comment-attachment-download-${widget.attachment.id}',
                  ),
                  borderRadius: BorderRadius.circular(8),
                  onTap: _isDownloading ? null : _download,
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: Center(
                      child: _isDownloading
                          ? const shadcn.CircularProgressIndicator(
                              size: 13,
                              color: Colors.white,
                            )
                          : const Icon(
                              shadcn.LucideIcons.arrowDownToLine,
                              size: 16,
                              color: Colors.white,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DocumentAttachmentCard extends StatefulWidget {
  final CommentAttachment attachment;
  final CommentAttachmentDownloadCallback? onDownload;

  const _DocumentAttachmentCard({required this.attachment, this.onDownload});

  @override
  State<_DocumentAttachmentCard> createState() =>
      _DocumentAttachmentCardState();
}

class _DocumentAttachmentCardState extends State<_DocumentAttachmentCard> {
  bool _isDownloading = false;

  Future<void> _download() async {
    if (_isDownloading) return;
    setState(() => _isDownloading = true);
    try {
      if (widget.onDownload != null) {
        await widget.onDownload!(widget.attachment);
      } else {
        await defaultDownloadCommentAttachment(context, widget.attachment);
      }
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final docVisual = _documentIconForAttachment(widget.attachment);
    final ext = _attachmentExtensionLabel(widget.attachment);
    final sizeText = _formatAttachmentSize(widget.attachment.sizeBytes);
    final subtitle = sizeText.isEmpty ? ext : '$ext · $sizeText';

    return Container(
      key: ValueKey('comment-attachment-doc-${widget.attachment.id}'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs + 2,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: docVisual.color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(docVisual.icon, size: 18, color: docVisual.color),
          ),
          const SizedBox(width: AppSpacing.xs + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: widget.attachment.name,
                  child: Text(
                    widget.attachment.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall!.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xxs),
          Tooltip(
            message: 'Download ${widget.attachment.name}',
            child: UiPressable(
              key: ValueKey(
                'comment-attachment-download-${widget.attachment.id}',
              ),
              borderRadius: BorderRadius.circular(8),
              onTap: _isDownloading ? null : _download,
              child: SizedBox(
                width: 28,
                height: 28,
                child: Center(
                  child: _isDownloading
                      ? shadcn.CircularProgressIndicator(
                          size: 13,
                          color: tokens.textMuted,
                        )
                      : Icon(
                          shadcn.LucideIcons.arrowDownToLine,
                          size: 16,
                          color: tokens.textMuted,
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
