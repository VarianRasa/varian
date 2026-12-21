import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/domain/bulk_sticky_builder.dart';

class BulkStickyResult {
  final List<String> lines;
  final Color selectedColor;
  final bool cycleColors;

  const BulkStickyResult({
    required this.lines,
    required this.selectedColor,
    required this.cycleColors,
  });
}

class BulkStickyDialog extends StatefulWidget {
  final Color initialColor;
  final bool initialCycleColors;
  final int maxNotes;

  const BulkStickyDialog({
    super.key,
    this.initialColor = const Color(0xFFFEF08A),
    this.initialCycleColors = false,
    this.maxNotes = 100,
  });

  @override
  State<BulkStickyDialog> createState() => _BulkStickyDialogState();
}

class _BulkStickyDialogState extends State<BulkStickyDialog> {
  static const List<String> _colorNames = <String>[
    'Yellow',
    'Mint',
    'Sky',
    'Pink',
    'Lavender',
    'Peach',
  ];

  late final TextEditingController _controller;
  late Color _selectedColor;
  late bool _cycleColors;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _selectedColor = widget.initialColor;
    _cycleColors = widget.initialCycleColors;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<String> get _parsedLines =>
      BulkStickyBuilder.parseLines(_controller.text, maxNotes: widget.maxNotes);

  int get _rawNonEmptyLineCount {
    var count = 0;
    for (final rawLine in _controller.text.split(RegExp(r'\r?\n'))) {
      if (rawLine.trim().isNotEmpty) {
        count++;
      }
    }
    return count;
  }

  void _submit() {
    final lines = _parsedLines;
    if (lines.isEmpty) return;
    Navigator.of(context).pop(
      BulkStickyResult(
        lines: lines,
        selectedColor: _selectedColor,
        cycleColors: _cycleColors,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final lines = _parsedLines;
    final rawNonEmptyCount = _rawNonEmptyLineCount;
    final count = lines.length;
    final countLabel = count == 1
        ? 'Create 1 sticky note'
        : 'Create $count sticky notes';
    final counterLabel = count == 0
        ? 'Enter one note per line'
        : '$count sticky ${count == 1 ? 'note' : 'notes'} ready';
    final maxWidth = AppResponsive.dialogWidth(context, preferred: 520);
    final maxHeight = AppResponsive.dialogHeight(context, preferred: 560);

    return UiDialog(
      semanticsLabel: 'Bulk create sticky notes',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      builder: (dialogContext, style) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          child: Padding(
            padding: AppResponsive.dialogPadding(dialogContext),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppDialogHeader(
                  title: 'Bulk create sticky notes',
                  subtitle:
                      'Paste or type one idea per line to lay out sticky notes in a grid.',
                  icon: LucideIcons.fileText,
                  onClose: () => Navigator.of(dialogContext).pop(),
                ),
                const SizedBox(height: AppSpacing.md),
                UiTextField(
                  key: const ValueKey('bulk-sticky-input'),
                  controller: _controller,
                  hint: 'One sticky note per line...',
                  minLines: 6,
                  maxLines: 8,
                  autofocus: true,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Sticky color',
                  style: Theme.of(dialogContext).textTheme.labelMedium
                      ?.copyWith(
                        color: tokens.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (
                      var index = 0;
                      index < BulkStickyConfig.defaultPalette.length;
                      index++
                    )
                      _ColorSwatchButton(
                        key: ValueKey('bulk-sticky-color-$index'),
                        color: BulkStickyConfig.defaultPalette[index],
                        label: index < _colorNames.length
                            ? _colorNames[index]
                            : 'Color ${index + 1}',
                        selected:
                            !_cycleColors &&
                            _selectedColor ==
                                BulkStickyConfig.defaultPalette[index],
                        dimmed: _cycleColors,
                        onTap: () => setState(() {
                          _selectedColor =
                              BulkStickyConfig.defaultPalette[index];
                          _cycleColors = false;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                UiSwitch(
                  key: const ValueKey('bulk-sticky-cycle-colors'),
                  value: _cycleColors,
                  onChange: (value) => setState(() => _cycleColors = value),
                  label: const Text('Cycle palette colors'),
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            counterLabel,
                            key: const ValueKey('bulk-sticky-counter'),
                            style: Theme.of(dialogContext).textTheme.bodySmall
                                ?.copyWith(color: tokens.textMuted),
                          ),
                          if (rawNonEmptyCount > widget.maxNotes)
                            Text(
                              'Capped at ${widget.maxNotes} of $rawNonEmptyCount lines',
                              key: const ValueKey('bulk-sticky-capped-notice'),
                              style: Theme.of(dialogContext).textTheme.bodySmall
                                  ?.copyWith(color: tokens.warning),
                            ),
                        ],
                      ),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          UiButton(
                            variant: UiButtonVariant.ghost,
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            child: const Text('Cancel'),
                          ),
                          UiButton(
                            key: const ValueKey('bulk-sticky-submit'),
                            variant: UiButtonVariant.primary,
                            onPressed: count == 0 ? null : _submit,
                            child: Text(countLabel),
                          ),
                        ],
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

class _ColorSwatchButton extends StatelessWidget {
  final Color color;
  final String label;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;

  const _ColorSwatchButton({
    super.key,
    required this.color,
    required this.label,
    required this.selected,
    required this.dimmed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label sticky color',
      child: Tooltip(
        message: label,
        child: UiPressable(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: AppControlSize.minimumHitTarget,
            height: AppControlSize.minimumHitTarget,
            child: Center(
              child: AnimatedOpacity(
                duration: AppMotion.durationFor(context, AppMotion.short),
                opacity: dimmed ? 0.55 : 1.0,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? tokens.accent : tokens.panelBorder,
                      width: selected ? 2.0 : AppBorder.thin,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: selected
                      ? const Icon(
                          LucideIcons.check,
                          size: 16,
                          color: Color(0xFF1E293B),
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
