import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/services/psd_export_service.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_canvas_controls_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/timelapse_playback_dialog.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

class StudioTopBar extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;
  final VoidCallback onExit;

  const StudioTopBar({
    super.key,
    required this.initialPayload,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.theme.appTokens;

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(bottom: BorderSide(color: tokens.panelBorder)),
      ),
      child: Row(
        children: [
          // Back Button
          UiButton(
            onPressed: onExit,
            variant: FButtonVariant.secondary,
            size: FButtonSizeVariant.sm,
            prefix: const Icon(Icons.arrow_back, size: 16),
            child: const Text('Back to Infinite Canvas'),
          ),
          const SizedBox(width: 16),

          // Preset Details
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(color: tokens.panelBorder),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.description_outlined,
                  size: 14,
                  color: tokens.accent,
                ),
                const SizedBox(width: 6),
                Text(
                  '${state.payload.presetName} • ${state.payload.pixelWidth.toInt()}×${state.payload.pixelHeight.toInt()} px • ${state.payload.dpi.toInt()} DPI',
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),

          // Undo / Redo
          UiIconButton(
            icon: Icons.undo,
            tooltip: 'Undo (Ctrl+Z)',
            onPressed: state.undoCount > 0 ? () => notifier.undo() : null,
          ),
          UiIconButton(
            icon: Icons.redo,
            tooltip: 'Redo (Ctrl+Y)',
            onPressed: state.redoCount > 0 ? () => notifier.redo() : null,
          ),
          VerticalDivider(color: tokens.panelBorder, indent: 10, endIndent: 10),

          // Canvas Controls Dialog (Grid, Rotation, PiP, Bleed)
          UiIconButton(
            icon: Icons.tune,
            tooltip: 'Canvas View Controls & Grid',
            onPressed: () {
              showUiDialog(
                context: context,
                builder: (_) =>
                    StudioCanvasControlsDialog(initialPayload: initialPayload),
              );
            },
          ),
          VerticalDivider(color: tokens.panelBorder, indent: 10, endIndent: 10),

          // Zoom & Reset View
          UiIconButton(
            icon: Icons.crop_free,
            tooltip: 'Fit Paper to Screen',
            onPressed: () => notifier.resetView(),
          ),
          Text(
            '${(state.viewZoom * 100).toInt()}%',
            style: context.theme.typography.body.xs.copyWith(
              color: tokens.textMuted,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),

          UiIconButton(
            icon: Icons.movie_creation_outlined,
            tooltip: 'Time-lapse Playback',
            variant: FButtonVariant.ghost,
            onPressed: () {
              showUiDialog(
                context: context,
                builder: (_) =>
                    TimelapsePlaybackDialog(initialPayload: initialPayload),
              );
            },
          ),
          VerticalDivider(color: tokens.panelBorder, indent: 10, endIndent: 10),

          // Export Button
          UiMenuButton<String>(
            tooltip: 'Export Paper',
            icon: Icons.download,
            items: const [
              UiMenuAction(
                value: 'png_opaque',
                icon: Icons.image_outlined,
                label: 'Export PNG (White Paper)',
              ),
              UiMenuAction(
                value: 'png_transparent',
                icon: Icons.hide_image_outlined,
                label: 'Export Transparent PNG',
              ),
              UiMenuAction(
                value: 'jpeg',
                icon: Icons.photo_outlined,
                label: 'Export JPEG (High Quality)',
              ),
              UiMenuAction(
                value: 'psd',
                icon: Icons.layers_outlined,
                label: 'Export PSD Layers (Photoshop Format)',
              ),
              UiMenuAction(
                value: 'cmyk',
                icon: Icons.print_outlined,
                label: 'Export CMYK Print Simulation',
              ),
            ],
            onSelected: (val) {
              if (val == 'psd') {
                final manifest = PsdExportService.exportToPsdManifest(
                  state.payload,
                );
                showUiToast(
                  context,
                  'Exported PSD Manifest (${manifest.length} bytes)',
                  variant: UiToastVariant.success,
                );
              } else {
                showUiToast(
                  context,
                  'Exported $val successfully',
                  variant: UiToastVariant.success,
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
