import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/services/adjustment_filter_service.dart';
import 'package:varian/features/drawing_paper/domain/services/psd_import_service.dart';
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
  final bool embeddedInInspector;

  const StudioLayerPanel({
    super.key,
    required this.initialPayload,
    this.embeddedInInspector = false,
  });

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
      width: embeddedInInspector ? double.infinity : 248,
      color: embeddedInInspector ? Colors.transparent : tokens.canvas,
      child: UiSurface(
        color: embeddedInInspector ? Colors.transparent : tokens.canvas,
        padding: EdgeInsets.zero,
        borderRadius: BorderRadius.zero,
        bordered: false,
        child: Column(
          mainAxisSize: embeddedInInspector
              ? MainAxisSize.min
              : MainAxisSize.max,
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
                        const UiMenuAction(
                          value: '__import_psd__',
                          icon: shadcn.LucideIcons.fileUp,
                          label: 'Import Photoshop (.psd)',
                        ),
                        for (final type in AdjustmentFilterType.values)
                          UiMenuAction(
                            value: type.name,
                            icon: shadcn.LucideIcons.contrast,
                            label: AdjustmentFilterService.labelFor(type),
                          ),
                      ],
                      onSelected: (selected) async {
                        if (selected == '__import_psd__') {
                          final files = await FilePicker.pickFiles(
                            type: FileType.custom,
                            allowedExtensions: const ['psd'],
                          );
                          if (files.isEmpty) return;
                          final file = files.first;
                          final bytes = await file.readAsBytes();
                          if (bytes.isEmpty) return;
                          final imported = PsdImportService.importFromPsdBinary(
                            bytes,
                            documentName: file.name,
                          );
                          if (!context.mounted) return;
                          if (imported == null) {
                            showUiToast(
                              context,
                              'Could not parse "${file.name}" as an 8-bit RGB PSD.',
                              variant: UiToastVariant.error,
                            );
                            return;
                          }
                          notifier.applyImportedPsdPayload(imported);
                          showUiToast(
                            context,
                            'Imported "${file.name}" (${imported.layers.length} layers).',
                            variant: UiToastVariant.success,
                          );
                          return;
                        }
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
                        _MiniToggle(
                          key: const ValueKey('studio-layer-fx-btn'),
                          label: active.effects.isActive ? 'fx*' : 'fx',
                          isActive: active.effects.isActive,
                          onTap: () => _showLayerEffectsDialog(
                            context,
                            active,
                            (nextEffects) => notifier.updateActiveLayer(
                              (l) => l.copyWith(effects: nextEffects),
                            ),
                          ),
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

            // Layers List (drag-to-reorder enabled in both standalone and inspector modes)
            if (embeddedInInspector)
              ReorderableListView.builder(
                key: const ValueKey('drawing-layer-reorderable-list'),
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: state.payload.layers.length,
                onReorderItem: (oldIndex, newIndex) {
                  notifier.moveLayer(oldIndex, newIndex);
                },
                itemBuilder: (context, index) => KeyedSubtree(
                  key: ValueKey('layer-item-${state.payload.layers[index].id}'),
                  child: _buildLayerRow(
                    context,
                    state,
                    notifier,
                    tokens,
                    index,
                  ),
                ),
              )
            else
              Expanded(
                child: ReorderableListView.builder(
                  key: const ValueKey('drawing-layer-reorderable-list'),
                  buildDefaultDragHandles: false,
                  itemCount: state.payload.layers.length,
                  onReorderItem: (oldIndex, newIndex) {
                    notifier.moveLayer(oldIndex, newIndex);
                  },
                  itemBuilder: (context, index) => KeyedSubtree(
                    key: ValueKey(
                      'layer-item-${state.payload.layers[index].id}',
                    ),
                    child: _buildLayerRow(
                      context,
                      state,
                      notifier,
                      tokens,
                      index,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLayerRow(
    BuildContext context,
    DrawingStudioState state,
    DrawingStudioNotifier notifier,
    AppTokens tokens,
    int index,
  ) {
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
      color: isSelected ? tokens.panelElevated : Colors.transparent,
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
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => notifier.setActiveLayerIndex(index),
            ),
          },
          child: GestureDetector(
            key: ValueKey('drawing-layer-row-${layer.id}'),
            onTap: () => notifier.setActiveLayerIndex(index),
            child: Row(
              children: [
                ReorderableDragStartListener(
                  index: index,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 2),
                    child: Icon(
                      shadcn.LucideIcons.gripVertical,
                      size: 13,
                      color: tokens.textMuted.withValues(alpha: 0.65),
                    ),
                  ),
                ),
                UiIconButton(
                  icon: layer.visible
                      ? shadcn.LucideIcons.eye
                      : shadcn.LucideIcons.eyeOff,
                  tooltip: layer.visible ? 'Hide layer' : 'Show layer',
                  size: UiButtonSize.sm,
                  onPressed: () {
                    notifier.updateLayerAt(
                      index,
                      (l) => l.copyWith(visible: !l.visible),
                    );
                  },
                ),
                const SizedBox(width: AppSpacing.xxs),
                _LayerThumbnailBox(
                  key: ValueKey('drawing-layer-thumb-${layer.id}'),
                  layer: layer,
                  paperSize: state.payload.pixelSize,
                  isSelected: isSelected,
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
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: isSelected ? tokens.text : tokens.textMuted,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                      if (layer.isReference ||
                          layer.hasMask ||
                          layer.clipToBelow ||
                          layer.effects.isActive)
                        Text(
                          [
                            if (layer.isReference) 'Ref',
                            if (layer.hasMask) 'Mask',
                            if (layer.clipToBelow) 'Clip',
                            if (layer.effects.isActive) 'fx',
                          ].join(' · '),
                          style: Theme.of(context).textTheme.labelSmall!
                              .copyWith(fontSize: 10, color: tokens.accent),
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
                          (name) => notifier.renameLayer(index, name),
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

  Future<void> _showLayerEffectsDialog(
    BuildContext context,
    DrawingLayer layer,
    ValueChanged<LayerEffects> onApply,
  ) async {
    var draft = layer.effects;
    const swatches = <Color>[
      Color(0xFF111827),
      Color(0xFFFFFFFF),
      Color(0xFF38BDF8),
      Color(0xFFEF4444),
      Color(0xFFF59E0B),
      Color(0xFF8B5CF6),
    ];

    await showUiDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final tokens = ctx.appTokens;
          return UiDialog(
            key: const ValueKey('studio-layer-effects-dialog'),
            semanticsLabel: 'Layer effects',
            constraints: const BoxConstraints(maxWidth: 400),
            builder: (innerCtx, style) => Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          shadcn.LucideIcons.sparkles,
                          size: 16,
                          color: tokens.accent,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            'Layer Effects · ${layer.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: style.titleTextStyle,
                          ),
                        ),
                        UiIconButton(
                          icon: shadcn.LucideIcons.x,
                          tooltip: 'Close effects',
                          size: UiButtonSize.sm,
                          onPressed: () => Navigator.pop(dialogContext),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // Stroke Outline
                    _EffectSection(
                      title: 'Stroke Outline',
                      enabled: draft.strokeEnabled,
                      onToggle: (v) => setModalState(
                        () => draft = draft.copyWith(strokeEnabled: v),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Width',
                                style: Theme.of(ctx).textTheme.labelSmall
                                    ?.copyWith(color: tokens.textMuted),
                              ),
                              Expanded(
                                child: UiSlider(
                                  value: ((draft.strokeWidth - 1.0) / 11.0)
                                      .clamp(0.0, 1.0),
                                  onChanged: (v) => setModalState(
                                    () => draft = draft.copyWith(
                                      strokeWidth: 1.0 + v * 11.0,
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                '${draft.strokeWidth.round()}px',
                                style: Theme.of(ctx).textTheme.labelSmall
                                    ?.copyWith(
                                      color: tokens.text,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            children: [
                              for (final c in swatches)
                                _EffectSwatch(
                                  color: c,
                                  selected:
                                      draft.strokeColor.toARGB32() ==
                                      c.toARGB32(),
                                  onTap: () => setModalState(
                                    () =>
                                        draft = draft.copyWith(strokeColor: c),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    // Outer Glow
                    _EffectSection(
                      title: 'Outer Glow',
                      enabled: draft.outerGlowEnabled,
                      onToggle: (v) => setModalState(
                        () => draft = draft.copyWith(outerGlowEnabled: v),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Radius',
                                style: Theme.of(ctx).textTheme.labelSmall
                                    ?.copyWith(color: tokens.textMuted),
                              ),
                              Expanded(
                                child: UiSlider(
                                  value: ((draft.glowRadius - 2.0) / 18.0)
                                      .clamp(0.0, 1.0),
                                  onChanged: (v) => setModalState(
                                    () => draft = draft.copyWith(
                                      glowRadius: 2.0 + v * 18.0,
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                '${draft.glowRadius.round()}px',
                                style: Theme.of(ctx).textTheme.labelSmall
                                    ?.copyWith(
                                      color: tokens.text,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            children: [
                              for (final c in swatches)
                                _EffectSwatch(
                                  color: c,
                                  selected:
                                      draft.glowColor.withValues(alpha: 1.0) ==
                                      c,
                                  onTap: () => setModalState(
                                    () => draft = draft.copyWith(
                                      glowColor: c.withValues(alpha: 0.8),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    // Drop Shadow
                    _EffectSection(
                      title: 'Drop Shadow',
                      enabled: draft.dropShadowEnabled,
                      onToggle: (v) => setModalState(
                        () => draft = draft.copyWith(dropShadowEnabled: v),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Blur',
                                style: Theme.of(ctx).textTheme.labelSmall
                                    ?.copyWith(color: tokens.textMuted),
                              ),
                              Expanded(
                                child: UiSlider(
                                  value: ((draft.shadowBlur - 1.0) / 17.0)
                                      .clamp(0.0, 1.0),
                                  onChanged: (v) => setModalState(
                                    () => draft = draft.copyWith(
                                      shadowBlur: 1.0 + v * 17.0,
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                '${draft.shadowBlur.round()}px',
                                style: Theme.of(ctx).textTheme.labelSmall
                                    ?.copyWith(
                                      color: tokens.text,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        UiButton(
                          variant: UiButtonVariant.ghost,
                          onPressed: () {
                            onApply(const LayerEffects());
                            Navigator.pop(dialogContext);
                          },
                          child: const Text('Clear All'),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        UiButton(
                          key: const ValueKey('studio-layer-effects-apply'),
                          variant: UiButtonVariant.primary,
                          onPressed: () {
                            onApply(draft);
                            Navigator.pop(dialogContext);
                          },
                          child: const Text('Apply'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EffectSection extends StatelessWidget {
  final String title;
  final bool enabled;
  final ValueChanged<bool> onToggle;
  final Widget child;

  const _EffectSection({
    required this.title,
    required this.enabled,
    required this.onToggle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(
          color: enabled ? tokens.accent : tokens.panelBorder,
          width: AppBorder.thin,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Switch(
                value: enabled,
                onChanged: onToggle,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ],
          ),
          if (enabled) ...[const SizedBox(height: AppSpacing.xs), child],
        ],
      ),
    );
  }
}

class _EffectSwatch extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _EffectSwatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? tokens.accent : tokens.panelBorder,
            width: selected ? 2.0 : 1.0,
          ),
        ),
      ),
    );
  }
}

class _LayerThumbnailBox extends StatelessWidget {
  final DrawingLayer layer;
  final Size paperSize;
  final bool isSelected;

  const _LayerThumbnailBox({
    super.key,
    required this.layer,
    required this.paperSize,
    required this.isSelected,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    if (layer.type == LayerType.folder || layer.type == LayerType.adjustment) {
      return Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: tokens.panelElevated,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(
            color: isSelected ? tokens.accent : tokens.panelBorder,
            width: AppBorder.thin,
          ),
        ),
        child: Icon(
          layer.type == LayerType.folder
              ? shadcn.LucideIcons.folder
              : shadcn.LucideIcons.contrast,
          size: 14,
          color: isSelected ? tokens.accent : tokens.textMuted,
        ),
      );
    }

    return Container(
      width: 30,
      height: 30,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(
          color: isSelected ? tokens.accent : tokens.panelBorder,
          width: AppBorder.thin,
        ),
      ),
      child: CustomPaint(
        painter: _LayerThumbnailPainter(
          layer: layer,
          paperSize: paperSize,
          lightCheck: tokens.panel,
          darkCheck: tokens.panelBorder.withValues(alpha: 0.45),
        ),
        child: (layer.imageDataBase64?.isNotEmpty ?? false)
            ? Center(
                child: Icon(
                  shadcn.LucideIcons.image,
                  size: 13,
                  color: tokens.accent,
                ),
              )
            : null,
      ),
    );
  }
}

class _LayerThumbnailPainter extends CustomPainter {
  final DrawingLayer layer;
  final Size paperSize;
  final Color lightCheck;
  final Color darkCheck;

  const _LayerThumbnailPainter({
    required this.layer,
    required this.paperSize,
    required this.lightCheck,
    required this.darkCheck,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Subtle checkerboard background
    canvas.drawRect(Offset.zero & size, Paint()..color = lightCheck);
    const cell = 5.0;
    final darkPaint = Paint()..color = darkCheck;
    for (double y = 0; y < size.height; y += cell) {
      for (double x = 0; x < size.width; x += cell) {
        if ((((x / cell).floor() + (y / cell).floor()) & 1) == 1) {
          canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), darkPaint);
        }
      }
    }

    final pw = paperSize.width > 0 ? paperSize.width : 1000.0;
    final ph = paperSize.height > 0 ? paperSize.height : 1000.0;
    final scale = (size.width / pw < size.height / ph)
        ? size.width / pw
        : size.height / ph;
    final dx = (size.width - pw * scale) * 0.5;
    final dy = (size.height - ph * scale) * 0.5;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale);

    // 2. Gradients
    for (final grad in layer.gradients) {
      final paint = Paint()
        ..shader = LinearGradient(
          colors: [
            grad.startColor.withValues(alpha: grad.opacity),
            grad.endColor.withValues(alpha: grad.opacity),
          ],
        ).createShader(Rect.fromLTWH(0, 0, pw, ph));
      canvas.drawRect(Rect.fromLTWH(0, 0, pw, ph), paint);
    }

    // 3. Vector shapes
    for (final shape in layer.shapes) {
      final path = shape.toPath();
      if (shape.fill.a > 0) {
        canvas.drawPath(path, Paint()..color = shape.fill);
      }
      if (shape.strokeWidth > 0 && shape.stroke.a > 0) {
        canvas.drawPath(
          path,
          Paint()
            ..color = shape.stroke
            ..style = PaintingStyle.stroke
            ..strokeWidth = (shape.strokeWidth).clamp(1.0 / scale, 24.0),
        );
      }
    }

    // 4. Strokes (fast decimated preview)
    for (final stroke in layer.strokes) {
      if (stroke.isEraser || stroke.points.isEmpty) continue;
      final paint = Paint()
        ..color = stroke.color.withValues(
          alpha: (stroke.opacity * layer.opacity).clamp(0.15, 1.0),
        )
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = (stroke.size).clamp(1.4 / scale, 60.0);
      if (stroke.points.length == 1) {
        final p = stroke.points.first.offset;
        canvas.drawCircle(
          p,
          paint.strokeWidth * 0.5,
          Paint()..color = paint.color,
        );
      } else {
        final path = Path()
          ..moveTo(stroke.points.first.x, stroke.points.first.y);
        final step = (stroke.points.length / 24).ceil().clamp(1, 20);
        for (int i = step; i < stroke.points.length; i += step) {
          path.lineTo(stroke.points[i].x, stroke.points[i].y);
        }
        path.lineTo(stroke.points.last.x, stroke.points.last.y);
        canvas.drawPath(path, paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LayerThumbnailPainter oldDelegate) =>
      !identical(oldDelegate.layer, layer) ||
      oldDelegate.paperSize != paperSize;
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
      AdjustmentFilterType.gradientMap => const [('amount', 'Mix', 0.0, 1.0)],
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

    final selectedGradientPreset = (layer.adjustmentParams['preset'] ?? 0.0)
        .round()
        .clamp(0, AdjustmentFilterService.gradientMapPresets.length - 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (type == AdjustmentFilterType.gradientMap) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (
                int idx = 0;
                idx < AdjustmentFilterService.gradientMapPresets.length;
                idx++
              )
                GestureDetector(
                  key: ValueKey('gradient-map-preset-$idx'),
                  onTap: () => onParamChanged('preset', idx.toDouble()),
                  child: Tooltip(
                    message: AdjustmentFilterService.gradientMapPresets[idx].$1,
                    child: Container(
                      width: 36,
                      height: 18,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(
                          color: selectedGradientPreset == idx
                              ? tokens.accent
                              : tokens.panelBorder,
                          width: selectedGradientPreset == idx ? 1.8 : 1.0,
                        ),
                        gradient: LinearGradient(
                          colors: [
                            AdjustmentFilterService.gradientMapPresets[idx].$2,
                            AdjustmentFilterService.gradientMapPresets[idx].$3,
                            AdjustmentFilterService.gradientMapPresets[idx].$4,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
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
    super.key,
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
