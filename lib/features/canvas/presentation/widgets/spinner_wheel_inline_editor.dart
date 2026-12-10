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
    final boldText = MediaQuery.boldTextOf(context);
    return Material(
      color: tokens.panelElevated,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
          borderRadius: BorderRadius.circular(AppRadius.panel),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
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
            Divider(height: AppBorder.thin, color: tokens.panelBorder),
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
                            'Options',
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
                      'Double-click the card to edit. Single-click spins the wheel.',
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
