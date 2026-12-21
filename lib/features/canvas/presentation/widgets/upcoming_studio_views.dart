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
import 'package:varian/features/canvas/domain/canva_template_catalog.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/presentation/widgets/canva_template_browser.dart';
import 'package:varian/features/canvas/state/motion_timeline_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

/// Bottom Figma Motion-style keyframe timeline strip anchored beneath the live canvas.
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
  Ticker? _ticker;
  Duration? _lastTickElapsed;
  int _presetIndex = 0;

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
      for (final node in widget.nodes.take(4)) {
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
    final tickStep = duration <= 4.0
        ? 1
        : duration <= 8.0
        ? 2
        : 3;

    return Container(
      key: const ValueKey('motion-timeline-dock-strip'),
      height: 164,
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Column(
        children: [
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
            ),
            child: Row(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      UiIconButton(
                        key: const ValueKey('motion-timeline-play-toggle'),
                        icon: timeline.isPlaying
                            ? LucideIcons.pause
                            : LucideIcons.play,
                        tooltip: timeline.isPlaying
                            ? 'Pause'
                            : 'Play motion preview',
                        size: UiButtonSize.sm,
                        selected: timeline.isPlaying,
                        onPressed: notifier.togglePlay,
                      ),
                      UiIconButton(
                        key: const ValueKey('motion-timeline-jump-start'),
                        icon: LucideIcons.skipBack,
                        tooltip: 'Jump to 0s',
                        size: UiButtonSize.sm,
                        onPressed: notifier.jumpToStart,
                      ),
                      UiIconButton(
                        key: const ValueKey('motion-timeline-loop-toggle'),
                        icon: LucideIcons.repeat,
                        tooltip: timeline.isLooping
                            ? 'Loop Playback ON'
                            : 'Loop Playback OFF',
                        size: UiButtonSize.sm,
                        selected: timeline.isLooping,
                        onPressed: notifier.toggleLoop,
                      ),
                      const SizedBox(width: AppSpacing.xxs),
                      // Auto-record keyframe toggle
                      UiPressable(
                        key: const ValueKey('motion-timeline-record-toggle'),
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        onTap: notifier.toggleRecord,
                        child: Container(
                          height: 26,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs + 2,
                          ),
                          decoration: BoxDecoration(
                            color: timeline.isRecording
                                ? tokens.danger.withValues(alpha: 0.16)
                                : tokens.panel,
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                            border: Border.all(
                              color: timeline.isRecording
                                  ? tokens.danger
                                  : tokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: timeline.isRecording
                                      ? tokens.danger
                                      : tokens.textMuted,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                timeline.isRecording ? 'REC' : 'Record',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: timeline.isRecording
                                          ? tokens.danger
                                          : tokens.text,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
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
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      UiPressable(
                        key: const ValueKey('motion-timeline-duration-chip'),
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        onTap: notifier.cycleDuration,
                        child: Container(
                          height: 24,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs + 1,
                          ),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: tokens.panel,
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                            border: Border.all(
                              color: tokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                          child: Text(
                            '${duration.round()}s',
                            style:
                                AppTypography.mono(
                                  context,
                                  fontSize: 10.5,
                                  color: tokens.textMuted,
                                  fontWeight: FontWeight.w600,
                                ).copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      // Record/stamp manual keyframe at playhead
                      UiPressable(
                        key: const ValueKey('motion-timeline-add-keyframe'),
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        onTap: primaryTarget == null
                            ? null
                            : () {
                                final existing = timeline
                                    .tracks[primaryTarget.id]
                                    ?.sampleAt(timeline.playheadSeconds);
                                notifier.upsertKeyframe(
                                  primaryTarget.id,
                                  (existing ?? MotionKeyframe.identity)
                                      .copyWith(
                                        timeSeconds: timeline.playheadSeconds,
                                      ),
                                );
                              },
                        child: Container(
                          height: 26,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs + 2,
                          ),
                          decoration: BoxDecoration(
                            color: primaryTarget == null
                                ? tokens.panel.withValues(alpha: 0.45)
                                : tokens.panel,
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                            border: Border.all(
                              color: tokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.plus,
                                size: 12,
                                color: primaryTarget == null
                                    ? tokens.textMuted
                                    : tokens.accent,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Keyframe',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: primaryTarget == null
                                          ? tokens.textMuted
                                          : tokens.text,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xxs),
                      // One-click preset cycler/applier
                      UiPressable(
                        key: const ValueKey('motion-timeline-preset-chip'),
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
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
                        child: Container(
                          height: 26,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs + 2,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.accentSoft,
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                            border: Border.all(
                              color: tokens.accent.withValues(alpha: 0.4),
                              width: AppBorder.thin,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.sparkles,
                                size: 12,
                                color: tokens.accent,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                currentPreset.label,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: tokens.text,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (widget.onExportGif != null) ...[
                        const SizedBox(width: AppSpacing.xxs),
                        UiPressable(
                          key: const ValueKey('motion-timeline-export-gif'),
                          borderRadius: BorderRadius.circular(
                            tokens.controlRadius,
                          ),
                          onTap: widget.isExporting ? null : widget.onExportGif,
                          child: Container(
                            height: 26,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.accent,
                              borderRadius: BorderRadius.circular(
                                tokens.controlRadius,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.film,
                                  size: 12,
                                  color: tokens.accentForeground,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  widget.isExporting
                                      ? 'Rendering...'
                                      : 'Export GIF',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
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
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (
                        var sec = 0;
                        sec <= duration.round();
                        sec += tickStep
                      )
                        Text(
                          '${sec}s',
                          style:
                              AppTypography.mono(
                                context,
                                fontSize: 10.5,
                                color: tokens.textMuted,
                              ).copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Row(
              children: [
                SizedBox(
                  width: 184,
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border(
                        right: BorderSide(
                          color: tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                    ),
                    child: trackedNodes.isEmpty
                        ? Center(
                            child: Text(
                              'No layers on canvas',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.xs,
                            ),
                            itemCount: trackedNodes.length,
                            itemBuilder: (context, index) {
                              final node = trackedNodes[index];
                              final selected = widget.selectedNodeIds.contains(
                                node.id,
                              );
                              final keyCount =
                                  timeline.tracks[node.id]?.keyframes.length ??
                                  0;
                              return UiPressable(
                                onTap: () => widget.onSelectNode?.call(node.id),
                                child: Container(
                                  height: 24,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.md,
                                  ),
                                  color: selected
                                      ? tokens.accentSoft
                                      : Colors.transparent,
                                  alignment: Alignment.centerLeft,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          node.name?.isNotEmpty == true
                                              ? node.name!
                                              : '${node.type.name} #${index + 1}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: selected
                                                    ? tokens.text
                                                    : tokens.textMuted,
                                                fontWeight: selected
                                                    ? FontWeight.w600
                                                    : FontWeight.w500,
                                              ),
                                        ),
                                      ),
                                      if (keyCount > 0)
                                        Text(
                                          '${keyCount}k',
                                          style: AppTypography.mono(
                                            context,
                                            fontSize: 10,
                                            color: tokens.accent,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, trackConstraints) {
                      final usableWidth = math.max(
                        1.0,
                        trackConstraints.maxWidth - (AppSpacing.sm * 2),
                      );
                      void scrubToLocal(double dx) {
                        final fraction = ((dx - AppSpacing.sm) / usableWidth)
                            .clamp(0.0, 1.0);
                        notifier.seekTo(fraction * duration);
                      }

                      final playheadRatio = duration > 0
                          ? (timeline.playheadSeconds / duration).clamp(
                              0.0,
                              1.0,
                            )
                          : 0.0;

                      return GestureDetector(
                        key: const ValueKey('motion-timeline-scrubber'),
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) => scrubToLocal(d.localPosition.dx),
                        onHorizontalDragUpdate: (d) =>
                            scrubToLocal(d.localPosition.dx),
                        child: Stack(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: AppSpacing.xs,
                              ),
                              child: trackedNodes.isEmpty
                                  ? Center(
                                      child: Text(
                                        'Select a node and tap Preset or Record to animate keyframes.',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: tokens.textMuted),
                                      ),
                                    )
                                  : ListView.builder(
                                      itemCount: trackedNodes.length,
                                      itemBuilder: (context, index) {
                                        final node = trackedNodes[index];
                                        final track = timeline.tracks[node.id];
                                        final keyframes =
                                            track?.keyframes ??
                                            const <MotionKeyframe>[];
                                        final startRatio = keyframes.isNotEmpty
                                            ? (keyframes.first.timeSeconds /
                                                      duration)
                                                  .clamp(0.0, 1.0)
                                            : 0.0;
                                        final endRatio = keyframes.length >= 2
                                            ? (keyframes.last.timeSeconds /
                                                      duration)
                                                  .clamp(startRatio, 1.0)
                                            : (keyframes.isNotEmpty
                                                  ? math.min(
                                                      1.0,
                                                      startRatio + 0.08,
                                                    )
                                                  : 0.0);
                                        return SizedBox(
                                          height: 24,
                                          child: Stack(
                                            alignment: Alignment.centerLeft,
                                            children: [
                                              Container(
                                                height: 10,
                                                decoration: BoxDecoration(
                                                  color: tokens.panel,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        AppRadius.pill,
                                                      ),
                                                ),
                                              ),
                                              if (keyframes.isNotEmpty)
                                                Positioned(
                                                  left:
                                                      startRatio * usableWidth,
                                                  width: math.max(
                                                    10.0,
                                                    (endRatio - startRatio) *
                                                        usableWidth,
                                                  ),
                                                  child: Container(
                                                    height: 10,
                                                    decoration: BoxDecoration(
                                                      color: tokens.accentSoft,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            AppRadius.pill,
                                                          ),
                                                      border: Border.all(
                                                        color: tokens.accent
                                                            .withValues(
                                                              alpha: 0.75,
                                                            ),
                                                        width: AppBorder.thin,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              for (
                                                var k = 0;
                                                k < keyframes.length;
                                                k++
                                              )
                                                Positioned(
                                                  left:
                                                      ((keyframes[k].timeSeconds /
                                                                  duration)
                                                              .clamp(0.0, 1.0) *
                                                          usableWidth) -
                                                      5,
                                                  child: GestureDetector(
                                                    key: ValueKey(
                                                      'motion-keyframe-${node.id}-$k',
                                                    ),
                                                    onTap: () =>
                                                        notifier.seekTo(
                                                          keyframes[k]
                                                              .timeSeconds,
                                                        ),
                                                    child: Transform.rotate(
                                                      angle: math.pi / 4,
                                                      child: Container(
                                                        width: 10,
                                                        height: 10,
                                                        decoration: BoxDecoration(
                                                          color: tokens.accent,
                                                          border: Border.all(
                                                            color: tokens
                                                                .panelElevated,
                                                            width: 1.5,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                            ),
                            // Playhead vertical scrub line
                            Positioned(
                              key: const ValueKey(
                                'motion-timeline-playhead-line',
                              ),
                              left: AppSpacing.sm + playheadRatio * usableWidth,
                              top: 0,
                              bottom: 0,
                              child: IgnorePointer(
                                child: Container(
                                  width: 2,
                                  color: timeline.isRecording
                                      ? tokens.danger
                                      : tokens.accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _DevRailTab { inspect, build, tokens }

/// Right-hand Figma Dev Mode inspector + Code-to-Canvas builder rail sitting beside the live canvas.
class DevInspectorRailPanel extends ConsumerStatefulWidget {
  final List<CanvasNode> nodes;
  final Set<String> selectedNodeIds;
  final double width;
  final void Function(
    WorkspaceDevFramework framework,
    DevUiBlueprint blueprint,
  )?
  onInsertBlueprint;
  final void Function(WorkspaceDevFramework framework, String code)?
  onRenderCodeToCanvas;
  final void Function(WorkspaceDevFramework framework, String code)?
  onExportCode;

  const DevInspectorRailPanel({
    super.key,
    required this.nodes,
    required this.selectedNodeIds,
    this.width = 280,
    this.onInsertBlueprint,
    this.onRenderCodeToCanvas,
    this.onExportCode,
  });

  @override
  ConsumerState<DevInspectorRailPanel> createState() =>
      _DevInspectorRailPanelState();
}

class _DevInspectorRailPanelState extends ConsumerState<DevInspectorRailPanel> {
  _DevRailTab _activeTab = _DevRailTab.inspect;
  late final TextEditingController _codeController;
  WorkspaceDevFramework? _lastSeededFramework;

  @override
  void initState() {
    super.initState();
    final initialFw = ref.read(workspaceDevFrameworkProvider);
    _lastSeededFramework = initialFw;
    _codeController = TextEditingController(
      text: DevFrameworkCodegen.starterSnippet(initialFw),
    );
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _syncSnippetForFramework(WorkspaceDevFramework framework) {
    if (_lastSeededFramework == framework) return;
    final prevStarter = _lastSeededFramework == null
        ? null
        : DevFrameworkCodegen.starterSnippet(_lastSeededFramework!);
    _lastSeededFramework = framework;
    if (prevStarter == null ||
        _codeController.text.trim().isEmpty ||
        _codeController.text == prevStarter) {
      _codeController.text = DevFrameworkCodegen.starterSnippet(framework);
    }
  }

  Widget _buildFrameworkChips(
    BuildContext context,
    AppTokens tokens,
    WorkspaceDevFramework activeFramework,
  ) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        for (final fw in WorkspaceDevFramework.values)
          UiPressable(
            key: ValueKey('dev-studio-framework-${fw.name}'),
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            onTap: () {
              ref.read(workspaceDevFrameworkProvider.notifier).state = fw;
              _syncSnippetForFramework(fw);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: activeFramework == fw
                    ? tokens.success.withValues(alpha: 0.14)
                    : tokens.panel,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: activeFramework == fw
                      ? tokens.success
                      : tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Text(
                fw.label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: activeFramework == fw ? tokens.success : tokens.text,
                  fontWeight: activeFramework == fw
                      ? FontWeight.w600
                      : FontWeight.w500,
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final framework = ref.watch(workspaceDevFrameworkProvider);
    ref.listen<WorkspaceDevFramework>(
      workspaceDevFrameworkProvider,
      (_, next) => _syncSnippetForFramework(next),
    );

    final selectedNodes = widget.nodes
        .where((node) => widget.selectedNodeIds.contains(node.id))
        .toList(growable: false);
    final inspectTarget = selectedNodes.isNotEmpty ? selectedNodes.first : null;
    final code = DevFrameworkCodegen.generateCode(
      framework,
      inspectTarget,
      allNodes: widget.nodes,
    );

    return Container(
      key: const ValueKey('dev-inspector-rail-panel'),
      width: widget.width,
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          left: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _DevTabButton(
                          key: const ValueKey('dev-inspector-tab-inspect'),
                          label: 'Inspect',
                          selected: _activeTab == _DevRailTab.inspect,
                          accent: tokens.success,
                          onTap: () =>
                              setState(() => _activeTab = _DevRailTab.inspect),
                        ),
                        const SizedBox(width: 4),
                        _DevTabButton(
                          key: const ValueKey('dev-inspector-tab-build'),
                          label: 'Build',
                          selected: _activeTab == _DevRailTab.build,
                          accent: tokens.success,
                          onTap: () =>
                              setState(() => _activeTab = _DevRailTab.build),
                        ),
                        const SizedBox(width: 4),
                        _DevTabButton(
                          key: const ValueKey('dev-inspector-tab-tokens'),
                          label: 'Tokens',
                          selected: _activeTab == _DevRailTab.tokens,
                          accent: tokens.success,
                          onTap: () =>
                              setState(() => _activeTab = _DevRailTab.tokens),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs + 1,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.success.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(
                      color: tokens.success.withValues(alpha: 0.45),
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Text(
                    'DEV',
                    style: AppTypography.mono(
                      context,
                      fontSize: 10,
                      color: tokens.success,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            thickness: AppBorder.thin,
            color: tokens.panelBorder,
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: switch (_activeTab) {
                _DevRailTab.tokens => _buildTokensSection(context, tokens),
                _DevRailTab.build => _buildComposerSection(
                  context,
                  tokens,
                  framework,
                ),
                _DevRailTab.inspect => _buildInspectSection(
                  context,
                  tokens,
                  framework,
                  inspectTarget,
                  code,
                ),
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInspectSection(
    BuildContext context,
    AppTokens tokens,
    WorkspaceDevFramework framework,
    CanvasNode? inspectTarget,
    String code,
  ) {
    final childCount = inspectTarget == null
        ? 0
        : widget.nodes.where((n) => n.parentId == inspectTarget.id).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                inspectTarget == null
                    ? 'PAGE OVERVIEW'
                    : (inspectTarget.name?.isNotEmpty == true
                          ? inspectTarget.name!
                          : inspectTarget.type.name.toUpperCase()),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.text,
                  fontWeight: FontWeight.w600,
                  letterSpacing: AppTypography.overlineTracking,
                ),
              ),
            ),
            UiBadge(framework.platformTarget),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        if (inspectTarget == null)
          Text(
            'Select any object or frame on the canvas to inspect layout metrics, tokens, and framework code.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          )
        else ...[
          _MetricRow(
            label: 'Size',
            value:
                '${inspectTarget.width.round()} × ${inspectTarget.height.round()}',
          ),
          _MetricRow(
            label: 'Position',
            value:
                'X ${inspectTarget.x.round()} · Y ${inspectTarget.y.round()}',
          ),
          _MetricRow(
            label: 'Opacity',
            value: '${(inspectTarget.opacity * 100).round()}%',
          ),
          _MetricRow(
            label: 'Rotation',
            value: '${(inspectTarget.rotation * 180 / math.pi).round()}°',
          ),
          if (childCount > 0)
            _MetricRow(label: 'Children', value: '$childCount'),
        ],
        const SizedBox(height: AppSpacing.md),
        Divider(
          height: 1,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: Text(
                framework.sampleFileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.mono(
                  context,
                  fontSize: 10.5,
                  color: tokens.textMuted,
                ),
              ),
            ),
            UiIconButton(
              key: const ValueKey('dev-inspector-copy-code'),
              icon: LucideIcons.copy,
              tooltip: 'Copy generated code',
              size: UiButtonSize.sm,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                showUiToast(context, '${framework.label} code copied');
              },
            ),
            if (widget.onExportCode != null)
              UiIconButton(
                key: const ValueKey('dev-inspector-export-code'),
                icon: LucideIcons.code,
                tooltip: 'Save ${framework.sampleFileName}',
                size: UiButtonSize.sm,
                onPressed: () => widget.onExportCode!(framework, code),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        _buildFrameworkChips(context, tokens, framework),
        const SizedBox(height: AppSpacing.sm),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: SelectableText(
            code,
            style: AppTypography.mono(
              context,
              fontSize: 11.2,
              color: tokens.text,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildComposerSection(
    BuildContext context,
    AppTokens tokens,
    WorkspaceDevFramework framework,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'TARGET FRAMEWORK',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontWeight: FontWeight.w600,
                  letterSpacing: AppTypography.overlineTracking,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Flexible(child: UiBadge(framework.platformTarget)),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        _buildFrameworkChips(context, tokens, framework),
        const SizedBox(height: AppSpacing.md),
        Text(
          'QUICK UI BLUEPRINTS',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: tokens.textMuted,
            fontWeight: FontWeight.w600,
            letterSpacing: AppTypography.overlineTracking,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final bp in DevUiBlueprint.values)
              UiPressable(
                key: ValueKey('dev-blueprint-${bp.name}'),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                onTap: widget.onInsertBlueprint == null
                    ? null
                    : () => widget.onInsertBlueprint!(framework, bp),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs + 1,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.panel,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.plus, size: 12, color: tokens.success),
                      const SizedBox(width: 4),
                      Text(
                        bp.label,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.text,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Divider(
          height: 1,
          thickness: AppBorder.thin,
          color: tokens.panelBorder,
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Text(
              'CODE TO CANVAS',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.textMuted,
                fontWeight: FontWeight.w600,
                letterSpacing: AppTypography.overlineTracking,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                framework.subtitle,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Container(
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: TextField(
            key: const ValueKey('dev-code-to-canvas-input'),
            controller: _codeController,
            minLines: 6,
            maxLines: 10,
            style: AppTypography.mono(
              context,
              fontSize: 11,
              color: tokens.text,
            ),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          width: double.infinity,
          child: UiButton(
            key: const ValueKey('dev-render-code-to-canvas'),
            size: UiButtonSize.sm,
            onPressed: widget.onRenderCodeToCanvas == null
                ? null
                : () => widget.onRenderCodeToCanvas!(
                    framework,
                    _codeController.text,
                  ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.sparkles,
                  size: 13,
                  color: tokens.accentForeground,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Generate ${framework.label} on Canvas',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTokensSection(BuildContext context, AppTokens tokens) {
    final cssTokens = DevFrameworkCodegen.generateCssTokens(tokens);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'THEME TOKENS',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.textMuted,
                fontWeight: FontWeight.w600,
                letterSpacing: AppTypography.overlineTracking,
              ),
            ),
            const Spacer(),
            UiIconButton(
              key: const ValueKey('dev-inspector-copy-tokens'),
              icon: LucideIcons.copy,
              tooltip: 'Copy CSS Tokens',
              size: UiButtonSize.sm,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: cssTokens));
                showUiToast(context, 'CSS tokens copied');
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        _MetricRow(
          label: 'Canvas',
          value:
              '#${tokens.canvas.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
        ),
        _MetricRow(
          label: 'Panel',
          value:
              '#${tokens.panel.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
        ),
        _MetricRow(
          label: 'Accent',
          value:
              '#${tokens.accent.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
        ),
        _MetricRow(
          label: 'Control Radius',
          value: '${tokens.controlRadius.round()}px',
        ),
        _MetricRow(
          label: 'Panel Radius',
          value: '${AppRadius.panel.round()}px',
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: SelectableText(
            cssTokens,
            style: AppTypography.mono(
              context,
              fontSize: 10.5,
              color: tokens.textMuted,
            ),
          ),
        ),
      ],
    );
  }
}

/// Bottom Canva & Decks format strip for inserting slide/banner/poster frames
/// and navigating, organizing, duplicating, and presenting slides on canvas.
class DecksFormatToolbarStrip extends ConsumerWidget {
  final List<CanvasNode> nodes;
  final Set<String> selectedNodeIds;
  final ValueChanged<WorkspaceDeckFormat> onInsertDeckFrame;
  final void Function(CanvaTemplateSpec spec, CanvaTemplatePalette palette)?
  onInsertCanvaTemplate;
  final ValueChanged<CanvasNode>? onFocusFrame;
  final VoidCallback? onDuplicateSelectedFrame;
  final VoidCallback? onTidyDeckFrames;
  final VoidCallback? onStartPresentation;

  const DecksFormatToolbarStrip({
    super.key,
    required this.nodes,
    required this.selectedNodeIds,
    required this.onInsertDeckFrame,
    this.onInsertCanvaTemplate,
    this.onFocusFrame,
    this.onDuplicateSelectedFrame,
    this.onTidyDeckFrames,
    this.onStartPresentation,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final activeFormat = ref.watch(workspaceDeckFormatProvider);
    final activeTemplate = ref.watch(workspaceDeckTemplateProvider);
    final activeTheme = ref.watch(workspaceDeckThemeProvider);
    final frames =
        nodes
            .where(
              (node) =>
                  node.type == NodeType.frame && node.payload is FramePayload,
            )
            .toList(growable: false)
          ..sort((a, b) {
            final cmpX = a.x.compareTo(b.x);
            return cmpX != 0 ? cmpX : a.y.compareTo(b.y);
          });

    final selectedFrameIdx = frames.indexWhere(
      (f) => selectedNodeIds.contains(f.id),
    );
    final currentSlideIdx = selectedFrameIdx >= 0 ? selectedFrameIdx : 0;

    return Container(
      key: const ValueKey('decks-format-dock-strip'),
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Row(
        children: [
          Text(
            'DECKS & PRINT',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: tokens.textMuted,
              fontWeight: FontWeight.w600,
              letterSpacing: AppTypography.overlineTracking,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // Canva-style Templates gallery button
                  UiPressable(
                    key: const ValueKey('decks-studio-templates-gallery-chip'),
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    onTap: () async {
                      final picked = await showCanvaTemplateBrowser(context);
                      if (picked != null) {
                        onInsertCanvaTemplate?.call(
                          picked.spec,
                          picked.palette,
                        );
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm + 2,
                        vertical: AppSpacing.xs + 1,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accentSoft,
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        border: Border.all(
                          color: tokens.accent.withValues(alpha: 0.35),
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.layoutTemplate,
                            size: 13,
                            color: tokens.accent,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Templates',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: tokens.accent,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  // Layout template cycler
                  UiPressable(
                    key: const ValueKey('decks-studio-template-chip'),
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    onTap: () {
                      const values = WorkspaceDeckTemplate.values;
                      final next =
                          values[(values.indexOf(activeTemplate) + 1) %
                              values.length];
                      ref.read(workspaceDeckTemplateProvider.notifier).state =
                          next;
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs + 1,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.panel,
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        border: Border.all(
                          color: tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.layoutGrid,
                            size: 13,
                            color: tokens.accent,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            activeTemplate.label,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: tokens.text,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  // Deck color theme cycler
                  UiPressable(
                    key: const ValueKey('decks-studio-theme-chip'),
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    onTap: () {
                      const values = WorkspaceDeckTheme.values;
                      final next =
                          values[(values.indexOf(activeTheme) + 1) %
                              values.length];
                      ref.read(workspaceDeckThemeProvider.notifier).state =
                          next;
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs + 1,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.panel,
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        border: Border.all(
                          color: tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              color: Color(activeTheme.backgroundArgb),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Color(activeTheme.accentArgb),
                                width: 2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            activeTheme.label,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: tokens.text,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    width: AppBorder.thin,
                    height: 20,
                    margin: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    color: tokens.panelBorder,
                  ),
                  for (final preset in WorkspaceDeckFormat.values) ...[
                    UiPressable(
                      key: ValueKey('decks-studio-format-${preset.name}'),
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      onTap: () {
                        ref.read(workspaceDeckFormatProvider.notifier).state =
                            preset;
                        onInsertDeckFrame(preset);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm + 2,
                          vertical: AppSpacing.xs + 1,
                        ),
                        decoration: BoxDecoration(
                          color: activeFormat == preset
                              ? tokens.accentSoft
                              : tokens.panel,
                          borderRadius: BorderRadius.circular(
                            tokens.controlRadius,
                          ),
                          border: Border.all(
                            color: activeFormat == preset
                                ? tokens.accent
                                : tokens.panelBorder,
                            width: AppBorder.thin,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.plus,
                              size: 13,
                              color: activeFormat == preset
                                  ? tokens.accent
                                  : tokens.textMuted,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              preset.label,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: tokens.text,
                                    fontWeight: activeFormat == preset
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  UiPressable(
                    key: const ValueKey('decks-studio-binder-chip'),
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    onTap: () {
                      ref
                          .read(activeToolProvider.notifier)
                          .setTool(CanvasTool.binder);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm + 2,
                        vertical: AppSpacing.xs + 1,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.panel,
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        border: Border.all(
                          color: tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.bookHeart,
                            size: 13,
                            color: const Color(0xFFCE77B7),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Binder',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: tokens.text,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  if (frames.isNotEmpty) ...[
                    Container(
                      width: AppBorder.thin,
                      height: 20,
                      margin: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                      ),
                      color: tokens.panelBorder,
                    ),
                    for (var i = 0; i < frames.length; i++) ...[
                      UiPressable(
                        key: ValueKey('decks-studio-slide-chip-$i'),
                        onTap: () => onFocusFrame?.call(frames[i]),
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: selectedNodeIds.contains(frames[i].id)
                                ? tokens.accentSoft
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(
                              tokens.controlRadius,
                            ),
                            border: Border.all(
                              color: selectedNodeIds.contains(frames[i].id)
                                  ? tokens.accent
                                  : tokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                          child: Text(
                            (frames[i].payload as FramePayload).name,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: tokens.text),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                    ],
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          if (frames.length >= 2) ...[
            UiIconButton(
              key: const ValueKey('decks-studio-prev-slide'),
              icon: LucideIcons.chevronLeft,
              tooltip: 'Previous Slide',
              size: UiButtonSize.sm,
              onPressed: currentSlideIdx > 0
                  ? () => onFocusFrame?.call(frames[currentSlideIdx - 1])
                  : null,
            ),
            UiIconButton(
              key: const ValueKey('decks-studio-next-slide'),
              icon: LucideIcons.chevronRight,
              tooltip: 'Next Slide',
              size: UiButtonSize.sm,
              onPressed: currentSlideIdx < frames.length - 1
                  ? () => onFocusFrame?.call(frames[currentSlideIdx + 1])
                  : null,
            ),
            const SizedBox(width: 2),
          ],
          if (frames.isNotEmpty && onDuplicateSelectedFrame != null) ...[
            UiIconButton(
              key: const ValueKey('decks-studio-duplicate-slide'),
              icon: LucideIcons.copy,
              tooltip: 'Duplicate Slide',
              size: UiButtonSize.sm,
              onPressed: onDuplicateSelectedFrame,
            ),
            const SizedBox(width: 2),
          ],
          if (frames.length >= 2 && onTidyDeckFrames != null) ...[
            UiIconButton(
              key: const ValueKey('decks-studio-tidy-deck'),
              icon: LucideIcons.layoutGrid,
              tooltip: 'Tidy Slides into Row',
              size: UiButtonSize.sm,
              onPressed: onTidyDeckFrames,
            ),
            const SizedBox(width: 2),
          ],
          UiBadge('${frames.length} slides'),
          if (frames.isNotEmpty && onStartPresentation != null) ...[
            const SizedBox(width: AppSpacing.xs),
            UiPressable(
              key: const ValueKey('decks-studio-present-button'),
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              onTap: onStartPresentation,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm + 2,
                  vertical: AppSpacing.xs + 1,
                ),
                decoration: BoxDecoration(
                  color: tokens.accent,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.play,
                      size: 13,
                      color: tokens.accentForeground,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Present',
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
}

class _DevTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _DevTabButton({
    super.key,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs + 2,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: selected ? tokens.panel : Colors.transparent,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          border: selected
              ? Border.all(color: accent.withValues(alpha: 0.4), width: 1)
              : null,
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: selected ? tokens.text : tokens.textMuted,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  final String label;
  final String value;

  const _MetricRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
          ),
          const Spacer(),
          Text(
            value,
            style: AppTypography.mono(
              context,
              fontSize: 11.5,
              color: tokens.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
