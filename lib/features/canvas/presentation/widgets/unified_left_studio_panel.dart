import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';

import 'canvas_editor_panel_controller.dart';

class UnifiedLeftStudioPanel extends StatelessWidget {
  const UnifiedLeftStudioPanel({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
    required this.toggle,
    required this.child,
  });

  final List<StudioPanelTab> tabs;
  final StudioPanelTab selected;
  final ValueChanged<StudioPanelTab> onSelected;
  final Widget toggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final outerRadius = BorderRadius.circular(tokens.controlRadius + 2);
    return ColoredBox(
      color: tokens.canvas,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.xxs,
            ),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
            ),
            child: Row(
              children: [
                toggle,
                const SizedBox(width: AppSpacing.xxs),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(
                      AppSpacing.xxs + AppBorder.thin,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.panel,
                      borderRadius: outerRadius,
                      border: Border.all(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                    child: Row(
                      children: [
                        for (final tab in tabs) _segment(context, tab),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _segment(BuildContext context, StudioPanelTab tab) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final active = tab == selected;
    final duration = AppMotion.durationFor(context, AppMotion.standard);
    final (label, flex) = switch (tab) {
      StudioPanelTab.layers => ('Layers', 3),
      StudioPanelTab.workspace => ('Workspace', 4),
      StudioPanelTab.ai => ('AI', 2),
    };
    return Expanded(
      flex: flex,
      child: Semantics(
        button: true,
        selected: active,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('studio-tab-${tab.name}'),
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            onTap: () => onSelected(tab),
            child: AnimatedContainer(
              duration: duration,
              curve: AppMotion.smoothCurve,
              height: AppControlSize.compact,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              decoration: BoxDecoration(
                color: active ? tokens.panelElevated : Colors.transparent,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: active
                    ? Border.all(
                        color: tokens.panelBorder.withValues(alpha: 0.7),
                        width: AppBorder.thin,
                      )
                    : null,
                boxShadow: active
                    ? AppShadows.secondaryControl(tokens, dark: isDark)
                    : const [],
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: active ? tokens.text : tokens.textMuted,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    letterSpacing: AppTypography.actionLabelTracking,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
