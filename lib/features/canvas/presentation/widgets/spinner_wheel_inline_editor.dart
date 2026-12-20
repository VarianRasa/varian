import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';

class SpinnerWheelInlineEditor extends StatefulWidget {
  const SpinnerWheelInlineEditor({
    super.key,
    required this.payload,
    required this.onChanged,
    required this.onSave,
    required this.onCancel,
  });

  final SpinnerWheelPayload payload;
  final ValueChanged<SpinnerWheelPayload> onChanged;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  @override
  State<SpinnerWheelInlineEditor> createState() =>
      _SpinnerWheelInlineEditorState();
}

class _SpinnerWheelInlineEditorState extends State<SpinnerWheelInlineEditor> {
  late final TextEditingController _titleController;
  late final List<TextEditingController> _segmentControllers;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.payload.title);
    _segmentControllers = widget.payload.segments
        .map((segment) => TextEditingController(text: segment))
        .toList();
  }

  @override
  void didUpdateWidget(covariant SpinnerWheelInlineEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_titleController.text != widget.payload.title) {
      _titleController.value = TextEditingValue(
        text: widget.payload.title,
        selection: TextSelection.collapsed(offset: widget.payload.title.length),
      );
    }
    while (_segmentControllers.length > widget.payload.segments.length) {
      _segmentControllers.removeLast().dispose();
    }
    while (_segmentControllers.length < widget.payload.segments.length) {
      _segmentControllers.add(
        TextEditingController(
          text: widget.payload.segments[_segmentControllers.length],
        ),
      );
    }
    for (var i = 0; i < _segmentControllers.length; i++) {
      final value = widget.payload.segments[i];
      if (_segmentControllers[i].text != value) {
        _segmentControllers[i].value = TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
        );
      }
    }
  }

  SpinnerWheelPayload _sync() => widget.payload.copyWith(
    title: _titleController.text,
    segments: _segmentControllers.map((controller) => controller.text).toList(),
  );

  void _emit() => widget.onChanged(_sync());

  @override
  void dispose() {
    _titleController.dispose();
    for (final controller in _segmentControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final boldText = MediaQuery.boldTextOf(context);
    final chassisTop = isDark
        ? const Color(0xFF283244)
        : const Color(0xFFF3F1EC);
    final chassisBottom = isDark
        ? const Color(0xFF171E2A)
        : const Color(0xFFE0DBD0);
    final headerBg = isDark ? const Color(0xFF2E394C) : const Color(0xFFE7E2D8);
    const wedgeSwatches = <Color>[
      Color(0xFF334155),
      Color(0xFF1E3A5F),
      Color(0xFF0F766E),
      Color(0xFFD97706),
      Color(0xFFBE123C),
      Color(0xFF475569),
      Color(0xFF7C3AED),
      Color(0xFF059669),
    ];

    return Material(
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [chassisTop, chassisBottom],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.14)
                : const Color(0xFFB8B2A6),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.52 : 0.2),
              offset: const Offset(0, 8),
              blurRadius: 18,
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.18),
              offset: const Offset(0, 4),
              blurRadius: 0,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: headerBg,
                  border: Border(
                    bottom: BorderSide(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.5 : 0.14,
                      ),
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      const ExcludeSemantics(
                        child: Icon(
                          LucideIcons.refreshCw,
                          size: AppIconSize.regular,
                        ),
                      ),
                      SizedBox(
                        width: 180,
                        child: UiTextField(
                          key: const ValueKey('spinner-inline-title'),
                          controller: _titleController,
                          hint: 'Spinner Wheel',
                          onChanged: (_) => _emit(),
                        ),
                      ),
                      UiIconButton(
                        icon: LucideIcons.check,
                        tooltip: 'Save spinner wheel',
                        onPressed: widget.onSave,
                      ),
                      UiIconButton(
                        icon: LucideIcons.x,
                        tooltip: 'Cancel spinner wheel changes',
                        onPressed: widget.onCancel,
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Wheel segments',
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(
                                    color: tokens.text,
                                    fontWeight: boldText
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                  ),
                            ),
                          ),
                          Semantics(
                            button: true,
                            label: 'Add spinner option',
                            sortKey: const OrdinalSortKey(0),
                            child: UiIconButton(
                              icon: LucideIcons.plus,
                              tooltip: 'Add option',
                              onPressed: () {
                                final synced = _sync();
                                final next = [
                                  ...synced.segments,
                                  'Option ${synced.segments.length + 1}',
                                ];
                                widget.onChanged(
                                  synced.copyWith(
                                    segments: next,
                                    clearSelectedIndex: true,
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      for (var i = 0; i < _segmentControllers.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                          child: Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                margin: const EdgeInsets.only(
                                  right: AppSpacing.xs,
                                ),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    center: const Alignment(-0.3, -0.3),
                                    colors: [
                                      Color.lerp(
                                        wedgeSwatches[i % wedgeSwatches.length],
                                        Colors.white,
                                        0.45,
                                      )!,
                                      wedgeSwatches[i % wedgeSwatches.length],
                                    ],
                                  ),
                                  border: Border.all(
                                    color: const Color(
                                      0xFFFDE68A,
                                    ).withValues(alpha: 0.7),
                                    width: 1.0,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.28,
                                      ),
                                      offset: const Offset(0, 1),
                                      blurRadius: 2,
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: UiTextField(
                                  key: ValueKey('spinner-inline-option-$i'),
                                  controller: _segmentControllers[i],
                                  hint: 'Option ${i + 1}',
                                  onChanged: (_) => _emit(),
                                ),
                              ),
                              if (_segmentControllers.length > 2)
                                Semantics(
                                  button: true,
                                  label: 'Delete option ${i + 1}',
                                  hint: 'Removes this option from the wheel',
                                  sortKey: OrdinalSortKey(i + 1.0),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minWidth: 44,
                                      minHeight: 44,
                                    ),
                                    child: UiIconButton(
                                      icon: LucideIcons.trash2,
                                      color: tokens.danger,
                                      tooltip: 'Delete option ${i + 1}',
                                      iconSize: AppIconSize.regular,
                                      onPressed: () {
                                        final synced = _sync();
                                        final next = [...synced.segments]
                                          ..removeAt(i);
                                        widget.onChanged(
                                          synced.copyWith(
                                            segments: next,
                                            clearSelectedIndex: true,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Double-click the board to open settings. Single-click spins the wheel.',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
