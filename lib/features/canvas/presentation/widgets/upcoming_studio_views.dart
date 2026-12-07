import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/features/canvas/presentation/widgets/workspace_studio_switcher.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';

/// Adaptive workspace shell for upcoming studio modes ([WorkspaceStudioMode.motion],
/// [WorkspaceStudioMode.dev], and [WorkspaceStudioMode.decks]).
///
/// Replaces the full page canvas area cleanly when selected from the
/// [WorkspaceStudioSwitcher], styled consistently with [AppTokens] / shadcn.
class AdaptiveWorkspaceStudioView extends ConsumerWidget {
  final WorkspaceStudioMode mode;
  final List<CanvasNode> nodes;
  final Set<String> selectedNodeIds;
  final ValueChanged<WorkspaceStudioMode> onSelectMode;

  const AdaptiveWorkspaceStudioView({
    super.key,
    required this.mode,
    required this.nodes,
    required this.selectedNodeIds,
    required this.onSelectMode,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final selectedNodes = nodes
        .where((node) => selectedNodeIds.contains(node.id))
        .toList(growable: false);
    final compact = MediaQuery.sizeOf(context).width < AppBreakpoints.medium;

    return ColoredBox(
      key: ValueKey('workspace-studio-view-${mode.id}'),
      color: tokens.canvas,
      child: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Column(
              children: [
                _buildStudioHeader(context, tokens),
                Expanded(
                  child: switch (mode) {
                    WorkspaceStudioMode.motion => _MotionStudioBody(
                      nodes: nodes,
                      selectedNodes: selectedNodes,
                    ),
                    WorkspaceStudioMode.dev => _DevStudioBody(
                      nodes: nodes,
                      selectedNodes: selectedNodes,
                    ),
                    WorkspaceStudioMode.decks => _DecksStudioBody(
                      nodes: nodes,
                      selectedNodes: selectedNodes,
                    ),
                    _ => const SizedBox.shrink(),
                  },
                ),
                const SizedBox(height: 68),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: AppSpacing.md,
              child: Center(
                child: AppFloatingBar(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: AppSpacing.xxs,
                  ),
                  child: WorkspaceStudioSwitcher(
                    selectedMode: mode,
                    compact: compact,
                    onSelected: onSelectMode,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStudioHeader(BuildContext context, AppTokens tokens) {
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Row(
        children: [
          UiButton(
            key: ValueKey('studio-back-to-canvas-${mode.id}'),
            variant: UiButtonVariant.secondary,
            size: UiButtonSize.sm,
            prefix: const Icon(LucideIcons.chevronLeft, size: 15),
            onPressed: () => onSelectMode(WorkspaceStudioMode.canvas),
            child: const Text('Canvas'),
          ),
          const SizedBox(width: AppSpacing.md),
          Icon(mode.icon, size: 16, color: tokens.accent),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mode.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  mode.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                ),
              ],
            ),
          ),
          UiBadge('${nodes.length} canvas nodes'),
        ],
      ),
    );
  }
}

class _MotionStudioBody extends StatelessWidget {
  final List<CanvasNode> nodes;
  final List<CanvasNode> selectedNodes;

  const _MotionStudioBody({required this.nodes, required this.selectedNodes});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final trackedNodes = selectedNodes.isNotEmpty
        ? selectedNodes
        : nodes.take(6).toList(growable: false);

    return Column(
      children: [
        Expanded(
          child: Center(
            child: Container(
              margin: const EdgeInsets.all(AppSpacing.lg),
              constraints: const BoxConstraints(maxWidth: 720, maxHeight: 420),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(AppRadius.panel),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.film, size: 32, color: tokens.accent),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Motion & Video Stage',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Animate canvas nodes across keyframes, record walkthroughs, and export motion video.',
                      textAlign: TextAlign.center,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      alignment: WrapAlignment.center,
                      children: const [
                        UiBadge('60 FPS Stage'),
                        UiBadge('Keyframe Easing'),
                        UiBadge('Canvas Recording'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Container(
          height: 132,
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            border: Border(
              top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    LucideIcons.slidersHorizontal,
                    size: 14,
                    color: tokens.textMuted,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'TIMELINE TRACKS (${trackedNodes.length})',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontWeight: FontWeight.w600,
                      letterSpacing: AppTypography.overlineTracking,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '00:00.00 / 00:05.00',
                    style: AppTypography.mono(
                      context,
                      fontSize: 11.5,
                      color: tokens.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: trackedNodes.isEmpty
                    ? Center(
                        child: Text(
                          'Add shapes, frames, or text on Canvas to animate them here.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: tokens.textMuted),
                        ),
                      )
                    : ListView.separated(
                        itemCount: trackedNodes.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.xxs),
                        itemBuilder: (context, index) {
                          final item = trackedNodes[index];
                          return Row(
                            children: [
                              SizedBox(
                                width: 148,
                                child: Text(
                                  item.name?.isNotEmpty == true
                                      ? item.name!
                                      : '${item.type.name} #${index + 1}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(color: tokens.text),
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: tokens.panel,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.pill,
                                    ),
                                  ),
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: 0.45 + ((index % 3) * 0.15),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: tokens.accentSoft,
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.pill,
                                        ),
                                        border: Border.all(
                                          color: tokens.accent,
                                          width: AppBorder.thin,
                                        ),
                                      ),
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
        ),
      ],
    );
  }
}

class _DevStudioBody extends ConsumerWidget {
  final List<CanvasNode> nodes;
  final List<CanvasNode> selectedNodes;

  const _DevStudioBody({required this.nodes, required this.selectedNodes});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final framework = ref.watch(workspaceDevFrameworkProvider);
    final inspectTarget = selectedNodes.isNotEmpty
        ? selectedNodes.first
        : (nodes.isNotEmpty ? nodes.first : null);

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final fw in WorkspaceDevFramework.values)
                UiPressable(
                  key: ValueKey('dev-studio-framework-${fw.name}'),
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  onTap: () =>
                      ref.read(workspaceDevFrameworkProvider.notifier).state =
                          fw,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: framework == fw
                          ? tokens.accentSoft
                          : tokens.panelElevated,
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(
                        color: framework == fw
                            ? tokens.accent
                            : tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                    child: Text(
                      '${fw.label} · ${fw.subtitle}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: framework == fw ? tokens.accent : tokens.text,
                        fontWeight: framework == fw
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: tokens.panelElevated,
                      borderRadius: BorderRadius.circular(AppRadius.panel),
                      border: Border.all(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              LucideIcons.code,
                              size: 15,
                              color: tokens.accent,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              framework.sampleFileName,
                              style: AppTypography.mono(
                                context,
                                fontSize: 12,
                                color: tokens.text,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            UiBadge(framework.label),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Expanded(
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(AppSpacing.md),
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
                            child: SingleChildScrollView(
                              child: SelectableText(
                                _generatePreviewSnippet(
                                  framework,
                                  inspectTarget,
                                ),
                                style: AppTypography.mono(
                                  context,
                                  fontSize: 12,
                                  color: tokens.text,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: tokens.panelElevated,
                      borderRadius: BorderRadius.circular(AppRadius.panel),
                      border: Border.all(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'LAYOUT & TOKENS',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: tokens.textMuted,
                                fontWeight: FontWeight.w600,
                                letterSpacing: AppTypography.overlineTracking,
                              ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        if (inspectTarget == null)
                          Text(
                            'Select or create an element on Canvas to inspect dimensions, spacing, and generated framework code.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tokens.textMuted),
                          )
                        else ...[
                          _TokenRow(
                            label: 'Type',
                            value: inspectTarget.type.name,
                          ),
                          _TokenRow(
                            label: 'Size',
                            value:
                                '${inspectTarget.width.round()} × ${inspectTarget.height.round()} px',
                          ),
                          _TokenRow(
                            label: 'Position',
                            value:
                                'X: ${inspectTarget.x.round()}  Y: ${inspectTarget.y.round()}',
                          ),
                          _TokenRow(
                            label: 'Opacity',
                            value: '${(inspectTarget.opacity * 100).round()}%',
                          ),
                          _TokenRow(
                            label: 'Rotation',
                            value: '${inspectTarget.rotation.round()}°',
                          ),
                        ],
                      ],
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

  static String _generatePreviewSnippet(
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
      {/* Synced from canvas $name */}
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

class _DecksStudioBody extends ConsumerWidget {
  final List<CanvasNode> nodes;
  final List<CanvasNode> selectedNodes;

  const _DecksStudioBody({required this.nodes, required this.selectedNodes});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final format = ref.watch(workspaceDeckFormatProvider);

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final preset in WorkspaceDeckFormat.values)
                UiPressable(
                  key: ValueKey('decks-studio-format-${preset.name}'),
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  onTap: () =>
                      ref.read(workspaceDeckFormatProvider.notifier).state =
                          preset,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: format == preset
                          ? tokens.accentSoft
                          : tokens.panelElevated,
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(
                        color: format == preset
                            ? tokens.accent
                            : tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                    child: Text(
                      '${preset.label} · ${preset.dimensions}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: format == preset ? tokens.accent : tokens.text,
                        fontWeight: format == preset
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: format.widthPx / format.heightPx,
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: tokens.panelElevated,
                    borderRadius: BorderRadius.circular(AppRadius.panel),
                    border: Border.all(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                    boxShadow: AppShadows.dock(
                      tokens,
                      dark: Theme.of(context).brightness == Brightness.dark,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(LucideIcons.layers, size: 32, color: tokens.accent),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        format.label,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: tokens.text,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        '${format.dimensions} · Ready for slides, banners & social layouts',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TokenRow extends StatelessWidget {
  final String label;
  final String value;

  const _TokenRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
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
