import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

class PaperTemplateDialog extends StatefulWidget {
  final Function(DrawingPaperPayload payload) onSelected;

  const PaperTemplateDialog({super.key, required this.onSelected});

  @override
  State<PaperTemplateDialog> createState() => _PaperTemplateDialogState();
}

class _PaperTemplateDialogState extends State<PaperTemplateDialog> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final size = MediaQuery.sizeOf(context);
    final dialogWidth = (size.width - 32).clamp(280.0, 600.0);
    final dialogHeight = (size.height - 32).clamp(360.0, 460.0);

    return FDialog(
      semanticsLabel: 'New drawing paper',
      constraints: BoxConstraints(minWidth: 280, maxWidth: dialogWidth),
      builder: (context, style) => SizedBox(
        width: 600,
        height: dialogHeight,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.note_add_outlined, color: tokens.accent, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'New Drawing Paper',
                      style: style.titleTextStyle,
                    ),
                  ),
                  UiIconButton(
                    icon: Icons.close,
                    tooltip: 'Close paper template dialog',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Choose a standard physical paper preset or digital art canvas resolution:',
                style: TextStyle(color: tokens.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: GridView.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: size.width < 520 ? 420 : 280,
                    childAspectRatio: 2.8,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: PaperPresetSpec.presets.length,
                  itemBuilder: (context, index) {
                    final preset = PaperPresetSpec.presets[index];
                    final isSelected = index == _selectedIndex;
                    return Semantics(
                      button: true,
                      selected: isSelected,
                      label: '${preset.name} paper preset',
                      child: UiButton(
                        onPressed: () => setState(() => _selectedIndex = index),
                        variant: isSelected
                            ? FButtonVariant.primary
                            : FButtonVariant.outline,
                        mainAxisSize: MainAxisSize.max,
                        child: Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.description_outlined,
                                    size: 16,
                                    color: isSelected
                                        ? tokens.accentForeground
                                        : tokens.textMuted,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      preset.name,
                                      style: TextStyle(
                                        color: isSelected
                                            ? tokens.accentForeground
                                            : tokens.text,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${preset.pixelWidth} × ${preset.pixelHeight} px • ${preset.defaultDpi.toInt()} DPI',
                                style: TextStyle(
                                  color: isSelected
                                      ? tokens.accentForeground.withValues(
                                          alpha: 0.72,
                                        )
                                      : tokens.info,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                preset.description,
                                style: TextStyle(
                                  color: isSelected
                                      ? tokens.accentForeground.withValues(
                                          alpha: 0.72,
                                        )
                                      : tokens.textMuted,
                                  fontSize: 10,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.of(context).pop(),
                    variant: FButtonVariant.ghost,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  UiButton(
                    onPressed: () {
                      final spec = PaperPresetSpec.presets[_selectedIndex];
                      widget.onSelected(
                        DrawingPaperPayload(
                          presetName: spec.name,
                          dpi: spec.defaultDpi,
                          pixelWidth: spec.pixelWidth.toDouble(),
                          pixelHeight: spec.pixelHeight.toDouble(),
                          paperColor: Colors.white,
                        ),
                      );
                      Navigator.of(context).pop();
                    },
                    prefix: const Icon(Icons.add),
                    child: const Text('Create Paper on Canvas'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
