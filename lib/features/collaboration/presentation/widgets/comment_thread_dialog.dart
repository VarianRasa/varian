import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/features/collaboration/state/collaboration_provider.dart';

class CommentThreadDialog extends ConsumerStatefulWidget {
  final CanvasComment comment;
  final void Function(CanvasComment updatedComment)? onUpdate;

  const CommentThreadDialog({super.key, required this.comment, this.onUpdate});

  @override
  ConsumerState<CommentThreadDialog> createState() =>
      _CommentThreadDialogState();
}

class _CommentThreadDialogState extends ConsumerState<CommentThreadDialog> {
  late CanvasComment _currentComment;
  final _replyController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _currentComment = widget.comment;
  }

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  void _sendReply() {
    final text = _replyController.text.trim();
    if (text.isEmpty) return;

    final mentionRegex = RegExp(r'@([a-zA-Z0-9_]+)');
    final foundMentions = mentionRegex
        .allMatches(text)
        .map((m) => m.group(1)!)
        .toList();
    final reply = CommentReply(
      id: const Uuid().v4(),
      authorId: 'user_self',
      authorName: 'You',
      text: text,
      createdAt: DateTime.now(),
    );
    final updated = _currentComment.copyWith(
      replies: [..._currentComment.replies, reply],
      mentions: {..._currentComment.mentions, ...foundMentions}.toList(),
    );
    setState(() => _currentComment = updated);
    _replyController.clear();
    ref.read(commentsProvider.notifier).addComment(updated);
    widget.onUpdate?.call(updated);
  }

  void _toggleReaction(String emoji) {
    final currentCount = _currentComment.reactions[emoji] ?? 0;
    final updatedReactions = Map<String, int>.from(_currentComment.reactions);
    if (currentCount > 0) {
      updatedReactions.remove(emoji);
    } else {
      updatedReactions[emoji] = 1;
    }
    final updated = _currentComment.copyWith(reactions: updatedReactions);
    setState(() => _currentComment = updated);
    ref.read(commentsProvider.notifier).addComment(updated);
    widget.onUpdate?.call(updated);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final size = MediaQuery.sizeOf(context);
    final width = (size.width - 32).clamp(280.0, 440.0);
    return FDialog(
      semanticsLabel: 'Comment thread',
      constraints: BoxConstraints(minWidth: 280, maxWidth: width),
      builder: (context, style) => SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: tokens.accent,
                    child: Text(
                      _currentComment.authorName.substring(0, 1).toUpperCase(),
                      style: TextStyle(
                        color: tokens.panelElevated,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _currentComment.authorName,
                          style: TextStyle(
                            color: tokens.text,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _currentComment.createdAt
                              .toLocal()
                              .toString()
                              .substring(0, 16),
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  UiIconButton(
                    icon: Icons.close,
                    tooltip: 'Close comment thread',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _currentComment.text,
                style: TextStyle(color: tokens.text, fontSize: 13),
              ),
              if (_currentComment.mentions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: _currentComment.mentions
                      .map(
                        (mention) => UiBadge(
                          '@$mention',
                          variant: FBadgeVariant.secondary,
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: ['👍', '❤️', '🚀', '👀'].map((emoji) {
                  final count = _currentComment.reactions[emoji] ?? 0;
                  final selected = count > 0;
                  return UiButton(
                    onPressed: () => _toggleReaction(emoji),
                    variant: selected
                        ? FButtonVariant.primary
                        : FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    child: Text('$emoji ${count > 0 ? count : ''}'.trim()),
                  );
                }).toList(),
              ),
              Divider(color: tokens.panelBorder, height: 24),
              if (_currentComment.replies.isNotEmpty) ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _currentComment.replies.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final reply = _currentComment.replies[index];
                      return UiSurface(
                        padding: const EdgeInsets.all(8),
                        color: tokens.panelElevated,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  reply.authorName,
                                  style: TextStyle(
                                    color: tokens.text,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  reply.createdAt
                                      .toLocal()
                                      .toString()
                                      .substring(11, 16),
                                  style: TextStyle(
                                    color: tokens.textMuted,
                                    fontSize: 9,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              reply.text,
                              style: TextStyle(
                                color: tokens.text,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: UiTextField(
                      controller: _replyController,
                      hint: 'Reply or type @name...',
                      onSubmitted: (_) => _sendReply(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  UiIconButton(
                    icon: Icons.send_rounded,
                    tooltip: 'Send reply',
                    onPressed: _sendReply,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
