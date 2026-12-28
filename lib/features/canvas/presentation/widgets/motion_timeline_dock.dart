import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/state/motion_timeline_provider.dart';

enum _MotionSubTrackKind {
  position('position', 'Position'),
  scale('scale', 'Scale'),
  rotation('rotation', 'Rotation'),
  opacity('opacity', 'Opacity'),
  styleTrim('styleTrim', 'Style / Trim');

  final String keySuffix;
  final String label;
  const _MotionSubTrackKind(this.keySuffix, this.label);
}

class _TimelineRowEntry {
  final CanvasNode node;
  final int nodeIndex;
  final _MotionSubTrackKind? subTrack;

  const _TimelineRowEntry.layer(this.node, this.nodeIndex) : subTrack = null;
  const _TimelineRowEntry.subTrack(this.node, this.nodeIndex, this.subTrack);
}

/// Studio-grade Motion timeline dock anchored beneath the live canvas, built
/// with Varian's semantic tokens and hairline-first hierarchy.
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
  static const double _subRowHeight = 22.0;
  static const double _audioRowHeight = 32.0;
  static const double _graphEditorHeight = 152.0;

  Ticker? _ticker;
  Duration? _lastTickElapsed;
  int _presetIndex = 0;

  late final ScrollController _horizontalScrollController;
  late final ScrollController _sidebarVScrollController;
  late final ScrollController _tracksVScrollController;
  bool _syncingVerticalScroll = false;

  bool _showGraphEditor = false;
  final Set<String> _expandedNodeIds = <String>{};

  // Tracks active keyframe drag state so retiming feels smooth and undoable once.
  String? _draggingKfNodeId;
  double? _draggingKfTime;

  // Tracks active clip trim drag state so trimming records 1 undo step.
  String? _draggingTrimNodeId;
  double? _draggingTrimStart;
  double? _draggingTrimEnd;

  @override
  void initState() {
    super.initState();
    _horizontalScrollController = ScrollController();
    _sidebarVScrollController = ScrollController();
    _tracksVScrollController = ScrollController();
    _sidebarVScrollController.addListener(_syncTracksFromSidebar);
    _tracksVScrollController.addListener(_syncSidebarFromTracks);
    _ticker = createTicker(_handleTick);
    if (ref.read(motionTimelineProvider).isPlaying) {
      _ticker!.start();
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _sidebarVScrollController.removeListener(_syncTracksFromSidebar);
    _tracksVScrollController.removeListener(_syncSidebarFromTracks);
    _horizontalScrollController.dispose();
    _sidebarVScrollController.dispose();
    _tracksVScrollController.dispose();
    super.dispose();
  }

  void _syncTracksFromSidebar() {
    if (_syncingVerticalScroll ||
        !_sidebarVScrollController.hasClients ||
        !_tracksVScrollController.hasClients) {
      return;
    }
    _syncingVerticalScroll = true;
    final target = _sidebarVScrollController.offset.clamp(
      0.0,
      _tracksVScrollController.position.maxScrollExtent,
    );
    _tracksVScrollController.jumpTo(target);
    _syncingVerticalScroll = false;
  }

  void _syncSidebarFromTracks() {
    if (_syncingVerticalScroll ||
        !_sidebarVScrollController.hasClients ||
        !_tracksVScrollController.hasClients) {
      return;
    }
    _syncingVerticalScroll = true;
    final target = _tracksVScrollController.offset.clamp(
      0.0,
      _sidebarVScrollController.position.maxScrollExtent,
    );
    _sidebarVScrollController.jumpTo(target);
    _syncingVerticalScroll = false;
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

  List<_TimelineRowEntry> _buildRowEntries(List<CanvasNode> trackedNodes) {
    final rows = <_TimelineRowEntry>[];
    for (var i = 0; i < trackedNodes.length; i++) {
      final node = trackedNodes[i];
      rows.add(_TimelineRowEntry.layer(node, i));
      if (_expandedNodeIds.contains(node.id)) {
        for (final prop in _MotionSubTrackKind.values) {
          rows.add(_TimelineRowEntry.subTrack(node, i, prop));
        }
      }
    }
    return rows;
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

  void _addAudioLane(
    MotionTimelineNotifier notifier,
    MotionTimelineState timeline,
  ) {
    CanvasNode? audioNode;
    for (final node in widget.nodes) {
      if (node.type == NodeType.audioCard) {
        final alreadyLinked = timeline.audioTracks.any(
          (t) => t.nodeId == node.id,
        );
        if (!alreadyLinked) {
          audioNode = node;
          break;
        }
      }
    }
    final payload = audioNode?.payload is AudioPayload
        ? audioNode!.payload as AudioPayload
        : null;
    final waveform = payload?.mediaTimeline?.waveformSamples.isNotEmpty == true
        ? payload!.mediaTimeline!.waveformSamples
        : List<double>.generate(
            48,
            (i) => (0.25 + 0.65 * math.sin(i * 0.45).abs()).clamp(0.1, 1.0),
          );
    final idx = timeline.audioTracks.length + 1;
    notifier.upsertAudioTrack(
      MotionAudioTrack(
        id: audioNode != null ? 'audio-${audioNode.id}' : 'audio-track-$idx',
        name: payload?.trackName.isNotEmpty == true
            ? payload!.trackName
            : (audioNode?.name?.isNotEmpty == true
                  ? audioNode!.name!
                  : 'Audio $idx'),
        nodeId: audioNode?.id,
        artifactRef: payload?.audioArtifactReference,
        startTime: 0.0,
        durationSeconds: timeline.durationSeconds,
        waveformSamples: waveform,
      ),
    );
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

    // Resolve active keyframe for Graph Editor (selected keyframe, or last keyframe on primary target).
    MotionKeyframeSelection? graphTargetRef = selKfRef;
    MotionKeyframe? graphTargetKf = selKf;
    if (graphTargetKf == null && primaryTarget != null) {
      final track = timeline.tracks[primaryTarget.id];
      if (track != null && track.keyframes.isNotEmpty) {
        graphTargetKf = track.keyframes.last;
        graphTargetRef = MotionKeyframeSelection(
          nodeId: primaryTarget.id,
          timeSeconds: graphTargetKf.timeSeconds,
        );
      }
    }

    final audioLaneCount = math.min(2, timeline.audioTracks.length);
    final audioSectionHeight = audioLaneCount == 0
        ? 0.0
        : (audioLaneCount * _audioRowHeight) + AppBorder.thin;
    final dockHeight =
        204.0 +
        (selKf != null ? 30.0 : 0.0) +
        (_showGraphEditor ? _graphEditorHeight : 0.0) +
        audioSectionHeight;

    final rowEntries = _buildRowEntries(trackedNodes);

    return Container(
      key: const ValueKey('motion-timeline-dock-strip'),
      height: dockHeight,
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
          if (_showGraphEditor)
            _buildGraphEditorPanel(
              context,
              tokens: tokens,
              notifier: notifier,
              targetRef: graphTargetRef,
              targetKf: graphTargetKf,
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

                void scrubAt(double contentDx) {
                  final fraction = ((contentDx - AppSpacing.sm) / usableWidth)
                      .clamp(0.0, 1.0);
                  notifier.seekTo(fraction * duration);
                }

                return Row(
                  children: [
                    // Pinned left layer & audio headers
                    SizedBox(
                      width: _sidebarWidth,
                      height: constraints.maxHeight,
                      child: Column(
                        children: [
                          _buildSidebarRulerHeader(
                            context,
                            tokens: tokens,
                            trackedCount: trackedNodes.length,
                          ),
                          Expanded(
                            child: trackedNodes.isEmpty
                                ? _buildEmptySidebar(context, tokens)
                                : ListView.builder(
                                    controller: _sidebarVScrollController,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: AppSpacing.xxs,
                                    ),
                                    itemCount: rowEntries.length,
                                    itemBuilder: (context, idx) {
                                      final entry = rowEntries[idx];
                                      if (entry.subTrack != null) {
                                        return _buildSubTrackSidebarCell(
                                          context,
                                          tokens: tokens,
                                          node: entry.node,
                                          kind: entry.subTrack!,
                                        );
                                      }
                                      return _buildLayerSidebarCell(
                                        context,
                                        tokens: tokens,
                                        node: entry.node,
                                        index: entry.nodeIndex,
                                        timeline: timeline,
                                        notifier: notifier,
                                      );
                                    },
                                  ),
                          ),
                          if (timeline.audioTracks.isNotEmpty)
                            _buildAudioSidebarSection(
                              context,
                              tokens: tokens,
                              timeline: timeline,
                              notifier: notifier,
                              height: audioSectionHeight,
                            ),
                        ],
                      ),
                    ),
                    // Synchronized horizontally-scrollable timeline ruler + tracks + audio waveform
                    Expanded(
                      child: SingleChildScrollView(
                        key: const ValueKey('motion-timeline-scroll-view'),
                        controller: _horizontalScrollController,
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: trackContentWidth,
                          height: constraints.maxHeight,
                          child: Column(
                            children: [
                              _buildRulerLane(
                                context,
                                tokens: tokens,
                                timeline: timeline,
                                usableWidth: usableWidth,
                                playheadRatio: playheadRatio,
                                onScrub: scrubAt,
                              ),
                              Expanded(
                                child: trackedNodes.isEmpty
                                    ? _buildEmptyTracksPane(context, tokens)
                                    : ListView.builder(
                                        controller: _tracksVScrollController,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: AppSpacing.xxs,
                                        ),
                                        itemCount: rowEntries.length,
                                        itemBuilder: (context, idx) {
                                          final entry = rowEntries[idx];
                                          if (entry.subTrack != null) {
                                            return _buildSubTrackLaneRow(
                                              context,
                                              tokens: tokens,
                                              node: entry.node,
                                              kind: entry.subTrack!,
                                              timeline: timeline,
                                              notifier: notifier,
                                              usableWidth: usableWidth,
                                              playheadRatio: playheadRatio,
                                              onScrub: scrubAt,
                                            );
                                          }
                                          return _buildLayerTrackLaneRow(
                                            context,
                                            tokens: tokens,
                                            node: entry.node,
                                            timeline: timeline,
                                            notifier: notifier,
                                            usableWidth: usableWidth,
                                            playheadRatio: playheadRatio,
                                            onScrub: scrubAt,
                                          );
                                        },
                                      ),
                              ),
                              if (timeline.audioTracks.isNotEmpty)
                                _buildAudioTrackSection(
                                  context,
                                  tokens: tokens,
                                  timeline: timeline,
                                  notifier: notifier,
                                  usableWidth: usableWidth,
                                  playheadRatio: playheadRatio,
                                  onScrub: scrubAt,
                                  height: audioSectionHeight,
                                ),
                            ],
                          ),
                        ),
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
      child: Row(
        children: [
          Expanded(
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
                    icon: timeline.isPlaying
                        ? LucideIcons.pause
                        : LucideIcons.play,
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
                    style:
                        AppTypography.mono(
                          context,
                          fontSize: 11.5,
                          color: tokens.text,
                          fontWeight: FontWeight.w600,
                        ).copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'F${timeline.currentFrameIndex}/${timeline.totalFrames}',
                    style:
                        AppTypography.mono(
                          context,
                          fontSize: 10.5,
                          color: tokens.textMuted,
                        ).copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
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
                  if (timeline.onionSkinEnabled) ...[
                    const SizedBox(width: AppSpacing.xxs),
                    _buildOnionSkinStepper(
                      context,
                      tokens: tokens,
                      frames: timeline.onionSkinFrames,
                      notifier: notifier,
                    ),
                  ],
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
                    key: const ValueKey('motion-graph-editor-toggle'),
                    icon: LucideIcons.slidersHorizontal,
                    tooltip: _showGraphEditor
                        ? 'Hide Graph Editor'
                        : 'Show Curve & Spring Graph Editor',
                    size: UiButtonSize.xs,
                    iconSize: 14,
                    selected: _showGraphEditor,
                    onPressed: () =>
                        setState(() => _showGraphEditor = !_showGraphEditor),
                  ),
                  UiIconButton(
                    key: const ValueKey('motion-timeline-zoom-out'),
                    icon: LucideIcons.zoomOut,
                    tooltip: 'Zoom out timeline',
                    size: UiButtonSize.xs,
                    iconSize: 14,
                    onPressed: timeline.timelineZoom > 1.0
                        ? () => notifier.setTimelineZoom(
                            timeline.timelineZoom - 0.5,
                          )
                        : null,
                  ),
                  UiIconButton(
                    key: const ValueKey('motion-timeline-zoom-in'),
                    icon: LucideIcons.zoomIn,
                    tooltip: 'Zoom in timeline',
                    size: UiButtonSize.xs,
                    iconSize: 14,
                    onPressed: timeline.timelineZoom < 4.0
                        ? () => notifier.setTimelineZoom(
                            timeline.timelineZoom + 0.5,
                          )
                        : null,
                  ),
                  UiIconButton(
                    key: const ValueKey('motion-timeline-add-audio'),
                    icon: LucideIcons.music,
                    tooltip: 'Add audio waveform lane',
                    size: UiButtonSize.xs,
                    iconSize: 14,
                    selected: timeline.audioTracks.isNotEmpty,
                    onPressed: () => _addAudioLane(notifier, timeline),
                  ),
                  if (timeline.audioTracks.isNotEmpty)
                    UiIconButton(
                      key: const ValueKey('motion-timeline-stamp-beat'),
                      icon: LucideIcons.diamond,
                      tooltip: 'Stamp beat marker at playhead',
                      size: UiButtonSize.xs,
                      iconSize: 13,
                      color: tokens.warning,
                      onPressed: () => notifier.addBeatMarker(
                        timeline.audioTracks.first.id,
                        timeline.playheadSeconds,
                      ),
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
                      color: primaryTarget == null
                          ? tokens.textMuted
                          : tokens.accent,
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
                    tooltip:
                        'Apply ${currentPreset.label} preset to selected layer',
                    onTap: primaryTarget == null
                        ? null
                        : () {
                            final preset =
                                MotionPreset.values[_presetIndex %
                                    MotionPreset.values.length];
                            notifier.applyPreset(primaryTarget.id, preset);
                            setState(() {
                              _presetIndex =
                                  (_presetIndex + 1) %
                                  MotionPreset.values.length;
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
                ],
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
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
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
    );
  }

  Widget _buildOnionSkinStepper(
    BuildContext context, {
    required AppTokens tokens,
    required int frames,
    required MotionTimelineNotifier notifier,
  }) {
    return Container(
      key: const ValueKey('motion-timeline-onion-frames-stepper'),
      height: 22,
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Fewer onion-skin frames',
            child: UiPressable(
              key: const ValueKey('motion-timeline-onion-frames-dec'),
              onTap: frames > 1
                  ? () => notifier.setOnionSkinFrames(frames - 1)
                  : null,
              child: SizedBox(
                width: 18,
                height: 20,
                child: Icon(
                  LucideIcons.minus,
                  size: 10,
                  color: frames > 1 ? tokens.text : tokens.textMuted,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              '${frames}f',
              key: const ValueKey('motion-timeline-onion-frames-value'),
              style: AppTypography.mono(
                context,
                fontSize: 10.0,
                color: tokens.text,
                fontWeight: FontWeight.w600,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
          Tooltip(
            message: 'More onion-skin frames',
            child: UiPressable(
              key: const ValueKey('motion-timeline-onion-frames-inc'),
              onTap: frames < 5
                  ? () => notifier.setOnionSkinFrames(frames + 1)
                  : null,
              child: SizedBox(
                width: 18,
                height: 20,
                child: Icon(
                  LucideIcons.plus,
                  size: 10,
                  color: frames < 5 ? tokens.text : tokens.textMuted,
                ),
              ),
            ),
          ),
        ],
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
    final multiCount = timeline.effectiveSelectedKeyframes.length;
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
              multiCount > 1
                  ? '$multiCount Keyframes · ${keyframe.timeSeconds.toStringAsFixed(2)}s'
                  : 'Keyframe ${keyframe.timeSeconds.toStringAsFixed(2)}s',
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
            if (multiCount > 1) ...[
              _vDivider(tokens),
              _monoChip(
                context,
                tokens: tokens,
                key: const ValueKey('motion-keyframe-stagger'),
                label: 'Stagger +0.15s',
                tooltip: 'Stagger selected keyframes by 0.15s',
                onTap: () => notifier.staggerSelectedKeyframes(0.15),
              ),
              const SizedBox(width: AppSpacing.xxs),
              _monoChip(
                context,
                tokens: tokens,
                key: const ValueKey('motion-keyframe-offset-plus'),
                label: '+0.2s',
                tooltip: 'Offset selected keyframes by +0.2s',
                onTap: () => notifier.offsetSelectedKeyframes(0.2),
              ),
            ],
            _vDivider(tokens),
            UiIconButton(
              key: const ValueKey('motion-timeline-copy-kf-btn'),
              icon: LucideIcons.copy,
              tooltip: 'Copy keyframe (Ctrl/Cmd+C)',
              size: UiButtonSize.xs,
              iconSize: 13,
              onPressed: notifier.copySelectedKeyframe,
            ),
            UiIconButton(
              key: const ValueKey('motion-keyframe-duplicate'),
              icon: LucideIcons.plus,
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
                tooltip: 'Paste keyframe at playhead (Ctrl/Cmd+V)',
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

  Widget _buildGraphEditorPanel(
    BuildContext context, {
    required AppTokens tokens,
    required MotionTimelineNotifier notifier,
    required MotionKeyframeSelection? targetRef,
    required MotionKeyframe? targetKf,
  }) {
    final easing = targetKf?.easing ?? MotionEasing.cubicBezier;
    final bezier = targetKf?.cubicBezier ?? MotionCubicBezier.easeInOut;
    final spring = targetKf?.springParams ?? MotionSpringParams.standard;

    void updateBezier(MotionCubicBezier next, {bool recordUndo = false}) {
      if (targetRef == null) return;
      notifier.setKeyframeCurve(
        targetRef.nodeId,
        targetRef.timeSeconds,
        easing: MotionEasing.cubicBezier,
        cubicBezier: next,
        recordUndo: recordUndo,
      );
    }

    void updateSpring(MotionSpringParams next, {bool recordUndo = false}) {
      if (targetRef == null) return;
      notifier.setKeyframeCurve(
        targetRef.nodeId,
        targetRef.timeSeconds,
        easing: MotionEasing.spring,
        springParams: next,
        recordUndo: recordUndo,
      );
    }

    return Container(
      key: const ValueKey('motion-graph-editor-panel'),
      height: _graphEditorHeight,
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Row(
        children: [
          // Left curve controls column
          Container(
            width: _sidebarWidth,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Graph Editor',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Wrap(
                    spacing: AppSpacing.xxs,
                    runSpacing: AppSpacing.xxs,
                    children: [
                      _monoChip(
                        context,
                        tokens: tokens,
                        key: const ValueKey('motion-graph-mode-bezier'),
                        label: 'Bezier',
                        selected: easing == MotionEasing.cubicBezier,
                        tooltip: 'Edit cubic-bezier handles',
                        onTap: () => updateBezier(bezier, recordUndo: true),
                      ),
                      _monoChip(
                        context,
                        tokens: tokens,
                        key: const ValueKey('motion-graph-mode-spring'),
                        label: 'Spring',
                        selected: easing == MotionEasing.spring,
                        tooltip: 'Edit physical spring parameters',
                        onTap: () => updateSpring(spring, recordUndo: true),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (easing == MotionEasing.spring) ...[
                    _graphSliderRow(
                      context,
                      tokens: tokens,
                      sliderKey: const ValueKey('motion-graph-spring-mass'),
                      label: 'Mass',
                      valueText: spring.mass.toStringAsFixed(1),
                      value: ((spring.mass - 0.2) / 4.8).clamp(0.0, 1.0),
                      onChanged: targetRef == null
                          ? null
                          : (v) => updateSpring(
                              spring.copyWith(mass: 0.2 + v * 4.8),
                              recordUndo: true,
                            ),
                    ),
                    _graphSliderRow(
                      context,
                      tokens: tokens,
                      sliderKey: const ValueKey(
                        'motion-graph-spring-stiffness',
                      ),
                      label: 'Stiff',
                      valueText: spring.stiffness.round().toString(),
                      value: ((spring.stiffness - 20.0) / 580.0).clamp(
                        0.0,
                        1.0,
                      ),
                      onChanged: targetRef == null
                          ? null
                          : (v) => updateSpring(
                              spring.copyWith(stiffness: 20.0 + v * 580.0),
                              recordUndo: true,
                            ),
                    ),
                    _graphSliderRow(
                      context,
                      tokens: tokens,
                      sliderKey: const ValueKey('motion-graph-spring-damping'),
                      label: 'Damp',
                      valueText: spring.damping.toStringAsFixed(1),
                      value: ((spring.damping - 2.0) / 48.0).clamp(0.0, 1.0),
                      onChanged: targetRef == null
                          ? null
                          : (v) => updateSpring(
                              spring.copyWith(damping: 2.0 + v * 48.0),
                              recordUndo: true,
                            ),
                    ),
                  ] else ...[
                    Text(
                      'P1 (${bezier.x1.toStringAsFixed(2)}, ${bezier.y1.toStringAsFixed(2)})',
                      style: AppTypography.mono(
                        context,
                        fontSize: 10.0,
                        color: tokens.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'P2 (${bezier.x2.toStringAsFixed(2)}, ${bezier.y2.toStringAsFixed(2)})',
                      style: AppTypography.mono(
                        context,
                        fontSize: 10.0,
                        color: tokens.textMuted,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xxs,
                      runSpacing: AppSpacing.xxs,
                      children: [
                        _monoChip(
                          context,
                          tokens: tokens,
                          key: const ValueKey('motion-graph-preset-snappy'),
                          label: 'Snappy',
                          tooltip: 'Apply snappy cubic-bezier',
                          onTap: () => updateBezier(
                            MotionCubicBezier.snappy,
                            recordUndo: true,
                          ),
                        ),
                        _monoChip(
                          context,
                          tokens: tokens,
                          key: const ValueKey('motion-graph-preset-smooth'),
                          label: 'Smooth',
                          tooltip: 'Apply smooth cubic-bezier',
                          onTap: () => updateBezier(
                            MotionCubicBezier.smooth,
                            recordUndo: true,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          // Right interactive curve canvas
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final width = math.max(80.0, box.maxWidth);
                  final height = math.max(48.0, box.maxHeight);
                  const padX = 12.0;
                  const padY = 14.0;
                  final plotW = math.max(20.0, width - padX * 2);
                  final plotH = math.max(20.0, height - padY * 2);

                  Offset normToCanvas(double nx, double ny) =>
                      Offset(padX + nx * plotW, padY + (1.0 - ny) * plotH);

                  final p1Pos = normToCanvas(bezier.x1, bezier.y1);
                  final p2Pos = normToCanvas(bezier.x2, bezier.y2);
                  final showHandles =
                      targetRef != null &&
                      easing != MotionEasing.spring &&
                      easing != MotionEasing.step;

                  return Stack(
                    key: const ValueKey('motion-graph-editor-canvas'),
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _MotionCurveGraphPainter(
                            easing: easing,
                            bezier: bezier,
                            spring: spring,
                            showBezierHandles: showHandles,
                            accentColor: tokens.accent,
                            gridColor: tokens.panelBorder,
                            mutedColor: tokens.textMuted,
                            padX: padX,
                            padY: padY,
                          ),
                        ),
                      ),
                      if (showHandles) ...[
                        Positioned(
                          left: p1Pos.dx - 7,
                          top: p1Pos.dy - 7,
                          child: GestureDetector(
                            key: const ValueKey('motion-graph-handle-p1'),
                            onPanStart: (_) => notifier.beginGestureEdit(),
                            onPanUpdate: (details) {
                              final nx = (bezier.x1 + details.delta.dx / plotW)
                                  .clamp(0.0, 1.0)
                                  .toDouble();
                              final ny = (bezier.y1 - details.delta.dy / plotH)
                                  .clamp(-0.5, 1.5)
                                  .toDouble();
                              updateBezier(
                                bezier.copyWith(x1: nx, y1: ny),
                                recordUndo: false,
                              );
                            },
                            onPanEnd: (_) => notifier.commitGestureEdit(),
                            onPanCancel: notifier.commitGestureEdit,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.grab,
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: tokens.accent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: tokens.panelElevated,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: p2Pos.dx - 7,
                          top: p2Pos.dy - 7,
                          child: GestureDetector(
                            key: const ValueKey('motion-graph-handle-p2'),
                            onPanStart: (_) => notifier.beginGestureEdit(),
                            onPanUpdate: (details) {
                              final nx = (bezier.x2 + details.delta.dx / plotW)
                                  .clamp(0.0, 1.0)
                                  .toDouble();
                              final ny = (bezier.y2 - details.delta.dy / plotH)
                                  .clamp(-0.5, 1.5)
                                  .toDouble();
                              updateBezier(
                                bezier.copyWith(x2: nx, y2: ny),
                                recordUndo: false,
                              );
                            },
                            onPanEnd: (_) => notifier.commitGestureEdit(),
                            onPanCancel: notifier.commitGestureEdit,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.grab,
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: tokens.text,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: tokens.accent,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _graphSliderRow(
    BuildContext context, {
    required AppTokens tokens,
    required Key sliderKey,
    required String label,
    required String valueText,
    required double value,
    required ValueChanged<double>? onChanged,
  }) {
    return SizedBox(
      height: 24,
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.mono(
                context,
                fontSize: 9.5,
                color: tokens.textMuted,
              ),
            ),
          ),
          Expanded(
            child: UiSlider(key: sliderKey, value: value, onChanged: onChanged),
          ),
          SizedBox(
            width: 36,
            child: Text(
              valueText,
              maxLines: 1,
              textAlign: TextAlign.right,
              style: AppTypography.mono(
                context,
                fontSize: 9.5,
                color: tokens.text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebarRulerHeader(
    BuildContext context, {
    required AppTokens tokens,
    required int trackedCount,
  }) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        border: Border(
          right: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Text(
        trackedCount == 0 ? 'Layers' : 'Layers ($trackedCount)',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: tokens.textMuted,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildRulerLane(
    BuildContext context, {
    required AppTokens tokens,
    required MotionTimelineState timeline,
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
      child: GestureDetector(
        key: const ValueKey('motion-timeline-scrubber'),
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => onScrub(d.localPosition.dx),
        onHorizontalDragUpdate: (d) => onScrub(d.localPosition.dx),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = 0; i < ticks.length; i++)
              Positioned(
                left:
                    AppSpacing.sm +
                    ((ticks[i] / math.max(0.1, duration)).clamp(0.0, 1.0) *
                        usableWidth),
                top: 0,
                bottom: 0,
                child: Transform.translate(
                  offset: Offset(i == ticks.length - 1 ? -16 : -6, 0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ticks[i] == ticks[i].roundToDouble()
                            ? '${ticks[i].round()}s'
                            : '${ticks[i].toStringAsFixed(1)}s',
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
                      Container(width: 1, height: 4, color: tokens.panelBorder),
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
    );
  }

  Widget _buildEmptySidebar(BuildContext context, AppTokens tokens) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(
          right: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Text(
        'No layers on canvas',
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
      ),
    );
  }

  Widget _buildEmptyTracksPane(BuildContext context, AppTokens tokens) {
    return Center(
      child: Text(
        'Select a node and tap Preset, Record, or Cel to animate.',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
      ),
    );
  }

  Widget _buildLayerSidebarCell(
    BuildContext context, {
    required AppTokens tokens,
    required CanvasNode node,
    required int index,
    required MotionTimelineState timeline,
    required MotionTimelineNotifier notifier,
  }) {
    final selected = widget.selectedNodeIds.contains(node.id);
    final track = timeline.tracks[node.id];
    final keyframes = track?.keyframes ?? const <MotionKeyframe>[];
    final expanded = _expandedNodeIds.contains(node.id);

    return Container(
      height: _rowHeight,
      padding: const EdgeInsets.only(left: AppSpacing.xs, right: AppSpacing.xs),
      decoration: BoxDecoration(
        color: selected ? tokens.accentSoft : Colors.transparent,
        border: Border(
          right: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Row(
        children: [
          Tooltip(
            message: expanded
                ? 'Collapse property sub-tracks'
                : 'Expand property sub-tracks',
            waitDuration: const Duration(milliseconds: 350),
            child: UiPressable(
              key: ValueKey('motion-layer-expand-${node.id}'),
              borderRadius: BorderRadius.circular(4),
              onTap: () => setState(() {
                if (!_expandedNodeIds.remove(node.id)) {
                  _expandedNodeIds.add(node.id);
                }
              }),
              child: SizedBox(
                width: 18,
                height: 20,
                child: Icon(
                  expanded ? LucideIcons.chevronDown : LucideIcons.chevronRight,
                  size: 12,
                  color: tokens.textMuted,
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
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
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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
    );
  }

  Widget _buildSubTrackSidebarCell(
    BuildContext context, {
    required AppTokens tokens,
    required CanvasNode node,
    required _MotionSubTrackKind kind,
  }) {
    return Container(
      key: ValueKey('motion-subtrack-${node.id}-${kind.keySuffix}'),
      height: _subRowHeight,
      padding: const EdgeInsets.only(
        left: AppSpacing.xl + 6,
        right: AppSpacing.xs,
      ),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: tokens.panel.withValues(alpha: 0.4),
        border: Border(
          right: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Text(
        kind.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.mono(
          context,
          fontSize: 9.5,
          color: tokens.textMuted,
        ),
      ),
    );
  }

  Widget _buildLayerTrackLaneRow(
    BuildContext context, {
    required AppTokens tokens,
    required CanvasNode node,
    required MotionTimelineState timeline,
    required MotionTimelineNotifier notifier,
    required double usableWidth,
    required double playheadRatio,
    required ValueChanged<double> onScrub,
  }) {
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
    final activeSelections = timeline.effectiveSelectedKeyframes;

    return SizedBox(
      height: _rowHeight,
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
            // Active clip span bar with In/Out trim handles (1 undo step per drag)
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
                        key: ValueKey('motion-clip-trim-in-${node.id}'),
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: (_) {
                          notifier.beginGestureEdit();
                          _draggingTrimNodeId = node.id;
                          _draggingTrimStart = clipStart;
                          _draggingTrimEnd = clipEnd;
                        },
                        onHorizontalDragUpdate: (details) {
                          if (_draggingTrimNodeId != node.id ||
                              _draggingTrimStart == null ||
                              _draggingTrimEnd == null) {
                            return;
                          }
                          final deltaSec =
                              (details.delta.dx / usableWidth) * duration;
                          final nextStart = (_draggingTrimStart! + deltaSec)
                              .clamp(
                                0.0,
                                math.max(0.0, _draggingTrimEnd! - 0.05),
                              )
                              .toDouble();
                          _draggingTrimStart = nextStart;
                          notifier.setTrackClipRange(
                            node.id,
                            startTime: nextStart,
                            recordUndo: false,
                          );
                        },
                        onHorizontalDragEnd: (_) {
                          _draggingTrimNodeId = null;
                          _draggingTrimStart = null;
                          _draggingTrimEnd = null;
                          notifier.commitGestureEdit();
                        },
                        onHorizontalDragCancel: () {
                          _draggingTrimNodeId = null;
                          _draggingTrimStart = null;
                          _draggingTrimEnd = null;
                          notifier.commitGestureEdit();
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
                        key: ValueKey('motion-clip-trim-out-${node.id}'),
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: (_) {
                          notifier.beginGestureEdit();
                          _draggingTrimNodeId = node.id;
                          _draggingTrimStart = clipStart;
                          _draggingTrimEnd = clipEnd;
                        },
                        onHorizontalDragUpdate: (details) {
                          if (_draggingTrimNodeId != node.id ||
                              _draggingTrimStart == null ||
                              _draggingTrimEnd == null) {
                            return;
                          }
                          final deltaSec =
                              (details.delta.dx / usableWidth) * duration;
                          final nextEnd = (_draggingTrimEnd! + deltaSec)
                              .clamp(
                                math.min(duration, _draggingTrimStart! + 0.05),
                                duration,
                              )
                              .toDouble();
                          _draggingTrimEnd = nextEnd;
                          notifier.setTrackClipRange(
                            node.id,
                            endTime: nextEnd,
                            recordUndo: false,
                          );
                        },
                        onHorizontalDragEnd: (_) {
                          _draggingTrimNodeId = null;
                          _draggingTrimStart = null;
                          _draggingTrimEnd = null;
                          notifier.commitGestureEdit();
                        },
                        onHorizontalDragCancel: () {
                          _draggingTrimNodeId = null;
                          _draggingTrimStart = null;
                          _draggingTrimEnd = null;
                          notifier.commitGestureEdit();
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
                isSelected: activeSelections.any(
                  (sel) =>
                      sel.nodeId == node.id &&
                      (sel.timeSeconds - keyframes[k].timeSeconds).abs() <=
                          0.04,
                ),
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
                  color: timeline.isRecording ? tokens.danger : tokens.accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _keyframeTouchesSubTrack(MotionKeyframe kf, _MotionSubTrackKind kind) {
    return switch (kind) {
      _MotionSubTrackKind.position => kf.dx.abs() > 1e-3 || kf.dy.abs() > 1e-3,
      _MotionSubTrackKind.scale =>
        (kf.scale - 1.0).abs() > 1e-3 || kf.scaleX != null || kf.scaleY != null,
      _MotionSubTrackKind.rotation =>
        kf.rotationDeg.abs() > 1e-3 ||
            kf.skewX.abs() > 1e-3 ||
            kf.skewY.abs() > 1e-3,
      _MotionSubTrackKind.opacity => (kf.opacity - 1.0).abs() > 1e-3,
      _MotionSubTrackKind.styleTrim => kf.hasStyleOrTrimOverrides,
    };
  }

  Widget _buildSubTrackLaneRow(
    BuildContext context, {
    required AppTokens tokens,
    required CanvasNode node,
    required _MotionSubTrackKind kind,
    required MotionTimelineState timeline,
    required MotionTimelineNotifier notifier,
    required double usableWidth,
    required double playheadRatio,
    required ValueChanged<double> onScrub,
  }) {
    final track = timeline.tracks[node.id];
    final keyframes = track?.keyframes ?? const <MotionKeyframe>[];
    final duration = timeline.durationSeconds;

    return SizedBox(
      height: _subRowHeight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => onScrub(d.localPosition.dx),
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            Positioned(
              left: AppSpacing.sm,
              right: AppSpacing.sm,
              child: Container(
                height: 1,
                color: tokens.panelBorder.withValues(alpha: 0.65),
              ),
            ),
            for (var k = 0; k < keyframes.length; k++)
              Positioned(
                left:
                    AppSpacing.sm +
                    ((keyframes[k].timeSeconds / math.max(0.1, duration)).clamp(
                          0.0,
                          1.0,
                        ) *
                        usableWidth) -
                    3.5,
                child: GestureDetector(
                  onTap: () => notifier.selectKeyframe(
                    node.id,
                    keyframes[k].timeSeconds,
                  ),
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: _keyframeTouchesSubTrack(keyframes[k], kind)
                          ? tokens.accent
                          : tokens.panelBorder,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            Positioned(
              left: AppSpacing.sm + playheadRatio * usableWidth,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: Container(
                  width: 1.5,
                  color: timeline.isRecording ? tokens.danger : tokens.accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAudioSidebarSection(
    BuildContext context, {
    required AppTokens tokens,
    required MotionTimelineState timeline,
    required MotionTimelineNotifier notifier,
    required double height,
  }) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
          right: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: ListView.builder(
        itemCount: timeline.audioTracks.length,
        itemBuilder: (context, idx) {
          final track = timeline.audioTracks[idx];
          return SizedBox(
            height: _audioRowHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.music,
                    size: 12,
                    color: track.muted ? tokens.textMuted : tokens.accent,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      track.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: track.muted ? tokens.textMuted : tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _tinyTrackIcon(
                    context,
                    tokens: tokens,
                    key: ValueKey('motion-audio-add-beat-${track.id}'),
                    tooltip: 'Add beat marker at playhead',
                    icon: LucideIcons.diamond,
                    active: track.beatMarkers.isNotEmpty,
                    onTap: () => notifier.addBeatMarker(
                      track.id,
                      timeline.playheadSeconds,
                    ),
                  ),
                  _tinyTrackIcon(
                    context,
                    tokens: tokens,
                    key: ValueKey('motion-audio-mute-${track.id}'),
                    tooltip: track.muted ? 'Unmute audio' : 'Mute audio',
                    icon: track.muted
                        ? LucideIcons.volumeX
                        : LucideIcons.volume2,
                    active: track.muted,
                    onTap: () => notifier.toggleAudioTrackMute(track.id),
                  ),
                  _tinyTrackIcon(
                    context,
                    tokens: tokens,
                    tooltip: 'Remove audio lane',
                    icon: LucideIcons.x,
                    active: false,
                    onTap: () => notifier.removeAudioTrack(track.id),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildAudioTrackSection(
    BuildContext context, {
    required AppTokens tokens,
    required MotionTimelineState timeline,
    required MotionTimelineNotifier notifier,
    required double usableWidth,
    required double playheadRatio,
    required ValueChanged<double> onScrub,
    required double height,
  }) {
    final duration = timeline.durationSeconds;
    return Container(
      key: const ValueKey('motion-audio-waveform-lane'),
      height: height,
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: ListView.builder(
        itemCount: timeline.audioTracks.length,
        itemBuilder: (context, idx) {
          final track = timeline.audioTracks[idx];
          final startRatio = (track.startTime / math.max(0.1, duration)).clamp(
            0.0,
            1.0,
          );
          final endRatio =
              ((track.startTime + track.durationSeconds) /
                      math.max(0.1, duration))
                  .clamp(startRatio, 1.0);
          final spanWidth = math.max(
            20.0,
            (endRatio - startRatio) * usableWidth,
          );

          return SizedBox(
            key: ValueKey('motion-audio-track-${track.id}'),
            height: _audioRowHeight,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => onScrub(d.localPosition.dx),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Positioned(
                    left: AppSpacing.sm + startRatio * usableWidth,
                    width: spanWidth,
                    top: 4,
                    bottom: 4,
                    child: Container(
                      decoration: BoxDecoration(
                        color: tokens.accentSoft.withValues(
                          alpha: track.muted ? 0.25 : 0.7,
                        ),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: track.muted
                              ? tokens.panelBorder
                              : tokens.accent.withValues(alpha: 0.65),
                          width: AppBorder.thin,
                        ),
                      ),
                      child: CustomPaint(
                        painter: _MotionAudioWaveformPainter(
                          samples: track.waveformSamples,
                          waveColor: track.muted
                              ? tokens.textMuted
                              : tokens.accent,
                        ),
                      ),
                    ),
                  ),
                  for (var b = 0; b < track.beatMarkers.length; b++)
                    Positioned(
                      key: ValueKey('motion-audio-beat-${track.id}-$b'),
                      left:
                          AppSpacing.sm +
                          ((track.beatMarkers[b] / math.max(0.1, duration))
                                  .clamp(0.0, 1.0) *
                              usableWidth) -
                          4,
                      top: 2,
                      bottom: 2,
                      child: Tooltip(
                        message:
                            'Beat ${track.beatMarkers[b].toStringAsFixed(2)}s · Tap to seek',
                        child: GestureDetector(
                          onTap: () => notifier.seekTo(track.beatMarkers[b]),
                          child: SizedBox(
                            width: 8,
                            child: Center(
                              child: Container(width: 2, color: tokens.warning),
                            ),
                          ),
                        ),
                      ),
                    ),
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
          );
        },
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
            '${keyframe.timeSeconds.toStringAsFixed(2)}s (${keyframe.easing.label}) · Drag to move · Shift+Click to multi-select',
        waitDuration: const Duration(milliseconds: 350),
        child: GestureDetector(
          key: ValueKey('motion-keyframe-$nodeId-$index'),
          onTap: () {
            widget.onSelectNode?.call(nodeId);
            final shiftPressed = HardwareKeyboard.instance.isShiftPressed;
            if (shiftPressed) {
              notifier.toggleKeyframeInSelection(nodeId, keyframe.timeSeconds);
            } else {
              notifier.selectKeyframe(nodeId, keyframe.timeSeconds);
            }
          },
          onHorizontalDragStart: (_) {
            notifier.beginGestureEdit();
            _draggingKfNodeId = nodeId;
            _draggingKfTime = keyframe.timeSeconds;
          },
          onHorizontalDragUpdate: (details) {
            if (_draggingKfNodeId != nodeId || _draggingKfTime == null) return;
            final deltaSec = (details.delta.dx / usableWidth) * duration;
            final nextTime = (_draggingKfTime! + deltaSec).clamp(0.0, duration);
            notifier.moveKeyframe(
              nodeId,
              _draggingKfTime!,
              nextTime,
              recordUndo: false,
            );
            _draggingKfTime = nextTime;
          },
          onHorizontalDragEnd: (_) {
            _draggingKfNodeId = null;
            _draggingKfTime = null;
            notifier.commitGestureEdit();
          },
          onHorizontalDragCancel: () {
            _draggingKfNodeId = null;
            _draggingKfTime = null;
            notifier.commitGestureEdit();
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
    Key? key,
    required AppTokens tokens,
    required String tooltip,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
  }) => Tooltip(
    message: tooltip,
    waitDuration: const Duration(milliseconds: 350),
    child: UiPressable(
      key: key,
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

class _MotionCurveGraphPainter extends CustomPainter {
  final MotionEasing easing;
  final MotionCubicBezier bezier;
  final MotionSpringParams spring;
  final bool showBezierHandles;
  final Color accentColor;
  final Color gridColor;
  final Color mutedColor;
  final double padX;
  final double padY;

  const _MotionCurveGraphPainter({
    required this.easing,
    required this.bezier,
    required this.spring,
    required this.showBezierHandles,
    required this.accentColor,
    required this.gridColor,
    required this.mutedColor,
    required this.padX,
    required this.padY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = math.max(1.0, size.width - padX * 2);
    final plotH = math.max(1.0, size.height - padY * 2);

    Offset toCanvas(double nx, double ny) =>
        Offset(padX + nx * plotW, padY + (1.0 - ny) * plotH);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    // 4x4 subtle coordinate grid
    for (var i = 0; i <= 4; i++) {
      final frac = i / 4.0;
      canvas.drawLine(toCanvas(frac, 0), toCanvas(frac, 1), gridPaint);
      canvas.drawLine(toCanvas(0, frac), toCanvas(1, frac), gridPaint);
    }

    // Diagonal linear reference line
    final refPaint = Paint()
      ..color = mutedColor.withValues(alpha: 0.35)
      ..strokeWidth = 1.0;
    canvas.drawLine(toCanvas(0, 0), toCanvas(1, 1), refPaint);

    // Cubic-bezier tangent arms
    if (showBezierHandles) {
      final armPaint = Paint()
        ..color = mutedColor.withValues(alpha: 0.7)
        ..strokeWidth = 1.25;
      canvas.drawLine(toCanvas(0, 0), toCanvas(bezier.x1, bezier.y1), armPaint);
      canvas.drawLine(toCanvas(1, 1), toCanvas(bezier.x2, bezier.y2), armPaint);
    }

    // Evaluated easing curve
    final curvePaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final path = Path();
    const segments = 64;
    for (var i = 0; i <= segments; i++) {
      final t = i / segments;
      final y = easing.evaluate(t, cubicBezier: bezier, springParams: spring);
      final pt = toCanvas(t, y);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    canvas.drawPath(path, curvePaint);
  }

  @override
  bool shouldRepaint(covariant _MotionCurveGraphPainter oldDelegate) =>
      oldDelegate.easing != easing ||
      oldDelegate.bezier != bezier ||
      oldDelegate.spring != spring ||
      oldDelegate.showBezierHandles != showBezierHandles ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.mutedColor != mutedColor;
}

class _MotionAudioWaveformPainter extends CustomPainter {
  final List<double> samples;
  final Color waveColor;

  const _MotionAudioWaveformPainter({
    required this.samples,
    required this.waveColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final effective = samples.isEmpty
        ? const <double>[0.2, 0.5, 0.8, 0.4, 0.65, 0.9, 0.35, 0.6]
        : samples;
    final paint = Paint()
      ..color = waveColor.withValues(alpha: 0.85)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final step = size.width / effective.length;
    final midY = size.height * 0.5;
    for (var i = 0; i < effective.length; i++) {
      final amp = effective[i].clamp(0.05, 1.0).toDouble();
      final x = (i + 0.5) * step;
      final halfH = amp * size.height * 0.42;
      canvas.drawLine(Offset(x, midY - halfH), Offset(x, midY + halfH), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MotionAudioWaveformPainter oldDelegate) =>
      oldDelegate.samples != samples || oldDelegate.waveColor != waveColor;
}
