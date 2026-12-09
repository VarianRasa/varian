import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

/// Compact inline rich-text description viewer and multiline editor supporting
/// `**bold**`, `*italic*`, `` `code` ``, and `- ` bullet lists.
class InlineRichDescriptionBox extends StatefulWidget {
  final String? description;
  final String hint;
  final bool readOnly;
  final bool autoEditWhenEmpty;
  final ValueChanged<String>? onSubmitDescription;

  const InlineRichDescriptionBox({
    super.key,
    required this.description,
    this.hint = 'Tambahkan deskripsi...',
    this.readOnly = false,
    this.autoEditWhenEmpty = false,
    this.onSubmitDescription,
  });

  @override
  State<InlineRichDescriptionBox> createState() =>
      _InlineRichDescriptionBoxState();
}

class _InlineRichDescriptionBoxState extends State<InlineRichDescriptionBox> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode(debugLabel: 'Inline rich description');
  final FocusNode _previewFocusNode = FocusNode(
    debugLabel: 'Inline rich description preview',
  );
  bool _previewFocused = false;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.description ?? '';
    _focusNode.addListener(_handleFocusChange);
    if (widget.autoEditWhenEmpty &&
        !widget.readOnly &&
        widget.onSubmitDescription != null &&
        (widget.description?.trim().isEmpty ?? true)) {
      _editing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _editing) {
          _focusNode.requestFocus();
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant InlineRichDescriptionBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.description ?? '';
    if (!_editing && _controller.text != next) {
      _controller.text = next;
    }
    if (widget.readOnly && _editing) {
      _editing = false;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _previewFocusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus && _editing) {
      _submit();
    }
  }

  void _startEditing() {
    if (widget.readOnly || widget.onSubmitDescription == null) return;
    setState(() {
      _editing = true;
      _controller.text = widget.description ?? '';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.requestFocus();
    });
  }

  void _submit() {
    if (!_editing) return;
    final trimmed = _controller.text.trim();
    setState(() => _editing = false);
    if (trimmed != (widget.description ?? '').trim()) {
      widget.onSubmitDescription?.call(trimmed);
    }
  }

  void _cancel() {
    setState(() {
      _editing = false;
      _controller.text = widget.description ?? '';
    });
  }

  void _wrapSelection(String prefix, String suffix) {
    final text = _controller.text;
    final selection = _controller.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final selected = text.substring(start, end);
    final replacement = '$prefix$selected$suffix';
    _controller.value = TextEditingValue(
      text: text.replaceRange(start, end, replacement),
      selection: TextSelection.collapsed(
        offset: start + prefix.length + selected.length,
      ),
    );
    _focusNode.requestFocus();
  }

  void _insertBulletLine() {
    final text = _controller.text;
    final selection = _controller.selection;
    final offset = selection.isValid ? selection.start : text.length;
    final needsNewline = offset > 0 && text[offset - 1] != '\n';
    final insertion = '${needsNewline ? '\n' : ''}- ';
    _controller.value = TextEditingValue(
      text: text.replaceRange(offset, offset, insertion),
      selection: TextSelection.collapsed(offset: offset + insertion.length),
    );
    _focusNode.requestFocus();
  }

  Widget _buildRichText(String source, AppTokens tokens) {
    final baseStyle = Theme.of(
      context,
    ).textTheme.bodySmall!.copyWith(color: tokens.textMuted, height: 1.4);
    final lines = source.split('\n');
    final spans = <InlineSpan>[];
    final tokenPattern = RegExp(r'(\*\*[^*]+\*\*|\*[^*]+\*|`[^`]+`)');

    for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
      var line = lines[lineIndex];
      if (line.startsWith('- ')) {
        line = '• ${line.substring(2)}';
      }
      var cursor = 0;
      for (final match in tokenPattern.allMatches(line)) {
        if (match.start > cursor) {
          spans.add(TextSpan(text: line.substring(cursor, match.start)));
        }
        final token = match.group(0)!;
        if (token.startsWith('**') && token.endsWith('**')) {
          spans.add(
            TextSpan(
              text: token.substring(2, token.length - 2),
              style: baseStyle.copyWith(
                fontWeight: FontWeight.w700,
                color: tokens.text,
              ),
            ),
          );
        } else if (token.startsWith('*') && token.endsWith('*')) {
          spans.add(
            TextSpan(
              text: token.substring(1, token.length - 1),
              style: baseStyle.copyWith(fontStyle: FontStyle.italic),
            ),
          );
        } else if (token.startsWith('`') && token.endsWith('`')) {
          spans.add(
            TextSpan(
              text: token.substring(1, token.length - 1),
              style: baseStyle.copyWith(
                fontFamily: 'monospace',
                color: tokens.accent,
              ),
            ),
          );
        }
        cursor = match.end;
      }
      if (cursor < line.length) {
        spans.add(TextSpan(text: line.substring(cursor)));
      }
      if (lineIndex < lines.length - 1) {
        spans.add(const TextSpan(text: '\n'));
      }
    }

    return RichText(
      maxLines: 6,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(style: baseStyle, children: spans),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final canEdit = !widget.readOnly && widget.onSubmitDescription != null;
    final text = widget.description?.trim() ?? '';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.panelElevated.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: tokens.panelBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        child: _editing
            ? Focus(
                onKeyEvent: (_, event) {
                  if (event is! KeyDownEvent) return KeyEventResult.ignored;
                  if (event.logicalKey == LogicalKeyboardKey.escape) {
                    _cancel();
                    return KeyEventResult.handled;
                  }
                  final isCtrlOrMeta =
                      HardwareKeyboard.instance.isControlPressed ||
                      HardwareKeyboard.instance.isMetaPressed;
                  if (isCtrlOrMeta &&
                      (event.logicalKey == LogicalKeyboardKey.enter ||
                          event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
                    _submit();
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        UiIconButton(
                          key: const ValueKey('rich-desc-bold'),
                          icon: LucideIcons.bold,
                          tooltip: 'Bold (**text**)',
                          size: UiButtonSize.sm,
                          onPressed: () => _wrapSelection('**', '**'),
                        ),
                        UiIconButton(
                          key: const ValueKey('rich-desc-italic'),
                          icon: LucideIcons.italic,
                          tooltip: 'Italic (*text*)',
                          size: UiButtonSize.sm,
                          onPressed: () => _wrapSelection('*', '*'),
                        ),
                        UiIconButton(
                          key: const ValueKey('rich-desc-list'),
                          icon: LucideIcons.list,
                          tooltip: 'Bullet list (- item)',
                          size: UiButtonSize.sm,
                          onPressed: _insertBulletLine,
                        ),
                        const Spacer(),
                        UiIconButton(
                          key: const ValueKey('rich-desc-save'),
                          icon: LucideIcons.check,
                          tooltip: 'Save description (Ctrl+Enter)',
                          size: UiButtonSize.sm,
                          onPressed: _submit,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onDoubleTap: () {},
                      child: UiTextField(
                        key: const Key('rich-desc-editor'),
                        controller: _controller,
                        focusNode: _focusNode,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        minLines: 2,
                        maxLines: 5,
                        hint:
                            'Tambahkan deskripsi (**bold**, *italic*, - list)...',
                      ),
                    ),
                  ],
                ),
              )
            : _buildPreview(canEdit, text, tokens),
      ),
    );
  }

  Widget _buildPreview(bool canEdit, String text, AppTokens tokens) {
    final Widget preview = GestureDetector(
      key: text.isEmpty
          ? const Key('rich-desc-placeholder')
          : const Key('rich-desc-text'),
      behavior: HitTestBehavior.opaque,
      onTap: canEdit ? _startEditing : null,
      child: text.isEmpty
          ? Text(
              widget.hint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall!.copyWith(
                color: tokens.textMuted.withValues(alpha: 0.75),
                fontStyle: FontStyle.italic,
              ),
            )
          : _buildRichText(text, tokens),
    );
    if (!canEdit) return preview;
    return FocusableActionDetector(
      focusNode: _previewFocusNode,
      onShowFocusHighlight: (focused) {
        if (_previewFocused != focused) {
          setState(() => _previewFocused = focused);
        }
      },
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _startEditing();
            return null;
          },
        ),
      },
      child: Semantics(
        button: true,
        label: 'Edit description',
        onTap: _startEditing,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: _previewFocused ? tokens.selection : Colors.transparent,
              width: AppBorder.focus,
            ),
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: preview,
        ),
      ),
    );
  }
}
