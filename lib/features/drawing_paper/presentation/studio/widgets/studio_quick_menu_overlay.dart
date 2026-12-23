import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

class QuickMenuAction {
  final String label;
  final IconData icon;
  final VoidCallback onSelect;
  final bool active;

  const QuickMenuAction({
    required this.label,
    required this.icon,
    required this.onSelect,
    this.active = false,
  });
}

/// Procreate-style radial QuickMenu dialog exposing rapid artist actions around
/// a central dismiss trigger.
Future<void> showStudioQuickMenu(
  BuildContext context, {
  required List<QuickMenuAction> actions,
}) {
  return showUiDialog<void>(
    context: context,
    useDock: false,
    builder: (dialogContext) {
      final tokens = dialogContext.appTokens;
      const radius = 112.0;
      const menuSize = 320.0;
      return Center(
        child: Material(
          color: Colors.transparent,
          child: SizedBox(
            width: menuSize,
            height: menuSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Translucent radial ring
                Container(
                  width: radius * 2 + 24,
                  height: radius * 2 + 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tokens.panelElevated.withValues(alpha: 0.92),
                    border: Border.all(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                    boxShadow: AppShadows.popover(tokens),
                  ),
                ),
                // Center close trigger
                UiIconButton(
                  icon: shadcn.LucideIcons.x,
                  tooltip: 'Close QuickMenu (Esc)',
                  variant: UiButtonVariant.secondary,
                  onPressed: () => Navigator.pop(dialogContext),
                ),
                // Radial action buttons
                for (int i = 0; i < actions.length; i++)
                  () {
                    final angle =
                        -math.pi / 2 + (2 * math.pi * i) / actions.length;
                    final dx = math.cos(angle) * radius;
                    final dy = math.sin(angle) * radius;
                    final action = actions[i];
                    return Transform.translate(
                      offset: Offset(dx, dy),
                      child: UiButton(
                        key: ValueKey('quickmenu-action-$i'),
                        size: UiButtonSize.sm,
                        variant: action.active
                            ? UiButtonVariant.primary
                            : UiButtonVariant.secondary,
                        prefix: Icon(action.icon, size: 13),
                        onPressed: () {
                          Navigator.pop(dialogContext);
                          action.onSelect();
                        },
                        child: Text(action.label),
                      ),
                    );
                  }(),
              ],
            ),
          ),
        ),
      );
    },
  );
}
