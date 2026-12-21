import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/canvas/domain/motion_clip_exporter.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';

/// User-selected configuration returned by [MotionExportDialog].
@immutable
class MotionExportConfig {
  final MotionExportFormat format;
  final int fps;
  final MotionExportResolution resolution;
  final bool transparentBackground;

  const MotionExportConfig({
    this.format = MotionExportFormat.gif,
    this.fps = 15,
    this.resolution = MotionExportResolution.hd720,
    this.transparentBackground = false,
  });
}

/// Dialog for configuring and launching Motion Studio exports (GIF, PNG ZIP, JSON).
class MotionExportDialog extends StatefulWidget {
  final MotionTimelineState timeline;

  const MotionExportDialog({super.key, required this.timeline});

  static Future<MotionExportConfig?> show(
    BuildContext context, {
    required MotionTimelineState timeline,
  }) => showUiDialog<MotionExportConfig>(
    context: context,
    builder: (_) => MotionExportDialog(timeline: timeline),
  );

  @override
  State<MotionExportDialog> createState() => _MotionExportDialogState();
}

class _MotionExportDialogState extends State<MotionExportDialog> {
  MotionExportFormat _format = MotionExportFormat.gif;
  int _fps = 15;
  MotionExportResolution _resolution = MotionExportResolution.hd720;
  bool _transparentBackground = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final maxFrames = _format == MotionExportFormat.pngSequenceZip ? 180 : 120;
    final estimatedFrames = MotionClipExporter.computeSampleTimestamps(
      durationSeconds: widget.timeline.durationSeconds,
      fps: _fps,
      maxFrames: maxFrames,
    ).length;

    return UiDialog(
      semanticsLabel: 'Export Motion',
      constraints: const BoxConstraints(maxWidth: 420),
      builder: (dialogContext, style) => Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Export Motion', style: style.titleTextStyle),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              '${widget.timeline.durationSeconds.toStringAsFixed(1)}s timeline · ${widget.timeline.tracks.length} animated layer(s)',
              style: AppTypography.bodySmall(
                dialogContext,
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const UiSectionHeader(title: 'FORMAT'),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                for (final fmt in MotionExportFormat.values) ...[
                  Expanded(
                    child: UiButton(
                      key: ValueKey('motion-export-format-${fmt.name}'),
                      variant: _format == fmt
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      size: UiButtonSize.sm,
                      mainAxisSize: MainAxisSize.max,
                      onPressed: () => setState(() => _format = fmt),
                      child: Flexible(
                        child: Text(
                          switch (fmt) {
                            MotionExportFormat.gif => 'GIF',
                            MotionExportFormat.pngSequenceZip => 'PNG ZIP',
                            MotionExportFormat.jsonSpec => 'JSON',
                          },
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  if (fmt != MotionExportFormat.values.last)
                    const SizedBox(width: AppSpacing.xs),
                ],
              ],
            ),
            if (_format != MotionExportFormat.jsonSpec) ...[
              const SizedBox(height: AppSpacing.lg),
              Divider(height: 1, color: tokens.panelBorder),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const UiSectionHeader(title: 'FRAME RATE'),
                        const SizedBox(height: AppSpacing.xs),
                        UiSelect<int>(
                          value: _fps,
                          items: const {
                            '12 FPS': 12,
                            '15 FPS': 15,
                            '24 FPS': 24,
                            '30 FPS': 30,
                          },
                          onChanged: (value) {
                            if (value != null) setState(() => _fps = value);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const UiSectionHeader(title: 'RESOLUTION'),
                        const SizedBox(height: AppSpacing.xs),
                        UiSelect<MotionExportResolution>(
                          value: _resolution,
                          items: {
                            for (final res in MotionExportResolution.values)
                              res.label: res,
                          },
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _resolution = value);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_format == MotionExportFormat.pngSequenceZip) ...[
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Transparent background',
                        style: Theme.of(
                          dialogContext,
                        ).textTheme.labelMedium?.copyWith(color: tokens.text),
                      ),
                    ),
                    UiSwitch(
                      value: _transparentBackground,
                      semanticsLabel: 'Transparent background',
                      onChange: (value) =>
                          setState(() => _transparentBackground = value),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Text(
                'Renders $estimatedFrames frames at $_fps FPS (${_resolution.maxWidth}x${_resolution.maxHeight} max).',
                style: AppTypography.bodySmall(
                  dialogContext,
                  color: tokens.textMuted,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ] else ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                'Exports all tracks, keyframes, easing curves, and clip in/out timing as portable JSON.',
                style: AppTypography.bodySmall(
                  dialogContext,
                  color: tokens.textMuted,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                UiButton(
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.sm,
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.sm),
                UiButton(
                  key: const ValueKey('motion-export-confirm'),
                  variant: UiButtonVariant.primary,
                  size: UiButtonSize.sm,
                  prefix: const Icon(LucideIcons.download, size: 14),
                  onPressed: () => Navigator.of(dialogContext).pop(
                    MotionExportConfig(
                      format: _format,
                      fps: _fps,
                      resolution: _resolution,
                      transparentBackground: _transparentBackground,
                    ),
                  ),
                  child: Text('Export ${_format.extension.toUpperCase()}'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
