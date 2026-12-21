import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/state/motion_timeline_provider.dart';

/// Studio-grade Motion timeline dock anchored beneath the live canvas, built
/// with Varian's `shadcn_flutter` semantic tokens and hairline-first hierarchy.
class MotionTimelineDockStrip extends ConsumerStatefulWidget {
  final List<CanvasNode> nodes;
  final Set<String> selectedNodeIds;
  final ValueChanged<String>? onSelectNode;
  final VoidCallback? onExportGif;
  final bool isExporting;

  const MotionTimelineDockStrip({
    super.key,
    required this.nodes,
    required this.selectedNodeIds,
    this.onSelectNode,
    this.onExportGif,
    this.isExporting = false,
  });

  @override
  ConsumerState<MotionTimelineDockStrip> createState() =>
      _MotionTimelineDockStripState();
}

class _MotionTimelineDockStripState
    extends ConsumerState<MotionTimelineDockStrip>
    with SingleTickerProviderStateMixin {
  static const double _sidebarWidth = 204.0;
  static const double _rowHeight = 28.0;

  Ticker? _ticker;
  Duration? _lastTickElapsed;
  int _presetIndex = 0;

  // Tracks active keyframe drag state so retiming feels smooth and undoable once.
  String? _draggingKfNodeId;
  double? _draggingKfTime;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_handleTick);
    if (ref.read(motionTimelineProvider).isPlaying) {
      _ticker!.start();
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  void _syncTicker(bool shouldPlay) {
    final ticker = _ticker;
    if (ticker == null) return;
    if (shouldPlay && !ticker.isActive) {
      _lastTickElapsed = null;
      ticker.start();
    } else if (!shouldPlay && ticker.isActive) {
      ticker.stop();
      _lastTickElapsed = null;
    }
  }

  void _handleTick(Duration elapsed) {
    final prev = _lastTickElapsed;
    _lastTickElapsed = elapsed;
    if (prev == null) return;
    final dt = ((elapsed - prev).inMicroseconds / 1000000.0).clamp(0.0, 0.1);
    ref.read(motionTimelineProvider.notifier).tickPlayback(dt);
  }

  String _formattedTime(double seconds) {
    final totalMs = (seconds * 1000).round();
    final mins = (totalMs ~/ 60000).toString().padLeft(2, '0');
    final secs = ((totalMs % 60000) ~/ 1000).toString().padLeft(2, '0');
    final ms = (totalMs % 1000).toString().padLeft(3, '0');
    return '$mins:$secs.$ms';
  }

  List<CanvasNode> _resolveTrackedNodes(MotionTimelineState timeline) {
    final seen = <String>{};
    final result = <CanvasNode>[];
    for (final node in widget.nodes) {
      if (widget.selectedNodeIds.contains(node.id) ||
          timeline.tracks.containsKey(node.id)) {
        if (seen.add(node.id)) result.add(node);
      }
    }
    if (result.isEmpty) {
      for (final node in widget.nodes.take(6)) {
        if (seen.add(node.id)) result.add(node);
      }
    }
    return result;
  }

  CanvasNode? _primaryTargetNode(List<CanvasNode> trackedNodes) {
    for (final node in widget.nodes) {
      if (widget.selectedNodeIds.contains(node.id)) return node;
    }
    return trackedNodes.isNotEmpty ? trackedNodes.first : null;
  }

  void _cycleFps(MotionTimelineNotifier notifier, int current) {
    const options = [12, 24, 30, 60];
    final idx = options.indexOf(current);
    notifier.setFps(options[(idx + 1) % options.length]);
  }

  void _cycleSpeed(MotionTimelineNotifier notifier, double current) {
    const options = [0.5, 1.0, 1.5, 2.0];
    final idx = options.indexWhere((s) => (s - current).abs() < 0.05);
    notifier.setPlaybackSpeed(options[(idx + 1) % options.length]);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final timeline = ref.watch(motionTimelineProvider);
    ref.listen<bool>(
      motionTimelineProvider.select((state) => state.isPlaying),
      (_, nextPlaying) => _syncTicker(nextPlaying),
    );
    final notifier = ref.read(motionTimelineProvider.notifier);
    final trackedNodes = _resolveTrackedNodes(timeline);
    final primaryTarget = _primaryTargetNode(trackedNodes);
    final duration = timeline.durationSeconds;
    final currentPreset =
        MotionPreset.values[_presetIndex % MotionPreset.values.length];

    final selKfRef = timeline.selectedKeyframe;
    final selKf = selKfRef == null
        ? null
        : timeline.tracks[selKfRef.nodeId]?.keyframeNear(selKfRef.timeSeconds);

    return Container(
      key: const ValueKey('motion-timeline-dock-strip'),
      height: selKf != null ? 234 : 204,
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Column(
        children: [
          _buildTransportToolbar(
            context,
            tokens: tokens,
            timeline: timeline,
            notifier: notifier,
            primaryTarget: primaryTarget,
            currentPreset: currentPreset,
          ),
          if (selKf != null && selKfRef != null)
            _buildSelectedKeyframeBar(
              context,
              tokens: tokens,
              timeline: timeline,
              notifier: notifier,
              selection: selKfRef,
              keyframe: selKf,
              primaryTarget: primaryTarget,
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final trackViewportWidth = math.max(
                  120.0,
                  constraints.maxWidth - _sidebarWidth,
                );
                final trackContentWidth =
                    trackViewportWidth * timeline.timelineZoom;
                final usableWidth = math.max(
                  1.0,
                  trackContentWidth - (AppSpacing.sm * 2),
                );
                final playheadRatio = duration > 0
                    ? (timeline.playheadSeconds / duration).clamp(0.0, 1.0)
                    : 0.0;

                void scrubAt(double localDx) {
                  final fraction = ((localDx - AppSpacing.sm) / usableWidth)
                      .clamp(0.0, 1.0);
                  notifier.seekTo(fraction * duration);
                }

                return Column(
                  children: [
                    // Aligned Time Ruler row directly above the tracks
                    _buildRulerRow(
                      context,
                      tokens: tokens,
                      timeline: timeline,
                      trackedCount: trackedNodes.length,
                      trackViewportWidth: trackViewportWidth,
                      trackContentWidth: trackContentWidth,
                      usableWidth: usableWidth,
                      playheadRatio: playheadRatio,
                      onScrub: scrubAt,
                    ),
                    // Synchronized Layer + Track list
                    Expanded(
                      child: trackedNodes.isEmpty
                          ? _buildEmptyState(context, tokens)
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.xxs,
                              ),
                              itemCount: trackedNodes.length,
                              itemBuilder: (context, index) {
                                final node = trackedNodes[index];
                                return _buildLayerTrackRow(
                                  context,
                                  tokens: tokens,
                                  node: node,
                                  index: index,
                                  timeline: timeline,
                                  notifier: notifier,
                                  usableWidth: usableWidth,
                                  playheadRatio: playheadRatio,
                                  onScrub: scrubAt,
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransportToolbar(
    BuildContext context, {
    required AppTokens tokens,
    required MotionTimelineState timeline,
    required MotionTimelineNotifier notifier,
    required CanvasNode? primaryTarget,
    required MotionPreset currentPreset,
  }) {
    final duration = timeline.durationSeconds;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            UiIconButton(
              key: const ValueKey('motion-timeline-undo'),
              icon: LucideIcons.undo2,
              tooltip: 'Undo motion edit',
              size: UiButtonSize.xs,
              iconSize: 14,
              onPressed: notifier.canUndo ? notifier.undo : null,
            ),
            UiIconButton(
              key: const ValueKey('motion-timeline-redo'),
              icon: LucideIcons.redo2,
              tooltip: 'Redo motion edit',
              size: UiButtonSize.xs,
              iconSize: 14,
              onPressed: notifier.canRedo ? notifier.redo : null,
            ),
            _vDivider(tokens),
            UiIconButton(
              key: const ValueKey('motion-timeline-jump-start'),
              icon: LucideIcons.skipBack,
              tooltip: 'Jump to 0s',
              size: UiButtonSize.xs,
              iconSize: 14,
              onPressed: notifier.jumpToStart,
            ),
            UiIconButton(
              key: const ValueKey('motion-timeline-step-prev'),
              icon: LucideIcons.chevronLeft,
              tooltip: 'Previous frame (,)',
              size: UiButtonSize.xs,
              iconSize: 14,
              onPressed: () => notifier.stepFrame(-1),
            ),
            UiIconButton(
              key: const ValueKey('motion-timeline-play-toggle'),
              icon: timeline.isPlaying ? LucideIcons.pause : LucideIcons.play,
              tooltip: timeline.isPlaying
                  ? 'Pause (Space)'
                  : 'Play motion preview (Space)',
              size: UiButtonSize.sm,
              iconSize: 15,
              selected: timeline.isPlaying,
              onPressed: notifier.togglePlay,
            ),
            UiIconButton(
              key: const ValueKey('motion-timeline-step-next'),
              icon: LucideIcons.chevronRight,
              tooltip: 'Next frame (.)',
              size: UiButtonSize.xs,
              iconSize: 14,
              onPressed: () => notifier.stepFrame(1),
            ),
            UiIconButton(
              key: const ValueKey('motion-timeline-jump-end'),
              icon: LucideIcons.skipForward,
              tooltip: 'Jump to end',
              size: UiButtonSize.xs,
              iconSize: 14,
              onPressed: notifier.jumpToEnd,
            ),
            UiIconButton(
              key: const ValueKey('motion-timeline-loop-toggle'),
              icon: LucideIcons.repeat,
              tooltip: timeline.isLooping
                  ? 'Loop playback ON'
                  : 'Loop playback OFF',
              size: UiButtonSize.xs,
              iconSize: 14,
              selected: timeline.isLooping,
              onPressed: notifier.toggleLoop,
            ),
            _vDivider(tokens),
            // Record pose-to-pose toggle
            _pillToggle(
              context,
              tokens: tokens,
              key: const ValueKey('motion-timeline-record-toggle'),
              active: timeline.isRecording,
              danger: true,
              tooltip:
                  'Record keyframes automatically when moving, resizing, rotating, or drawing',
              onTap: notifier.toggleRecord,
              leading: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: timeline.isRecording
                      ? tokens.danger
                      : tokens.textMuted,
                  shape: BoxShape.circle,
                ),
              ),
              label: timeline.isRecording ? 'REC' : 'Record',
            ),
            const SizedBox(width: AppSpacing.xs),
            // Frame-by-Frame Cel drawing toggle
            _pillToggle(
              context,
              tokens: tokens,
              key: const ValueKey('motion-timeline-cel-toggle'),
              active: timeline.celModeEnabled,
              tooltip:
                  'Frame-by-Frame Cel Mode: drawings at playhead clip to current frame',
              onTap: notifier.toggleCelMode,
              leading: Icon(
                LucideIcons.clapperboard,
                size: 12,
                color: timeline.celModeEnabled
                    ? tokens.accent
                    : tokens.textMuted,
              ),
              label: 'Cel',
            ),
            if (timeline.celModeEnabled) ...[
              const SizedBox(width: AppSpacing.xxs),
              _pillToggle(
                context,
                tokens: tokens,
                key: const ValueKey('motion-timeline-next-cel'),
                active: false,
                tooltip: 'Advance to next cel frame for drawing',
                onTap: () => notifier.stepFrame(2),
                leading: Icon(
                  LucideIcons.stepForward,
                  size: 12,
                  color: tokens.text,
                ),
                label: '+ Frame',
              ),
            ],
            _vDivider(tokens),
            // Timecode + frame counter
            Text(
              _formattedTime(timeline.playheadSeconds),
              key: const ValueKey('motion-timeline-playhead-readout'),
              style: AppTypography.mono(
                context,
                fontSize: 11.5,
                color: tokens.text,
                fontWeight: FontWeight.w600,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              'F${timeline.currentFrameIndex}/${timeline.totalFrames}',
              style: AppTypography.mono(
                context,
                fontSize: 10.5,
                color: tokens.textMuted,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            const SizedBox(width: AppSpacing.xs),
            // Duration chip (cycles 3s/6s/12s on tap)
            _monoChip(
              context,
              tokens: tokens,
              key: const ValueKey('motion-timeline-duration-chip'),
              label: '${duration.round()}s',
              tooltip: 'Cycle duration (3s / 6s / 12s)',
              onTap: notifier.cycleDuration,
            ),
            const SizedBox(width: AppSpacing.xxs),
            _monoChip(
              context,
              tokens: tokens,
              key: const ValueKey('motion-timeline-fps-chip'),
              label: '${timeline.fps}fps',
              tooltip: 'Cycle frame rate (12 / 24 / 30 / 60 FPS)',
              onTap: () => _cycleFps(notifier, timeline.fps),
            ),
            const SizedBox(width: AppSpacing.xxs),
            _monoChip(
              context,
              tokens: tokens,
              key: const ValueKey('motion-timeline-speed-chip'),
              label:
                  '${timeline.playbackSpeed == timeline.playbackSpeed.roundToDouble() ? timeline.playbackSpeed.round() : timeline.playbackSpeed}x',
              tooltip: 'Cycle playback speed',
              onTap: () => _cycleSpeed(notifier, timeline.playbackSpeed),
            ),
            _vDivider(tokens),
            UiIconButton(
              key: const ValueKey('motion-timeline-onion-toggle'),
              icon: LucideIcons.layers,
              tooltip: timeline.onionSkinEnabled
                  ? 'Onion Skin ON (O)'
                  : 'Onion Skin OFF (O)',
              size: UiButtonSize.xs,
              iconSize: 14,
              selected: timeline.onionSkinEnabled,
              onPressed: notifier.toggleOnionSkin,
            ),
            UiIconButton(
              key: const ValueKey('motion-timeline-paths-toggle'),
              icon: LucideIcons.route,
              tooltip: timeline.showMotionPaths
                  ? 'Motion Paths ON'
                  : 'Motion Paths OFF',
              size: UiButtonSize.xs,
              iconSize: 14,
              selected: timeline.showMotionPaths,
              onPressed: notifier.toggleMotionPaths,
            ),
            UiIconButton(
              key: const ValueKey('motion-timeline-zoom-out'),
              icon: LucideIcons.zoomOut,
              tooltip: 'Zoom out timeline',
              size: UiButtonSize.xs,
              iconSize: 14,
              onPressed: timeline.timelineZoom > 1.0
                  ? () => notifier.setTimelineZoom(timeline.timelineZoom - 0.5)
                  : null,
            ),
            UiIconButton(
              key: const ValueKey('motion-timeline-zoom-in'),
              icon: LucideIcons.zoomIn,
              tooltip: 'Zoom in timeline',
              size: UiButtonSize.xs,
              iconSize: 14,
              onPressed: timeline.timelineZoom < 4.0
                  ? () => notifier.setTimelineZoom(timeline.timelineZoom + 0.5)
                  : null,
            ),
            _vDivider(tokens),
            // Stamp manual keyframe
            _pillToggle(
              context,
              tokens: tokens,
              key: const ValueKey('motion-timeline-add-keyframe'),
              active: false,
              enabled: primaryTarget != null,
              tooltip: 'Stamp keyframe at playhead (K)',
              onTap: primaryTarget == null
                  ? null
                  : () {
                      final existing = timeline.tracks[primaryTarget.id]
                          ?.sampleAt(timeline.playheadSeconds);
                      notifier.upsertKeyframe(
                        primaryTarget.id,
                        (existing ?? MotionKeyframe.identity).copyWith(
                          timeSeconds: timeline.playheadSeconds,
                        ),
                      );
                    },
              leading: Icon(
                LucideIcons.plus,
                size: 12,
                color: primaryTarget == null ? tokens.textMuted : tokens.accent,
              ),
              label: 'Keyframe',
            ),
            const SizedBox(width: AppSpacing.xxs),
            // Quick preset apply + full preset menu
            _pillToggle(
              context,
              tokens: tokens,
              key: const ValueKey('motion-timeline-preset-chip'),
              active: true,
              enabled: primaryTarget != null,
              tooltip: 'Apply ${currentPreset.label} preset to selected layer',
              onTap: primaryTarget == null
                  ? null
                  : () {
                      final preset = MotionPreset
                          .values[_presetIndex % MotionPreset.values.length];
                      notifier.applyPreset(primaryTarget.id, preset);
                      setState(() {
                        _presetIndex =
                            (_presetIndex + 1) % MotionPreset.values.length;
                      });
                    },
              leading: Icon(
                LucideIcons.activity,
                size: 12,
                color: tokens.accent,
              ),
              label: currentPreset.label,
            ),
            if (primaryTarget != null)
              PopupMenuButton<MotionPreset>(
                key: const ValueKey('motion-timeline-preset-menu'),
                tooltip: 'Choose animation preset',
                padding: EdgeInsets.zero,
                onSelected: (preset) {
                  notifier.applyPreset(
                    primaryTarget.id,
                    preset,
                    startAtPlayhead: timeline.playheadSeconds > 0.05,
                  );
                  setState(() {
                    _presetIndex = MotionPreset.values.indexOf(preset);
                  });
                },
                itemBuilder: (context) => [
                  for (final preset in MotionPreset.values)
                    PopupMenuItem<MotionPreset>(
                      value: preset,
                      height: 32,
                      child: Text(
                        preset.label,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                ],
                child: SizedBox(
                  width: 22,
                  height: 26,
                  child: Icon(
                    LucideIcons.chevronDown,
                    size: 13,
                    color: tokens.textMuted,
                  ),
                ),
              ),
            if (widget.onExportGif != null) ...[
              const SizedBox(width: AppSpacing.xs),
              UiPressable(
                key: const ValueKey('motion-timeline-export-gif'),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                onTap: widget.isExporting ? null : widget.onExportGif,
                child: Container(
                  height: 26,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.accent,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.download,
                        size: 12,
                        color: tokens.accentForeground,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        widget.isExporting ? 'Rendering...' : 'Export',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.accentForeground,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedKeyframeBar(
    BuildContext context, {
    required AppTokens tokens,
    required MotionTimelineState timeline,
    required MotionTimelineNotifier notifier,
    required MotionKeyframeSelection selection,
    required MotionKeyframe keyframe,
    required CanvasNode? primaryTarget,
  }) {
    return Container(
      key: const ValueKey('motion-selected-keyframe-bar'),
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.diamond, size: 11, color: tokens.accent),
            const SizedBox(width: AppSpacing.xs),
            Text(
              'Keyframe ${keyframe.timeSeconds.toStringAsFixed(2)}s',
              style: AppTypography.mono(
                context,
                fontSize: 10.5,
                color: tokens.text,
                fontWeight: FontWeight.w600,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            _vDivider(tokens),
            for (final easing in MotionEasing.values) ...[
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.xxs),
                child: _monoChip(
                  context,
                  tokens: tokens,
                  key: ValueKey('motion-easing-${easing.name}'),
                  label: easing.label,
                  selected: keyframe.easing == easing,
                  tooltip: 'Set easing to ${easing.label}',
                  onTap: () => notifier.setKeyframeEasing(
                    selection.nodeId,
                    selection.timeSeconds,
                    easing,
                  ),
                ),
              ),
            ],
            _vDivider(tokens),
            UiIconButton(
              key: const ValueKey('motion-keyframe-duplicate'),
              icon: LucideIcons.copy,
              tooltip: 'Duplicate keyframe (+0.5s)',
              size: UiButtonSize.xs,
              iconSize: 13,
              onPressed: () => notifier.duplicateKeyframe(
                selection.nodeId,
                selection.timeSeconds,
                selection.timeSeconds + 0.5,
              ),
            ),
            if (timeline.clipboardKeyframe != null && primaryTarget != null)
              UiIconButton(
                key: const ValueKey('motion-keyframe-paste'),
                icon: LucideIcons.clipboardPaste,
                tooltip: 'Paste keyframe at playhead',
                size: UiButtonSize.xs,
                iconSize: 13,
                onPressed: () =>
                    notifier.pasteKeyframeAtPlayhead(primaryTarget.id),
              ),
            UiIconButton(
              key: const ValueKey('motion-keyframe-delete'),
              icon: LucideIcons.trash2,
              tooltip: 'Delete selected keyframe',
              size: UiButtonSize.xs,
              iconSize: 13,
              color: tokens.danger,
              onPressed: () => notifier.removeKeyframe(
                selection.nodeId,
                selection.timeSeconds,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRulerRow(
    BuildContext context, {
    required AppTokens tokens,
    required MotionTimelineState timeline,
    required int trackedCount,
    required double trackViewportWidth,
    required double trackContentWidth,
    required double usableWidth,
    required double playheadRatio,
    required ValueChanged<double> onScrub,
  }) {
    final duration = timeline.durationSeconds;
    final tickStep = duration <= 4.0
        ? 0.5
        : duration <= 12.0
        ? 1.0
        : duration <= 30.0
        ? 2.0
        : 5.0;
    final ticks = <double>[];
    for (var s = 0.0; s <= duration + 0.001; s += tickStep) {
      ticks.add(math.min(s, duration));
    }

    return Container(
      height: 24,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: _sidebarWidth,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
            ),
            child: Text(
              trackedCount == 0 ? 'Layers' : 'Layers ($trackedCount)',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              key: const ValueKey('motion-timeline-scrubber'),
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => onScrub(d.localPosition.dx),
              onHorizontalDragUpdate: (d) => onScrub(d.localPosition.dx),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final sec in ticks)
                    Positioned(
                      left:
                          AppSpacing.sm +
                          ((sec / math.max(0.1, duration)).clamp(0.0, 1.0) *
                              usableWidth),
                      top: 0,
                      bottom: 0,
                      child: Transform.translate(
                        offset: const Offset(-8, 0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sec == sec.roundToDouble()
                                  ? '${sec.round()}s'
                                  : '${sec.toStringAsFixed(1)}s',
                              style:
                                  AppTypography.mono(
                                    context,
                                    fontSize: 9.5,
                                    color: tokens.textMuted,
                                  ).copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                            Container(
                              width: 1,
                              height: 4,
                              color: tokens.panelBorder,
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Playhead marker in ruler
                  Positioned(
                    key: const ValueKey('motion-timeline-playhead-line'),
                    left: AppSpacing.sm + playheadRatio * usableWidth - 4,
                    top: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      child: Column(
                        children: [
                          Container(
                            width: 9,
                            height: 7,
                            decoration: BoxDecoration(
                              color: timeline.isRecording
                                  ? tokens.danger
                                  : tokens.accent,
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.circular(3),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Container(
                              width: 2,
                              color: timeline.isRecording
                                  ? tokens.danger
                                  : tokens.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, AppTokens tokens) {
    return Row(
      children: [
        Container(
          width: _sidebarWidth,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              right: BorderSide(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
          ),
          child: Text(
            'No layers on canvas',
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
          ),
        ),
        Expanded(
          child: Center(
            child: Text(
              'Select a node and tap Preset, Record, or Cel to animate.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLayerTrackRow(
    BuildContext context, {
    required AppTokens tokens,
    required CanvasNode node,
    required int index,
    required MotionTimelineState timeline,
    required MotionTimelineNotifier notifier,
    required double usableWidth,
    required double playheadRatio,
    required ValueChanged<double> onScrub,
  }) {
    final selected = widget.selectedNodeIds.contains(node.id);
    final track = timeline.tracks[node.id];
    final keyframes = track?.keyframes ?? const <MotionKeyframe>[];
    final duration = timeline.durationSeconds;

    final clipStart = track?.startTime ?? 0.0;
    final clipEnd = track?.endTime ?? duration;
    final clipStartRatio = (clipStart / math.max(0.1, duration)).clamp(
      0.0,
      1.0,
    );
    final clipEndRatio = (clipEnd / math.max(0.1, duration)).clamp(
      clipStartRatio,
      1.0,
    );
    final hasClip =
        track != null && (track.hasClipBounds || keyframes.isNotEmpty);

    return SizedBox(
      height: _rowHeight,
      child: Row(
        children: [
          // Synchronized Left Layer Cell
          Container(
            width: _sidebarWidth,
            height: _rowHeight,
            padding: const EdgeInsets.only(
              left: AppSpacing.md,
              right: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: selected ? tokens.accentSoft : Colors.transparent,
              border: Border(
                right: BorderSide(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: UiPressable(
                    onTap: () => widget.onSelectNode?.call(node.id),
                    child: Text(
                      node.name?.isNotEmpty == true
                          ? node.name!
                          : '${node.type.name} #${index + 1}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: track?.muted == true
                            ? tokens.textMuted
                            : selected
                            ? tokens.text
                            : tokens.textMuted,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                if (keyframes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xxs),
                    child: Text(
                      '${keyframes.length}k',
                      style: AppTypography.mono(
                        context,
                        fontSize: 9.5,
                        color: tokens.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (track != null) ...[
                  _tinyTrackIcon(
                    context,
                    tokens: tokens,
                    tooltip: track.muted ? 'Unmute track' : 'Mute track',
                    icon: track.muted ? LucideIcons.eyeOff : LucideIcons.eye,
                    active: track.muted,
                    onTap: () => notifier.toggleTrackMute(node.id),
                  ),
                  _tinyTrackText(
                    context,
                    tokens: tokens,
                    tooltip: track.solo ? 'Unsolo track' : 'Solo track',
                    label: 'S',
                    active: track.solo,
                    onTap: () => notifier.toggleTrackSolo(node.id),
                  ),
                  _tinyTrackIcon(
                    context,
                    tokens: tokens,
                    tooltip: 'Clear track animation',
                    icon: LucideIcons.x,
                    active: false,
                    onTap: () => notifier.clearTrack(node.id),
                  ),
                ],
              ],
            ),
          ),
          // Synchronized Right Track Lane
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => onScrub(d.localPosition.dx),
              onHorizontalDragUpdate: (d) => onScrub(d.localPosition.dx),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  // Base lane rail
                  Positioned(
                    left: AppSpacing.sm,
                    right: AppSpacing.sm,
                    child: Container(
                      height: 12,
                      decoration: BoxDecoration(
                        color: tokens.panel,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                      ),
                    ),
                  ),
                  // Active clip span bar with In/Out trim handles
                  if (hasClip)
                    Positioned(
                      left: AppSpacing.sm + clipStartRatio * usableWidth,
                      width: math.max(
                        16.0,
                        (clipEndRatio - clipStartRatio) * usableWidth,
                      ),
                      child: Container(
                        height: 14,
                        decoration: BoxDecoration(
                          color: track.muted ? tokens.panel : tokens.accentSoft,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: track.muted
                                ? tokens.panelBorder
                                : tokens.accent.withValues(alpha: 0.72),
                            width: AppBorder.thin,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Left In-Trim handle
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onHorizontalDragUpdate: (details) {
                                final deltaSec =
                                    (details.delta.dx / usableWidth) * duration;
                                notifier.setTrackClipRange(
                                  node.id,
                                  startTime: (clipStart + deltaSec).clamp(
                                    0.0,
                                    math.max(0.0, clipEnd - 0.05),
                                  ),
                                );
                              },
                              child: MouseRegion(
                                cursor: SystemMouseCursors.resizeLeftRight,
                                child: SizedBox(
                                  width: 6,
                                  height: 14,
                                  child: Center(
                                    child: Container(
                                      width: 2,
                                      height: 8,
                                      color: tokens.accent,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            // Right Out-Trim handle
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onHorizontalDragUpdate: (details) {
                                final deltaSec =
                                    (details.delta.dx / usableWidth) * duration;
                                notifier.setTrackClipRange(
                                  node.id,
                                  endTime: (clipEnd + deltaSec).clamp(
                                    math.min(duration, clipStart + 0.05),
                                    duration,
                                  ),
                                );
                              },
                              child: MouseRegion(
                                cursor: SystemMouseCursors.resizeLeftRight,
                                child: SizedBox(
                                  width: 6,
                                  height: 14,
                                  child: Center(
                                    child: Container(
                                      width: 2,
                                      height: 8,
                                      color: tokens.accent,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Draggable Keyframe Diamonds
                  for (var k = 0; k < keyframes.length; k++)
                    _buildKeyframeDiamond(
                      tokens: tokens,
                      nodeId: node.id,
                      index: k,
                      keyframe: keyframes[k],
                      duration: duration,
                      usableWidth: usableWidth,
                      isSelected:
                          timeline.selectedKeyframe?.nodeId == node.id &&
                          ((timeline.selectedKeyframe!.timeSeconds -
                                      keyframes[k].timeSeconds)
                                  .abs() <=
                              0.04),
                      notifier: notifier,
                    ),
                  // Playhead vertical scrub line across row
                  Positioned(
                    left: AppSpacing.sm + playheadRatio * usableWidth,
                    top: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      child: Container(
                        width: 1.5,
                        color: timeline.isRecording
                            ? tokens.danger
                            : tokens.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKeyframeDiamond({
    required AppTokens tokens,
    required String nodeId,
    required int index,
    required MotionKeyframe keyframe,
    required double duration,
    required double usableWidth,
    required bool isSelected,
    required MotionTimelineNotifier notifier,
  }) {
    final leftPx =
        AppSpacing.sm +
        ((keyframe.timeSeconds / math.max(0.1, duration)).clamp(0.0, 1.0) *
            usableWidth) -
        5.5;
    return Positioned(
      left: leftPx,
      child: Tooltip(
        message:
            '${keyframe.timeSeconds.toStringAsFixed(2)}s (${keyframe.easing.label}) · Drag to move',
        waitDuration: const Duration(milliseconds: 350),
        child: GestureDetector(
          key: ValueKey('motion-keyframe-$nodeId-$index'),
          onTap: () {
            widget.onSelectNode?.call(nodeId);
            notifier.selectKeyframe(nodeId, keyframe.timeSeconds);
          },
          onHorizontalDragStart: (_) {
            _draggingKfNodeId = nodeId;
            _draggingKfTime = keyframe.timeSeconds;
          },
          onHorizontalDragUpdate: (details) {
            if (_draggingKfNodeId != nodeId || _draggingKfTime == null) return;
            final deltaSec = (details.delta.dx / usableWidth) * duration;
            final nextTime = (_draggingKfTime! + deltaSec).clamp(0.0, duration);
            notifier.moveKeyframe(nodeId, _draggingKfTime!, nextTime);
            _draggingKfTime = nextTime;
          },
          onHorizontalDragEnd: (_) {
            _draggingKfNodeId = null;
            _draggingKfTime = null;
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: Transform.rotate(
              angle: math.pi / 4,
              child: Container(
                width: isSelected ? 11 : 10,
                height: isSelected ? 11 : 10,
                decoration: BoxDecoration(
                  color: isSelected ? tokens.text : tokens.accent,
                  border: Border.all(
                    color: isSelected ? tokens.accent : tokens.panelElevated,
                    width: isSelected ? 2.0 : 1.5,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _vDivider(AppTokens tokens) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
    child: SizedBox(
      width: AppBorder.thin,
      height: 18,
      child: ColoredBox(color: tokens.panelBorder),
    ),
  );

  Widget _pillToggle(
    BuildContext context, {
    required AppTokens tokens,
    required Key key,
    required bool active,
    required String tooltip,
    required Widget leading,
    required String label,
    VoidCallback? onTap,
    bool enabled = true,
    bool danger = false,
  }) {
    final bg = !enabled
        ? tokens.panel.withValues(alpha: 0.45)
        : active
        ? (danger ? tokens.danger.withValues(alpha: 0.16) : tokens.accentSoft)
        : tokens.panel;
    final border = active
        ? (danger ? tokens.danger : tokens.accent.withValues(alpha: 0.5))
        : tokens.panelBorder;
    final textColor = !enabled
        ? tokens.textMuted
        : (active && danger)
        ? tokens.danger
        : tokens.text;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: UiPressable(
        key: key,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        onTap: enabled ? onTap : null,
        child: Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs + 2),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(color: border, width: AppBorder.thin),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              leading,
              const SizedBox(width: 4),
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _monoChip(
    BuildContext context, {
    required AppTokens tokens,
    required Key key,
    required String label,
    required String tooltip,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: UiPressable(
        key: key,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        onTap: onTap,
        child: Container(
          height: 22,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs + 1),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? tokens.accentSoft : tokens.panel,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: selected ? tokens.accent : tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Text(
            label,
            style: AppTypography.mono(
              context,
              fontSize: 10.0,
              color: selected ? tokens.text : tokens.textMuted,
              fontWeight: FontWeight.w600,
            ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
      ),
    );
  }

  Widget _tinyTrackIcon(
    BuildContext context, {
    required AppTokens tokens,
    required String tooltip,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
  }) => Tooltip(
    message: tooltip,
    waitDuration: const Duration(milliseconds: 350),
    child: UiPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: 20,
        height: 20,
        child: Icon(
          icon,
          size: 12,
          color: active ? tokens.accent : tokens.textMuted,
        ),
      ),
    ),
  );

  Widget _tinyTrackText(
    BuildContext context, {
    required AppTokens tokens,
    required String tooltip,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) => Tooltip(
    message: tooltip,
    waitDuration: const Duration(milliseconds: 350),
    child: UiPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        width: 18,
        height: 18,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? tokens.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: AppTypography.mono(
            context,
            fontSize: 9.5,
            color: active ? tokens.accent : tokens.textMuted,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}
