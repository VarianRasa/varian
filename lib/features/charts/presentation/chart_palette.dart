import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_wind_drag_preview.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'chart_theme_colors.dart';

class ChartPalette extends ConsumerWidget {
  final VoidCallback? onClose;

  const ChartPalette({this.onClose, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final selected = ref.watch(activeChartTypeProvider);
    return ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: AppCanvasPaletteSize.chartFlyoutMaxWidth,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(child: UiSectionHeader(title: 'CHART TYPES')),
                Text(
                  '${ChartType.values.length} types',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Drag a chart to the canvas or tap to select it.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
            const SizedBox(height: AppSpacing.md),
            LayoutBuilder(
              builder: (context, constraints) {
                const tileWidth = AppCanvasPaletteSize.chartTileWidth;
                const tileSpacing = AppSpacing.sm;
                final columnCount =
                    ((constraints.maxWidth + tileSpacing) /
                            (tileWidth + tileSpacing))
                        .floor()
                        .clamp(1, 3)
                        .toInt();
                final responsiveTileWidth = math.min(
                  tileWidth,
                  (constraints.maxWidth - tileSpacing * (columnCount - 1)) /
                      columnCount,
                );

                return Wrap(
                  alignment: WrapAlignment.center,
                  spacing: tileSpacing,
                  runSpacing: tileSpacing,
                  children: [
                    for (final chartType in ChartType.values)
                      _ChartTypeTile(
                        chartType: chartType,
                        selected: chartType == selected,
                        width: responsiveTileWidth,
                        onPressed: () {
                          ref.read(activeChartTypeProvider.notifier).state =
                              chartType;
                          ref
                              .read(activeToolProvider.notifier)
                              .setTool(CanvasTool.chart);
                          onClose?.call();
                        },
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartTypeTile extends StatelessWidget {
  final ChartType chartType;
  final bool selected;
  final double width;
  final VoidCallback onPressed;

  const _ChartTypeTile({
    required this.chartType,
    required this.selected,
    required this.width,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final button = UiFollowerSafeTooltip(
      message: chartTypeLabel(chartType),
      child: Semantics(
        button: true,
        container: true,
        selected: selected,
        focusable: true,
        excludeSemantics: true,
        label: chartTypeLabel(chartType),
        hint: 'Drag to canvas or tap to select',
        onTap: onPressed,
        child: UiPressable(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppControlSize.minimumHitTarget + AppSpacing.lg,
            ),
            child: SizedBox(
              width: width,
              child: UiSurface(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: AppSpacing.sm,
                ),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                color: selected
                    ? Color.alphaBlend(
                        tokens.accent.withValues(alpha: 0.12),
                        tokens.panelElevated,
                      )
                    : tokens.panelElevated,
                borderColor: selected ? tokens.accent : tokens.panelBorder,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      chartTypeIcon(chartType),
                      size: AppIconSize.large,
                      color: selected ? tokens.accent : tokens.textMuted,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      chartTypeLabel(chartType),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: selected ? tokens.text : tokens.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return Draggable<ChartType>(
      data: chartType,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      maxSimultaneousDrags: 1,
      feedback: CanvasWindDragPreview(
        offset: const Offset(-46, -24),
        child: Container(
          width: 92,
          height: 68,
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: tokens.accent.withValues(alpha: 0.72),
              width: 1.2,
            ),
            boxShadow: AppShadows.dock(
              tokens,
              dark: Theme.of(context).brightness == Brightness.dark,
            ),
          ),
          child: Center(
            child: Icon(
              chartTypeIcon(chartType),
              size: AppControlSize.extraSmall,
              color: tokens.accent,
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.45, child: button),
      child: button,
    );
  }
}
