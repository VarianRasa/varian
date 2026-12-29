import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/motion_timeline_provider.dart';
import 'package:varian/features/drawing_paper/domain/services/animation_export_service.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_studio_bridge_service.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_animation_service.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';
import 'package:varian/features/export/data/export_file_saver.dart';

/// Procreate/Krita-style Animation Assist timeline bar treating raster layers
/// as sequential animation frames with live Onion Skinning and FPS playback.
class AnimationAssistBar extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;
  final VoidCallback? onSentToMotion;

  const AnimationAssistBar({
    super.key,
    required this.initialPayload,
    this.onSentToMotion,
  });

  @override
  ConsumerState<AnimationAssistBar> createState() => _AnimationAssistBarState();
}

class _AnimationAssistBarState extends ConsumerState<AnimationAssistBar> {
  Timer? _timer;
  bool _playing = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _togglePlay(DrawingStudioState state, DrawingStudioNotifier notifier) {
    if (_playing) {
      _timer?.cancel();
      setState(() => _playing = false);
      return;
    }
    final frameIndices = _frameLayerIndices(state.payload.layers);
    if (frameIndices.length <= 1) return;
    setState(() => _playing = true);
    final intervalMs = (1000 / state.animationFps.clamp(1, 60)).round();
    _timer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
      if (!mounted) return;
      final live = ref.read(drawingStudioProviderFamily(widget.initialPayload));
      final frames = _frameLayerIndices(live.payload.layers);
      if (frames.isEmpty) return;
      // Frames are stored newest-on-top in layer stack; play bottom-to-top.
      final ordered = frames.reversed.toList(growable: false);
      final currentPos = ordered.indexOf(live.activeLayerIndex);
      final nextPos = (currentPos + 1) % ordered.length;
      notifier.setActiveLayerIndex(ordered[nextPos]);
    });
  }

  List<int> _frameLayerIndices(List<DrawingLayer> layers) {
    final indices = <int>[];
    for (int i = 0; i < layers.length; i++) {
      if (layers[i].type != LayerType.folder &&
          layers[i].type != LayerType.adjustment) {
        indices.add(i);
      }
    }
    return indices;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );
    if (!state.animationAssistEnabled) return const SizedBox.shrink();

    final tokens = context.appTokens;
    final frameIndices = _frameLayerIndices(
      state.payload.layers,
    ).reversed.toList(growable: false);

    return Container(
      key: const ValueKey('studio-animation-assist-bar'),
      height: 54,
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Row(
        children: [
          UiIconButton(
            key: const ValueKey('animation-play-btn'),
            icon: _playing ? shadcn.LucideIcons.pause : shadcn.LucideIcons.play,
            tooltip: _playing ? 'Pause animation' : 'Play animation',
            size: UiButtonSize.sm,
            variant: _playing ? UiButtonVariant.primary : UiButtonVariant.ghost,
            onPressed: () => _togglePlay(state, notifier),
          ),
          const SizedBox(width: AppSpacing.xs),
          UiButton(
            key: const ValueKey('animation-onion-skin-btn'),
            size: UiButtonSize.sm,
            variant: state.onionSkinEnabled
                ? UiButtonVariant.primary
                : UiButtonVariant.outline,
            onPressed: notifier.toggleOnionSkin,
            child: const Text('Onion'),
          ),
          const SizedBox(width: AppSpacing.xs),
          for (final fps in const [6, 12, 24])
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: UiButton(
                size: UiButtonSize.sm,
                variant: state.animationFps == fps
                    ? UiButtonVariant.secondary
                    : UiButtonVariant.ghost,
                onPressed: () {
                  notifier.setAnimationFps(fps);
                  if (_playing) {
                    _togglePlay(state, notifier);
                    _togglePlay(state.copyWith(animationFps: fps), notifier);
                  }
                },
                child: Text('${fps}fps'),
              ),
            ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: frameIndices.length,
              separatorBuilder: (_, _) => const SizedBox(width: 4),
              itemBuilder: (context, idx) {
                final layerIndex = frameIndices[idx];
                final layer = state.payload.layers[layerIndex];
                final selected = layerIndex == state.activeLayerIndex;
                return Center(
                  child: UiButton(
                    key: ValueKey('animation-frame-btn-$idx'),
                    size: UiButtonSize.sm,
                    variant: selected
                        ? UiButtonVariant.primary
                        : UiButtonVariant.outline,
                    onPressed: () => notifier.setActiveLayerIndex(layerIndex),
                    child: Text(
                      'F${idx + 1} · ${layer.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          UiButton(
            key: const ValueKey('animation-send-to-motion-btn'),
            size: UiButtonSize.sm,
            variant: UiButtonVariant.secondary,
            prefix: const Icon(shadcn.LucideIcons.clapperboard, size: 13),
            onPressed: () => _sendToMotion(context, state),
            child: const Text('Send to Motion'),
          ),
          const SizedBox(width: 4),
          UiButton(
            key: const ValueKey('animation-export-gif-btn'),
            size: UiButtonSize.sm,
            variant: UiButtonVariant.outline,
            onPressed: () => _exportAnimation(context, state, asGif: true),
            child: const Text('GIF'),
          ),
          const SizedBox(width: 4),
          UiButton(
            key: const ValueKey('animation-export-sprite-btn'),
            size: UiButtonSize.sm,
            variant: UiButtonVariant.outline,
            onPressed: () => _exportAnimation(context, state, asGif: false),
            child: const Text('Sprite'),
          ),
          const SizedBox(width: 4),
          UiButton(
            key: const ValueKey('animation-add-frame-btn'),
            size: UiButtonSize.sm,
            variant: UiButtonVariant.secondary,
            prefix: const Icon(shadcn.LucideIcons.plus, size: 13),
            onPressed: notifier.addAnimationFrame,
            child: const Text('Frame'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendToMotion(
    BuildContext context,
    DrawingStudioState state,
  ) async {
    final result =
        await DrawingStudioBridgeService.exportAnimationToMotionTimeline(
          payload: state.payload,
          animationFps: state.animationFps,
          nodesNotifier: ref.read(documentNodesProvider.notifier),
          motionNotifier: ref.read(motionTimelineProvider.notifier),
          currentMotionState: ref.read(motionTimelineProvider),
        );
    widget.onSentToMotion?.call();
    if (!context.mounted) return;
    if (result.isEmpty) {
      showUiToast(
        context,
        'No drawable animation frames available to send.',
        variant: UiToastVariant.info,
      );
      return;
    }
    showUiToast(
      context,
      'Sent ${result.frameNodes.length} cel frame(s) to Motion Studio (${result.fps}fps).',
      variant: UiToastVariant.success,
    );
  }

  Future<void> _exportAnimation(
    BuildContext context,
    DrawingStudioState state, {
    required bool asGif,
  }) async {
    final saver = ExportFileSaver();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bytes = state.payload.scene3d.enabled
        ? (asGif
              ? await Feather3DAnimationService.exportAnimationGif(
                  state.payload,
                  fps: state.animationFps,
                  isDark: isDark,
                )
              : await Feather3DAnimationService.exportSpriteSheetPng(
                  state.payload,
                  isDark: isDark,
                ))
        : (asGif
              ? AnimationExportService.exportAnimatedGif(
                  state.payload,
                  fps: state.animationFps,
                )
              : AnimationExportService.exportSpriteSheetPng(state.payload));
    if (!context.mounted) return;
    if (bytes == null || bytes.isEmpty) {
      showUiToast(
        context,
        'Could not encode animation frames.',
        variant: UiToastVariant.error,
      );
      return;
    }
    final outcome = await saver.save(
      fileName: asGif ? 'drawing-animation.gif' : 'drawing-sprite-sheet.png',
      bytes: bytes,
      mimeType: asGif ? 'image/gif' : 'image/png',
      dialogTitle: asGif ? 'Export Animated GIF' : 'Export PNG Sprite Sheet',
    );
    if (!context.mounted) return;
    showUiToast(
      context,
      outcome == ExportSaveOutcome.saved
          ? 'Saved ${asGif ? 'drawing-animation.gif' : 'drawing-sprite-sheet.png'} (${bytes.length} bytes).'
          : 'Export ${outcome.name}.',
      variant: outcome == ExportSaveOutcome.saved
          ? UiToastVariant.success
          : UiToastVariant.info,
    );
  }
}
