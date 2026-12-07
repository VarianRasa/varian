import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

/// Bottom Figma Motion-style timeline strip anchored beneath the live canvas.
class MotionTimelineDockStrip extends StatefulWidget {
  final List<CanvasNode> nodes;
  final Set<String> selectedNodeIds;
  final ValueChanged<String>? onSelectNode;

  const MotionTimelineDockStrip({
    super.key,
    required this.nodes,
    required this.selectedNodeIds,
    this.onSelectNode,
  });

  @override
  State<MotionTimelineDockStrip> createState() =>
      _MotionTimelineDockStripState();
}

class _MotionTimelineDockStripState extends State<MotionTimelineDockStrip> {
  bool _isPlaying = false;
  double _playheadSeconds = 0.0;
  static const double _maxDurationSeconds = 12.0;

  String _formattedTime(double seconds) {
    final totalMs = (seconds * 1000).round();
    final mins = (totalMs ~/ 60000).toString().padLeft(2, '0');
    final secs = ((totalMs % 60000) ~/ 1000).toString().padLeft(2, '0');
    final ms = (totalMs % 1000).toString().padLeft(3, '0');
    return '$mins:$secs.$ms ms';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final trackedNodes = widget.selectedNodeIds.isNotEmpty
        ? widget.nodes
              .where((node) => widget.selectedNodeIds.contains(node.id))
              .toList(growable: false)
        : widget.nodes.take(4).toList(growable: false);

    return Container(
      key: const ValueKey('motion-timeline-dock-strip'),
      height: 156,
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Column(
        children: [
          Container(
            height: 36,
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
                UiIconButton(
                  key: const ValueKey('motion-timeline-play-toggle'),
                  icon: _isPlaying ? LucideIcons.pause : LucideIcons.play,
                  tooltip: _isPlaying ? 'Pause' : 'Play motion preview',
                  size: UiButtonSize.sm,
                  selected: _isPlaying,
                  onPressed: () => setState(() => _isPlaying = !_isPlaying),
                ),
                UiIconButton(
                  icon: LucideIcons.skipBack,
                  tooltip: 'Jump to 0s',
                  size: UiButtonSize.sm,
                  onPressed: () => setState(() {
                    _isPlaying = false;
                    _playheadSeconds = 0.0;
                  }),
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  _formattedTime(_playheadSeconds),
                  style: AppTypography.mono(
                    context,
                    fontSize: 11.5,
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var sec = 0; sec <= 12; sec += 2)
                        Text(
                          '${sec}s',
                          style: AppTypography.mono(
                            context,
                            fontSize: 10.5,
                            color: tokens.textMuted,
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
                              );
                            },
                          ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) {
                      final box = context.findRenderObject() as RenderBox?;
                      if (box == null) return;
                      final trackWidth = box.size.width - 184;
                      if (trackWidth <= 0) return;
                      final fraction = (details.localPosition.dx / trackWidth)
                          .clamp(0.0, 1.0);
                      setState(() {
                        _playheadSeconds = fraction * _maxDurationSeconds;
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      child: trackedNodes.isEmpty
                          ? Center(
                              child: Text(
                                'Add shapes, frames, or text on Canvas to animate keyframes.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: tokens.textMuted),
                              ),
                            )
                          : ListView.builder(
                              itemCount: trackedNodes.length,
                              itemBuilder: (context, index) {
                                final startFactor = ((index % 3) * 0.08).clamp(
                                  0.0,
                                  0.4,
                                );
                                final barFactor = (0.35 + ((index % 4) * 0.12))
                                    .clamp(0.2, 0.85);
                                return SizedBox(
                                  height: 24,
                                  child: Center(
                                    child: Container(
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: tokens.panel,
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.pill,
                                        ),
                                      ),
                                      alignment: Alignment.centerLeft,
                                      child: FractionallySizedBox(
                                        widthFactor: (startFactor + barFactor)
                                            .clamp(0.1, 1.0),
                                        child: Container(
                                          margin: EdgeInsets.only(
                                            left: startFactor * 120,
                                          ),
                                          decoration: BoxDecoration(
                                            color: tokens.accentSoft,
                                            borderRadius: BorderRadius.circular(
                                              AppRadius.pill,
                                            ),
                                            border: Border.all(
                                              color: tokens.accent.withValues(
                                                alpha: 0.7,
                                              ),
                                              width: AppBorder.thin,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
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

/// Right-hand Figma Dev Mode inspector rail sitting beside the live canvas.
class DevInspectorRailPanel extends ConsumerStatefulWidget {
  final List<CanvasNode> nodes;
  final Set<String> selectedNodeIds;
  final double width;

  const DevInspectorRailPanel({
    super.key,
    required this.nodes,
    required this.selectedNodeIds,
    this.width = 280,
  });

  @override
  ConsumerState<DevInspectorRailPanel> createState() =>
      _DevInspectorRailPanelState();
}

class _DevInspectorRailPanelState extends ConsumerState<DevInspectorRailPanel> {
  bool _showTokensTab = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final framework = ref.watch(workspaceDevFrameworkProvider);
    final selectedNodes = widget.nodes
        .where((node) => widget.selectedNodeIds.contains(node.id))
        .toList(growable: false);
    final inspectTarget = selectedNodes.isNotEmpty ? selectedNodes.first : null;
    final code = _generateCode(framework, inspectTarget);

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
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                _DevTabButton(
                  label: 'Inspect',
                  selected: !_showTokensTab,
                  accent: tokens.success,
                  onTap: () => setState(() => _showTokensTab = false),
                ),
                const SizedBox(width: AppSpacing.xs),
                _DevTabButton(
                  label: 'Tokens',
                  selected: _showTokensTab,
                  accent: tokens.success,
                  onTap: () => setState(() => _showTokensTab = true),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs + 2,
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
                      fontSize: 10.5,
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
              child: _showTokensTab
                  ? _buildTokensSection(context, tokens)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          inspectTarget == null
                              ? 'PAGE OVERVIEW'
                              : (inspectTarget.name?.isNotEmpty == true
                                    ? inspectTarget.name!
                                    : inspectTarget.type.name.toUpperCase()),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: tokens.text,
                                fontWeight: FontWeight.w600,
                                letterSpacing: AppTypography.overlineTracking,
                              ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        if (inspectTarget == null)
                          Text(
                            'Select any object or frame on the canvas to inspect layout metrics and framework code.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tokens.textMuted),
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
                            value: '${inspectTarget.rotation.round()}°',
                          ),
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
                            Text(
                              'CODE SETTINGS',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: tokens.textMuted,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing:
                                        AppTypography.overlineTracking,
                                  ),
                            ),
                            const Spacer(),
                            UiIconButton(
                              icon: LucideIcons.copy,
                              tooltip: 'Copy generated code',
                              size: UiButtonSize.sm,
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: code));
                                showUiToast(context, 'Code copied');
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            for (final fw in WorkspaceDevFramework.values)
                              UiPressable(
                                key: ValueKey(
                                  'dev-studio-framework-${fw.name}',
                                ),
                                borderRadius: BorderRadius.circular(
                                  tokens.controlRadius,
                                ),
                                onTap: () =>
                                    ref
                                            .read(
                                              workspaceDevFrameworkProvider
                                                  .notifier,
                                            )
                                            .state =
                                        fw,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.sm,
                                    vertical: AppSpacing.xs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: framework == fw
                                        ? tokens.success.withValues(alpha: 0.14)
                                        : tokens.panel,
                                    borderRadius: BorderRadius.circular(
                                      tokens.controlRadius,
                                    ),
                                    border: Border.all(
                                      color: framework == fw
                                          ? tokens.success
                                          : tokens.panelBorder,
                                      width: AppBorder.thin,
                                    ),
                                  ),
                                  child: Text(
                                    fw.label,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: framework == fw
                                              ? tokens.success
                                              : tokens.text,
                                          fontWeight: framework == fw
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                        ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppSpacing.sm),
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
                          child: SelectableText(
                            code,
                            style: AppTypography.mono(
                              context,
                              fontSize: 11.5,
                              color: tokens.text,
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

  Widget _buildTokensSection(BuildContext context, AppTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'THEME TOKENS',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: tokens.textMuted,
            fontWeight: FontWeight.w600,
            letterSpacing: AppTypography.overlineTracking,
          ),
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
      ],
    );
  }

  static String _generateCode(
    WorkspaceDevFramework framework,
    CanvasNode? node,
  ) {
    final w = node?.width.round() ?? 320;
    final h = node?.height.round() ?? 180;
    final name = node?.type.name ?? 'Container';
    switch (framework) {
      case WorkspaceDevFramework.flutter:
        return '''Container(
  width: $w.0,
  height: $h.0,
  decoration: BoxDecoration(
    borderRadius: BorderRadius.circular(8),
  ),
  child: const Text('$name'),
)''';
      case WorkspaceDevFramework.react:
      case WorkspaceDevFramework.nextjs:
        return '''export function CanvasSelection() {
  return (
    <div style={{ width: $w, height: $h, borderRadius: 8 }}>
      {/* $name */}
    </div>
  );
}''';
      case WorkspaceDevFramework.htmlCss:
        return '''.canvas-selection {
  width: ${w}px;
  height: ${h}px;
  border-radius: 8px;
}''';
      case WorkspaceDevFramework.vue:
        return '''<template>
  <div class="canvas-selection" :style="{ width: '${w}px', height: '${h}px' }" />
</template>''';
    }
  }
}

/// Bottom Canva & Decks format strip for inserting slide/banner/poster frames
/// and navigating, organizing, duplicating, and presenting slides on canvas.
class DecksFormatToolbarStrip extends ConsumerWidget {
  final List<CanvasNode> nodes;
  final Set<String> selectedNodeIds;
  final ValueChanged<WorkspaceDeckFormat> onInsertDeckFrame;
  final ValueChanged<CanvasNode>? onFocusFrame;
  final VoidCallback? onDuplicateSelectedFrame;
  final VoidCallback? onTidyDeckFrames;
  final VoidCallback? onStartPresentation;

  const DecksFormatToolbarStrip({
    super.key,
    required this.nodes,
    required this.selectedNodeIds,
    required this.onInsertDeckFrame,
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
          horizontal: AppSpacing.sm + 2,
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
