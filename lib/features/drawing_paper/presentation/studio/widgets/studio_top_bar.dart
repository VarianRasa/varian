import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mix/mix.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/motion_timeline_provider.dart';
import 'package:varian/features/drawing_paper/domain/services/color_harmony_service.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_studio_bridge_service.dart';
import 'package:varian/features/drawing_paper/domain/services/psd_export_service.dart';
import 'package:varian/features/export/data/export_file_saver.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/brush_studio_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/community_artwork_gallery.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/publish_artwork_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_canvas_controls_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_filter_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_quick_menu_overlay.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/timelapse_playback_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_color_panel.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_layer_panel.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

class StudioTopBar extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;
  final VoidCallback onExit;
  final VoidCallback? onFlushDraft;

  const StudioTopBar({
    super.key,
    required this.initialPayload,
    required this.onExit,
    this.onFlushDraft,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.appTokens;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < AppBreakpoints.medium;
        final backButton = UiButton(
          onPressed: onExit,
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          prefix: const Icon(shadcn.LucideIcons.chevronLeft, size: 16),
          child: const Text(
            'Back to Infinite Canvas',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
        final presetDetails = UiSurface(
          color: tokens.panelElevated,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            children: [
              Icon(shadcn.LucideIcons.fileText, size: 14, color: tokens.accent),
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              Flexible(
                child: Tooltip(
                  message:
                      '${state.payload.presetName} • ${state.payload.pixelWidth.toInt()}×${state.payload.pixelHeight.toInt()} px • ${state.payload.dpi.toInt()} DPI',
                  child: Text(
                    '${state.payload.presetName} • ${state.payload.pixelWidth.toInt()}×${state.payload.pixelHeight.toInt()} px • ${state.payload.dpi.toInt()} DPI',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall!.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
        final actionBar = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (compact) ...[
              UiMenuButton<_StudioCompactPanel>(
                tooltip: 'Open studio panels',
                icon: shadcn.LucideIcons.layoutGrid,
                items: const [
                  UiMenuAction(
                    value: _StudioCompactPanel.colors,
                    icon: shadcn.LucideIcons.paintbrush,
                    label: 'Color studio',
                  ),
                  UiMenuAction(
                    value: _StudioCompactPanel.layers,
                    icon: shadcn.LucideIcons.layers,
                    label: 'Layers',
                  ),
                ],
                onSelected: (panel) {
                  showUiDialog<void>(
                    context: context,
                    builder: (_) => _StudioCompactPanelDialog(
                      initialPayload: initialPayload,
                      panel: panel,
                    ),
                  );
                },
              ),
              VerticalDivider(
                color: tokens.panelBorder,
                thickness: AppBorder.thin,
                indent: AppSpacing.sm + AppSpacing.xxs,
                endIndent: AppSpacing.sm + AppSpacing.xxs,
              ),
            ],
            // Undo / Redo
            UiIconButton(
              icon: shadcn.LucideIcons.undo,
              tooltip: 'Undo (Ctrl+Z)',
              onPressed: state.undoCount > 0 ? () => notifier.undo() : null,
            ),
            UiIconButton(
              icon: shadcn.LucideIcons.redo,
              tooltip: 'Redo (Ctrl+Y)',
              onPressed: state.redoCount > 0 ? () => notifier.redo() : null,
            ),
            VerticalDivider(
              color: tokens.panelBorder,
              thickness: AppBorder.thin,
              indent: AppSpacing.sm + AppSpacing.xxs,
              endIndent: AppSpacing.sm + AppSpacing.xxs,
            ),

            // Canvas Controls Dialog (Grid, Rotation, PiP, Bleed)
            UiIconButton(
              icon: shadcn.LucideIcons.slidersHorizontal,
              tooltip: 'Canvas View Controls & Grid',
              onPressed: () {
                showUiDialog(
                  context: context,
                  builder: (_) => StudioCanvasControlsDialog(
                    initialPayload: initialPayload,
                  ),
                );
              },
            ),
            VerticalDivider(
              color: tokens.panelBorder,
              thickness: AppBorder.thin,
              indent: AppSpacing.sm + AppSpacing.xxs,
              endIndent: AppSpacing.sm + AppSpacing.xxs,
            ),

            // Zoom & Reset View
            UiIconButton(
              icon: shadcn.LucideIcons.scan,
              tooltip: 'Fit Paper to Screen',
              onPressed: () => notifier.resetView(),
            ),
            Text(
              '${(state.viewZoom * 100).toInt()}%',
              style: AppTypography.mono(
                context,
                fontSize: AppTypography.metadataSize,
                color: tokens.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),

            UiIconButton(
              key: const ValueKey('studio-flip-horizontal-btn'),
              icon: shadcn.LucideIcons.flipHorizontal2,
              tooltip: state.canvasFlippedH
                  ? 'Reset Canvas Flip (M)'
                  : 'Flip Canvas Horizontally (M)',
              variant: state.canvasFlippedH
                  ? UiButtonVariant.primary
                  : UiButtonVariant.ghost,
              onPressed: notifier.toggleCanvasFlipH,
            ),
            UiIconButton(
              key: const ValueKey('studio-filters-btn'),
              icon: shadcn.LucideIcons.slidersHorizontal,
              tooltip: 'Filters & Liquify',
              variant: UiButtonVariant.ghost,
              onPressed: () => showStudioFilterDialog(
                context,
                initialPayload: initialPayload,
              ),
            ),
            UiIconButton(
              key: const ValueKey('studio-quickmenu-btn'),
              icon: shadcn.LucideIcons.compass,
              tooltip: 'QuickMenu (Q)',
              variant: UiButtonVariant.ghost,
              onPressed: () => showStudioQuickMenu(
                context,
                actions: [
                  QuickMenuAction(
                    label: 'Value',
                    icon: shadcn.LucideIcons.contrast,
                    active: state.valueCheckEnabled,
                    onSelect: notifier.toggleValueCheck,
                  ),
                  QuickMenuAction(
                    label: 'Flip H',
                    icon: shadcn.LucideIcons.flipHorizontal2,
                    active: state.canvasFlippedH,
                    onSelect: notifier.toggleCanvasFlipH,
                  ),
                  QuickMenuAction(
                    label: 'Swap',
                    icon: shadcn.LucideIcons.arrowLeftRight,
                    onSelect: notifier.swapColors,
                  ),
                  QuickMenuAction(
                    label: 'Undo',
                    icon: shadcn.LucideIcons.undo,
                    onSelect: notifier.undo,
                  ),
                  QuickMenuAction(
                    label: 'Redo',
                    icon: shadcn.LucideIcons.redo,
                    onSelect: notifier.redo,
                  ),
                  QuickMenuAction(
                    label: 'Brushes',
                    icon: shadcn.LucideIcons.brush,
                    onSelect: () => showBrushStudioDialog(
                      context,
                      initialPayload: initialPayload,
                    ),
                  ),
                  QuickMenuAction(
                    label: 'Filters',
                    icon: shadcn.LucideIcons.slidersHorizontal,
                    onSelect: () => showStudioFilterDialog(
                      context,
                      initialPayload: initialPayload,
                    ),
                  ),
                  QuickMenuAction(
                    label: 'Publish',
                    icon: shadcn.LucideIcons.globe,
                    onSelect: () => showPublishArtworkDialog(
                      context,
                      initialPayload: initialPayload,
                    ),
                  ),
                ],
              ),
            ),
            UiIconButton(
              key: const ValueKey('studio-animation-assist-toggle'),
              icon: shadcn.LucideIcons.film,
              tooltip: state.animationAssistEnabled
                  ? 'Disable Animation Assist'
                  : 'Animation Assist & Onion Skinning',
              variant: state.animationAssistEnabled
                  ? UiButtonVariant.primary
                  : UiButtonVariant.ghost,
              onPressed: notifier.toggleAnimationAssist,
            ),
            UiIconButton(
              icon: shadcn.LucideIcons.video,
              tooltip: 'Time-lapse Playback',
              variant: UiButtonVariant.ghost,
              onPressed: () {
                showUiDialog(
                  context: context,
                  builder: (_) =>
                      TimelapsePlaybackDialog(initialPayload: initialPayload),
                );
              },
            ),
            UiIconButton(
              key: const ValueKey('studio-community-gallery-btn'),
              icon: shadcn.LucideIcons.layoutGrid,
              tooltip: 'Community Artwork Gallery',
              variant: UiButtonVariant.ghost,
              onPressed: () => showCommunityArtworkGallery(context),
            ),
            UiButton(
              key: const ValueKey('studio-publish-artwork-btn'),
              size: UiButtonSize.sm,
              variant: UiButtonVariant.outline,
              prefix: const Icon(shadcn.LucideIcons.globe, size: 14),
              onPressed: () => showPublishArtworkDialog(
                context,
                initialPayload: initialPayload,
              ),
              child: const Text('Publish'),
            ),
            VerticalDivider(
              color: tokens.panelBorder,
              thickness: AppBorder.thin,
              indent: AppSpacing.sm + AppSpacing.xxs,
              endIndent: AppSpacing.sm + AppSpacing.xxs,
            ),

            // Cross-Studio Bridges Menu
            UiMenuButton<String>(
              key: const ValueKey('studio-bridges-menu-btn'),
              tooltip: 'Send to Studio',
              icon: shadcn.LucideIcons.share2,
              items: const [
                UiMenuAction(
                  value: 'vectorize_canvas',
                  icon: shadcn.LucideIcons.spline,
                  label: 'Vectorize to Canvas',
                ),
                UiMenuAction(
                  value: 'send_decks_assets',
                  icon: shadcn.LucideIcons.layoutTemplate,
                  label: 'Send to Decks / Assets',
                ),
                UiMenuAction(
                  value: 'send_motion',
                  icon: shadcn.LucideIcons.clapperboard,
                  label: 'Send to Motion',
                ),
              ],
              onSelected: (action) async {
                final nodesNotifier = ref.read(documentNodesProvider.notifier);
                try {
                  if (action == 'vectorize_canvas') {
                    final nodes =
                        DrawingStudioBridgeService.vectorizeStrokesToCanvasNodes(
                          payload: state.payload,
                          nodesNotifier: nodesNotifier,
                        );
                    onFlushDraft?.call();
                    if (!context.mounted) return;
                    showUiToast(
                      context,
                      nodes.isEmpty
                          ? 'No visible strokes to vectorize.'
                          : 'Vectorized ${nodes.length} stroke(s) to Canvas.',
                      variant: nodes.isEmpty
                          ? UiToastVariant.info
                          : UiToastVariant.success,
                    );
                    return;
                  }
                  if (action == 'send_decks_assets') {
                    final result =
                        await DrawingStudioBridgeService.exportArtboardAsCanvasImageNode(
                          payload: state.payload,
                          transparentBackground: true,
                          nodesNotifier: nodesNotifier,
                        );
                    onFlushDraft?.call();
                    if (!context.mounted) return;
                    if (result == null) {
                      showUiToast(
                        context,
                        'Could not render transparent artboard.',
                        variant: UiToastVariant.error,
                      );
                      return;
                    }
                    showUiToast(
                      context,
                      'Sent artboard to Decks / Assets (${result.pixelWidth}×${result.pixelHeight}).',
                      variant: UiToastVariant.success,
                    );
                    return;
                  }
                  if (action == 'send_motion') {
                    final result =
                        await DrawingStudioBridgeService.exportAnimationToMotionTimeline(
                          payload: state.payload,
                          animationFps: state.animationFps,
                          nodesNotifier: nodesNotifier,
                          motionNotifier: ref.read(
                            motionTimelineProvider.notifier,
                          ),
                          currentMotionState: ref.read(motionTimelineProvider),
                        );
                    onFlushDraft?.call();
                    if (!context.mounted) return;
                    showUiToast(
                      context,
                      result.isEmpty
                          ? 'No drawable frames available for Motion Studio.'
                          : 'Sent ${result.frameNodes.length} cel frame(s) to Motion Studio (${result.fps}fps).',
                      variant: result.isEmpty
                          ? UiToastVariant.info
                          : UiToastVariant.success,
                    );
                  }
                } catch (error) {
                  if (!context.mounted) return;
                  showUiToast(
                    context,
                    'Cross-studio export failed: $error',
                    variant: UiToastVariant.error,
                  );
                }
              },
            ),

            // Export Button
            UiMenuButton<String>(
              tooltip: 'Export Paper',
              icon: shadcn.LucideIcons.arrowDownToLine,
              items: const [
                UiMenuAction(
                  value: 'png_opaque',
                  icon: shadcn.LucideIcons.image,
                  label: 'Export PNG (White Paper)',
                ),
                UiMenuAction(
                  value: 'png_transparent',
                  icon: shadcn.LucideIcons.image,
                  label: 'Export Transparent PNG',
                ),
                UiMenuAction(
                  value: 'jpeg',
                  icon: shadcn.LucideIcons.image,
                  label: 'Export JPEG (High Quality)',
                ),
                UiMenuAction(
                  value: 'psd',
                  icon: shadcn.LucideIcons.layers,
                  label: 'Export PSD Layers (Photoshop Format)',
                ),
                UiMenuAction(
                  value: 'cmyk',
                  icon: shadcn.LucideIcons.printer,
                  label: 'Export CMYK Print Simulation',
                ),
              ],
              onSelected: (val) async {
                final saver = ExportFileSaver();
                try {
                  if (val == 'cmyk') {
                    final preview = DrawingPaperRenderer.buildRasterPreview(
                      state.payload,
                      maxDimension: 2048,
                    );
                    final pixels = preview.surface.pixels;
                    for (int i = 0; i + 3 < pixels.length; i += 4) {
                      final proof = ColorHarmonyService.softProofCmyk(
                        Color.fromARGB(
                          pixels[i + 3],
                          pixels[i],
                          pixels[i + 1],
                          pixels[i + 2],
                        ),
                      );
                      pixels[i] = (proof.r * 255).round().clamp(0, 255);
                      pixels[i + 1] = (proof.g * 255).round().clamp(0, 255);
                      pixels[i + 2] = (proof.b * 255).round().clamp(0, 255);
                    }
                    final cmykImg = img.Image.fromBytes(
                      width: preview.surface.width,
                      height: preview.surface.height,
                      bytes: pixels.buffer,
                      numChannels: 4,
                    );
                    final cmykBytes = Uint8List.fromList(
                      img.encodePng(cmykImg),
                    );
                    final outcome = await saver.save(
                      fileName: 'drawing-paper-cmyk-proof.png',
                      bytes: cmykBytes,
                      mimeType: 'image/png',
                      dialogTitle: 'Save CMYK Soft-Proof PNG',
                    );
                    if (!context.mounted) return;
                    showUiToast(
                      context,
                      switch (outcome) {
                        ExportSaveOutcome.saved =>
                          'Saved CMYK soft-proof PNG (${cmykBytes.length} bytes).',
                        ExportSaveOutcome.canceled => 'Export canceled.',
                        ExportSaveOutcome.failed => 'Export failed.',
                      },
                      variant: outcome == ExportSaveOutcome.saved
                          ? UiToastVariant.success
                          : UiToastVariant.info,
                    );
                    return;
                  }
                  if (val == 'psd') {
                    final psdBytes = PsdExportService.exportToPsdBinary(
                      state.payload,
                    );
                    final outcome = await saver.save(
                      fileName: 'drawing-paper.psd',
                      bytes: psdBytes,
                      mimeType: 'application/vnd.adobe.photoshop',
                      dialogTitle: 'Export Adobe Photoshop (.psd)',
                    );
                    if (!context.mounted) return;
                    showUiToast(
                      context,
                      switch (outcome) {
                        ExportSaveOutcome.saved =>
                          'Saved drawing-paper.psd (${psdBytes.length} bytes)',
                        ExportSaveOutcome.canceled => 'Export canceled.',
                        ExportSaveOutcome.failed => 'Export failed.',
                      },
                      variant: outcome == ExportSaveOutcome.saved
                          ? UiToastVariant.success
                          : UiToastVariant.info,
                    );
                    return;
                  }

                  final targetPayload = val == 'png_transparent'
                      ? state.payload.copyWith(
                          paperColor: const Color(0x00000000),
                        )
                      : state.payload;
                  final pngBytes = await DrawingPaperRenderer.renderPng(
                    targetPayload,
                    maxDimension: null,
                  );
                  if (!context.mounted) return;
                  if (pngBytes == null || pngBytes.isEmpty) {
                    showUiToast(
                      context,
                      'Export failed: could not render drawing paper image.',
                      variant: UiToastVariant.error,
                    );
                    return;
                  }

                  final Uint8List outBytes;
                  final String fileName;
                  final String mimeType;
                  if (val == 'jpeg') {
                    final decoded = img.decodePng(pngBytes);
                    if (decoded == null) {
                      showUiToast(
                        context,
                        'Export failed: could not encode JPEG.',
                        variant: UiToastVariant.error,
                      );
                      return;
                    }
                    outBytes = Uint8List.fromList(
                      img.encodeJpg(decoded, quality: 92),
                    );
                    fileName = 'drawing-paper.jpg';
                    mimeType = 'image/jpeg';
                  } else {
                    outBytes = pngBytes;
                    fileName = val == 'png_transparent'
                        ? 'drawing-paper-transparent.png'
                        : 'drawing-paper.png';
                    mimeType = 'image/png';
                  }

                  final outcome = await saver.save(
                    fileName: fileName,
                    bytes: outBytes,
                    mimeType: mimeType,
                    dialogTitle: 'Export Drawing Paper',
                  );
                  if (!context.mounted) return;
                  showUiToast(
                    context,
                    switch (outcome) {
                      ExportSaveOutcome.saved => 'Saved $fileName.',
                      ExportSaveOutcome.canceled => 'Export canceled.',
                      ExportSaveOutcome.failed => 'Export failed.',
                    },
                    variant: outcome == ExportSaveOutcome.saved
                        ? UiToastVariant.success
                        : UiToastVariant.info,
                  );
                } catch (error) {
                  if (!context.mounted) return;
                  showUiToast(
                    context,
                    'Export failed: $error',
                    variant: UiToastVariant.error,
                  );
                }
              },
            ),
          ],
        );

        return MixScope.inherit(
          colors: AppMixTokens.colors(tokens),
          child: SizedBox(
            height: compact ? 96 : 48,
            child: Box(
              style: BoxStyler()
                  .color(AppMixTokens.canvas())
                  .borderBottom(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  )
                  .padding(
                    EdgeInsetsGeometryMix.value(
                      const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                    ),
                  ),
              child: compact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 220,
                                ),
                                child: backButton,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(child: presetDetails),
                            ],
                          ),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            hitTestBehavior: HitTestBehavior.deferToChild,
                            child: actionBar,
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        backButton,
                        const SizedBox(width: AppSpacing.md),
                        Flexible(flex: 2, child: presetDetails),
                        const SizedBox(width: AppSpacing.sm),
                        Flexible(
                          flex: 5,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              hitTestBehavior: HitTestBehavior.deferToChild,
                              child: actionBar,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }
}

enum _StudioCompactPanel { colors, layers }

class _StudioCompactPanelDialog extends StatelessWidget {
  final DrawingPaperPayload initialPayload;
  final _StudioCompactPanel panel;

  const _StudioCompactPanelDialog({
    required this.initialPayload,
    required this.panel,
  });

  @override
  Widget build(BuildContext context) {
    final isLayers = panel == _StudioCompactPanel.layers;
    final title = isLayers ? 'Layers' : 'Color studio';
    final width = AppResponsive.dialogWidth(context, preferred: 300);
    final height = AppResponsive.dialogHeight(context, preferred: 560);
    return UiDialog(
      semanticsLabel: title,
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 320,
        maxHeight: 600,
      ),
      builder: (context, style) => SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(title, style: style.titleTextStyle)),
                  UiIconButton(
                    icon: shadcn.LucideIcons.x,
                    tooltip: 'Close $title panel',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              Divider(
                color: context.appTokens.panelBorder,
                thickness: AppBorder.thin,
              ),
              Expanded(
                child: isLayers
                    ? StudioLayerPanel(initialPayload: initialPayload)
                    : SingleChildScrollView(
                        child: StudioColorPanel(initialPayload: initialPayload),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
