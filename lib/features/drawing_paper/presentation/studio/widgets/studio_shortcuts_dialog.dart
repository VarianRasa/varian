import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

Future<void> showStudioShortcutsDialog(BuildContext context) {
  return showUiDialog<void>(
    context: context,
    builder: (dialogContext) => const StudioShortcutsDialog(),
  );
}

class StudioShortcutsDialog extends StatelessWidget {
  const StudioShortcutsDialog({super.key});

  static const _toolShortcuts = <(String, String)>[
    ('B', 'Brush / Freehand'),
    ('E', 'Eraser'),
    ('V', 'Item Selection'),
    ('H / Space', 'Hand Pan Canvas'),
    ('I', 'Eyedropper Color Pick'),
    ('G', 'Gradient Tool'),
    ('L', 'Liquify Tool'),
    ('[ / ]', 'Decrease / Increase Brush Size'),
    ('X', 'Swap Primary & Secondary Color'),
    ('Alt + Backspace', 'Fill Active Selection'),
  ];

  static const _canvasShortcuts = <(String, String)>[
    ('Ctrl/Cmd + Z', 'Undo'),
    ('Ctrl/Cmd + Shift + Z', 'Redo'),
    ('M', 'Flip Canvas Horizontally'),
    ('Q', 'Open QuickMenu Wheel'),
    ('Ctrl/Cmd + C / X / V', 'Copy / Cut / Paste Selection'),
    ('Ctrl/Cmd + D', 'Duplicate Selected Items'),
    ('Ctrl/Cmd + A', 'Select All Items'),
    ('Arrow / Shift+Arrow', 'Nudge Selected Items (1px / 10px)'),
    ('Esc', 'Clear Selection / Exit Editor'),
    ('?', 'Open Shortcuts & Gestures'),
  ];

  static const _gestureItems = <(String, String)>[
    ('Draw & Hold (0.4s)', 'QuickShape Snap (Line, Circle, Rect, Triangle)'),
    ('Drag Color Swatch', 'ColorDrop Flood Fill onto Canvas'),
    ('2-Finger Tap', 'Undo'),
    ('3-Finger Tap', 'Redo'),
    ('3-Finger Scrub (Left/Right)', 'Clear Active Layer'),
    ('2-Finger Pinch & Twist', 'Zoom, Pan & Rotate Canvas'),
    ('Stylus Barrel Invert', 'Auto-Switch to Eraser'),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiDialog(
      key: const ValueKey('studio-shortcuts-dialog'),
      semanticsLabel: 'Keyboard shortcuts and touch gestures',
      constraints: const BoxConstraints(maxWidth: 680, maxHeight: 560),
      builder: (ctx, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  shadcn.LucideIcons.keyboard,
                  size: 18,
                  color: tokens.accent,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Shortcuts & Gestures',
                    style: style.titleTextStyle,
                  ),
                ),
                UiIconButton(
                  icon: shadcn.LucideIcons.x,
                  tooltip: 'Close shortcuts',
                  size: UiButtonSize.sm,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Keyboard shortcuts, stylus controls, and multi-touch gestures active in Drawing Studio.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
            const SizedBox(height: AppSpacing.md),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final twoCol = constraints.maxWidth >= 520;
                        if (!twoCol) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _ShortcutSection(
                                title: 'Drawing Tools',
                                items: _toolShortcuts,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              _ShortcutSection(
                                title: 'Canvas & Editing',
                                items: _canvasShortcuts,
                              ),
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _ShortcutSection(
                                title: 'Drawing Tools',
                                items: _toolShortcuts,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.lg),
                            Expanded(
                              child: _ShortcutSection(
                                title: 'Canvas & Editing',
                                items: _canvasShortcuts,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    const AppDivider(variant: AppDividerVariant.small),
                    const SizedBox(height: AppSpacing.sm),
                    _ShortcutSection(
                      title: 'Touch, ColorDrop & Stylus Gestures',
                      items: _gestureItems,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  variant: UiButtonVariant.primary,
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Done'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ShortcutSection extends StatelessWidget {
  final String title;
  final List<(String, String)> items;

  const _ShortcutSection({required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: tokens.textMuted,
            fontWeight: FontWeight.w600,
            letterSpacing: AppTypography.menuSectionTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final (keys, desc) in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    desc,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: tokens.text),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.panelElevated,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Text(
                    keys,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
