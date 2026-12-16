import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/features/media/universal_media_classifier.dart';

/// Displays and enables inline editing of universal media captions on canvas cards.
class UniversalCaptionOverlay extends StatefulWidget {
  final CanvasNode node;
  final UniversalDescriptionSnapshot snapshot;
  final bool selected;
  final bool canEdit;
  final VoidCallback? onSelect;
  final ValueChanged<String> onUpdateText;

  const UniversalCaptionOverlay({
    super.key,
    required this.node,
    required this.snapshot,
    required this.selected,
    required this.canEdit,
    required this.onUpdateText,
    this.onSelect,
  });

  @override
  State<UniversalCaptionOverlay> createState() =>
      _UniversalCaptionOverlayState();
}

class _UniversalCaptionOverlayState extends State<UniversalCaptionOverlay> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  bool _editing = false;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.snapshot.text ?? '');
    _focusNode = FocusNode(debugLabel: 'Canvas universal caption')
      ..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant UniversalCaptionOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.node.id != widget.node.id) {
      _editing = false;
      _syncController(widget.snapshot.text ?? '');
    } else if (!_focusNode.hasFocus) {
      _syncController(widget.snapshot.text ?? '');
    }
    if (!widget.canEdit && _editing) {
      _editing = false;
    }
  }

  void _syncController(String nextText) {
    if (_controller.text == nextText) return;
    _syncing = true;
    try {
      _controller.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: nextText.length),
      );
    } finally {
      _syncing = false;
    }
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus && _editing) {
      setState(() => _editing = false);
      _syncController(widget.snapshot.text ?? '');
    }
  }

  void _startEditing() {
    if (!widget.canEdit) return;
    if (!widget.selected) {
      widget.onSelect?.call();
    }
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.requestFocus();
      _controller.selection = TextSelection.collapsed(
        offset: _controller.text.length,
      );
    });
  }

  void _finishEditing() {
    if (!_editing) return;
    setState(() => _editing = false);
    _focusNode.unfocus();
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChange)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final trimmed = widget.snapshot.text?.trim() ?? '';
    final isInside = widget.snapshot.placement == 'inside';

    if (trimmed.isEmpty && !widget.canEdit && !_editing) {
      return const SizedBox.shrink();
    }

    if (_editing && widget.canEdit) {
      return Container(
        decoration: BoxDecoration(
          color: tokens.panelElevated.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.accent, width: AppBorder.thin),
        ),
        child: UiTextField(
          key: ValueKey('canvas-inline-caption-input-${widget.node.id}'),
          controller: _controller,
          focusNode: _focusNode,
          hint: 'Add caption...',
          minLines: 1,
          maxLines: 3,
          minimal: true,
          autofocus: true,
          textInputAction: TextInputAction.done,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xxs + 2,
          ),
          textStyle: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: tokens.text),
          onChanged: (value) {
            if (!_syncing) {
              widget.onUpdateText(value);
            }
          },
          onSubmitted: (_) => _finishEditing(),
        ),
      );
    }

    final displayWidget = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs + 1,
      ),
      decoration: BoxDecoration(
        color: isInside
            ? tokens.panelElevated.withValues(alpha: 0.92)
            : tokens.panelElevated.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(
          color: tokens.panelBorder.withValues(alpha: isInside ? 0.9 : 0.7),
          width: AppBorder.thin,
        ),
      ),
      child: Text(
        trimmed.isNotEmpty ? trimmed : 'Add caption...',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: trimmed.isNotEmpty
              ? tokens.text
              : tokens.textMuted.withValues(alpha: 0.8),
          fontStyle: trimmed.isEmpty ? FontStyle.italic : FontStyle.normal,
        ),
      ),
    );

    final allowInteractiveTap =
        widget.canEdit && (!isInside || widget.selected);
    if (!allowInteractiveTap) {
      return IgnorePointer(child: displayWidget);
    }

    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: GestureDetector(
        key: ValueKey('canvas-caption-pill-${widget.node.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: _startEditing,
        child: displayWidget,
      ),
    );
  }
}
