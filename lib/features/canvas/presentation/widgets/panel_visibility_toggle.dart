import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import '../../../../app/widgets/forui_primitives.dart';

/// Explicit enable/disable actions for a panel button preference.
class PanelVisibilityToggle extends StatelessWidget {
  final String id;
  final String label;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const PanelVisibilityToggle({
    required this.id,
    required this.label,
    required this.enabled,
    required this.onChanged,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      UiButton(
        key: ValueKey('panel-enable-$id'),
        size: FButtonSizeVariant.xs,
        variant: enabled ? FButtonVariant.primary : FButtonVariant.outline,
        semanticsLabel: 'Enable $label button',
        onPressed: () => onChanged(true),
        child: const Text('Enable'),
      ),
      const SizedBox(width: 4),
      UiButton(
        key: ValueKey('panel-disable-$id'),
        size: FButtonSizeVariant.xs,
        variant: enabled ? FButtonVariant.outline : FButtonVariant.primary,
        semanticsLabel: 'Disable $label button',
        onPressed: () => onChanged(false),
        child: const Text('Disable'),
      ),
    ],
  );
}
