import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

int _layerDepth(List<DrawingLayer> layers, DrawingLayer layer) {
  final byId = {for (final candidate in layers) candidate.id: candidate};
  final visited = <String>{};
  var depth = 0;
  var parentId = layer.parentFolderId;
  while (parentId != null && visited.add(parentId)) {
    final parent = byId[parentId];
    if (parent == null) break;
    depth++;
    parentId = parent.parentFolderId;
  }
  return depth;
}

class StudioLayerPanel extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;

  const StudioLayerPanel({super.key, required this.initialPayload});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.theme.appTokens;

    return Container(
      width: 240,
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(left: BorderSide(color: tokens.panelBorder)),
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: tokens.panelBorder)),
            ),
            child: Row(
              children: [
                Icon(Icons.layers_outlined, size: 16, color: tokens.accent),
                const SizedBox(width: 8),
                Text(
                  'Layers',
                  style: context.theme.typography.body.xs.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                UiIconButton(
                  icon: Icons.create_new_folder_outlined,
                  tooltip: 'Add Folder Group',
                  size: FButtonSizeVariant.sm,
                  onPressed: () => notifier.addFolderLayer(),
                ),
                const SizedBox(width: 4),
                UiIconButton(
                  icon: Icons.add,
                  tooltip: 'Add New Layer',
                  size: FButtonSizeVariant.sm,
                  onPressed: () => notifier.addLayer(),
                ),
              ],
            ),
          ),

          // Layer Properties Toolbar (Opacity, Blend mode, Alpha lock, Clipping)
          if (state.activeLayer != null) ...[
            Container(
              padding: const EdgeInsets.all(8),
              color: tokens.panelElevated,
              child: Column(
                children: [
                  Row(
                    children: [
                      Text(
                        'Blend: ',
                        style: TextStyle(color: tokens.textMuted, fontSize: 10),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: UiSelect<BlendMode>(
                          items: const {
                            'Normal': BlendMode.srcOver,
                            'Multiply': BlendMode.multiply,
                            'Screen': BlendMode.screen,
                            'Overlay': BlendMode.overlay,
                            'Color Dodge': BlendMode.colorDodge,
                            'Color Burn': BlendMode.colorBurn,
                            'Hard Light': BlendMode.hardLight,
                            'Soft Light': BlendMode.softLight,
                          },
                          value: state.activeLayer!.blendMode,
                          label: 'BLEND',
                          onChanged: (mode) {
                            if (mode != null) {
                              notifier.updateActiveLayer(
                                (l) => l.copyWith(blendMode: mode),
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Text(
                        'Opacity: ',
                        style: TextStyle(color: tokens.textMuted, fontSize: 10),
                      ),
                      Expanded(
                        child: FSlider(
                          control: FSliderControl.managedContinuous(
                            initial: FSliderValue(
                              max: state.activeLayer!.opacity.clamp(0.0, 1.0),
                            ),
                            onChange: (value) {
                              notifier.updateActiveLayer(
                                (l) => l.copyWith(opacity: value.max),
                              );
                            },
                          ),
                          tooltipControls:
                              const FSliderTooltipControls.disabled(),
                        ),
                      ),
                      Text(
                        '${(state.activeLayer!.opacity * 100).toInt()}%',
                        style: TextStyle(color: tokens.textMuted, fontSize: 10),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    alignment: WrapAlignment.center,
                    children: [
                      _MiniToggle(
                        label: 'α-Lock',
                        isActive: state.activeLayer!.alphaLocked,
                        onTap: () {
                          notifier.updateActiveLayer(
                            (l) => l.copyWith(alphaLocked: !l.alphaLocked),
                          );
                        },
                      ),
                      _MiniToggle(
                        label: 'Clip',
                        isActive: state.activeLayer!.clipToBelow,
                        onTap: () {
                          notifier.updateActiveLayer(
                            (l) => l.copyWith(clipToBelow: !l.clipToBelow),
                          );
                        },
                      ),
                      _MiniToggle(
                        label: 'Lock',
                        isActive: state.activeLayer!.locked,
                        onTap: () {
                          notifier.updateActiveLayer(
                            (l) => l.copyWith(locked: !l.locked),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          // Layers List
          Expanded(
            child: ListView.builder(
              itemCount: state.payload.layers.length,
              itemBuilder: (context, index) {
                final layer = state.payload.layers[index];
                final isSelected = index == state.activeLayerIndex;
                final depth = _layerDepth(state.payload.layers, layer);

                return UiSurface(
                  padding: EdgeInsets.only(
                    left: 10 + depth * 16.0,
                    right: 10,
                    top: 6,
                    bottom: 6,
                  ),
                  color: isSelected ? tokens.panelElevated : Colors.transparent,
                  bordered: false,
                  child: GestureDetector(
                    onTap: () => notifier.setActiveLayerIndex(index),
                    child: Row(
                      children: [
                        // Visibility Eye
                        UiIconButton(
                          icon: layer.visible
                              ? Icons.visibility
                              : Icons.visibility_off,
                          tooltip: layer.visible ? 'Hide layer' : 'Show layer',
                          size: FButtonSizeVariant.sm,
                          onPressed: () {
                            notifier.updateLayerAt(
                              index,
                              (l) => l.copyWith(visible: !l.visible),
                            );
                          },
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          layer.type == LayerType.folder
                              ? Icons.folder_outlined
                              : Icons.layers_outlined,
                          size: 15,
                          color: isSelected ? tokens.accent : tokens.textMuted,
                        ),
                        const SizedBox(width: 6),

                        // Layer Name
                        Expanded(
                          child: Text(
                            layer.name,
                            style: TextStyle(
                              color: isSelected
                                  ? tokens.text
                                  : tokens.textMuted,
                              fontSize: 11,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),

                        // Action Menu
                        UiMenuButton<String>(
                          tooltip: 'Layer actions',
                          icon: Icons.more_vert,
                          items: const [
                            UiMenuAction(
                              value: 'duplicate',
                              icon: Icons.copy_outlined,
                              label: 'Duplicate Layer',
                            ),
                            UiMenuAction(
                              value: 'merge',
                              icon: Icons.merge_type,
                              label: 'Merge Down',
                            ),
                            UiMenuAction(
                              value: 'clear',
                              icon: Icons.layers_clear_outlined,
                              label: 'Clear Contents',
                            ),
                            UiMenuAction(
                              value: 'delete',
                              icon: Icons.delete_outline,
                              label: 'Delete Layer',
                              destructive: true,
                            ),
                          ],
                          onSelected: (val) {
                            if (val == 'duplicate') {
                              notifier.duplicateLayer(index);
                            }
                            if (val == 'merge') {
                              notifier.mergeLayerDown(index);
                            }
                            if (val == 'clear') {
                              notifier.clearLayerAt(index);
                            }
                            if (val == 'delete') {
                              notifier.removeLayer(index);
                            }
                          },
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
    );
  }
}

class _MiniToggle extends StatelessWidget {
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _MiniToggle({
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return UiButton(
      onPressed: onTap,
      variant: isActive ? FButtonVariant.primary : FButtonVariant.outline,
      size: FButtonSizeVariant.sm,
      child: Text(label),
    );
  }
}
