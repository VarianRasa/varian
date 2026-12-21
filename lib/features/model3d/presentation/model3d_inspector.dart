import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../../../domain/models/model3d_payload.dart';
import '../../../domain/models/model3d_studio.dart';
import '../../../domain/models/node.dart';
import '../../canvas/state/document_nodes_provider.dart';

class Model3DInspectorControls extends ConsumerWidget {
  final CanvasNode node;
  final Model3DPayload payload;
  final VoidCallback? onReset;
  final VoidCallback? onRetry;
  final Future<void> Function()? onReplace;
  final bool embedded;

  const Model3DInspectorControls({
    required this.node,
    required this.payload,
    this.onReset,
    this.onRetry,
    this.onReplace,
    this.embedded = false,
    super.key,
  });

  List<int> _wireframeColors(BuildContext context) {
    final tokens = context.appTokens;
    final colors = <int>[
      tokens.text.toARGB32(),
      tokens.textMuted.toARGB32(),
      0xFFEF4444,
      0xFF2563EB,
      0xFF22C55E,
      0xFFFACC15,
    ];
    if (!colors.contains(payload.wireframeColor)) {
      colors.add(payload.wireframeColor);
    }
    return colors;
  }

  void _update(WidgetRef ref, Model3DPayload next) {
    ref
        .read(documentNodesProvider.notifier)
        .updateNode(node.copyWith(payload: next));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final source = payload.artifactReference?.trim().isNotEmpty == true
        ? 'Local artifact'
        : payload.modelUrl?.trim().isNotEmpty == true
        ? 'Remote URL'
        : payload.modelPath?.trim().isNotEmpty == true
        ? 'Local path'
        : 'Unavailable';

    Widget metadataRow(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.labelSmall!.copyWith(color: tokens.text),
            ),
          ),
        ],
      ),
    );

    final metadataContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        metadataRow('File', payload.displayName),
        metadataRow('Size', payload.fileSizeText),
        metadataRow('Source', source),
        if (payload.sourceError?.trim().isNotEmpty == true)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
            child: Text(
              payload.sourceError!,
              style: Theme.of(
                context,
              ).textTheme.labelSmall!.copyWith(color: tokens.danger),
            ),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const UiSectionHeader(title: 'GLB MODEL'),
        const SizedBox(height: AppSpacing.sm),
        if (embedded) ...[
          metadataContent,
          if (onRetry != null) ...[
            const SizedBox(height: AppSpacing.xs),
            SizedBox(
              width: double.infinity,
              child: UiButton(
                onPressed: onRetry,
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                mainAxisSize: MainAxisSize.max,
                prefix: const Icon(LucideIcons.refreshCw, size: 15),
                child: const Flexible(child: Text('Retry preview')),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.md),
        ] else ...[
          UiSurface(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: metadataContent,
          ),
          const SizedBox(height: AppSpacing.sm),
          UiSurface(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _switchRow(
                  context,
                  label: 'Auto-rotate preview',
                  value: payload.autoRotate,
                  onChanged: (value) =>
                      _update(ref, payload.copyWith(autoRotate: value)),
                ),
                const SizedBox(height: AppSpacing.xs),
                _switchRow(
                  context,
                  label: 'Show floating toolbar',
                  value: payload.showToolbar,
                  onChanged: (value) =>
                      _update(ref, payload.copyWith(showToolbar: value)),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: UiButton(
                        onPressed: onReset,
                        variant: UiButtonVariant.outline,
                        size: UiButtonSize.sm,
                        mainAxisSize: MainAxisSize.max,
                        prefix: const Icon(LucideIcons.crosshair, size: 15),
                        child: const Flexible(child: Text('Reset view')),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: UiButton(
                        onPressed: onRetry,
                        variant: UiButtonVariant.outline,
                        size: UiButtonSize.sm,
                        mainAxisSize: MainAxisSize.max,
                        prefix: const Icon(LucideIcons.refreshCw, size: 15),
                        child: const Flexible(child: Text('Retry preview')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  width: double.infinity,
                  child: UiButton(
                    onPressed: onReplace,
                    variant: UiButtonVariant.outline,
                    size: UiButtonSize.sm,
                    mainAxisSize: MainAxisSize.max,
                    prefix: const Icon(LucideIcons.fileUp, size: 15),
                    child: const Flexible(child: Text('Replace GLB')),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
            ),
          ),
        ],
        _buildWireframeSection(context, ref),
        const SizedBox(height: AppSpacing.md),
        _buildViewportSection(context, ref),
        const SizedBox(height: AppSpacing.md),
        _buildStudioSection(context, ref),
        const SizedBox(height: AppSpacing.md),
        _buildChoiceSection(
          context,
          ref,
          title: 'RENDER (1)',
          choices: [
            _Choice(
              'Final Render',
              LucideIcons.circle,
              payload.inspectorSelection ==
                  Model3DInspectorSelection.finalRender,
              () => _select(ref, Model3DInspectorSelection.finalRender),
            ),
            _Choice(
              'No Post-Processing',
              LucideIcons.circle,
              payload.inspectorSelection ==
                  Model3DInspectorSelection.noPostProcessing,
              () => _select(ref, Model3DInspectorSelection.noPostProcessing),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _buildChoiceSection(
          context,
          ref,
          title: 'MATERIAL CHANNELS (2)',
          choices: [
            _materialChoice(
              ref,
              'Base Color',
              LucideIcons.paintbrush,
              Model3DMaterialChannel.baseColor,
            ),
            _materialChoice(
              ref,
              'Metalness',
              LucideIcons.zap,
              Model3DMaterialChannel.metalness,
            ),
            _materialChoice(
              ref,
              'Roughness',
              LucideIcons.grip,
              Model3DMaterialChannel.roughness,
            ),
            _materialChoice(
              ref,
              'Normal Map',
              LucideIcons.compass,
              Model3DMaterialChannel.normalMap,
            ),
            _materialChoice(
              ref,
              'AO map',
              LucideIcons.grip,
              Model3DMaterialChannel.aoMap,
            ),
            _materialChoice(
              ref,
              'Cavity',
              LucideIcons.palette,
              Model3DMaterialChannel.cavity,
            ),
            _materialChoice(
              ref,
              'Opacity',
              LucideIcons.droplet,
              Model3DMaterialChannel.opacity,
            ),
            _materialChoice(
              ref,
              'Specular F0',
              LucideIcons.circle,
              Model3DMaterialChannel.specularF0,
            ),
            _materialChoice(
              ref,
              'Clear Coat',
              LucideIcons.layers,
              Model3DMaterialChannel.clearCoat,
            ),
            _materialChoice(
              ref,
              'Clear Coat Roughness',
              LucideIcons.grip,
              Model3DMaterialChannel.clearCoatRoughness,
            ),
            _materialChoice(
              ref,
              'Clear Coat Normal Map',
              LucideIcons.compass,
              Model3DMaterialChannel.clearCoatNormalMap,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _buildChoiceSection(
          context,
          ref,
          title: 'GEOMETRY (3)',
          choices: [
            _geometryChoice(
              ref,
              'Matcap',
              LucideIcons.circle,
              Model3DGeometryMode.matcap,
            ),
            _geometryChoice(
              ref,
              'Matcap+Surface',
              LucideIcons.circle,
              Model3DGeometryMode.matcapSurface,
            ),
            _geometryChoice(
              ref,
              'Wireframe',
              LucideIcons.square,
              Model3DGeometryMode.wireframe,
            ),
            if (payload.inspectorSelection ==
                Model3DInspectorSelection.wireframe)
              _Choice(
                'Disable wireframe',
                LucideIcons.x,
                false,
                () => _select(ref, Model3DInspectorSelection.finalRender),
              ),
            _geometryChoice(
              ref,
              'Vertex Normals',
              LucideIcons.maximize2,
              Model3DGeometryMode.vertexNormals,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _buildChoiceSection(
          context,
          ref,
          title: 'UV (4)',
          choices: [
            _Choice(
              'UV Checker',
              LucideIcons.grid3x3,
              payload.inspectorSelection == Model3DInspectorSelection.uvChecker,
              () => _select(ref, Model3DInspectorSelection.uvChecker),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStudioSection(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final activeBookmark = payload.cameraBookmarks
        .where((bookmark) => bookmark.id == payload.activeCameraBookmarkId)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const UiSectionHeader(title: '3D STUDIO'),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        Row(
          children: [
            Expanded(
              child: UiSelect<Model3DLightingPreset>(
                items: {
                  for (final preset in Model3DLightingPreset.values)
                    _lightingLabel(preset): preset,
                },
                value: payload.lightingPreset,
                onChanged: (value) {
                  if (value != null) {
                    _update(ref, payload.copyWith(lightingPreset: value));
                  }
                },
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            UiButton(
              variant: UiButtonVariant.outline,
              size: UiButtonSize.sm,
              prefix: const Icon(LucideIcons.plus, size: 14),
              onPressed: () {
                final id = 'camera-${DateTime.now().microsecondsSinceEpoch}';
                final next = payload
                    .upsertCameraBookmark(
                      Model3DCameraBookmark(
                        id: id,
                        label: 'View ${payload.cameraBookmarks.length + 1}',
                      ),
                    )
                    .copyWith(activeCameraBookmarkId: id);
                _update(ref, next);
              },
              child: const Text('Camera'),
            ),
          ],
        ),
        if (payload.cameraBookmarks.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
          Row(
            children: [
              Expanded(
                child: UiSelect<String>(
                  hint: 'Select camera bookmark',
                  items: {
                    for (final bookmark in payload.cameraBookmarks)
                      bookmark.label: bookmark.id,
                  },
                  value: activeBookmark?.id,
                  onChanged: (value) => _update(
                    ref,
                    payload.copyWith(activeCameraBookmarkId: value),
                  ),
                ),
              ),
              UiIconButton(
                icon: LucideIcons.trash2,
                tooltip: 'Remove camera bookmark',
                onPressed: activeBookmark == null
                    ? null
                    : () => _update(
                        ref,
                        payload.removeCameraBookmark(activeBookmark.id),
                      ),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                payload.annotations.isEmpty
                    ? 'No annotations'
                    : '${payload.annotations.length} annotation(s)',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
              ),
            ),
            UiButton(
              variant: UiButtonVariant.ghost,
              size: UiButtonSize.sm,
              prefix: const Icon(LucideIcons.messageSquareText, size: 14),
              onPressed: () {
                final id =
                    'annotation-${DateTime.now().microsecondsSinceEpoch}';
                _update(
                  ref,
                  payload.upsertAnnotation(
                    Model3DAnnotation(
                      id: id,
                      label: 'Note ${payload.annotations.length + 1}',
                    ),
                  ),
                );
              },
              child: const Text('Add note'),
            ),
          ],
        ),
        for (final annotation in payload.annotations.take(4))
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  LucideIcons.mapPin,
                  size: 16,
                  color: Color(annotation.colorArgb),
                ),
                const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(annotation.label),
                      Text(
                        annotation.text.isEmpty
                            ? 'No annotation text'
                            : annotation.text,
                        style: AppTypography.bodySmall(
                          context,
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                UiIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Remove annotation',
                  onPressed: () =>
                      _update(ref, payload.removeAnnotation(annotation.id)),
                ),
              ],
            ),
          ),
        SizedBox(
          width: double.infinity,
          child: UiButton(
            variant: UiButtonVariant.outline,
            size: UiButtonSize.sm,
            mainAxisSize: MainAxisSize.max,
            prefix: const Icon(LucideIcons.camera, size: 14),
            onPressed: () {
              final id = 'snapshot-${DateTime.now().microsecondsSinceEpoch}';
              _update(
                ref,
                payload.upsertSnapshot(
                  Model3DSnapshot(
                    id: id,
                    label: 'Snapshot ${payload.snapshots.length + 1}',
                    cameraBookmarkId: payload.activeCameraBookmarkId,
                    createdAt: DateTime.now().toUtc().toIso8601String(),
                  ),
                ),
              );
            },
            child: const Flexible(child: Text('Save snapshot metadata')),
          ),
        ),
        if (payload.snapshots.isNotEmpty)
          Text(
            '${payload.snapshots.length} snapshot(s) recorded',
            style: AppTypography.bodySmall(context, color: tokens.textMuted),
          ),
        if (payload.diagnostics.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          for (final message in payload.diagnostics)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
              child: Text(
                message,
                style: AppTypography.bodySmall(context, color: tokens.warning),
              ),
            ),
        ],
      ],
    );
  }

  String _lightingLabel(Model3DLightingPreset preset) => switch (preset) {
    Model3DLightingPreset.studio => 'Studio lighting',
    Model3DLightingPreset.neutral => 'Neutral lighting',
    Model3DLightingPreset.dramatic => 'Dramatic lighting',
    Model3DLightingPreset.flat => 'Flat lighting',
  };

  Widget _buildWireframeSection(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const UiSectionHeader(title: 'WIREFRAME (5)'),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final color in _wireframeColors(context))
              _swatchButton(
                context,
                label: 'Use wireframe color',
                color: Color(color),
                selected:
                    payload.inspectorSelection ==
                        Model3DInspectorSelection.wireframe &&
                    payload.wireframeColor == color,
                onPressed: () => _select(
                  ref,
                  Model3DInspectorSelection.wireframe,
                  wireframeColor: color,
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                payload.doubleSided ? 'Double Sided' : 'Single Sided',
                style: Theme.of(
                  context,
                ).textTheme.labelMedium!.copyWith(color: tokens.text),
              ),
            ),
            UiSwitch(
              value: payload.doubleSided,
              semanticsLabel: 'Double-sided model',
              onChange: (value) =>
                  _update(ref, payload.copyWith(doubleSided: value)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildViewportSection(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const UiSectionHeader(title: 'VIEWPORT'),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        Row(
          children: [
            for (final choice in [
              (label: '3D', mode: Model3DViewportMode.threeD),
              (label: '3D + 2D', mode: Model3DViewportMode.threeDAndTwoD),
              (label: '2D', mode: Model3DViewportMode.twoD),
            ])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: UiButton(
                    onPressed: () => _update(
                      ref,
                      payload.copyWith(viewportMode: choice.mode),
                    ),
                    variant: payload.viewportMode == choice.mode
                        ? UiButtonVariant.primary
                        : UiButtonVariant.ghost,
                    size: UiButtonSize.sm,
                    mainAxisSize: MainAxisSize.max,
                    child: Flexible(child: Text(choice.label)),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        _switchRow(
          context,
          label: 'Transparent background',
          value: payload.transparentBackground,
          onChanged: (value) =>
              _update(ref, payload.copyWith(transparentBackground: value)),
        ),
      ],
    );
  }

  _Choice _materialChoice(
    WidgetRef ref,
    String label,
    IconData icon,
    Model3DMaterialChannel channel,
  ) {
    final selection = _selectionForMaterial(channel);
    return _Choice(
      label,
      icon,
      payload.inspectorSelection == selection,
      () => _select(ref, selection),
    );
  }

  _Choice _geometryChoice(
    WidgetRef ref,
    String label,
    IconData icon,
    Model3DGeometryMode mode,
  ) {
    final selection = _selectionForGeometry(mode);
    return _Choice(
      label,
      icon,
      payload.inspectorSelection == selection,
      () => _select(ref, selection),
    );
  }

  void _select(
    WidgetRef ref,
    Model3DInspectorSelection selection, {
    int? wireframeColor,
  }) => _update(
    ref,
    payload.copyWithInspectorSelection(
      selection,
      wireframeColor: wireframeColor,
    ),
  );

  Model3DInspectorSelection _selectionForMaterial(
    Model3DMaterialChannel channel,
  ) => switch (channel) {
    Model3DMaterialChannel.baseColor => Model3DInspectorSelection.baseColor,
    Model3DMaterialChannel.metalness => Model3DInspectorSelection.metalness,
    Model3DMaterialChannel.roughness => Model3DInspectorSelection.roughness,
    Model3DMaterialChannel.normalMap => Model3DInspectorSelection.normalMap,
    Model3DMaterialChannel.aoMap => Model3DInspectorSelection.aoMap,
    Model3DMaterialChannel.cavity => Model3DInspectorSelection.cavity,
    Model3DMaterialChannel.opacity => Model3DInspectorSelection.opacity,
    Model3DMaterialChannel.specularF0 => Model3DInspectorSelection.specularF0,
    Model3DMaterialChannel.clearCoat => Model3DInspectorSelection.clearCoat,
    Model3DMaterialChannel.clearCoatRoughness =>
      Model3DInspectorSelection.clearCoatRoughness,
    Model3DMaterialChannel.clearCoatNormalMap =>
      Model3DInspectorSelection.clearCoatNormalMap,
  };

  Model3DInspectorSelection _selectionForGeometry(Model3DGeometryMode mode) =>
      switch (mode) {
        Model3DGeometryMode.matcap => Model3DInspectorSelection.matcap,
        Model3DGeometryMode.matcapSurface =>
          Model3DInspectorSelection.matcapSurface,
        Model3DGeometryMode.wireframe => Model3DInspectorSelection.wireframe,
        Model3DGeometryMode.vertexNormals =>
          Model3DInspectorSelection.vertexNormals,
        Model3DGeometryMode.none => Model3DInspectorSelection.finalRender,
      };

  Widget _buildChoiceSection(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required List<_Choice> choices,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      UiSectionHeader(title: title),
      const SizedBox(height: AppSpacing.xs),
      for (final choice in choices) _choiceButton(context, choice),
    ],
  );

  Widget _choiceButton(BuildContext context, _Choice choice) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
    child: UiButton(
      onPressed: choice.onPressed,
      variant: choice.selected
          ? UiButtonVariant.primary
          : UiButtonVariant.ghost,
      size: UiButtonSize.sm,
      mainAxisSize: MainAxisSize.max,
      prefix: Icon(choice.icon, size: 16),
      semanticsLabel: choice.label,
      child: Flexible(
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(choice.label),
        ),
      ),
    ),
  );

  Widget _switchRow(
    BuildContext context, {
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final tokens = context.appTokens;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelMedium!.copyWith(color: tokens.text),
          ),
        ),
        UiSwitch(value: value, semanticsLabel: label, onChange: onChanged),
      ],
    );
  }

  Widget _swatchButton(
    BuildContext context, {
    required String label,
    required Color color,
    required bool selected,
    required VoidCallback onPressed,
    IconData? icon,
  }) {
    final tokens = context.appTokens;
    return UiButton(
      onPressed: onPressed,
      variant: selected ? UiButtonVariant.primary : UiButtonVariant.ghost,
      size: UiButtonSize.sm,
      semanticsLabel: label,
      child: SizedBox(
        width: 20,
        height: 20,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: selected ? tokens.accentForeground : tokens.panelBorder,
            ),
          ),
          child: icon == null ? null : Icon(icon, size: 14, color: tokens.text),
        ),
      ),
    );
  }
}

class _Choice {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onPressed;

  const _Choice(this.label, this.icon, this.selected, this.onPressed);
}
