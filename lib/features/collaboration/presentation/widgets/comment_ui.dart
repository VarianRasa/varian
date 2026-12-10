import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'comment_attachment_preview.dart';
import 'comment_emoji_picker.dart';
import 'comment_metadata_ui.dart';

String formatCommentTimestamp(BuildContext context, DateTime timestamp) {
  final local = timestamp.toLocal();
  final date = MaterialLocalizations.of(context).formatMediumDate(local);
  final time = MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat:
        MediaQuery.maybeOf(context)?.alwaysUse24HourFormat ?? false,
  );
  return '$date · $time';
}

double _commentPanelWidth(BuildContext context) {
  final viewportWidth = MediaQuery.sizeOf(context).width;
  final availableWidth = viewportWidth - AppSpacing.page * 2;
  if (!AppResponsive.isCompact(context)) {
    return availableWidth.clamp(264.0, 320.0).toDouble();
  }
  return availableWidth.clamp(0.0, 320.0).toDouble();
}

double _boundedCommentPanelWidth(BuildContext context, double? maxWidth) {
  final width = _commentPanelWidth(context);
  return maxWidth == null ? width : width.clamp(0.0, maxWidth).toDouble();
}

class CommentAvatar extends StatelessWidget {
  final String name;
  final Color color;
  final double radius;

  const CommentAvatar({
    required this.name,
    required this.color,
    this.radius = 14,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final normalized = name.trim();
    final initial = normalized.isEmpty ? '?' : normalized[0].toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor: color,
      child: Text(
        initial,
        style: TextStyle(
          color: color.computeLuminance() > 0.5
              ? AppTokens.dark.accentForeground
              : AppTokens.light.accentForeground,
          fontSize: radius * 0.8,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class CommentDraftEditor extends StatefulWidget {
  final CanvasComment comment;
  final bool readOnly;
  final VoidCallback onCancel;
  final ValueChanged<String> onSave;

  const CommentDraftEditor({
    required this.comment,
    required this.readOnly,
    required this.onCancel,
    required this.onSave,
    super.key,
  });

  @override
  State<CommentDraftEditor> createState() => _CommentDraftEditorState();
}

class _CommentDraftEditorState extends State<CommentDraftEditor> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.comment.text);
  }

  @override
  void didUpdateWidget(covariant CommentDraftEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.comment.id != widget.comment.id) {
      _controller.text = widget.comment.text;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.readOnly) return;
    widget.onSave(text);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Container(
      width: _commentPanelWidth(context),
      margin: const EdgeInsets.only(left: AppSpacing.sm),
      child: UiSurface(
        color: tokens.panelElevated,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CommentAvatar(
                  name: widget.comment.authorName,
                  color: tokens.accent,
                  radius: 13,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Komentar baru',
                        style: Theme.of(context).textTheme.labelMedium!
                            .copyWith(
                              color: tokens.text,
                              fontSize: AppTypography.labelSize,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        'Bagikan catatan untuk kolaborator',
                        style: Theme.of(context).textTheme.labelSmall!.copyWith(
                          color: tokens.textMuted,
                          fontSize: AppTypography.metadataSize,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  formatCommentTimestamp(context, widget.comment.createdAt),
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
            UiTextField(
              controller: _controller,
              autofocus: true,
              enabled: !widget.readOnly,
              hint: 'Tulis komentar untuk kolaborator...',
              minLines: 3,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  onPressed: widget.onCancel,
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.sm,
                  child: const Text('Batal'),
                ),
                const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                UiButton(
                  onPressed: widget.readOnly ? null : _save,
                  size: UiButtonSize.sm,
                  prefix: const Icon(shadcn.LucideIcons.send, size: 14),
                  child: const Text('Kirim komentar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class NewCommentComposer extends StatefulWidget {
  final String threadId;
  final bool readOnly;
  final ValueChanged<String> onSubmit;
  final Future<void> Function()? onPickAttachment;

  const NewCommentComposer({
    required this.threadId,
    required this.readOnly,
    required this.onSubmit,
    this.onPickAttachment,
    super.key,
  });

  @override
  State<NewCommentComposer> createState() => _NewCommentComposerState();
}

class _NewCommentComposerState extends State<NewCommentComposer> {
  final _controller = TextEditingController();
  bool _isAttaching = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.readOnly) return;
    widget.onSubmit(text);
    _controller.clear();
  }

  void _appendEmoji(String emoji) {
    final text = _controller.text;
    final next = text.isEmpty || text.endsWith(' ')
        ? '$text$emoji '
        : '$text $emoji ';
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    setState(() {});
  }

  Future<void> _openEmojiPicker() async {
    final selected = await showCommentEmojiPicker(context);
    if (!mounted || selected == null) return;
    _appendEmoji(selected);
  }

  Future<void> _handleAttach() async {
    final picker = widget.onPickAttachment;
    if (picker == null || _isAttaching || widget.readOnly) return;
    setState(() => _isAttaching = true);
    try {
      await picker();
    } finally {
      if (mounted) setState(() => _isAttaching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final hasText = _controller.text.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: shadcn.TextField(
              key: ValueKey('comment-new-field-${widget.threadId}'),
              controller: _controller,
              enabled: !widget.readOnly,
              minLines: 1,
              maxLines: 4,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.send,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
              style: Theme.of(
                context,
              ).textTheme.bodySmall!.copyWith(color: tokens.text),
              placeholder: Text(
                'Reply or @mention',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
              ),
              border: const Border.fromBorderSide(BorderSide.none),
              filled: false,
              padding: const EdgeInsets.symmetric(vertical: 6),
              cursorColor: tokens.accent,
            ),
          ),
          if (!widget.readOnly && widget.onPickAttachment != null)
            Tooltip(
              message: 'Attach file',
              child: UiPressable(
                key: ValueKey('comment-new-attach-${widget.threadId}'),
                borderRadius: BorderRadius.circular(8),
                onTap: _isAttaching ? null : _handleAttach,
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: Center(
                    child: _isAttaching
                        ? shadcn.CircularProgressIndicator(
                            size: 13,
                            color: tokens.textMuted,
                          )
                        : Icon(
                            shadcn.LucideIcons.paperclip,
                            size: 16,
                            color: tokens.textMuted,
                          ),
                  ),
                ),
              ),
            ),
          if (!widget.readOnly)
            Tooltip(
              message: 'Add emoji',
              child: UiPressable(
                key: ValueKey('comment-new-emoji-${widget.threadId}'),
                borderRadius: BorderRadius.circular(8),
                onTap: _openEmojiPicker,
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: Center(
                    child: Icon(
                      shadcn.LucideIcons.smile,
                      size: 16,
                      color: tokens.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(width: 4),
          UiPressable(
            key: ValueKey('comment-new-send-${widget.threadId}'),
            onTap: widget.readOnly ? null : _submit,
            borderRadius: BorderRadius.circular(10),
            child: AnimatedContainer(
              duration: AppMotion.durationFor(context, AppMotion.hover),
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: hasText && !widget.readOnly
                    ? tokens.accent
                    : tokens.panelBorder.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                shadcn.LucideIcons.arrowUp,
                size: 16,
                color: hasText && !widget.readOnly
                    ? tokens.accentForeground
                    : tokens.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum CommentReplyAction { edit, delete }

class CommentReplyTile extends StatefulWidget {
  final CommentReply reply;
  final bool readOnly;
  final ValueChanged<String>? onEdit;
  final VoidCallback? onDelete;

  const CommentReplyTile({
    required this.reply,
    required this.readOnly,
    this.onEdit,
    this.onDelete,
    super.key,
  });

  @override
  State<CommentReplyTile> createState() => _CommentReplyTileState();
}

class _CommentReplyTileState extends State<CommentReplyTile> {
  late final TextEditingController _controller;
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.reply.text);
  }

  @override
  void didUpdateWidget(covariant CommentReplyTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reply.id != widget.reply.id) {
      _controller.text = widget.reply.text;
      _isEditing = false;
    } else if (!_isEditing && oldWidget.reply.text != widget.reply.text) {
      _controller.text = widget.reply.text;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _startEdit() {
    if (widget.readOnly || widget.onEdit == null) return;
    _controller
      ..text = widget.reply.text
      ..selection = TextSelection.collapsed(offset: widget.reply.text.length);
    setState(() => _isEditing = true);
  }

  void _saveEdit() {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.readOnly || widget.onEdit == null) return;
    widget.onEdit!(text);
    if (mounted) setState(() => _isEditing = false);
  }

  void _handleAction(CommentReplyAction action) {
    switch (action) {
      case CommentReplyAction.edit:
        _startEdit();
      case CommentReplyAction.delete:
        if (!widget.readOnly) widget.onDelete?.call();
    }
  }

  Widget _buildEditor(BuildContext context, AppTokens tokens) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: UiSurface(
      color: tokens.panelElevated,
      padding: const EdgeInsets.all(AppSpacing.sm),
      borderRadius: BorderRadius.circular(AppRadius.control),
      borderColor: tokens.accent.withValues(alpha: 0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiTextField(
            key: ValueKey('reply-edit-field-${widget.reply.id}'),
            controller: _controller,
            autofocus: true,
            hint: 'Edit balasan...',
            minLines: 1,
            maxLines: 5,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
          ),
          const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              UiButton(
                key: ValueKey('reply-edit-cancel-${widget.reply.id}'),
                onPressed: () => setState(() => _isEditing = false),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                child: const Text('Batal'),
              ),
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              UiButton(
                key: ValueKey('reply-edit-save-${widget.reply.id}'),
                onPressed: _saveEdit,
                size: UiButtonSize.sm,
                prefix: const Icon(shadcn.LucideIcons.check, size: 13),
                child: const Text('Simpan'),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final canShowMenu = widget.onEdit != null || widget.onDelete != null;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: UiSurface(
        color: tokens.panel,
        padding: const EdgeInsets.all(AppSpacing.sm),
        borderRadius: BorderRadius.circular(AppRadius.panel),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CommentAvatar(
              name: widget.reply.authorName,
              color: tokens.info,
              radius: 11,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: AppSpacing.xs + AppSpacing.xxs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Tooltip(
                              message: widget.reply.authorName,
                              child: Text(
                                widget.reply.authorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: tokens.text,
                                  fontSize: AppTypography.metadataSize,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (widget.reply.editedAt != null)
                              Text(
                                'Edited',
                                style: TextStyle(
                                  color: tokens.textMuted,
                                  fontSize: AppTypography.metadataSize,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                      Flexible(
                        child: Tooltip(
                          message: formatCommentTimestamp(
                            context,
                            widget.reply.createdAt,
                          ),
                          child: Text(
                            formatCommentTimestamp(
                              context,
                              widget.reply.createdAt,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: AppTypography.metadataSize,
                            ),
                          ),
                        ),
                      ),
                      if (canShowMenu)
                        UiMenuButton<CommentReplyAction>(
                          buttonKey: ValueKey('reply-menu-${widget.reply.id}'),
                          tooltip: 'Aksi balasan',
                          icon: shadcn.LucideIcons.ellipsis,
                          items: [
                            UiMenuAction(
                              value: CommentReplyAction.edit,
                              label: 'Edit balasan',
                              icon: shadcn.LucideIcons.pencil,
                              enabled:
                                  !widget.readOnly && widget.onEdit != null,
                            ),
                            UiMenuAction(
                              value: CommentReplyAction.delete,
                              label: 'Hapus balasan',
                              icon: shadcn.LucideIcons.trash2,
                              enabled:
                                  !widget.readOnly && widget.onDelete != null,
                              destructive: true,
                            ),
                          ],
                          onSelected: _handleAction,
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (_isEditing)
                    _buildEditor(context, tokens)
                  else
                    Text(
                      widget.reply.text,
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: AppTypography.metadataSize,
                        height: 1.35,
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
}

enum CommentCardAction { reply, reaction, edit, details, resolve, delete }

class CanvasCommentCard extends StatefulWidget {
  final CanvasComment comment;
  final bool readOnly;
  final ValueChanged<String> onReply;
  final ValueChanged<String> onEdit;
  final ValueChanged<String> onReaction;
  final ValueChanged<bool> onResolve;
  final VoidCallback onDelete;
  final void Function(CommentReply, String)? onEditReply;
  final ValueChanged<CommentReply>? onDeleteReply;
  final ValueChanged<CanvasComment>? onMetadataChanged;
  final CommentAttachmentPicker? onPickAttachment;
  final VoidCallback? onDismiss;
  final bool embedded;

  const CanvasCommentCard({
    required this.comment,
    required this.readOnly,
    required this.onReply,
    required this.onEdit,
    required this.onReaction,
    required this.onResolve,
    required this.onDelete,
    this.onEditReply,
    this.onDeleteReply,
    this.onMetadataChanged,
    this.onPickAttachment,
    this.onDismiss,
    this.embedded = false,
    super.key,
  });

  @override
  State<CanvasCommentCard> createState() => _CanvasCommentCardState();
}

class _CanvasCommentCardState extends State<CanvasCommentCard> {
  final _replyController = TextEditingController();
  final _editController = TextEditingController();
  bool _isReplying = false;
  bool _isEditing = false;
  bool _showReactionPicker = false;
  bool _showAllReplies = false;
  bool _showMetadata = false;
  bool _isAttachingReply = false;

  static const _reactionOptions = ['👍', '❤️', '🎉', '🚀', '👀'];

  @override
  void initState() {
    super.initState();
    _editController.text = widget.comment.text;
  }

  @override
  void didUpdateWidget(covariant CanvasCommentCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.comment.id != widget.comment.id) {
      _replyController.clear();
      _editController.text = widget.comment.text;
      _isReplying = false;
      _isEditing = false;
      _showReactionPicker = false;
      _showAllReplies = false;
      _showMetadata = false;
    } else if (!_isEditing && oldWidget.comment.text != widget.comment.text) {
      _editController.text = widget.comment.text;
    }
  }

  @override
  void dispose() {
    _replyController.dispose();
    _editController.dispose();
    super.dispose();
  }

  void _startReply() {
    if (widget.readOnly) return;
    setState(() {
      _isReplying = true;
      _isEditing = false;
      _showReactionPicker = false;
    });
  }

  void _startEdit() {
    if (widget.readOnly) return;
    _editController
      ..text = widget.comment.text
      ..selection = TextSelection.collapsed(offset: widget.comment.text.length);
    setState(() {
      _isEditing = true;
      _isReplying = false;
      _showReactionPicker = false;
    });
  }

  void _submitReply() {
    final text = _replyController.text.trim();
    if (text.isEmpty || widget.readOnly) return;
    widget.onReply(text);
    if (mounted) {
      setState(() {
        _replyController.clear();
        _isReplying = false;
      });
    }
  }

  void _saveEdit() {
    final text = _editController.text.trim();
    if (text.isEmpty || widget.readOnly) return;
    widget.onEdit(text);
    if (mounted) {
      setState(() => _isEditing = false);
    }
  }

  void _selectReaction(String emoji) {
    if (widget.readOnly) return;
    widget.onReaction(emoji);
    if (mounted) {
      setState(() => _showReactionPicker = false);
    }
  }

  void _handleAction(CommentCardAction action) {
    switch (action) {
      case CommentCardAction.reply:
        _startReply();
      case CommentCardAction.reaction:
        if (widget.readOnly) return;
        setState(() {
          _showReactionPicker = !_showReactionPicker;
          _isReplying = false;
          _isEditing = false;
        });
      case CommentCardAction.edit:
        _startEdit();
      case CommentCardAction.details:
        setState(() => _showMetadata = !_showMetadata);
      case CommentCardAction.resolve:
        if (!widget.readOnly) widget.onResolve(!widget.comment.resolved);
      case CommentCardAction.delete:
        if (!widget.readOnly) widget.onDelete();
    }
  }

  Widget _buildReplyPreview(CommentReply reply) => CommentReplyTile(
    key: ValueKey('comment-reply-${widget.comment.id}-${reply.id}'),
    reply: reply,
    readOnly: widget.readOnly,
    onEdit: widget.onEditReply == null
        ? null
        : (text) => widget.onEditReply!(reply, text),
    onDelete: widget.onDeleteReply == null
        ? null
        : () => widget.onDeleteReply!(reply),
  );

  Widget _buildEditEditor(BuildContext context, AppTokens tokens) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    child: UiSurface(
      color: tokens.panel,
      padding: const EdgeInsets.all(AppSpacing.sm),
      borderRadius: BorderRadius.circular(AppRadius.panel),
      borderColor: tokens.accent.withValues(alpha: 0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(shadcn.LucideIcons.pencil, size: 14, color: tokens.accent),
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              Text(
                'Edit komentar',
                style: Theme.of(context).textTheme.labelSmall!.copyWith(
                  color: tokens.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          UiTextField(
            key: ValueKey('comment-edit-field-${widget.comment.id}'),
            controller: _editController,
            autofocus: true,
            hint: 'Perbarui komentar...',
            minLines: 2,
            maxLines: 8,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              UiButton(
                key: ValueKey('comment-edit-cancel-${widget.comment.id}'),
                onPressed: () => setState(() => _isEditing = false),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                child: const Text('Batal'),
              ),
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              UiButton(
                key: ValueKey('comment-edit-save-${widget.comment.id}'),
                onPressed: _saveEdit,
                size: UiButtonSize.sm,
                prefix: const Icon(shadcn.LucideIcons.check, size: 14),
                child: const Text('Simpan'),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _buildReactionPicker(BuildContext context, AppTokens tokens) =>
      Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm + AppSpacing.xxs),
        child: UiSurface(
          color: tokens.panel,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm + AppSpacing.xxs,
            AppSpacing.sm,
            AppSpacing.sm,
            AppSpacing.sm,
          ),
          borderRadius: BorderRadius.circular(AppRadius.panel),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(shadcn.LucideIcons.smile, size: 14, color: tokens.textMuted),
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final emoji in _reactionOptions)
                      UiButton(
                        key: ValueKey(
                          'comment-reaction-option-${widget.comment.id}-$emoji',
                        ),
                        onPressed: () => _selectReaction(emoji),
                        variant: (widget.comment.reactions[emoji] ?? 0) > 0
                            ? UiButtonVariant.primary
                            : UiButtonVariant.ghost,
                        size: UiButtonSize.sm,
                        semanticsLabel: 'Beri reaksi $emoji',
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: AppIconSize.compact),
                        ),
                      ),
                  ],
                ),
              ),
              UiIconButton(
                key: ValueKey('comment-reaction-close-${widget.comment.id}'),
                icon: shadcn.LucideIcons.x,
                tooltip: 'Tutup pilihan reaksi',
                onPressed: () => setState(() => _showReactionPicker = false),
                size: UiButtonSize.sm,
              ),
            ],
          ),
        ),
      );

  void _appendReplyEmoji(String emoji) {
    final text = _replyController.text;
    final next = text.isEmpty || text.endsWith(' ')
        ? '$text$emoji '
        : '$text $emoji ';
    _replyController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    setState(() {});
  }

  Future<void> _openReplyEmojiPicker() async {
    final selected = await showCommentEmojiPicker(context);
    if (!mounted || selected == null) return;
    _appendReplyEmoji(selected);
  }

  Future<void> _handleReplyAttach() async {
    final picker = widget.onPickAttachment;
    final onMetadataChanged = widget.onMetadataChanged;
    if (picker == null ||
        onMetadataChanged == null ||
        _isAttachingReply ||
        widget.readOnly) {
      return;
    }
    setState(() => _isAttachingReply = true);
    try {
      final attachment = await picker();
      if (attachment == null || !mounted) return;
      onMetadataChanged(
        widget.comment.copyWith(
          attachments: [...widget.comment.attachments, attachment],
        ),
      );
    } finally {
      if (mounted) setState(() => _isAttachingReply = false);
    }
  }

  Widget _buildReplyComposer(BuildContext context, AppTokens tokens) {
    final hasText = _replyController.text.trim().isNotEmpty;
    final canAttach =
        !widget.readOnly &&
        widget.onPickAttachment != null &&
        widget.onMetadataChanged != null;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 4),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: tokens.accent.withValues(alpha: 0.45),
            width: AppBorder.thin,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(shadcn.LucideIcons.reply, size: 13, color: tokens.accent),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Tooltip(
                    message: 'Membalas ${widget.comment.authorName}',
                    child: Text(
                      'Membalas ${widget.comment.authorName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textMuted,
                        fontSize: AppTypography.metadataSize,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                Tooltip(
                  message: 'Batal membalas',
                  child: UiPressable(
                    key: ValueKey('comment-reply-close-${widget.comment.id}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() {
                      _replyController.clear();
                      _isReplying = false;
                    }),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        shadcn.LucideIcons.x,
                        size: 14,
                        color: tokens.textMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: shadcn.TextField(
                    key: ValueKey('comment-reply-field-${widget.comment.id}'),
                    controller: _replyController,
                    autofocus: true,
                    enabled: !widget.readOnly,
                    minLines: 1,
                    maxLines: 4,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.send,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _submitReply(),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall!.copyWith(color: tokens.text),
                    placeholder: Text(
                      'Tulis balasan...',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
                    ),
                    border: const Border.fromBorderSide(BorderSide.none),
                    filled: false,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    cursorColor: tokens.accent,
                  ),
                ),
                if (canAttach)
                  Tooltip(
                    message: 'Attach file',
                    child: UiPressable(
                      key: ValueKey(
                        'comment-reply-attach-${widget.comment.id}',
                      ),
                      borderRadius: BorderRadius.circular(8),
                      onTap: _isAttachingReply ? null : _handleReplyAttach,
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: Center(
                          child: _isAttachingReply
                              ? shadcn.CircularProgressIndicator(
                                  size: 13,
                                  color: tokens.textMuted,
                                )
                              : Icon(
                                  shadcn.LucideIcons.paperclip,
                                  size: 16,
                                  color: tokens.textMuted,
                                ),
                        ),
                      ),
                    ),
                  ),
                if (!widget.readOnly)
                  Tooltip(
                    message: 'Add emoji',
                    child: UiPressable(
                      key: ValueKey('comment-reply-emoji-${widget.comment.id}'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: _openReplyEmojiPicker,
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: Center(
                          child: Icon(
                            shadcn.LucideIcons.smile,
                            size: 16,
                            color: tokens.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
                Tooltip(
                  message: 'Kirim balasan',
                  child: UiPressable(
                    key: ValueKey('comment-reply-send-${widget.comment.id}'),
                    onTap: widget.readOnly ? null : _submitReply,
                    borderRadius: BorderRadius.circular(10),
                    child: AnimatedContainer(
                      duration: AppMotion.durationFor(context, AppMotion.hover),
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: hasText && !widget.readOnly
                            ? tokens.accent
                            : tokens.panelBorder.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        shadcn.LucideIcons.arrowUp,
                        size: 16,
                        color: hasText && !widget.readOnly
                            ? tokens.accentForeground
                            : tokens.textMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReactionChip(AppTokens tokens, String emoji, int count) =>
      UiButton(
        key: ValueKey('comment-reaction-$emoji-${widget.comment.id}'),
        onPressed: widget.readOnly ? null : () => _selectReaction(emoji),
        variant: UiButtonVariant.ghost,
        size: UiButtonSize.sm,
        child: Text(
          '$emoji $count',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final visibleReplies = _showAllReplies
        ? widget.comment.replies
        : widget.comment.replies.take(3).toList();
    final remainingReplies =
        widget.comment.replies.length - visibleReplies.length;
    final reactions = widget.comment.reactions.entries
        .where((entry) => entry.value > 0)
        .toList();

    final hasAnyMetadata =
        widget.comment.normalizedLabels.isNotEmpty ||
        (widget.comment.assigneeName?.trim().isNotEmpty ?? false) ||
        widget.comment.dueDate != null;

    final commentContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CommentAvatar(
              name: widget.comment.authorName,
              color: tokens.accent,
              radius: 13,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Tooltip(
                          message: widget.comment.authorName,
                          child: Text(
                            widget.comment.authorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.text,
                              fontSize: AppTypography.labelSize,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      if (widget.comment.editedAt != null) ...[
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          'Edited',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: AppTypography.metadataSize,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 1),
                  Tooltip(
                    message: formatCommentTimestamp(
                      context,
                      widget.comment.createdAt,
                    ),
                    child: Text(
                      formatCommentTimestamp(context, widget.comment.createdAt),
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
            if (widget.comment.resolved)
              const Padding(
                padding: EdgeInsets.only(right: AppSpacing.xxs),
                child: UiBadge('Selesai', variant: UiBadgeVariant.secondary),
              ),
            if (widget.onMetadataChanged != null)
              UiIconButton(
                key: ValueKey('comment-metadata-toggle-${widget.comment.id}'),
                icon: shadcn.LucideIcons.slidersHorizontal,
                tooltip: _showMetadata ? 'Hide details' : 'Details',
                size: UiButtonSize.xs,
                selected: _showMetadata || hasAnyMetadata,
                onPressed: () => setState(() => _showMetadata = !_showMetadata),
              ),
            UiMenuButton<CommentCardAction>(
              buttonKey: ValueKey('comment-menu-${widget.comment.id}'),
              tooltip: 'Aksi komentar',
              icon: shadcn.LucideIcons.ellipsis,
              items: [
                UiMenuAction(
                  value: CommentCardAction.reply,
                  label: 'Balas',
                  icon: shadcn.LucideIcons.reply,
                  enabled: !widget.readOnly,
                ),
                UiMenuAction(
                  value: CommentCardAction.reaction,
                  label: 'Beri reaksi',
                  icon: shadcn.LucideIcons.smile,
                  enabled: !widget.readOnly,
                ),
                UiMenuAction(
                  value: CommentCardAction.edit,
                  label: 'Edit',
                  icon: shadcn.LucideIcons.pencil,
                  enabled: !widget.readOnly,
                ),
                if (widget.onMetadataChanged != null)
                  UiMenuAction(
                    value: CommentCardAction.details,
                    label: _showMetadata
                        ? 'Sembunyikan detail'
                        : 'Detail & label',
                    icon: shadcn.LucideIcons.slidersHorizontal,
                  ),
                UiMenuAction(
                  value: CommentCardAction.resolve,
                  label: widget.comment.resolved
                      ? 'Buka kembali'
                      : 'Selesaikan',
                  icon: widget.comment.resolved
                      ? shadcn.LucideIcons.undo
                      : shadcn.LucideIcons.circle,
                  enabled: !widget.readOnly,
                ),
                UiMenuAction(
                  value: CommentCardAction.delete,
                  label: 'Hapus',
                  icon: shadcn.LucideIcons.trash2,
                  enabled: !widget.readOnly,
                  destructive: true,
                ),
              ],
              onSelected: _handleAction,
            ),
            if (widget.onDismiss != null)
              UiIconButton(
                key: ValueKey('comment-dismiss-${widget.comment.id}'),
                icon: shadcn.LucideIcons.x,
                tooltip: 'Tutup komentar',
                onPressed: widget.onDismiss,
                size: UiButtonSize.sm,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_isEditing)
          _buildEditEditor(context, tokens)
        else
          Text(
            widget.comment.text,
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: widget.comment.resolved ? tokens.textMuted : tokens.text,
              decoration: widget.comment.resolved
                  ? TextDecoration.lineThrough
                  : TextDecoration.none,
              decorationThickness: widget.comment.resolved ? 1.4 : null,
              height: 1.45,
            ),
          ),
        if (widget.comment.attachments.isNotEmpty)
          CommentAttachmentList(attachments: widget.comment.attachments),
        if (widget.onMetadataChanged != null && _showMetadata)
          CommentMetadataPanel(
            comment: widget.comment,
            readOnly: widget.readOnly,
            onChanged: widget.onMetadataChanged!,
            onPickAttachment: widget.onPickAttachment,
          )
        else if (hasAnyMetadata)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs + 2),
            child: UiPressable(
              borderRadius: BorderRadius.circular(AppRadius.control),
              onTap: widget.onMetadataChanged == null
                  ? null
                  : () => setState(() => _showMetadata = true),
              child: Wrap(
                spacing: AppSpacing.xxs,
                runSpacing: AppSpacing.xxs,
                children: [
                  for (final label in widget.comment.normalizedLabels)
                    UiBadge(label, variant: UiBadgeVariant.secondary),
                  if (widget.comment.assigneeName?.trim().isNotEmpty ?? false)
                    UiBadge(
                      widget.comment.assigneeName!.trim(),
                      variant: UiBadgeVariant.info,
                    ),
                  if (widget.comment.dueDate != null)
                    UiBadge(
                      '${widget.comment.dueDate!.toLocal().month}/${widget.comment.dueDate!.toLocal().day}',
                      variant: UiBadgeVariant.warning,
                    ),
                ],
              ),
            ),
          ),
        if (reactions.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
          Wrap(
            spacing: AppSpacing.xxs,
            runSpacing: AppSpacing.xxs,
            children: [
              for (final entry in reactions)
                _buildReactionChip(tokens, entry.key, entry.value),
            ],
          ),
        ],
        if (_showReactionPicker) _buildReactionPicker(context, tokens),
        if (widget.comment.replies.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Icon(
                shadcn.LucideIcons.messagesSquare,
                size: 14,
                color: tokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              Text(
                'Balasan',
                style: Theme.of(context).textTheme.labelSmall!.copyWith(
                  color: tokens.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              UiBadge('${widget.comment.replies.length}'),
            ],
          ),
          for (final reply in visibleReplies) _buildReplyPreview(reply),
          if (remainingReplies > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: UiButton(
                key: ValueKey('comment-show-replies-${widget.comment.id}'),
                onPressed: () => setState(() => _showAllReplies = true),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                prefix: const Icon(shadcn.LucideIcons.chevronDown, size: 14),
                child: Text(
                  'Lihat $remainingReplies balasan lainnya',
                  style: const TextStyle(fontSize: AppTypography.metadataSize),
                ),
              ),
            )
          else if (_showAllReplies && widget.comment.replies.length > 3)
            Align(
              alignment: Alignment.centerLeft,
              child: UiButton(
                key: ValueKey('comment-collapse-replies-${widget.comment.id}'),
                onPressed: () => setState(() => _showAllReplies = false),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                prefix: const Icon(shadcn.LucideIcons.chevronUp, size: 14),
                child: const Text(
                  'Sembunyikan balasan',
                  style: TextStyle(fontSize: AppTypography.metadataSize),
                ),
              ),
            ),
        ],
        if (widget.comment.replies.isNotEmpty || widget.comment.resolved) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (widget.comment.replies.isNotEmpty)
                UiButton(
                  key: ValueKey('comment-replies-count-${widget.comment.id}'),
                  onPressed: () =>
                      setState(() => _showAllReplies = !_showAllReplies),
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.sm,
                  prefix: const Icon(
                    shadcn.LucideIcons.messagesSquare,
                    size: 14,
                  ),
                  child: Text(
                    '${widget.comment.replies.length} balasan',
                    style: const TextStyle(
                      fontSize: AppTypography.metadataSize,
                    ),
                  ),
                ),
              if (widget.comment.resolved)
                const UiBadge('Selesai', variant: UiBadgeVariant.secondary),
            ],
          ),
        ],
        if (_isReplying) _buildReplyComposer(context, tokens),
        if (widget.comment.resolved) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Thread ini sudah diselesaikan.',
            style: TextStyle(
              color: tokens.success,
              fontSize: AppTypography.metadataSize,
            ),
          ),
        ],
      ],
    );
    if (widget.embedded) return commentContent;

    return Container(
      width: _commentPanelWidth(context),
      margin: const EdgeInsets.only(left: AppSpacing.sm),
      child: UiSurface(
        color: tokens.panelElevated,
        padding: const EdgeInsets.all(AppSpacing.md),
        borderColor: widget.comment.resolved
            ? tokens.success.withValues(alpha: 0.8)
            : null,
        child: commentContent,
      ),
    );
  }
}

@immutable
class CanvasCommentLeaderLineScene {
  const CanvasCommentLeaderLineScene({
    required this.start,
    required this.end,
    required this.color,
  });

  final Offset start;
  final Offset end;
  final Color color;

  @override
  bool operator ==(Object other) =>
      other is CanvasCommentLeaderLineScene &&
      other.start == start &&
      other.end == end &&
      other.color == color;

  @override
  int get hashCode => Object.hash(start, end, color);
}

class CanvasCommentLeaderLinePainter extends CustomPainter {
  CanvasCommentLeaderLinePainter({required this.scene});

  final CanvasCommentLeaderLineScene scene;
  final Paint _paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    _paint.color = scene.color;
    canvas.drawLine(scene.start, scene.end, _paint);
  }

  @override
  bool shouldRepaint(covariant CanvasCommentLeaderLinePainter oldDelegate) =>
      oldDelegate.scene != scene;
}

class CanvasCommentPreviewCard extends StatelessWidget {
  final CanvasComment comment;
  final VoidCallback onTap;
  final VoidCallback? onDragStart;
  final ValueChanged<Offset>? onDragUpdate;
  final VoidCallback? onDragEnd;
  final VoidCallback? onDragCancel;

  const CanvasCommentPreviewCard({
    required this.comment,
    required this.onTap,
    this.onDragStart,
    this.onDragUpdate,
    this.onDragEnd,
    this.onDragCancel,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final commentColor = Color(comment.colorValue ?? tokens.warning.toARGB32());
    final text = comment.text.trim().isEmpty
        ? 'Klik untuk menambahkan komentar'
        : comment.text.trim();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: onDragStart == null ? null : (_) => onDragStart!(),
      onPanUpdate: onDragUpdate == null
          ? null
          : (details) => onDragUpdate!(details.delta),
      onPanEnd: onDragEnd == null ? null : (_) => onDragEnd!(),
      onPanCancel: onDragCancel,
      child: Material(
        color: Colors.transparent,
        child: UiPressable(
          onTap: onTap,
          mouseCursor: SystemMouseCursors.click,
          borderRadius: BorderRadius.circular(AppRadius.panel),
          child: Container(
            width: 250,
            padding: const EdgeInsets.all(AppSpacing.sm + AppSpacing.xxs),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(AppRadius.panel),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
              boxShadow: AppShadows.dock(
                tokens,
                dark: Theme.of(context).brightness == Brightness.dark,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CommentAvatar(
                  name: comment.authorName,
                  color: commentColor,
                  radius: 12,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        comment.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.text,
                          fontSize: AppTypography.labelSize,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: AppTypography.bodySize,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CanvasCommentThreadCard extends StatelessWidget {
  final List<CanvasComment> comments;
  final bool readOnly;
  final void Function(CanvasComment, String) onReply;
  final void Function(CanvasComment, String) onEdit;
  final void Function(CanvasComment, String) onReaction;
  final void Function(CanvasComment, bool) onResolve;
  final ValueChanged<CanvasComment> onDelete;
  final void Function(CanvasComment, CommentReply, String)? onEditReply;
  final void Function(CanvasComment, CommentReply)? onDeleteReply;
  final void Function(CanvasComment, CanvasComment)? onMetadataChanged;
  final Future<CommentAttachment?> Function(CanvasComment)? onPickAttachment;
  final ValueChanged<String> onCreateNewComment;
  final VoidCallback? onDragStart;
  final ValueChanged<Offset>? onDragUpdate;
  final VoidCallback? onDragEnd;
  final VoidCallback? onDragCancel;

  static const _commentColors = <(String, Color)>[
    ('Amber', Color(0xFFFFC857)),
    ('Red', Color(0xFFEF6B73)),
    ('Orange', Color(0xFFFF9558)),
    ('Green', Color(0xFF61C59A)),
    ('Teal', Color(0xFF57C7C2)),
    ('Blue', Color(0xFF6AA9FF)),
    ('Purple', Color(0xFFAD8BFF)),
    ('Gray', Color(0xFF9AA4B2)),
  ];

  const CanvasCommentThreadCard({
    required this.comments,
    required this.readOnly,
    required this.onReply,
    required this.onEdit,
    required this.onReaction,
    required this.onResolve,
    required this.onDelete,
    required this.onCreateNewComment,
    this.onEditReply,
    this.onDeleteReply,
    this.onMetadataChanged,
    this.onPickAttachment,
    this.onDragStart,
    this.onDragUpdate,
    this.onDragEnd,
    this.onDragCancel,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final ordered = [...comments]
      ..sort((left, right) => left.createdAt.compareTo(right.createdAt));
    if (ordered.isEmpty) return const SizedBox.shrink();
    final threadId = ordered.first.feedbackThreadKey;
    final anchor = ordered.first;
    final hasResolvedComment = ordered.any((comment) => comment.resolved);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final commentColor = Color(anchor.colorValue ?? tokens.warning.toARGB32());

    return LayoutBuilder(
      builder: (context, constraints) => Container(
        width: _boundedCommentPanelWidth(
          context,
          constraints.hasBoundedWidth ? constraints.maxWidth : null,
        ),
        margin: const EdgeInsets.only(left: AppSpacing.sm),
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: hasResolvedComment
                ? tokens.success.withValues(alpha: 0.75)
                : tokens.panelBorder,
            width: AppBorder.thin,
          ),
          boxShadow: AppShadows.dock(tokens, dark: isDark),
        ),
        padding: const EdgeInsets.all(AppSpacing.sm + AppSpacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: onDragStart == null
                      ? null
                      : (_) => onDragStart!(),
                  onPanUpdate: onDragUpdate == null
                      ? null
                      : (details) => onDragUpdate!(details.delta),
                  onPanEnd: onDragEnd == null ? null : (_) => onDragEnd!(),
                  onPanCancel: onDragCancel,
                  child: SizedBox(
                    height: AppControlSize.minimumHitTarget,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: AppSpacing.xs,
                        ),
                        child: Text(
                          'Feedback',
                          style: Theme.of(context).textTheme.labelMedium!
                              .copyWith(
                                color: tokens.textMuted,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (ordered.length > 1) ...[
                  const SizedBox(width: AppSpacing.xs),
                  UiBadge('${ordered.length} komentar'),
                ],
                const Spacer(),
                if (!readOnly && onMetadataChanged != null) ...[
                  UiMenuButton<int>(
                    tooltip: 'Ubah warna komentar',
                    onSelected: (colorValue) => onMetadataChanged!(
                      anchor,
                      anchor.copyWith(colorValue: colorValue),
                    ),
                    items: [
                      for (final (name, color) in _commentColors)
                        UiMenuAction<int>(
                          value: color.toARGB32(),
                          label: name,
                          icon: shadcn.LucideIcons.circle,
                          selected: color.toARGB32() == anchor.colorValue,
                          child: Row(
                            children: [
                              Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Text(name),
                            ],
                          ),
                        ),
                    ],
                    trigger: SizedBox.square(
                      dimension: AppControlSize.minimumHitTarget,
                      child: Center(
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: commentColor,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: tokens.textMuted.withValues(alpha: 0.55),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  UiIconButton(
                    key: ValueKey('canvas-comment-pin-${anchor.id}'),
                    icon: anchor.isPinned
                        ? shadcn.LucideIcons.pin
                        : shadcn.LucideIcons.pin,
                    tooltip: anchor.isPinned
                        ? 'Lepas sematan komentar'
                        : 'Sematkan komentar',
                    size: UiButtonSize.sm,
                    selected: anchor.isPinned,
                    onPressed: () => onMetadataChanged!(
                      anchor,
                      anchor.copyWith(isPinned: !anchor.isPinned),
                    ),
                  ),
                ],
                if (!readOnly) ...[
                  UiIconButton(
                    icon: shadcn.LucideIcons.smile,
                    tooltip: 'React',
                    size: UiButtonSize.sm,
                    onPressed: () async {
                      final emoji = await showCommentEmojiPicker(context);
                      if (emoji != null) onReaction(anchor, emoji);
                    },
                  ),
                  UiIconButton(
                    icon: hasResolvedComment
                        ? shadcn.LucideIcons.circleCheck
                        : shadcn.LucideIcons.circle,
                    tooltip: hasResolvedComment
                        ? 'Reopen thread'
                        : 'Resolve thread',
                    size: UiButtonSize.sm,
                    selected: hasResolvedComment,
                    onPressed: () => onResolve(anchor, !hasResolvedComment),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
            for (var index = 0; index < ordered.length; index++) ...[
              CanvasCommentCard(
                key: ValueKey('comment-card-${ordered[index].id}'),
                comment: ordered[index],
                readOnly: readOnly,
                embedded: true,
                onReply: (text) => onReply(ordered[index], text),
                onEdit: (text) => onEdit(ordered[index], text),
                onReaction: (emoji) => onReaction(ordered[index], emoji),
                onResolve: (resolved) => onResolve(ordered[index], resolved),
                onDelete: () => onDelete(ordered[index]),
                onMetadataChanged: onMetadataChanged == null
                    ? null
                    : (updated) => onMetadataChanged!(ordered[index], updated),
                onPickAttachment: onPickAttachment == null
                    ? null
                    : () => onPickAttachment!(ordered[index]),
                onEditReply: onEditReply == null
                    ? null
                    : (reply, text) =>
                          onEditReply!(ordered[index], reply, text),
                onDeleteReply: onDeleteReply == null
                    ? null
                    : (reply) => onDeleteReply!(ordered[index], reply),
                onDismiss: null,
              ),
              if (index < ordered.length - 1)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: Divider(
                    height: AppBorder.thin,
                    color: tokens.panelBorder,
                  ),
                ),
            ],
            const SizedBox(height: AppSpacing.md),
            NewCommentComposer(
              threadId: threadId,
              readOnly: readOnly,
              onSubmit: onCreateNewComment,
              onPickAttachment:
                  !readOnly &&
                      onPickAttachment != null &&
                      onMetadataChanged != null
                  ? () async {
                      final attachment = await onPickAttachment!(anchor);
                      if (attachment == null) return;
                      onMetadataChanged!(
                        anchor,
                        anchor.copyWith(
                          attachments: [...anchor.attachments, attachment],
                        ),
                      );
                    }
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
