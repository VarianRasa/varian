import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/services/adjustment_filter_service.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_curves_graph.dart';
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

const Map<String, BlendMode> _studioBlendModes = {
  'Normal': BlendMode.srcOver,
  'Multiply': BlendMode.multiply,
  'Darken': BlendMode.darken,
  'Color Burn': BlendMode.colorBurn,
  'Screen': BlendMode.screen,
  'Lighten': BlendMode.lighten,
  'Color Dodge': BlendMode.colorDodge,
  'Add (Plus)': BlendMode.plus,
  'Overlay': BlendMode.overlay,
  'Soft Light': BlendMode.softLight,
  'Hard Light': BlendMode.hardLight,
  'Difference': BlendMode.difference,
  'Exclusion': BlendMode.exclusion,
  'Hue': BlendMode.hue,
  'Saturation': BlendMode.saturation,
  'Color': BlendMode.color,
  'Luminosity': BlendMode.luminosity,
  'Erase (Clear)': BlendMode.clear,
};

class StudioLayerPanel extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;

  const StudioLayerPanel({super.key, required this.initialPayload});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.appTokens;
    final active = state.activeLayer;

    return Container(
      key: const ValueKey('drawing-studio-layer-panel-frame'),
      width: 248,
      color: tokens.canvas,
      child: UiSurface(
        color: tokens.canvas,
        padding: EdgeInsets.zero,
        borderRadius: BorderRadius.zero,
        bordered: false,
        child: Column(
          children: [
            // Header
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
              ),
              child: UiSurface(
                color: tokens.canvas,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.sm,
                ),
                borderRadius: BorderRadius.zero,
                bordered: false,
                child: Row(
                  children: [
                    Icon(
                      shadcn.LucideIcons.layers,
                      size: 16,
                      color: tokens.text,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'Layers',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium!
                            .copyWith(
                              color: tokens.text,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    UiMenuButton<String>(
                      key: const ValueKey('studio-add-adjustment-layer'),
                      tooltip: 'Add Adjustment or Import Layer',
                      icon: shadcn.LucideIcons.slidersHorizontal,
                      items: [
                        const UiMenuAction(
                          value: '__import_image__',
                          icon: shadcn.LucideIcons.imagePlus,
                          label: 'Import Image as Layer',
                        ),
                        for (final type in AdjustmentFilterType.values)
                          UiMenuAction(
                            value: type.name,
                            icon: shadcn.LucideIcons.contrast,
                            label: AdjustmentFilterService.labelFor(type),
                          ),
                      ],
                      onSelected: (selected) async {
                        if (selected == '__import_image__') {
                          final files = await FilePicker.pickFiles(
                            type: FileType.custom,
                            allowedExtensions: const [
                              'png',
                              'jpg',
                              'jpeg',
                              'webp',
                            ],
                          );
                          if (files.isEmpty) return;
                          final file = files.first;
                          final bytes = await file.readAsBytes();
                          if (bytes.isEmpty) return;
                          final ok = notifier.importImageAsLayer(
                            bytes,
                            name: file.name,
                          );
                          if (!context.mounted) return;
                          showUiToast(
                            context,
                            ok
                                ? 'Imported "${file.name}" as a new layer.'
                                : 'Could not decode image "${file.name}".',
                            variant: ok
                                ? UiToastVariant.success
                                : UiToastVariant.error,
                          );
                          return;
                        }
                        final type = AdjustmentFilterType.values.firstWhere(
                          (t) => t.name == selected,
                          orElse: () => AdjustmentFilterType.brightnessContrast,
                        );
                        notifier.addAdjustmentLayer(type);
                      },
                    ),
                    UiIconButton(
                      icon: shadcn.LucideIcons.folderPlus,
                      tooltip: 'Add Folder Group',
                      size: UiButtonSize.sm,
                      onPressed: () => notifier.addFolderLayer(),
                    ),
                    UiIconButton(
                      icon: shadcn.LucideIcons.plus,
                      tooltip: 'Add New Layer',
                      size: UiButtonSize.sm,
                      onPressed: () => notifier.addLayer(),
                    ),
                  ],
                ),
              ),
            ),

            // Active Layer Properties Toolbar
            if (active != null) ...[
              UiSurface(
                padding: const EdgeInsets.all(AppSpacing.sm),
                color: tokens.panelElevated,
                borderRadius: BorderRadius.zero,
                bordered: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Blend: ',
                          style: Theme.of(context).textTheme.labelSmall!
                              .copyWith(color: tokens.textMuted),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: UiSelect<BlendMode>(
                            items: _studioBlendModes,
                            value:
                                _studioBlendModes.containsValue(
                                  active.blendMode,
                                )
                                ? active.blendMode
                                : BlendMode.srcOver,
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
                          style: Theme.of(context).textTheme.labelSmall!
                              .copyWith(color: tokens.textMuted),
                        ),
                        Expanded(
                          child: UiSlider(
                            value: active.opacity.clamp(0.0, 1.0),
                            onChanged: (value) {
                              notifier.updateActiveLayer(
                                (l) => l.copyWith(opacity: value),
                              );
                            },
                          ),
                        ),
                        SizedBox(
                          width: 34,
                          child: Text(
                            '${(active.opacity * 100).toInt()}%',
                            textAlign: TextAlign.right,
                            style: Theme.of(context).textTheme.labelSmall!
                                .copyWith(
                                  color: tokens.textMuted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        _MiniToggle(
                          label: 'α-Lock',
                          isActive: active.alphaLocked,
                          onTap: () => notifier.updateActiveLayer(
                            (l) => l.copyWith(alphaLocked: !l.alphaLocked),
                          ),
                        ),
                        _MiniToggle(
                          label: 'Clip',
                          isActive: active.clipToBelow,
                          onTap: () => notifier.updateActiveLayer(
                            (l) => l.copyWith(clipToBelow: !l.clipToBelow),
                          ),
                        ),
                        _MiniToggle(
                          label: 'Ref',
                          isActive: active.isReference,
                          onTap: () => notifier.toggleReferenceLayer(
                            state.activeLayerIndex,
                          ),
                        ),
                        _MiniToggle(
                          label: 'Lock',
                          isActive: active.locked,
                          onTap: () => notifier.updateActiveLayer(
                            (l) => l.copyWith(locked: !l.locked),
                          ),
                        ),
                        _MiniToggle(
                          label: active.hasMask
                              ? (state.editingMask ? 'Mask*' : 'Mask')
                              : '+ Mask',
                          isActive: active.hasMask && active.maskEnabled,
                          onTap: () {
                            if (!active.hasMask) {
                              notifier.toggleLayerMask(state.activeLayerIndex);
                            } else {
                              notifier.setEditingMask(!state.editingMask);
                            }
                          },
                        ),
                      ],
                    ),
                    if (active.hasMask) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          UiButton(
                            size: UiButtonSize.sm,
                            variant: UiButtonVariant.ghost,
                            onPressed: () => notifier.toggleLayerMask(
                              state.activeLayerIndex,
                            ),
                            child: Text(active.maskEnabled ? 'Hide' : 'Show'),
                          ),
                          UiButton(
                            size: UiButtonSize.sm,
                            variant: UiButtonVariant.ghost,
                            onPressed: () => notifier.invertLayerMask(
                              state.activeLayerIndex,
                            ),
                            child: const Text('Invert'),
                          ),
                          const Spacer(),
                          UiIconButton(
                            icon: shadcn.LucideIcons.trash2,
                            tooltip: 'Remove mask',
                            size: UiButtonSize.sm,
                            onPressed: () => notifier.removeLayerMask(
                              state.activeLayerIndex,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (active.type == LayerType.adjustment &&
                        active.adjustmentFilter != null) ...[
                      const AppDivider(
                        variant: AppDividerVariant.small,
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
                      ),
                      _AdjustmentInspector(
                        layer: active,
                        onParamChanged: (key, value) {
                          final next = Map<String, double>.from(
                            active.adjustmentParams,
                          )..[key] = value;
                          notifier.updateActiveLayer(
                            (l) => l.copyWith(adjustmentParams: next),
                          );
                        },
                      ),
                    ],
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
                      left: AppSpacing.sm + depth * AppSpacing.lg,
                      right: AppSpacing.xs,
                      top: AppSpacing.xs,
                      bottom: AppSpacing.xs,
                    ),
                    color: isSelected
                        ? tokens.panelElevated
                        : Colors.transparent,
                    bordered: false,
                    child: Semantics(
                      container: true,
                      button: true,
                      selected: isSelected,
                      label: 'Layer ${layer.name}',
                      onTap: () => notifier.setActiveLayerIndex(index),
                      child: FocusableActionDetector(
                        autofocus: isSelected,
                        shortcuts: const <ShortcutActivator, Intent>{
                          SingleActivator(LogicalKeyboardKey.enter):
                              ActivateIntent(),
                          SingleActivator(LogicalKeyboardKey.space):
                              ActivateIntent(),
                        },
                        actions: <Type, Action<Intent>>{
                          ActivateIntent: CallbackAction<ActivateIntent>(
                            onInvoke: (_) =>
                                notifier.setActiveLayerIndex(index),
                          ),
                        },
                        child: GestureDetector(
                          key: ValueKey('drawing-layer-row-${layer.id}'),
                          onTap: () => notifier.setActiveLayerIndex(index),
                          child: Row(
                            children: [
                              UiIconButton(
                                icon: layer.visible
                                    ? shadcn.LucideIcons.eye
                                    : shadcn.LucideIcons.eyeOff,
                                tooltip: layer.visible
                                    ? 'Hide layer'
                                    : 'Show layer',
                                size: UiButtonSize.sm,
                                onPressed: () {
                                  notifier.updateLayerAt(
                                    index,
                                    (l) => l.copyWith(visible: !l.visible),
                                  );
                                },
                              ),
                              const SizedBox(width: AppSpacing.xxs),
                              Icon(
                                switch (layer.type) {
                                  LayerType.folder => shadcn.LucideIcons.folder,
                                  LayerType.adjustment =>
                                    shadcn.LucideIcons.contrast,
                                  _ => shadcn.LucideIcons.layers,
                                },
                                size: 15,
                                color: isSelected
                                    ? tokens.accent
                                    : tokens.textMuted,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      layer.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: isSelected
                                                ? tokens.text
                                                : tokens.textMuted,
                                            fontWeight: isSelected
                                                ? FontWeight.w600
                                                : FontWeight.normal,
                                          ),
                                    ),
                                    if (layer.isReference ||
                                        layer.hasMask ||
                                        layer.clipToBelow)
                                      Text(
                                        [
                                          if (layer.isReference) 'Ref',
                                          if (layer.hasMask) 'Mask',
                                          if (layer.clipToBelow) 'Clip',
                                        ].join(' · '),
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall!
                                            .copyWith(
                                              fontSize: 10,
                                              color: tokens.accent,
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                              UiMenuButton<String>(
                                tooltip: 'Layer actions',
                                icon: shadcn.LucideIcons.ellipsisVertical,
                                items: [
                                  const UiMenuAction(
                                    value: 'rename',
                                    icon: shadcn.LucideIcons.pencil,
                                    label: 'Rename Layer',
                                  ),
                                  if (index > 0)
                                    const UiMenuAction(
                                      value: 'move_up',
                                      icon: shadcn.LucideIcons.arrowUp,
                                      label: 'Move Up',
                                    ),
                                  if (index < state.payload.layers.length - 1)
                                    const UiMenuAction(
                                      value: 'move_down',
                                      icon: shadcn.LucideIcons.arrowDown,
                                      label: 'Move Down',
                                    ),
                                  const UiMenuAction(
                                    value: 'duplicate',
                                    icon: shadcn.LucideIcons.copy,
                                    label: 'Duplicate Layer',
                                  ),
                                  const UiMenuAction(
                                    value: 'merge',
                                    icon: shadcn.LucideIcons.gitMerge,
                                    label: 'Merge Down',
                                  ),
                                  const UiMenuAction(
                                    value: 'flatten',
                                    icon: shadcn.LucideIcons.layers,
                                    label: 'Flatten Visible',
                                  ),
                                  const UiMenuAction(
                                    value: 'clear',
                                    icon: shadcn.LucideIcons.eraser,
                                    label: 'Clear Contents',
                                  ),
                                  const UiMenuAction(
                                    value: 'delete',
                                    icon: shadcn.LucideIcons.trash2,
                                    label: 'Delete Layer',
                                    destructive: true,
                                  ),
                                ],
                                onSelected: (val) {
                                  switch (val) {
                                    case 'rename':
                                      _promptRename(
                                        context,
                                        layer.name,
                                        (name) =>
                                            notifier.renameLayer(index, name),
                                      );
                                    case 'move_up':
                                      notifier.moveLayer(index, index - 1);
                                    case 'move_down':
                                      notifier.moveLayer(index, index + 1);
                                    case 'duplicate':
                                      notifier.duplicateLayer(index);
                                    case 'merge':
                                      notifier.mergeLayerDown(index);
                                    case 'flatten':
                                      notifier.flattenVisibleLayers();
                                    case 'clear':
                                      notifier.clearLayerAt(index);
                                    case 'delete':
                                      notifier.removeLayer(index);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _promptRename(
    BuildContext context,
    String currentName,
    ValueChanged<String> onRename,
  ) async {
    final controller = TextEditingController(text: currentName);
    await showUiDialog<void>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Rename layer',
        constraints: const BoxConstraints(maxWidth: 340),
        builder: (ctx, style) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Rename Layer', style: style.titleTextStyle),
              const SizedBox(height: AppSpacing.md),
              UiTextField(controller: controller, autofocus: true),
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  UiButton(
                    variant: UiButtonVariant.primary,
                    onPressed: () {
                      onRename(controller.text);
                      Navigator.pop(dialogContext);
                    },
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    controller.dispose();
  }
}

class _AdjustmentInspector extends StatelessWidget {
  final DrawingLayer layer;
  final void Function(String key, double value) onParamChanged;

  const _AdjustmentInspector({
    required this.layer,
    required this.onParamChanged,
  });

  @override
  Widget build(BuildContext context) {
    final type = layer.adjustmentFilter!;
    final tokens = context.appTokens;
    final specs = switch (type) {
      AdjustmentFilterType.brightnessContrast => const [
        ('brightness', 'Bright', -1.0, 1.0),
        ('contrast', 'Contrast', -1.0, 1.0),
      ],
      AdjustmentFilterType.hueSaturation => const [
        ('hue', 'Hue', -180.0, 180.0),
        ('saturation', 'Sat', -1.0, 1.0),
        ('lightness', 'Light', -1.0, 1.0),
      ],
      AdjustmentFilterType.colorBalance => const [
        ('red', 'Red', -1.0, 1.0),
        ('green', 'Green', -1.0, 1.0),
        ('blue', 'Blue', -1.0, 1.0),
      ],
      AdjustmentFilterType.curves => const [
        ('shadows', 'Shadow', -1.0, 1.0),
        ('midtones', 'Mid', -1.0, 1.0),
        ('highlights', 'High', -1.0, 1.0),
      ],
      AdjustmentFilterType.grayscale => const [('amount', 'Mix', 0.0, 1.0)],
      AdjustmentFilterType.gaussianBlur => const [('sigma', 'Blur', 0.0, 24.0)],
      AdjustmentFilterType.invert => const <(String, String, double, double)>[],
    };

    if (specs.isEmpty) {
      return Text(
        'Inverts colors beneath this layer. Adjust opacity to blend.',
        style: Theme.of(
          context,
        ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (type == AdjustmentFilterType.curves) ...[
          StudioCurvesGraph(
            shadows: layer.adjustmentParams['shadows'] ?? 0.0,
            midtones: layer.adjustmentParams['midtones'] ?? 0.0,
            highlights: layer.adjustmentParams['highlights'] ?? 0.0,
            onChanged: onParamChanged,
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        for (final (key, label, min, max) in specs)
          Row(
            children: [
              SizedBox(
                width: 44,
                child: Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
                ),
              ),
              Expanded(
                child: UiSlider(
                  value:
                      (((layer.adjustmentParams[key] ?? 0.0) - min) /
                              (max - min))
                          .clamp(0.0, 1.0),
                  onChanged: (norm) =>
                      onParamChanged(key, min + norm * (max - min)),
                ),
              ),
              SizedBox(
                width: 34,
                child: Text(
                  type == AdjustmentFilterType.hueSaturation && key == 'hue'
                      ? '${(layer.adjustmentParams[key] ?? 0.0).round()}°'
                      : (layer.adjustmentParams[key] ?? 0.0).toStringAsFixed(1),
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.labelSmall!.copyWith(
                    color: tokens.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
      ],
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
      variant: isActive ? UiButtonVariant.primary : UiButtonVariant.outline,
      size: UiButtonSize.sm,
      child: Text(label),
    );
  }
}
