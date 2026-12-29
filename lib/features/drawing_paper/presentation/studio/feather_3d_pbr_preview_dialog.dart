import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/model3d_payload.dart';
import 'package:varian/domain/models/model3d_studio.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_exporter.dart';
import 'package:varian/features/export/data/export_file_saver.dart';
import 'package:varian/features/model3d/data/model3d_artifact_store.dart';
import 'package:varian/features/model3d/presentation/model3d_node_widget.dart';

/// Dual-engine GPU PBR Preview dialog powered by `three_js` (WebGL / ANGLE).
///
/// Compiles the active [Feather3DSceneData] (all 3D strokes + Loft / 3D Fill /
/// Revolve meshes) into binary glTF 2.0 (`.glb`) and displays it inside Varian's
/// hardware-accelerated `three_js` viewer with PBR lighting presets, auto-rotate,
/// `.glb` download, and 1-click insertion as a standalone 3D Model card on Canvas.
Future<void> showFeather3DPbrPreviewDialog(
  BuildContext context, {
  required Feather3DSceneData scene,
  Set<String>? visibleLayerIds,
}) {
  return showUiDialog<void>(
    context: context,
    builder: (_) => _Feather3DPbrPreviewDialog(
      scene: scene,
      visibleLayerIds: visibleLayerIds,
    ),
  );
}

class _Feather3DPbrPreviewDialog extends ConsumerStatefulWidget {
  final Feather3DSceneData scene;
  final Set<String>? visibleLayerIds;

  const _Feather3DPbrPreviewDialog({required this.scene, this.visibleLayerIds});

  @override
  ConsumerState<_Feather3DPbrPreviewDialog> createState() =>
      _Feather3DPbrPreviewDialogState();
}

class _Feather3DPbrPreviewDialogState
    extends ConsumerState<_Feather3DPbrPreviewDialog> {
  final MemoryModel3DArtifactStore _previewStore = MemoryModel3DArtifactStore();
  Model3DLightingPreset _lightingPreset = Model3DLightingPreset.studio;
  bool _autoRotate = true;
  Uint8List? _glbBytes;
  Model3DPayload? _payload;
  int _vertexCount = 0;
  int _triangleCount = 0;
  String? _error;
  bool _insertingCard = false;

  @override
  void initState() {
    super.initState();
    _compileGlb();
  }

  Future<void> _compileGlb() async {
    try {
      final mesh = Feather3DExporter.buildMesh(
        widget.scene,
        visibleLayerIds: widget.visibleLayerIds,
      );
      if (mesh.isEmpty) {
        if (mounted) {
          setState(
            () => _error =
                'Draw at least one 3D stroke or mesh to preview in PBR WebGL.',
          );
        }
        return;
      }
      final bytes = Feather3DExporter.exportGlb(
        widget.scene,
        visibleLayerIds: widget.visibleLayerIds,
      );
      final artifact = await _previewStore.save(
        bytes,
        fileName: 'varian_feather_3d.glb',
      );
      if (!mounted) return;
      final kb = (bytes.length / 1024).toStringAsFixed(1);
      setState(() {
        _glbBytes = bytes;
        _vertexCount = mesh.positions.length;
        _triangleCount = mesh.indices.length ~/ 3;
        _payload = Model3DPayload(
          fileName: 'varian_feather_3d.glb',
          fileSizeText: '$kb KB',
          artifactReference: artifact.reference,
          autoRotate: _autoRotate,
          lightingPreset: _lightingPreset,
          doubleSided: true,
        );
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not compile 3D PBR scene: $e');
      }
    }
  }

  Future<void> _downloadGlb() async {
    final bytes = _glbBytes;
    if (bytes == null) return;
    final outcome = await ExportFileSaver().save(
      fileName: 'varian_feather_3d.glb',
      bytes: bytes,
      mimeType: 'model/gltf-binary',
      dialogTitle: 'Export 3D Model (.GLB)',
    );
    if (!mounted) return;
    if (outcome == ExportSaveOutcome.saved) {
      showUiToast(context, 'Exported varian_feather_3d.glb');
    }
  }

  Future<void> _insertAsModel3DCard() async {
    final bytes = _glbBytes;
    if (bytes == null || _insertingCard) return;
    setState(() => _insertingCard = true);
    try {
      final persistentStore = createModel3DArtifactStore();
      final artifact = await persistentStore.save(
        bytes,
        fileName: 'varian_feather_3d.glb',
      );
      final viewport = ref.read(viewportProvider);
      final kb = (bytes.length / 1024).toStringAsFixed(1);
      final node = CanvasNode(
        id: const Uuid().v4(),
        type: NodeType.model3d,
        x: -viewport.x / viewport.zoom + 180,
        y: -viewport.y / viewport.zoom + 120,
        width: 380,
        height: 320,
        payload: Model3DPayload(
          fileName: 'varian_feather_3d.glb',
          fileSizeText: '$kb KB',
          artifactReference: artifact.reference,
          autoRotate: true,
          lightingPreset: _lightingPreset,
          doubleSided: true,
        ),
      );
      ref.read(documentNodesProvider.notifier).addNode(node);
      if (!mounted) return;
      showUiToast(context, 'Inserted as interactive 3D Model card on Canvas');
      Navigator.of(context).maybePop();
    } catch (e) {
      if (mounted) {
        showUiToast(context, 'Failed to create 3D Model card: $e');
      }
    } finally {
      if (mounted) setState(() => _insertingCard = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final payload = _payload?.copyWith(
      lightingPreset: _lightingPreset,
      autoRotate: _autoRotate,
    );

    return UiDialog(
      key: const ValueKey('feather-3d-pbr-preview-dialog'),
      semanticsLabel: '3D PBR WebGL Preview',
      constraints: const BoxConstraints(maxWidth: 740, maxHeight: 620),
      builder: (ctx, _) => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(shadcn.LucideIcons.box, size: 16, color: tokens.accent),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '3D PBR Preview (three_js WebGL)',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: tokens.text,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (_triangleCount > 0)
                        Text(
                          '$_vertexCount vertices · $_triangleCount triangles · Binary glTF 2.0',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: tokens.textMuted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                    ],
                  ),
                ),
                UiIconButton(
                  icon: shadcn.LucideIcons.x,
                  tooltip: 'Close PBR Preview',
                  size: UiButtonSize.xs,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final preset in Model3DLightingPreset.values)
                  UiButton(
                    key: ValueKey('feather-3d-pbr-light-${preset.name}'),
                    size: UiButtonSize.xs,
                    variant: _lightingPreset == preset
                        ? UiButtonVariant.primary
                        : UiButtonVariant.outline,
                    onPressed: () => setState(() => _lightingPreset = preset),
                    child: Text(switch (preset) {
                      Model3DLightingPreset.studio => 'Studio',
                      Model3DLightingPreset.neutral => 'Neutral',
                      Model3DLightingPreset.dramatic => 'Dramatic',
                      Model3DLightingPreset.flat => 'Flat',
                    }),
                  ),
                UiButton(
                  key: const ValueKey('feather-3d-pbr-autorotate'),
                  size: UiButtonSize.xs,
                  variant: _autoRotate
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  prefix: const Icon(shadcn.LucideIcons.rotateCw, size: 12),
                  onPressed: () => setState(() => _autoRotate = !_autoRotate),
                  child: const Text('Turntable'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: Container(
                  decoration: BoxDecoration(
                    color: tokens.canvas,
                    border: Border.all(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                  ),
                  child: _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                          ),
                        )
                      : payload == null
                      ? const Center(child: CircularProgressIndicator())
                      : LayoutBuilder(
                          builder: (_, box) => Model3DNodeWidget(
                            payload: payload,
                            readOnly: false,
                            canMove: false,
                            selected: true,
                            interactive: true,
                            width: box.maxWidth,
                            height: box.maxHeight,
                            canvasColor: tokens.canvas,
                            panelColor: tokens.panel,
                            borderColor: tokens.panelBorder,
                            textColor: tokens.text,
                            mutedColor: tokens.textMuted,
                            artifactStore: _previewStore,
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  key: const ValueKey('feather-3d-pbr-download-glb'),
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.outline,
                  prefix: const Icon(shadcn.LucideIcons.download, size: 13),
                  onPressed: _glbBytes == null ? null : _downloadGlb,
                  child: const Text('Download .GLB'),
                ),
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('feather-3d-pbr-insert-card'),
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.primary,
                  prefix: const Icon(shadcn.LucideIcons.plus, size: 13),
                  onPressed: _glbBytes == null || _insertingCard
                      ? null
                      : _insertAsModel3DCard,
                  child: Text(
                    _insertingCard ? 'Inserting...' : 'Insert as 3D Model Card',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
