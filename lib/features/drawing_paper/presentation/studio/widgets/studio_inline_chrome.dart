import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';
import 'package:varian/features/drawing_paper/domain/models/ruler_guide.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';
import 'package:varian/features/drawing_paper/domain/services/color_harmony_service.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/psd_export_service.dart';
import 'package:varian/features/drawing_paper/domain/services/transform_warp_service.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/brush_studio_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/community_artwork_gallery.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/publish_artwork_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_canvas_controls_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_filter_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_quick_menu_overlay.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/timelapse_playback_dialog.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';
import 'package:varian/features/export/data/export_file_saver.dart';

/// Unified floating contextual header bar rendered inside the main Canvas Page
/// when [WorkspaceStudioMode.drawing] is active.
///
/// Follows Varian's `shadcn_flutter` "Neutral Precision Studio" tokens with
/// progressive disclosure: beginners see clean essentials immediately, while
/// context-sensitive controls surface pro tools only when relevant.
class StudioInlineHeaderBar extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;
  final VoidCallback? onExitToInfiniteCanvas;

  const StudioInlineHeaderBar({
    super.key,
    required this.initialPayload,
    this.onExitToInfiniteCanvas,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.appTokens;
    final colorScheme = shadcn.Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final compact = MediaQuery.sizeOf(context).width < 880;
    final hasReferenceLayer = state.payload.layers.any(
      (l) => l.isReference && l.visible,
    );
    final hasSymmetryGuide = state.rulers.any(
      (r) => r.type == RulerType.symmetryMirror,
    );

    return DecoratedBox(
      key: const ValueKey('inline-drawing-studio-header-bar'),
      decoration: BoxDecoration(
        color: tokens.panelElevated.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        boxShadow: AppShadows.dock(tokens, dark: isDark),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Paper preset + live zoom indicator (click for Paper/Grid/PiP Controls)
              Tooltip(
                message:
                    '${state.payload.presetName} (${state.payload.pixelWidth.toInt()}×${state.payload.pixelHeight.toInt()} px · ${state.payload.dpi.toInt()} DPI) — Click for paper & view settings',
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const ValueKey('inline-studio-paper-controls-btn'),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    onTap: () => showUiDialog<void>(
                      context: context,
                      builder: (_) => StudioCanvasControlsDialog(
                        initialPayload: initialPayload,
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs + 1,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.muted,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(
                          color: tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            shadcn.LucideIcons.fileText,
                            size: 13,
                            color: tokens.accent,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            compact
                                ? '${state.payload.dpi.toInt()} DPI'
                                : state.payload.presetName,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: tokens.text,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            '${(state.viewZoom * 100).round()}%',
                            style:
                                AppTypography.mono(
                                  context,
                                  fontSize: 11,
                                  color: tokens.textMuted,
                                  fontWeight: FontWeight.w500,
                                ).copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              UiIconButton(
                icon: shadcn.LucideIcons.scan,
                tooltip: 'Fit paper to screen',
                size: UiButtonSize.sm,
                onPressed: notifier.resetView,
              ),
              _barDivider(tokens),

              // Contextual active-tool quick controls
              ..._buildContextualToolControls(
                context,
                state: state,
                notifier: notifier,
                tokens: tokens,
                compact: compact,
                hasReferenceLayer: hasReferenceLayer,
                hasSymmetryGuide: hasSymmetryGuide,
              ),

              _barDivider(tokens),

              // Studio essentials (Flip, Filters, QuickMenu, Animation Assist)
              UiIconButton(
                key: const ValueKey('inline-studio-flip-btn'),
                icon: shadcn.LucideIcons.flipHorizontal2,
                tooltip: state.canvasFlippedH
                    ? 'Reset canvas flip (M)'
                    : 'Flip canvas horizontally (M)',
                selected: state.canvasFlippedH,
                size: UiButtonSize.sm,
                onPressed: notifier.toggleCanvasFlipH,
              ),
              UiIconButton(
                key: const ValueKey('inline-studio-filters-btn'),
                icon: shadcn.LucideIcons.slidersHorizontal,
                tooltip: 'Filters & Adjustments',
                size: UiButtonSize.sm,
                onPressed: () => showStudioFilterDialog(
                  context,
                  initialPayload: initialPayload,
                ),
              ),
              UiIconButton(
                key: const ValueKey('inline-studio-quickmenu-btn'),
                icon: shadcn.LucideIcons.compass,
                tooltip: 'Radial QuickMenu (Q)',
                size: UiButtonSize.sm,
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
                      icon: shadcn.LucideIcons.undo2,
                      onSelect: notifier.undo,
                    ),
                    QuickMenuAction(
                      label: 'Redo',
                      icon: shadcn.LucideIcons.redo2,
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
                key: const ValueKey('inline-studio-animation-btn'),
                icon: shadcn.LucideIcons.film,
                tooltip: state.animationAssistEnabled
                    ? 'Disable Animation Assist'
                    : 'Animation Assist & Onion Skinning',
                selected: state.animationAssistEnabled,
                size: UiButtonSize.sm,
                onPressed: notifier.toggleAnimationAssist,
              ),

              // Export, Timelapse, & Community menu
              UiMenuButton<String>(
                key: const ValueKey('inline-studio-more-menu'),
                tooltip: 'Export, Timelapse & Community',
                icon: shadcn.LucideIcons.arrowDownToLine,
                items: const [
                  UiMenuAction(
                    value: 'export_png_opaque',
                    icon: shadcn.LucideIcons.image,
                    label: 'Export PNG (White Paper)',
                  ),
                  UiMenuAction(
                    value: 'export_png_transparent',
                    icon: shadcn.LucideIcons.image,
                    label: 'Export Transparent PNG',
                  ),
                  UiMenuAction(
                    value: 'export_jpeg',
                    icon: shadcn.LucideIcons.image,
                    label: 'Export JPEG (High Quality)',
                  ),
                  UiMenuAction(
                    value: 'export_psd',
                    icon: shadcn.LucideIcons.layers,
                    label: 'Export PSD Layers (.psd)',
                  ),
                  UiMenuAction(
                    value: 'export_cmyk',
                    icon: shadcn.LucideIcons.printer,
                    label: 'Export CMYK Print Proof',
                  ),
                  UiMenuAction(
                    value: 'timelapse',
                    icon: shadcn.LucideIcons.video,
                    label: 'Time-lapse Playback',
                  ),
                  UiMenuAction(
                    value: 'publish',
                    icon: shadcn.LucideIcons.globe,
                    label: 'Publish Artwork to Community',
                  ),
                  UiMenuAction(
                    value: 'gallery',
                    icon: shadcn.LucideIcons.layoutGrid,
                    label: 'Community Artwork Gallery',
                  ),
                  UiMenuAction(
                    value: 'canvas_controls',
                    icon: shadcn.LucideIcons.slidersHorizontal,
                    label: 'Paper Grid, Bleed & Reference PiP',
                  ),
                ],
                onSelected: (action) =>
                    _handleStudioMenuAction(context, action, state),
              ),

              if (onExitToInfiniteCanvas != null) ...[
                _barDivider(tokens),
                Tooltip(
                  message:
                      'Switch to Infinite Canvas (saves artwork to paper object)',
                  child: UiButton(
                    key: const ValueKey('inline-studio-view-on-canvas'),
                    size: UiButtonSize.sm,
                    variant: UiButtonVariant.outline,
                    prefix: const Icon(shadcn.LucideIcons.layoutGrid, size: 13),
                    onPressed: onExitToInfiniteCanvas,
                    child: Text(compact ? 'Canvas' : 'Canvas Paper'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _barDivider(AppTokens tokens) => Container(
    width: AppBorder.thin,
    height: 18,
    margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
    color: tokens.panelBorder,
  );

  List<Widget> _buildContextualToolControls(
    BuildContext context, {
    required DrawingStudioState state,
    required DrawingStudioNotifier notifier,
    required AppTokens tokens,
    required bool compact,
    required bool hasReferenceLayer,
    required bool hasSymmetryGuide,
  }) {
    switch (state.activeTool) {
      case StudioTool.brush:
      case StudioTool.eraser:
        return [
          UiButton(
            key: const ValueKey('inline-studio-brush-studio-btn'),
            size: UiButtonSize.sm,
            variant: state.activeEngineConfig != null
                ? UiButtonVariant.primary
                : UiButtonVariant.outline,
            prefix: const Icon(shadcn.LucideIcons.brush, size: 13),
            onPressed: () =>
                showBrushStudioDialog(context, initialPayload: initialPayload),
            child: Text(compact ? 'Studio' : 'Brush Studio'),
          ),
          const SizedBox(width: AppSpacing.xs),
          UiIconButton(
            key: const ValueKey('inline-studio-symmetry-toggle'),
            icon: shadcn.LucideIcons.columns2,
            tooltip: hasSymmetryGuide
                ? 'Disable Symmetry Guide'
                : 'Quick Vertical Symmetry Guide',
            selected: hasSymmetryGuide,
            size: UiButtonSize.sm,
            onPressed: () {
              if (hasSymmetryGuide) {
                notifier.clearRulers();
              } else {
                final midX = state.payload.pixelWidth / 2;
                notifier.addRuler(
                  RulerGuide(
                    id: 'sym_${DateTime.now().microsecondsSinceEpoch}',
                    type: RulerType.symmetryMirror,
                    origin: Offset(midX, 0),
                    target: Offset(midX, state.payload.pixelHeight),
                    symmetrySlices: state.symmetrySlices,
                  ),
                );
              }
            },
          ),
          UiIconButton(
            key: const ValueKey('inline-studio-palm-rejection'),
            icon: state.stylusSettings.palmRejection
                ? shadcn.LucideIcons.penTool
                : shadcn.LucideIcons.hand,
            tooltip: state.stylusSettings.palmRejection
                ? 'Stylus-only mode (palm rejection ON)'
                : 'Touch & stylus draw enabled',
            selected: state.stylusSettings.palmRejection,
            size: UiButtonSize.sm,
            onPressed: () => notifier.updateStylusSettings(
              state.stylusSettings.copyWith(
                palmRejection: !state.stylusSettings.palmRejection,
              ),
            ),
          ),
        ];

      case StudioTool.selection:
        return [
          for (final entry in const [
            (SelectionToolType.rectangle, 'Rect'),
            (SelectionToolType.ellipse, 'Ellipse'),
            (SelectionToolType.lasso, 'Lasso'),
            (SelectionToolType.magicWand, 'Wand'),
          ]) ...[
            UiButton(
              size: UiButtonSize.xs,
              variant: state.activeSelectionTool == entry.$1
                  ? UiButtonVariant.primary
                  : UiButtonVariant.ghost,
              onPressed: () => notifier.setSelectionTool(entry.$1),
              child: Text(entry.$2),
            ),
            const SizedBox(width: 2),
          ],
          if (state.selection != null && state.selection!.isNotEmpty) ...[
            const SizedBox(width: AppSpacing.xs),
            UiButton(
              size: UiButtonSize.xs,
              variant: UiButtonVariant.secondary,
              onPressed: notifier.fillActiveSelection,
              child: const Text('Fill'),
            ),
            const SizedBox(width: 2),
            UiButton(
              size: UiButtonSize.xs,
              variant: UiButtonVariant.ghost,
              onPressed: notifier.invertSelection,
              child: const Text('Invert'),
            ),
            const SizedBox(width: 2),
            UiButton(
              size: UiButtonSize.xs,
              variant: UiButtonVariant.ghost,
              onPressed: notifier.clearSelection,
              child: const Text('Clear'),
            ),
          ],
        ];

      case StudioTool.bucketFill:
        return [
          Text(
            'Tolerance ${state.selectionTolerance.round()}',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: tokens.textMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          SizedBox(
            width: 84,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                overlayShape: SliderComponentShape.noOverlay,
              ),
              child: Slider(
                value: state.selectionTolerance.clamp(1.0, 160.0),
                min: 1,
                max: 160,
                activeColor: tokens.accent,
                onChanged: notifier.setSelectionTolerance,
              ),
            ),
          ),
          if (hasReferenceLayer)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs + 2,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: tokens.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              child: Text(
                'Ref Active',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ];

      case StudioTool.gradient:
        return [
          UiButton(
            size: UiButtonSize.xs,
            variant: !state.gradientRadial
                ? UiButtonVariant.primary
                : UiButtonVariant.outline,
            onPressed: () => notifier.setGradientRadial(false),
            child: const Text('Linear'),
          ),
          const SizedBox(width: AppSpacing.xs),
          UiButton(
            size: UiButtonSize.xs,
            variant: state.gradientRadial
                ? UiButtonVariant.primary
                : UiButtonVariant.outline,
            onPressed: () => notifier.setGradientRadial(true),
            child: const Text('Radial'),
          ),
          const SizedBox(width: AppSpacing.xs),
          UiButton(
            size: UiButtonSize.xs,
            variant: state.gradientToTransparent
                ? UiButtonVariant.primary
                : UiButtonVariant.outline,
            onPressed: () =>
                notifier.setGradientToTransparent(!state.gradientToTransparent),
            child: Text(state.gradientToTransparent ? 'To Clear' : '2-Color'),
          ),
        ];

      case StudioTool.liquify:
        return [
          for (final mode in LiquifyBrushMode.values) ...[
            UiButton(
              size: UiButtonSize.xs,
              variant: state.liquifyMode == mode
                  ? UiButtonVariant.primary
                  : UiButtonVariant.ghost,
              onPressed: () => notifier.setLiquifyMode(mode),
              child: Text(mode.label),
            ),
            const SizedBox(width: 2),
          ],
        ];

      case StudioTool.transform:
        return [
          for (final entry in const [
            (StudioTransformMode.free, 'Free'),
            (StudioTransformMode.perspective, 'Perspective'),
            (StudioTransformMode.meshWarp, 'Mesh Warp'),
          ]) ...[
            UiButton(
              size: UiButtonSize.xs,
              variant: state.transformMode == entry.$1
                  ? UiButtonVariant.primary
                  : UiButtonVariant.ghost,
              onPressed: () => notifier.setTransformMode(entry.$1),
              child: Text(entry.$2),
            ),
            const SizedBox(width: 2),
          ],
        ];

      case StudioTool.ruler:
        return [
          for (final entry in const [
            (RulerType.straight, 'Line'),
            (RulerType.symmetryMirror, 'Symmetry'),
            (RulerType.perspective1Point, '1P'),
            (RulerType.perspective2Point, '2P'),
            (RulerType.perspective3Point, '3P'),
          ]) ...[
            UiButton(
              size: UiButtonSize.xs,
              variant: state.activeRulerType == entry.$1
                  ? UiButtonVariant.primary
                  : UiButtonVariant.ghost,
              onPressed: () => notifier.setRulerType(entry.$1),
              child: Text(entry.$2),
            ),
            const SizedBox(width: 2),
          ],
          if (state.rulers.isNotEmpty)
            UiButton(
              size: UiButtonSize.xs,
              variant: UiButtonVariant.ghost,
              onPressed: notifier.clearRulers,
              child: const Text('Clear'),
            ),
        ];

      case StudioTool.shapes:
        return [
          for (final entry in const [
            (ShapeKind.line, 'Line'),
            (ShapeKind.rectangle, 'Rect'),
            (ShapeKind.ellipse, 'Ellipse'),
            (ShapeKind.polygon, 'Poly'),
            (ShapeKind.star, 'Star'),
          ]) ...[
            UiButton(
              size: UiButtonSize.xs,
              variant: state.activeShapeKind == entry.$1
                  ? UiButtonVariant.primary
                  : UiButtonVariant.ghost,
              onPressed: () => notifier.setShapeKind(entry.$1),
              child: Text(entry.$2),
            ),
            const SizedBox(width: 2),
          ],
        ];

      case StudioTool.speechBalloon:
        return [
          for (final entry in const [
            (SpeechBalloonType.speechOval, 'Oval'),
            (SpeechBalloonType.thoughtCloud, 'Thought'),
            (SpeechBalloonType.shoutExplosion, 'Shout'),
            (SpeechBalloonType.squareWhisper, 'Caption'),
          ]) ...[
            UiButton(
              size: UiButtonSize.xs,
              variant: state.activeBalloonType == entry.$1
                  ? UiButtonVariant.primary
                  : UiButtonVariant.ghost,
              onPressed: () => notifier.setBalloonType(entry.$1),
              child: Text(entry.$2),
            ),
            const SizedBox(width: 2),
          ],
        ];

      default:
        return [
          Text(
            _friendlyToolHint(state.activeTool),
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
          ),
        ];
    }
  }

  String _friendlyToolHint(StudioTool tool) => switch (tool) {
    StudioTool.hand => 'Drag to pan · Scroll to zoom',
    StudioTool.smudge => 'Drag to blend paint softly',
    StudioTool.blur => 'Drag to soften strokes',
    StudioTool.itemSelection => 'Click or drag marquee to select items',
    StudioTool.mangaPanel => 'Drag on paper to cut a comic panel',
    StudioTool.text => 'Click on paper to place typography',
    StudioTool.eyedropper => 'Click anywhere on paper to sample color',
    _ => 'Pro Drawing Studio active',
  };

  Future<void> _handleStudioMenuAction(
    BuildContext context,
    String action,
    DrawingStudioState state,
  ) async {
    if (action == 'timelapse') {
      await showUiDialog<void>(
        context: context,
        builder: (_) => TimelapsePlaybackDialog(initialPayload: initialPayload),
      );
      return;
    }
    if (action == 'publish') {
      await showPublishArtworkDialog(context, initialPayload: initialPayload);
      return;
    }
    if (action == 'gallery') {
      await showCommunityArtworkGallery(context);
      return;
    }
    if (action == 'canvas_controls') {
      await showUiDialog<void>(
        context: context,
        builder: (_) =>
            StudioCanvasControlsDialog(initialPayload: initialPayload),
      );
      return;
    }

    final saver = ExportFileSaver();
    try {
      if (action == 'export_cmyk') {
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
        final cmykBytes = Uint8List.fromList(img.encodePng(cmykImg));
        final outcome = await saver.save(
          fileName: 'drawing-paper-cmyk-proof.png',
          bytes: cmykBytes,
          mimeType: 'image/png',
          dialogTitle: 'Save CMYK Soft-Proof PNG',
        );
        if (!context.mounted) return;
        showUiToast(
          context,
          outcome == ExportSaveOutcome.saved
              ? 'Saved CMYK soft-proof PNG (${cmykBytes.length} bytes).'
              : 'Export ${outcome.name}.',
          variant: outcome == ExportSaveOutcome.saved
              ? UiToastVariant.success
              : UiToastVariant.info,
        );
        return;
      }

      if (action == 'export_psd') {
        final psdBytes = PsdExportService.exportToPsdBinary(state.payload);
        final outcome = await saver.save(
          fileName: 'drawing-paper.psd',
          bytes: psdBytes,
          mimeType: 'application/vnd.adobe.photoshop',
          dialogTitle: 'Export Adobe Photoshop (.psd)',
        );
        if (!context.mounted) return;
        showUiToast(
          context,
          outcome == ExportSaveOutcome.saved
              ? 'Saved drawing-paper.psd (${psdBytes.length} bytes).'
              : 'Export ${outcome.name}.',
          variant: outcome == ExportSaveOutcome.saved
              ? UiToastVariant.success
              : UiToastVariant.info,
        );
        return;
      }

      final targetPayload = action == 'export_png_transparent'
          ? state.payload.copyWith(paperColor: const Color(0x00000000))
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
      if (action == 'export_jpeg') {
        final decoded = img.decodePng(pngBytes);
        if (decoded == null) {
          showUiToast(
            context,
            'Export failed: could not encode JPEG.',
            variant: UiToastVariant.error,
          );
          return;
        }
        outBytes = Uint8List.fromList(img.encodeJpg(decoded, quality: 92));
        fileName = 'drawing-paper.jpg';
        mimeType = 'image/jpeg';
      } else {
        outBytes = pngBytes;
        fileName = action == 'export_png_transparent'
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
        outcome == ExportSaveOutcome.saved
            ? 'Saved $fileName.'
            : 'Export ${outcome.name}.',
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
  }
}

/// Slim floating vertical Pro Drawing tool rail harmonized with Varian's
/// `shadcn_flutter` canvas chrome, organized in 3 clear groups so both
/// beginners and pro illustrators find every tool immediately.
class StudioInlineToolRail extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;

  const StudioInlineToolRail({super.key, required this.initialPayload});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget toolBtn({
      required StudioTool tool,
      required IconData icon,
      required String tooltip,
    }) {
      final active = state.activeTool == tool;
      return UiIconButton(
        key: ValueKey('inline-studio-tool-${tool.name}'),
        icon: icon,
        tooltip: tooltip,
        size: UiButtonSize.sm,
        selected: active,
        onPressed: () => notifier.setTool(tool),
      );
    }

    final divider = Container(
      height: AppBorder.thin,
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xs,
      ),
      color: tokens.panelBorder,
    );

    return DecoratedBox(
      key: const ValueKey('inline-drawing-studio-tool-rail'),
      decoration: BoxDecoration(
        color: tokens.panelElevated.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        boxShadow: AppShadows.dock(tokens, dark: isDark),
      ),
      child: SizedBox(
        width: 48,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Group 1: Paint & Fill
              toolBtn(
                tool: StudioTool.brush,
                icon: shadcn.LucideIcons.pen,
                tooltip: 'Brush & Pen (B)',
              ),
              toolBtn(
                tool: StudioTool.eraser,
                icon: shadcn.LucideIcons.eraser,
                tooltip: 'Eraser (E)',
              ),
              toolBtn(
                tool: StudioTool.bucketFill,
                icon: shadcn.LucideIcons.paintBucket,
                tooltip: 'Bucket Fill (Reference-Aware)',
              ),
              toolBtn(
                tool: StudioTool.gradient,
                icon: shadcn.LucideIcons.contrast,
                tooltip: 'Gradient Fill (G)',
              ),
              toolBtn(
                tool: StudioTool.smudge,
                icon: shadcn.LucideIcons.droplets,
                tooltip: 'Smudge & Blend',
              ),
              toolBtn(
                tool: StudioTool.liquify,
                icon: shadcn.LucideIcons.waves,
                tooltip: 'Liquify Brush (L)',
              ),
              divider,
              // Group 2: Select, Transform & Guides
              toolBtn(
                tool: StudioTool.selection,
                icon: shadcn.LucideIcons.scan,
                tooltip: 'Selection & Magic Wand (S)',
              ),
              toolBtn(
                tool: StudioTool.itemSelection,
                icon: shadcn.LucideIcons.mousePointer,
                tooltip: 'Select Items (V)',
              ),
              toolBtn(
                tool: StudioTool.transform,
                icon: shadcn.LucideIcons.crop,
                tooltip: 'Transform & Mesh Warp',
              ),
              toolBtn(
                tool: StudioTool.ruler,
                icon: shadcn.LucideIcons.ruler,
                tooltip: 'Symmetry & Perspective Guides',
              ),
              divider,
              // Group 3: Create, Sample & Pan
              toolBtn(
                tool: StudioTool.shapes,
                icon: shadcn.LucideIcons.shapes,
                tooltip: 'Vector Shapes',
              ),
              toolBtn(
                tool: StudioTool.text,
                icon: shadcn.LucideIcons.type,
                tooltip: 'Text Object (T)',
              ),
              toolBtn(
                tool: StudioTool.mangaPanel,
                icon: shadcn.LucideIcons.layoutGrid,
                tooltip: 'Comic Panels',
              ),
              toolBtn(
                tool: StudioTool.speechBalloon,
                icon: shadcn.LucideIcons.messageSquare,
                tooltip: 'Speech Balloons',
              ),
              toolBtn(
                tool: StudioTool.eyedropper,
                icon: shadcn.LucideIcons.pipette,
                tooltip: 'Eyedropper Color Picker (I)',
              ),
              toolBtn(
                tool: StudioTool.hand,
                icon: shadcn.LucideIcons.hand,
                tooltip: 'Hand / Pan Paper (H / Space)',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
