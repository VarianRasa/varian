import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';

/// Explicit enable/disable actions for a panel button preference.
class PanelVisibilityToggle extends StatefulWidget {
  final String id;
  final String label;
  final String? semanticsLabel;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const PanelVisibilityToggle({
    required this.id,
    required this.label,
    required this.enabled,
    required this.onChanged,
    this.semanticsLabel,
    super.key,
  });

  @override
  State<PanelVisibilityToggle> createState() => _PanelVisibilityToggleState();
}

class _PanelVisibilityToggleState extends State<PanelVisibilityToggle> {
  late bool _enabled = widget.enabled;

  @override
  void didUpdateWidget(covariant PanelVisibilityToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) _enabled = widget.enabled;
  }

  void _setEnabled(bool enabled) {
    if (!mounted || _enabled == enabled) return;
    setState(() => _enabled = enabled);
    widget.onChanged(enabled);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: AppControlSize.minimumHitTarget,
      height: AppControlSize.minimumHitTarget,
      child: UiSwitch(
        key: ValueKey('panel-visibility-${widget.id}'),
        value: _enabled,
        onChange: _setEnabled,
        semanticsLabel:
            widget.semanticsLabel ?? 'Show ${widget.label} panel button',
      ),
    );
  }
}
