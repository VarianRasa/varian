import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/features/canvas/utils/frame_presets.dart';

class FramePresetDialog extends StatefulWidget {
  final FramePreset? currentPreset;
  final bool isLandscape;
  final void Function(FramePreset preset, bool isLandscape) onSelectPreset;

  const FramePresetDialog({
    super.key,
    this.currentPreset,
    this.isLandscape = false,
    required this.onSelectPreset,
  });

  @override
  State<FramePresetDialog> createState() => _FramePresetDialogState();
}

class _FramePresetDialogState extends State<FramePresetDialog> {
  late bool _isLandscape;
  FramePresetCategory _activeTab = FramePresetCategory.mobile;

  @override
  void initState() {
    super.initState();
    _isLandscape = widget.isLandscape;
    if (widget.currentPreset != null) {
      _activeTab = widget.currentPreset!.category;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final filtered = FramePresetsCatalog.presets
        .where((p) => p.category == _activeTab)
        .toList();
    final size = MediaQuery.sizeOf(context);
    final width = (size.width - 32).clamp(280.0, 620.0);
    final height = (size.height - 32).clamp(360.0, 520.0);

    return FDialog(
      semanticsLabel: 'Frame device and artboard presets',
      constraints: BoxConstraints(minWidth: 280, maxWidth: width),
      builder: (context, style) => SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.crop_free, color: tokens.accent, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'FRAME DEVICE & ARTBOARD PRESETS',
                      style: style.titleTextStyle,
                    ),
                  ),
                  _buildOrientationButton(
                    icon: Icons.stay_current_portrait,
                    label: 'Portrait',
                    isSelected: !_isLandscape,
                    onTap: () => setState(() => _isLandscape = false),
                  ),
                  const SizedBox(width: 4),
                  _buildOrientationButton(
                    icon: Icons.stay_current_landscape,
                    label: 'Landscape',
                    isSelected: _isLandscape,
                    onTap: () => setState(() => _isLandscape = true),
                  ),
                  const SizedBox(width: 8),
                  UiIconButton(
                    icon: Icons.close,
                    tooltip: 'Close frame presets',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: FramePresetCategory.values.map((cat) {
                    final selected = _activeTab == cat;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: UiButton(
                        onPressed: () => setState(() => _activeTab = cat),
                        variant: selected
                            ? FButtonVariant.primary
                            : FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        child: Text(cat.name.toUpperCase()),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: GridView.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: width < 480 ? 420 : 280,
                    childAspectRatio: 2.8,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final preset = filtered[index];
                    final selected = widget.currentPreset?.id == preset.id;
                    final w = preset.getWidth(_isLandscape).toInt();
                    final h = preset.getHeight(_isLandscape).toInt();
                    return Semantics(
                      button: true,
                      selected: selected,
                      label: '${preset.name}, $w by $h pixels',
                      child: UiButton(
                        onPressed: () {
                          Navigator.pop(context);
                          widget.onSelectPreset(preset, _isLandscape);
                        },
                        variant: selected
                            ? FButtonVariant.primary
                            : FButtonVariant.outline,
                        child: Row(
                          children: [
                            Icon(
                              preset.icon,
                              color: selected ? tokens.accent : tokens.info,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    preset.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: tokens.text,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$w × $h px',
                                    style: TextStyle(
                                      color: tokens.accent,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOrientationButton({
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) => UiButton(
    onPressed: onTap,
    variant: isSelected ? FButtonVariant.primary : FButtonVariant.outline,
    size: FButtonSizeVariant.sm,
    prefix: Icon(icon),
    child: Text(label),
  );
}
