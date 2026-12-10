import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

/// Segmented studio switcher capsule styled with shadcn/AppTokens.
///
/// Sits on the right side of the unified Canvas bottom dock and also appears as
/// a compact switcher strip in full-page studios ([DrawingStudioScreen],
/// Motion, Dev, Decks) so switching studios updates the entire workspace page.
class WorkspaceStudioSwitcher extends StatelessWidget {
  final WorkspaceStudioMode selectedMode;
  final ValueChanged<WorkspaceStudioMode> onSelected;
  final bool compact;
  final bool showLabels;
  final List<WorkspaceStudioMode> modes;

  const WorkspaceStudioSwitcher({
    super.key,
    required this.selectedMode,
    required this.onSelected,
    this.compact = false,
    this.showLabels = false,
    this.modes = WorkspaceStudioMode.values,
  });

  static const double slotWidth = 36.0;
  static const double labeledSlotWidth = 86.0;
  static const double slotHeight = 30.0;
  static const double trackPadding = 3.0;
  static const double rightInset = 2.0;

  static double preferredWidth({
    int count = 5,
    bool compact = false,
    bool showLabels = false,
  }) {
    if (compact) return AppControlSize.minimumHitTarget;
    final itemWidth = showLabels ? labeledSlotWidth : slotWidth;
    return (itemWidth * count) +
        (trackPadding * 2) +
        (AppBorder.thin * 2) +
        rightInset;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    if (compact) {
      return _buildCompactMenu(context, tokens);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final itemWidth = showLabels ? labeledSlotWidth : slotWidth;
    final selectedIndex = modes
        .indexOf(selectedMode)
        .clamp(0, modes.length - 1);
    final activeAccent = selectedMode == WorkspaceStudioMode.dev
        ? tokens.success
        : tokens.accent;
    final slideDuration = AppMotion.durationFor(
      context,
      const Duration(milliseconds: 220),
    );

    return Padding(
      padding: const EdgeInsets.only(right: rightInset),
      child: Container(
        key: const ValueKey('workspace-studio-switcher'),
        padding: const EdgeInsets.all(trackPadding),
        decoration: BoxDecoration(
          color: isDark
              ? Color.alphaBlend(
                  Colors.black.withValues(alpha: 0.28),
                  tokens.panel,
                )
              : Color.alphaBlend(
                  Colors.black.withValues(alpha: 0.06),
                  tokens.panel,
                ),
          borderRadius: BorderRadius.circular(
            tokens.controlRadius + trackPadding,
          ),
          border: Border.all(
            color: tokens.panelBorder.withValues(alpha: isDark ? 0.65 : 0.8),
            width: AppBorder.thin,
          ),
        ),
        child: SizedBox(
          width: itemWidth * modes.length,
          height: slotHeight,
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: slideDuration,
                curve: Curves.easeOutCubic,
                left: selectedIndex * itemWidth,
                top: 0,
                bottom: 0,
                width: itemWidth,
                child: IgnorePointer(
                  child: DecoratedBox(
                    key: const ValueKey('workspace-studio-sliding-highlight'),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Color.alphaBlend(
                              activeAccent.withValues(alpha: 0.20),
                              tokens.panel,
                            )
                          : Color.alphaBlend(
                              Colors.white.withValues(alpha: 0.94),
                              tokens.panel,
                            ),
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(
                        color: activeAccent.withValues(
                          alpha: isDark ? 0.55 : 0.42,
                        ),
                        width: AppBorder.thin,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Theme.of(
                            context,
                          ).shadowColor.withValues(alpha: isDark ? 0.34 : 0.14),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final mode in modes)
                    _buildStudioTab(
                      context,
                      mode: mode,
                      isSelected: mode == selectedMode,
                      tokens: tokens,
                      activeAccent: activeAccent,
                      width: itemWidth,
                      duration: slideDuration,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStudioTab(
    BuildContext context, {
    required WorkspaceStudioMode mode,
    required bool isSelected,
    required AppTokens tokens,
    required Color activeAccent,
    required double width,
    required Duration duration,
  }) => UiFollowerSafeTooltip(
    message: '${mode.title} — ${mode.description}',
    preferBelow: false,
    child: Semantics(
      button: true,
      label: '${mode.title} studio',
      selected: isSelected,
      child: Material(
        color: Colors.transparent,
        child: UiPressable(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          hoverColor: tokens.text.withValues(alpha: 0.08),
          splashColor: activeAccent.withValues(alpha: 0.14),
          onTap: () => onSelected(mode),
          child: SizedBox(
            key: ValueKey('workspace-studio-tab-${mode.id}'),
            width: width,
            height: slotHeight,
            child: Center(
              child: TweenAnimationBuilder<Color?>(
                key: ValueKey('workspace-studio-visual-${mode.id}'),
                tween: ColorTween(
                  end: isSelected ? activeAccent : tokens.textMuted,
                ),
                duration: duration,
                curve: Curves.easeOutCubic,
                builder: (context, color, _) {
                  final resolved = color ?? tokens.textMuted;
                  if (!showLabels) {
                    return Icon(
                      mode.icon,
                      size: AppIconSize.regular,
                      color: resolved,
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(mode.icon, size: 15, color: resolved),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            mode.shortLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: isSelected ? tokens.text : resolved,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildCompactMenu(BuildContext context, AppTokens tokens) =>
      UiMenuButton<WorkspaceStudioMode>(
        buttonKey: const ValueKey('workspace-studio-menu'),
        tooltip: 'Switch studio (${selectedMode.title})',
        onSelected: onSelected,
        items: [
          for (final mode in modes)
            UiMenuAction<WorkspaceStudioMode>(
              value: mode,
              label: mode.title,
              icon: mode.icon,
              selected: mode == selectedMode,
            ),
        ],
        trigger: SizedBox(
          key: ValueKey('workspace-studio-tab-${selectedMode.id}'),
          width: AppControlSize.minimumHitTarget,
          height: AppControlSize.minimumHitTarget,
          child: Center(
            child: AnimatedContainer(
              key: ValueKey('workspace-studio-visual-${selectedMode.id}'),
              duration: AppMotion.durationFor(context, AppMotion.hover),
              curve: AppMotion.snappyCurve,
              width: AppControlSize.regular + AppSpacing.sm,
              height: AppControlSize.regular + AppSpacing.sm,
              decoration: BoxDecoration(
                color: tokens.accent,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: tokens.accentForeground.withValues(alpha: 0.16),
                  width: AppBorder.thin,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    selectedMode.icon,
                    size: 16,
                    color: tokens.accentForeground,
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    LucideIcons.chevronsUpDown,
                    size: 11,
                    color: tokens.accentForeground,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
