import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

/// Screen-space controls stay readable independently of canvas zoom.
class AtelierHeadingSettings extends StatelessWidget {
  final Rect bounds;
  final int level;
  final String text;
  final bool open;
  final VoidCallback onToggle;
  final VoidCallback onShowAll;
  final ValueChanged<int> onLevel;
  final ValueChanged<String> onText;

  const AtelierHeadingSettings({
    super.key,
    required this.bounds,
    required this.level,
    required this.text,
    required this.open,
    required this.onToggle,
    required this.onShowAll,
    required this.onLevel,
    required this.onText,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final title = 'Heading $level';
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (!bounds.overlaps(Offset.zero & size)) {
          return const SizedBox.shrink();
        }
        final width = math.min(272.0, size.width);
        final x = bounds.left.clamp(0.0, size.width - width);
        const gap = AppSpacing.xs;
        const tagHeight = AppControlSize.compact;
        const cardHeight = 188.0;
        final tagTop = math.max(0.0, bounds.top - tagHeight - gap);
        final below = bounds.bottom + gap;
        final y = below + cardHeight <= size.height
            ? below
            : tagTop > cardHeight
            ? tagTop - cardHeight - gap
            : math.max(0.0, size.height - cardHeight);
        return Stack(
          children: [
            Positioned(
              left: x,
              top: tagTop,
              child: Material(
                key: const ValueKey('atelier-selection-tag'),
                color: tokens.accent,
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: InkWell(
                  key: const ValueKey('atelier-heading-toggle'),
                  onTap: onToggle,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  child: SizedBox(
                    height: tagHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              color: tokens.accentForeground,
                              fontSize: AppTypography.labelSize,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Icon(
                            LucideIcons.settings,
                            size: AppIconSize.small,
                            color: tokens.accentForeground,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (open)
              Positioned(
                left: x,
                top: y,
                width: width,
                child: Material(
                  key: const ValueKey('atelier-heading-settings'),
                  elevation: 4,
                  color: tokens.panelElevated,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: tokens.panelBorder),
                    borderRadius: BorderRadius.circular(AppRadius.panel),
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: math.min(size.height, cardHeight),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '$title settings',
                                  style: TextStyle(
                                    color: tokens.text,
                                    fontWeight: FontWeight.w600,
                                    fontSize: AppTypography.labelSize,
                                  ),
                                ),
                              ),
                              UiIconButton(
                                icon: LucideIcons.x,
                                tooltip: 'Close heading settings',
                                onPressed: onToggle,
                                size: UiButtonSize.xs,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Row(
                            children: [
                              SizedBox(
                                width: 44,
                                child: Text(
                                  'Tag',
                                  style: TextStyle(
                                    color: tokens.textMuted,
                                    fontSize: AppTypography.labelSize,
                                  ),
                                ),
                              ),
                              for (var i = 1; i <= 6; i++)
                                Expanded(
                                  child: Semantics(
                                    selected: level == i,
                                    label: 'Heading level $i',
                                    button: true,
                                    child: InkWell(
                                      key: ValueKey('atelier-heading-h$i'),
                                      onTap: () => onLevel(i),
                                      child: Container(
                                        height: AppControlSize.extraSmall,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: i == level
                                              ? tokens.accentSoft
                                              : tokens.panel,
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.control,
                                          ),
                                        ),
                                        child: Text(
                                          '$i',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: i == level
                                                ? tokens.accent
                                                : tokens.text,
                                            fontSize: AppTypography.labelSize,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            children: [
                              SizedBox(
                                width: 44,
                                child: Text(
                                  'Text',
                                  style: TextStyle(
                                    color: tokens.textMuted,
                                    fontSize: AppTypography.labelSize,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: _HeadingInput(
                                  value: text,
                                  onChanged: onText,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          UiButton(
                            key: const ValueKey('atelier-heading-all'),
                            size: UiButtonSize.sm,
                            variant: UiButtonVariant.outline,
                            onPressed: onShowAll,
                            child: const Text('Show all settings'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _HeadingInput extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _HeadingInput({required this.value, required this.onChanged});

  @override
  State<_HeadingInput> createState() => _HeadingInputState();
}

class _HeadingInputState extends State<_HeadingInput> {
  late final controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(_HeadingInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != controller.text) {
      controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UiTextField(
    key: const ValueKey('atelier-heading-text'),
    controller: controller,
    onChanged: widget.onChanged,
    textInputAction: TextInputAction.done,
  );
}
