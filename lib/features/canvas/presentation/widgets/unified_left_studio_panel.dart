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
    final radius = BorderRadius.circular(AppRadius.pill);
    return ColoredBox(
      color: tokens.canvas,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Row(
              children: [
                toggle,
                Expanded(
                  child: Material(
                    color: tokens.panelElevated,
                    borderOnForeground: true,
                    shape: RoundedRectangleBorder(
                      borderRadius: radius,
                      side: BorderSide(color: tokens.panelBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Row(
                      children: [
                        for (final tab in tabs) _segment(context, tab),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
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
    final active = tab == selected;
    final (label, flex) = switch (tab) {
      StudioPanelTab.layers => ('Layers', 3),
      StudioPanelTab.workspace => ('Workspace', 5),
      StudioPanelTab.ai => ('AI', 2),
    };
    return Expanded(
      flex: flex,
      child: Semantics(
        button: true,
        selected: active,
        child: Ink(
          color: active ? tokens.accentSoft : null,
          child: InkWell(
            key: ValueKey('studio-tab-${tab.name}'),
            onTap: () => onSelected(tab),
            child: SizedBox(
              height: AppControlSize.compact,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: active ? tokens.text : tokens.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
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
