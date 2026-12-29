import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';
import 'package:varian/features/drawing_paper/domain/models/ruler_guide.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';
import 'package:varian/features/drawing_paper/domain/services/animation_export_service.dart';
import 'package:varian/features/drawing_paper/domain/services/color_harmony_service.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_exporter.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_paint_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/psd_export_service.dart';
import 'package:varian/features/drawing_paper/domain/services/psd_import_service.dart';
import 'package:varian/features/drawing_paper/domain/services/transform_warp_service.dart';
import 'package:varian/features/drawing_paper/presentation/studio/feather_3d_painter.dart';
import 'package:varian/features/drawing_paper/presentation/studio/feather_3d_pbr_preview_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/feather_3d_viewcube.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/brush_studio_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/community_artwork_gallery.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/publish_artwork_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_canvas_controls_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_canvas_resize_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_filter_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_quick_menu_overlay.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_shortcuts_dialog.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/timelapse_playback_dialog.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';
import 'package:varian/features/export/data/export_file_saver.dart';

/// Compact descriptor for switching between multiple [DrawingPaper] nodes
/// directly from the inline Drawing Studio's `Studio` tab.
class InlineDrawingPaperOption {
  final String nodeId;
  final String label;
  final String dimensionsLabel;

  const InlineDrawingPaperOption({
    required this.nodeId,
    required this.label,
    required this.dimensionsLabel,
  });
}

/// Whether [tool] lives in the bottom-dock Pro Tools popover rather than the
/// core Select / Hand / Pen / Brush / Eraser dock slots.
bool isAdvancedDrawingStudioTool(StudioTool tool) => switch (tool) {
  StudioTool.bucketFill ||
  StudioTool.gradient ||
  StudioTool.smudge ||
  StudioTool.blur ||
  StudioTool.liquify ||
  StudioTool.selection ||
  StudioTool.transform ||
  StudioTool.ruler ||
  StudioTool.shapes ||
  StudioTool.text ||
  StudioTool.mangaPanel ||
  StudioTool.speechBalloon ||
  StudioTool.eyedropper => true,
  _ => false,
};

/// Crisp `LucideIcons` glyph representing each Drawing Studio tool.
IconData iconForDrawingStudioTool(StudioTool tool) => switch (tool) {
  StudioTool.brush => shadcn.LucideIcons.pen,
  StudioTool.eraser => shadcn.LucideIcons.eraser,
  StudioTool.bucketFill => shadcn.LucideIcons.paintBucket,
  StudioTool.gradient => shadcn.LucideIcons.contrast,
  StudioTool.smudge => shadcn.LucideIcons.droplets,
  StudioTool.blur => shadcn.LucideIcons.droplet,
  StudioTool.liquify => shadcn.LucideIcons.waves,
  StudioTool.selection => shadcn.LucideIcons.scan,
  StudioTool.itemSelection => shadcn.LucideIcons.mousePointer,
  StudioTool.transform => shadcn.LucideIcons.crop,
  StudioTool.ruler => shadcn.LucideIcons.ruler,
  StudioTool.shapes => shadcn.LucideIcons.shapes,
  StudioTool.text => shadcn.LucideIcons.type,
  StudioTool.mangaPanel => shadcn.LucideIcons.layoutGrid,
  StudioTool.speechBalloon => shadcn.LucideIcons.messageSquare,
  StudioTool.eyedropper => shadcn.LucideIcons.pipette,
  StudioTool.hand => shadcn.LucideIcons.hand,
  StudioTool.lassoFill => shadcn.LucideIcons.paintBucket,
};

String labelForDrawingStudioTool(StudioTool tool) => switch (tool) {
  StudioTool.brush => 'Brush',
  StudioTool.eraser => 'Eraser',
  StudioTool.bucketFill => 'Bucket Fill',
  StudioTool.gradient => 'Gradient',
  StudioTool.smudge => 'Smudge',
  StudioTool.blur => 'Blur',
  StudioTool.liquify => 'Liquify',
  StudioTool.selection => 'Selection',
  StudioTool.itemSelection => 'Select Items',
  StudioTool.transform => 'Warp',
  StudioTool.ruler => 'Guides',
  StudioTool.shapes => 'Shapes',
  StudioTool.text => 'Text',
  StudioTool.mangaPanel => 'Panels',
  StudioTool.speechBalloon => 'Balloons',
  StudioTool.eyedropper => 'Eyedropper',
  StudioTool.hand => 'Hand',
  StudioTool.lassoFill => 'Lasso Fill',
};

/// Categorized Pro Drawing tools popover anchored directly above Varian's
/// bottom Canvas dock (eliminating the separate left vertical tool rail).
class StudioProToolsPopover extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;
  final VoidCallback onClose;

  const StudioProToolsPopover({
    super.key,
    required this.initialPayload,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.appTokens;
    final colorScheme = shadcn.Theme.of(context).colorScheme;

    Widget buildGroup(String title, List<(StudioTool, String, String)> tools) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: tokens.textMuted,
              fontWeight: FontWeight.w600,
              letterSpacing: AppTypography.sectionHeaderTracking,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final entry in tools)
                Tooltip(
                  message: entry.$3,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: ValueKey('inline-studio-tool-${entry.$1.name}'),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      onTap: () {
                        notifier.setTool(entry.$1);
                        onClose();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs + 2,
                        ),
                        decoration: BoxDecoration(
                          color: state.activeTool == entry.$1
                              ? tokens.accent.withValues(alpha: 0.14)
                              : colorScheme.muted,
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          border: Border.all(
                            color: state.activeTool == entry.$1
                                ? tokens.accent
                                : tokens.panelBorder,
                            width: AppBorder.thin,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              iconForDrawingStudioTool(entry.$1),
                              size: 14,
                              color: state.activeTool == entry.$1
                                  ? tokens.accent
                                  : tokens.text,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              entry.$2,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: state.activeTool == entry.$1
                                        ? tokens.accent
                                        : tokens.text,
                                    fontWeight: state.activeTool == entry.$1
                                        ? FontWeight.w600
                                        : FontWeight.w500,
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
        ],
      );
    }

    return Column(
      key: const ValueKey('drawing-studio-pro-tools-popover'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(shadcn.LucideIcons.penTool, size: 14, color: tokens.accent),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                'Drawing Studio Tools',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: tokens.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            UiIconButton(
              icon: shadcn.LucideIcons.x,
              tooltip: 'Close tools',
              size: UiButtonSize.xs,
              onPressed: onClose,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        buildGroup('FILL & BLEND', const [
          (StudioTool.bucketFill, 'Bucket Fill', 'Reference-aware flood fill'),
          (StudioTool.gradient, 'Gradient', 'Linear & radial gradient (G)'),
          (StudioTool.smudge, 'Smudge', 'Soft paint smudge & blend'),
          (StudioTool.liquify, 'Liquify', 'Push, twirl, pinch & expand (L)'),
        ]),
        const SizedBox(height: AppSpacing.sm),
        buildGroup('SELECT & GUIDES', const [
          (
            StudioTool.selection,
            'Selection',
            'Rect, Ellipse, Lasso & Magic Wand (S)',
          ),
          (
            StudioTool.transform,
            'Transform & Warp',
            'Free, Perspective & 3×3 Mesh Warp',
          ),
          (
            StudioTool.ruler,
            'Guides & Symmetry',
            'Symmetry, Mandala & 1P/2P/3P Perspective',
          ),
          (StudioTool.eyedropper, 'Eyedropper', 'Sample color from paper (I)'),
        ]),
        const SizedBox(height: AppSpacing.sm),
        buildGroup('CREATE', const [
          (StudioTool.shapes, 'Shapes', 'Vector line, rect, ellipse & star'),
          (StudioTool.text, 'Text', 'Place typography on paper (T)'),
          (StudioTool.mangaPanel, 'Comic Panels', 'Cut manga & comic frames'),
          (
            StudioTool.speechBalloon,
            'Speech Balloons',
            'Add dialogue & caption balloons',
          ),
        ]),
      ],
    );
  }
}

/// Compact context-sensitive active tool options embedded cleanly inside the
/// Right Panel whenever a Pro Drawing tool (Liquify, Gradient, Selection,
/// Bucket Fill, Transform/Warp, Guides, Shapes, Balloons) is active.
class StudioContextualToolStrip extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;

  const StudioContextualToolStrip({super.key, required this.initialPayload});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.appTokens;
    final colorScheme = shadcn.Theme.of(context).colorScheme;

    if (!isAdvancedDrawingStudioTool(state.activeTool)) {
      return const SizedBox.shrink();
    }

    final hasReferenceLayer = state.payload.layers.any(
      (l) => l.isReference && l.visible,
    );

    Widget? content;
    switch (state.activeTool) {
      case StudioTool.selection:
        content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final entry in const [
                  (SelectionToolType.rectangle, 'Rect'),
                  (SelectionToolType.ellipse, 'Ellipse'),
                  (SelectionToolType.lasso, 'Lasso'),
                  (SelectionToolType.magicWand, 'Wand'),
                ])
                  UiButton(
                    size: UiButtonSize.xs,
                    variant: state.activeSelectionTool == entry.$1
                        ? UiButtonVariant.primary
                        : UiButtonVariant.outline,
                    onPressed: () => notifier.setSelectionTool(entry.$1),
                    child: Text(entry.$2),
                  ),
              ],
            ),
            if (state.activeSelectionTool == SelectionToolType.magicWand) ...[
              const SizedBox(height: AppSpacing.xs),
              _toleranceSlider(context, tokens, state, notifier),
            ],
            if (state.selection != null && state.selection!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  UiButton(
                    size: UiButtonSize.xs,
                    variant: UiButtonVariant.secondary,
                    onPressed: notifier.fillActiveSelection,
                    child: const Text('Fill'),
                  ),
                  UiButton(
                    key: const ValueKey('inline-studio-selection-expand'),
                    size: UiButtonSize.xs,
                    variant: UiButtonVariant.outline,
                    onPressed: () => notifier.expandSelection(4.0),
                    child: const Text('+4px'),
                  ),
                  UiButton(
                    key: const ValueKey('inline-studio-selection-contract'),
                    size: UiButtonSize.xs,
                    variant: UiButtonVariant.outline,
                    onPressed: () => notifier.contractSelection(4.0),
                    child: const Text('-4px'),
                  ),
                  UiButton(
                    size: UiButtonSize.xs,
                    variant: UiButtonVariant.ghost,
                    onPressed: notifier.invertSelection,
                    child: const Text('Invert'),
                  ),
                  UiButton(
                    size: UiButtonSize.xs,
                    variant: UiButtonVariant.ghost,
                    onPressed: notifier.clearSelection,
                    child: const Text('Clear'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Text(
                    'Feather',
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 5,
                        ),
                        overlayShape: SliderComponentShape.noOverlay,
                      ),
                      child: Slider(
                        value: state.selection!.featherRadius.clamp(0.0, 24.0),
                        min: 0,
                        max: 24,
                        activeColor: tokens.accent,
                        onChanged: notifier.setSelectionFeather,
                      ),
                    ),
                  ),
                  Text(
                    '${state.selection!.featherRadius.round()}px',
                    style:
                        AppTypography.mono(
                          context,
                          fontSize: 11,
                          color: tokens.textMuted,
                        ).copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
            ],
          ],
        );
      case StudioTool.bucketFill:
        content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _toleranceSlider(context, tokens, state, notifier),
            if (hasReferenceLayer)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  'Reference layer active for flood fill boundaries.',
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: tokens.accent),
                ),
              ),
          ],
        );
      case StudioTool.gradient:
        content = Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            UiButton(
              size: UiButtonSize.xs,
              variant: !state.gradientRadial
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              onPressed: () => notifier.setGradientRadial(false),
              child: const Text('Linear'),
            ),
            UiButton(
              size: UiButtonSize.xs,
              variant: state.gradientRadial
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              onPressed: () => notifier.setGradientRadial(true),
              child: const Text('Radial'),
            ),
            UiButton(
              size: UiButtonSize.xs,
              variant: state.gradientToTransparent
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              onPressed: () => notifier.setGradientToTransparent(
                !state.gradientToTransparent,
              ),
              child: Text(state.gradientToTransparent ? 'To Clear' : '2-Color'),
            ),
          ],
        );
      case StudioTool.liquify:
        content = Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final mode in LiquifyBrushMode.values)
              UiButton(
                size: UiButtonSize.xs,
                variant: state.liquifyMode == mode
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                onPressed: () => notifier.setLiquifyMode(mode),
                child: Text(mode.label),
              ),
          ],
        );
      case StudioTool.transform:
        content = Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final entry in const [
              (StudioTransformMode.free, 'Free'),
              (StudioTransformMode.perspective, 'Perspective'),
              (StudioTransformMode.meshWarp, 'Mesh Warp'),
            ])
              UiButton(
                size: UiButtonSize.xs,
                variant: state.transformMode == entry.$1
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                onPressed: () => notifier.setTransformMode(entry.$1),
                child: Text(entry.$2),
              ),
          ],
        );
      case StudioTool.ruler:
        content = Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final entry in const [
              (RulerType.straight, 'Line'),
              (RulerType.symmetryMirror, 'Symmetry'),
              (RulerType.perspective1Point, '1P'),
              (RulerType.perspective2Point, '2P'),
              (RulerType.perspective3Point, '3P'),
            ])
              UiButton(
                size: UiButtonSize.xs,
                variant: state.activeRulerType == entry.$1
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                onPressed: () => notifier.setRulerType(entry.$1),
                child: Text(entry.$2),
              ),
            if (state.rulers.isNotEmpty)
              UiButton(
                size: UiButtonSize.xs,
                variant: UiButtonVariant.ghost,
                onPressed: notifier.clearRulers,
                child: const Text('Clear'),
              ),
          ],
        );
      case StudioTool.shapes:
        content = Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final entry in const [
              (ShapeKind.line, 'Line'),
              (ShapeKind.rectangle, 'Rect'),
              (ShapeKind.ellipse, 'Ellipse'),
              (ShapeKind.polygon, 'Poly'),
              (ShapeKind.star, 'Star'),
            ])
              UiButton(
                size: UiButtonSize.xs,
                variant: state.activeShapeKind == entry.$1
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                onPressed: () => notifier.setShapeKind(entry.$1),
                child: Text(entry.$2),
              ),
          ],
        );
      case StudioTool.speechBalloon:
        content = Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final entry in const [
              (SpeechBalloonType.speechOval, 'Oval'),
              (SpeechBalloonType.thoughtCloud, 'Thought'),
              (SpeechBalloonType.shoutExplosion, 'Shout'),
              (SpeechBalloonType.squareWhisper, 'Caption'),
            ])
              UiButton(
                size: UiButtonSize.xs,
                variant: state.activeBalloonType == entry.$1
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                onPressed: () => notifier.setBalloonType(entry.$1),
                child: Text(entry.$2),
              ),
          ],
        );
      default:
        content = Text(
          switch (state.activeTool) {
            StudioTool.smudge => 'Drag over paint to soften and blend strokes.',
            StudioTool.eyedropper => 'Tap anywhere on paper to sample color.',
            StudioTool.mangaPanel => 'Drag on paper to cut a comic panel.',
            StudioTool.text => 'Tap on paper to insert editable text.',
            _ => 'Active tool ready on paper.',
          },
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
        );
    }

    return Container(
      key: const ValueKey('inline-studio-contextual-tool-strip'),
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: colorScheme.muted.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                iconForDrawingStudioTool(state.activeTool),
                size: 13,
                color: tokens.accent,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  labelForDrawingStudioTool(state.activeTool),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              UiButton(
                size: UiButtonSize.xs,
                variant: UiButtonVariant.ghost,
                onPressed: () => notifier.setTool(StudioTool.brush),
                child: const Text('Brush'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          content,
        ],
      ),
    );
  }

  Widget _toleranceSlider(
    BuildContext context,
    AppTokens tokens,
    DrawingStudioState state,
    DrawingStudioNotifier notifier,
  ) {
    return Row(
      children: [
        Text(
          'Tol',
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
        ),
        Expanded(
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
        Text(
          '${state.selectionTolerance.round()}',
          style: AppTypography.mono(
            context,
            fontSize: 11,
            color: tokens.textMuted,
          ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ],
    );
  }
}

/// Unified Draw Brush / 3D Paint Brush section embedded inside the Right Style
/// Panel's `Brush` tab whenever 3D Drawing Space is active.
class StudioInline3DPaintStyleSection extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;

  const StudioInline3DPaintStyleSection({
    super.key,
    required this.initialPayload,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final scene = state.payload.scene3d;
    if (!scene.enabled) return const SizedBox.shrink();

    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.appTokens;
    final colorScheme = shadcn.Theme.of(context).colorScheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    final Feather3DPaintMode? effectiveMode =
        state.activeTool == StudioTool.bucketFill
        ? Feather3DPaintMode.bucketFill
        : state.activeTool == StudioTool.gradient
        ? Feather3DPaintMode.gradient
        : state.activeTool == StudioTool.smudge
        ? Feather3DPaintMode.wetSmudge
        : (state.paint3DModeActive ? state.paint3DMode : null);
    final isPaintActive = effectiveMode != null;

    Widget subHeading(String label, {String? trailing}) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.textMuted,
                fontSize: 10.5,
              ),
            ),
        ],
      ),
    );

    Widget modeSegment({
      required Key key,
      required IconData icon,
      required String label,
      required bool active,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(AppRadius.control - 2),
            onTap: onTap,
            child: AnimatedContainer(
              duration: disableAnimations ? Duration.zero : AppMotion.short,
              curve: AppMotion.smoothCurve,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: active ? tokens.panelElevated : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.control - 2),
                border: active
                    ? Border.all(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      )
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 13,
                    color: active ? tokens.accent : tokens.textMuted,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: active ? tokens.text : tokens.textMuted,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          key: const ValueKey('style-panel-draw-paint-switcher'),
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: colorScheme.muted,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Row(
            children: [
              modeSegment(
                key: const ValueKey('feather-3d-draw-mode-btn'),
                icon: shadcn.LucideIcons.pen,
                label: 'Draw Brush',
                active: !isPaintActive,
                onTap: () => notifier.setPaint3DActive(false),
              ),
              modeSegment(
                key: const ValueKey('feather-3d-paint-toggle-btn'),
                icon: shadcn.LucideIcons.paintbrush,
                label: 'Paint Brush',
                active: isPaintActive,
                onTap: () => notifier.setPaint3DActive(true),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        // Flat (thin planar ribbon) vs 3D Tube stroke profile for BOTH Draw & Paint
        Row(
          children: [
            Text(
              '3D Shape',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Container(
                key: const ValueKey('style-panel-stroke-shape-switcher'),
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: colorScheme.muted,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Row(
                  children: [
                    modeSegment(
                      key: const ValueKey('feather-3d-stroke-flat-btn'),
                      icon: shadcn.LucideIcons.minus,
                      label: 'Flat',
                      active: scene.flatStrokeMode,
                      onTap: () => notifier.updateScene3d(
                        (s) => s.copyWith(
                          flatStrokeMode: true,
                          activeBrushStyle: Feather3DBrushStyle.flatRibbon,
                        ),
                      ),
                    ),
                    modeSegment(
                      key: const ValueKey('feather-3d-stroke-tube-btn'),
                      icon: shadcn.LucideIcons.cylinder,
                      label: '3D Tube',
                      active: !scene.flatStrokeMode,
                      onTap: () => notifier.updateScene3d(
                        (s) => s.copyWith(
                          flatStrokeMode: false,
                          activeBrushStyle: Feather3DBrushStyle.smoothTube,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (isPaintActive) ...[
          const SizedBox(height: AppSpacing.sm),
          Container(
            key: const ValueKey('feather-3d-paint-bar'),
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: colorScheme.muted.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                subHeading('Paint Medium', trailing: effectiveMode.label),
                Wrap(
                  spacing: AppSpacing.xxs + 1,
                  runSpacing: AppSpacing.xxs + 1,
                  children: [
                    for (final mode in Feather3DPaintMode.values)
                      Tooltip(
                        message: mode.description,
                        child: UiButton(
                          key: ValueKey('feather-3d-paint-mode-${mode.name}'),
                          size: UiButtonSize.xs,
                          variant: effectiveMode == mode
                              ? UiButtonVariant.primary
                              : UiButtonVariant.outline,
                          onPressed: () => notifier.setPaint3DMode(mode),
                          child: Text(mode.label),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                subHeading('Surface Channel & Mask'),
                Wrap(
                  spacing: AppSpacing.xxs + 1,
                  runSpacing: AppSpacing.xxs + 1,
                  children: [
                    for (final ch in Feather3DPbrChannel.values)
                      Tooltip(
                        message: ch.description,
                        child: UiButton(
                          key: ValueKey('feather-3d-pbr-channel-${ch.name}'),
                          size: UiButtonSize.xs,
                          variant: state.paint3DPbrChannel == ch
                              ? UiButtonVariant.primary
                              : UiButtonVariant.outline,
                          onPressed: () => notifier.setPaint3DPbrChannel(ch),
                          child: Text(ch.label),
                        ),
                      ),
                    UiButton(
                      key: const ValueKey('feather-3d-paint-alphalock-btn'),
                      size: UiButtonSize.xs,
                      variant: scene.alphaLockPaint
                          ? UiButtonVariant.primary
                          : UiButtonVariant.outline,
                      onPressed: () => notifier.updateScene3d(
                        (s) => s.copyWith(alphaLockPaint: !s.alphaLockPaint),
                      ),
                      child: const Text('Alpha Lock'),
                    ),
                  ],
                ),
                if (scene.alphaLockPaint) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Alpha Lock active: paints strictly onto existing strokes and 3D meshes.',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                subHeading('Pigment Mix'),
                Wrap(
                  spacing: AppSpacing.xxs + 1,
                  runSpacing: AppSpacing.xxs + 1,
                  children: [
                    for (final bm in Feather3DPaintBlendMode.values)
                      UiButton(
                        key: ValueKey('feather-3d-paint-blend-${bm.name}'),
                        size: UiButtonSize.xs,
                        variant: state.paint3DBlendMode == bm
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        onPressed: () => notifier.setPaint3DBlendMode(bm),
                        child: Text(bm.label),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                subHeading('Surface Grain'),
                Wrap(
                  spacing: AppSpacing.xxs + 1,
                  runSpacing: AppSpacing.xxs + 1,
                  children: [
                    for (final entry in const [
                      (CapyPaperTexture.none, 'Auto'),
                      (CapyPaperTexture.roughWatercolor, 'Watercolor'),
                      (CapyPaperTexture.heavyCanvas, 'Canvas'),
                      (CapyPaperTexture.linenWeave, 'Linen'),
                      (CapyPaperTexture.stucco, 'Stucco'),
                    ])
                      UiButton(
                        key: ValueKey(
                          'feather-3d-paint-grain-${entry.$1.name}',
                        ),
                        size: UiButtonSize.xs,
                        variant: state.paint3DGrain == entry.$1
                            ? UiButtonVariant.primary
                            : UiButtonVariant.outline,
                        onPressed: () => notifier.setPaint3DGrain(entry.$1),
                        child: Text(entry.$2),
                      ),
                  ],
                ),
                if (scene.meshes.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  UiButton(
                    key: const ValueKey('feather-3d-paint-subdivide-btn'),
                    size: UiButtonSize.xs,
                    variant: UiButtonVariant.outline,
                    mainAxisSize: MainAxisSize.max,
                    onPressed: () {
                      notifier.subdivideFeather3dMeshes();
                      showUiToast(
                        context,
                        'Subdivided 3D mesh for finer polypaint detail',
                      );
                    },
                    child: const Text('Subdivide Mesh for Polypaint'),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
      ],
    );
  }
}

/// Dedicated `Studio` tab embedded directly inside Varian's Right Panel so
/// Paper settings, Guides/Symmetry, Filters, Animation Assist, Timelapse,
/// Export (.psd / PNG / JPEG / CMYK), and Community Publishing are 1 tap away
/// while keeping the top of the canvas 100% open and uncluttered.
class StudioInlineRightStudioTab extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;
  final VoidCallback? onFitPaper;
  final VoidCallback? onExitToInfiniteCanvas;
  final List<InlineDrawingPaperOption> availablePapers;
  final String? activePaperNodeId;
  final ValueChanged<String>? onSelectPaperNode;
  final VoidCallback? onCreatePaperNode;

  const StudioInlineRightStudioTab({
    super.key,
    required this.initialPayload,
    this.onFitPaper,
    this.onExitToInfiniteCanvas,
    this.availablePapers = const [],
    this.activePaperNodeId,
    this.onSelectPaperNode,
    this.onCreatePaperNode,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.appTokens;
    final colorScheme = shadcn.Theme.of(context).colorScheme;
    final hasSymmetryGuide = state.rulers.any(
      (r) => r.type == RulerType.symmetryMirror,
    );

    Widget sectionHeading(String title, {String? trailing}) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: tokens.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing,
              style: AppTypography.mono(
                context,
                fontSize: 11,
                color: tokens.textMuted,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
        ],
      ),
    );

    Widget divider() => Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Divider(
        height: AppBorder.thin,
        thickness: AppBorder.thin,
        color: tokens.panelBorder,
      ),
    );

    Widget actionRow({
      Key? key,
      required IconData icon,
      required String label,
      bool active = false,
      VoidCallback? onTap,
    }) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(AppRadius.control),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs + 3,
            ),
            decoration: BoxDecoration(
              color: active
                  ? tokens.accent.withValues(alpha: 0.14)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: active ? tokens.accent : tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: active ? tokens.accent : tokens.text,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: active ? tokens.accent : tokens.text,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final scene3d = state.payload.scene3d;
    return Column(
      key: const ValueKey('inline-drawing-studio-right-tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 0. Feather-style 3D Drawing Space Controls
        sectionHeading(
          '3D Drawing Space',
          trailing:
              '${scene3d.strokes.length} strokes · ${scene3d.meshes.length} meshes',
        ),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            UiButton(
              key: const ValueKey('inline-studio-mode-3d-btn'),
              size: UiButtonSize.xs,
              variant: scene3d.enabled
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              prefix: const Icon(shadcn.LucideIcons.box, size: 12),
              onPressed: () =>
                  notifier.updateScene3d((s) => s.copyWith(enabled: true)),
              child: const Text('3D Space'),
            ),
            UiButton(
              key: const ValueKey('inline-studio-mode-2d-btn'),
              size: UiButtonSize.xs,
              variant: !scene3d.enabled
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              prefix: const Icon(shadcn.LucideIcons.fileText, size: 12),
              onPressed: () =>
                  notifier.updateScene3d((s) => s.copyWith(enabled: false)),
              child: const Text('2D Paper'),
            ),
          ],
        ),
        if (scene3d.enabled) ...[
          const SizedBox(height: AppSpacing.sm),
          sectionHeading('3D Material & Profile'),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final mat in Feather3DMaterialKind.values)
                UiButton(
                  key: ValueKey('inline-studio-3d-material-${mat.name}'),
                  size: UiButtonSize.xs,
                  variant: scene3d.activeMaterial == mat
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  onPressed: () => notifier.updateScene3d(
                    (s) => s.copyWith(activeMaterial: mat),
                  ),
                  child: Text(mat.label),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final style in Feather3DBrushStyle.values)
                UiButton(
                  key: ValueKey('inline-studio-3d-brush-${style.name}'),
                  size: UiButtonSize.xs,
                  variant: scene3d.activeBrushStyle == style
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  onPressed: () {
                    notifier.updateScene3d(
                      (s) => s.copyWith(
                        activeBrushStyle: style,
                        flatStrokeMode: style != Feather3DBrushStyle.smoothTube,
                      ),
                    );
                    final linkedBrush = switch (style) {
                      Feather3DBrushStyle.smoothTube => null,
                      Feather3DBrushStyle.flatRibbon =>
                        StudioBrushCategory.marker,
                      Feather3DBrushStyle.calligraphy =>
                        StudioBrushCategory.calligraphyNib,
                      Feather3DBrushStyle.toonInk => StudioBrushCategory.gPen,
                      Feather3DBrushStyle.neonGlow =>
                        StudioBrushCategory.fxGlow,
                      Feather3DBrushStyle.dotted =>
                        StudioBrushCategory.screentoneBrush,
                    };
                    if (linkedBrush != null) {
                      notifier.setBrush(linkedBrush);
                    }
                  },
                  child: Text(style.label),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          sectionHeading('Lighting & Backdrop'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Feather3DLightOrb(
                lightDirection: scene3d.lightDirection,
                lightColor: scene3d.lightColor,
                onChanged: (dir) => notifier.updateScene3d(
                  (s) => s.copyWith(lightDirection: dir),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        UiButton(
                          key: const ValueKey('inline-studio-3d-lighting-btn'),
                          size: UiButtonSize.xs,
                          variant: scene3d.lightingEnabled
                              ? UiButtonVariant.primary
                              : UiButtonVariant.outline,
                          onPressed: () => notifier.updateScene3d(
                            (s) =>
                                s.copyWith(lightingEnabled: !s.lightingEnabled),
                          ),
                          child: const Text('Light'),
                        ),
                        UiButton(
                          key: const ValueKey('inline-studio-3d-shadow-btn'),
                          size: UiButtonSize.xs,
                          variant: scene3d.floorShadowEnabled
                              ? UiButtonVariant.primary
                              : UiButtonVariant.outline,
                          onPressed: () => notifier.updateScene3d(
                            (s) => s.copyWith(
                              floorShadowEnabled: !s.floorShadowEnabled,
                            ),
                          ),
                          child: const Text('Shadow'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        for (final tint in const [
                          Color(0xFFFFFFFF),
                          Color(0xFFFFF1D6),
                          Color(0xFFD8EEFF),
                          Color(0xFFF5D0FE),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: GestureDetector(
                              onTap: () => notifier.updateScene3d(
                                (s) => s.copyWith(lightColor: tint),
                              ),
                              child: Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: tint,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color:
                                        scene3d.lightColor.toARGB32() ==
                                            tint.toARGB32()
                                        ? tokens.accent
                                        : tokens.panelBorder,
                                    width:
                                        scene3d.lightColor.toARGB32() ==
                                            tint.toARGB32()
                                        ? 2.0
                                        : 1.0,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final preset in Feather3DBackdropPreset.values)
                UiButton(
                  key: ValueKey('inline-studio-3d-backdrop-${preset.name}'),
                  size: UiButtonSize.xs,
                  variant: scene3d.backdrop == preset
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  onPressed: () => notifier.updateScene3d(
                    (s) => s.copyWith(backdrop: preset),
                  ),
                  child: Text(preset.label),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              UiButton(
                key: const ValueKey('inline-studio-3d-mirror-x-btn'),
                size: UiButtonSize.xs,
                variant: scene3d.mirrorX
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                onPressed: () => notifier.updateScene3d(
                  (s) => s.copyWith(mirrorX: !s.mirrorX),
                ),
                child: const Text('Mirror X'),
              ),
              UiButton(
                key: const ValueKey('inline-studio-3d-mirror-z-btn'),
                size: UiButtonSize.xs,
                variant: scene3d.mirrorZ
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                onPressed: () => notifier.updateScene3d(
                  (s) => s.copyWith(mirrorZ: !s.mirrorZ),
                ),
                child: const Text('Mirror Z'),
              ),
              UiButton(
                key: const ValueKey('inline-studio-3d-grid-btn'),
                size: UiButtonSize.xs,
                variant: scene3d.showFloorGrid
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                onPressed: () => notifier.updateScene3d(
                  (s) => s.copyWith(showFloorGrid: !s.showFloorGrid),
                ),
                child: const Text('3D Grid'),
              ),
              UiButton(
                key: const ValueKey('inline-studio-3d-guide-wire-btn'),
                size: UiButtonSize.xs,
                variant: scene3d.showGuideWireframe
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                onPressed: () => notifier.updateScene3d(
                  (s) => s.copyWith(showGuideWireframe: !s.showGuideWireframe),
                ),
                child: const Text('Guide'),
              ),
              UiButton(
                key: const ValueKey('inline-studio-3d-quickshape-btn'),
                size: UiButtonSize.xs,
                variant: scene3d.quickShapeEnabled
                    ? UiButtonVariant.primary
                    : UiButtonVariant.outline,
                onPressed: () => notifier.updateScene3d(
                  (s) => s.copyWith(quickShapeEnabled: !s.quickShapeEnabled),
                ),
                child: const Text('QuickShape'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final fx in Feather3DPostFx.values)
                UiButton(
                  key: ValueKey('inline-studio-3d-postfx-${fx.name}'),
                  size: UiButtonSize.xs,
                  variant: scene3d.postFx == fx
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  onPressed: () =>
                      notifier.updateScene3d((s) => s.copyWith(postFx: fx)),
                  child: Text(fx.label),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Text(
                'FOV ${scene3d.camera.fovDegrees.round()}°',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Expanded(
                child: UiSlider(
                  key: const ValueKey('inline-studio-3d-fov-slider'),
                  value: scene3d.camera.fovDegrees.clamp(18.0, 90.0),
                  min: 18.0,
                  max: 90.0,
                  onChanged: (v) => notifier.updateScene3d(
                    (s) => s.copyWith(camera: s.camera.copyWith(fovDegrees: v)),
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Text(
                'Guide ${scene3d.guideRadius.toStringAsFixed(1)}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Expanded(
                child: UiSlider(
                  key: const ValueKey('inline-studio-3d-guide-radius-slider'),
                  value: scene3d.guideRadius.clamp(0.5, 4.0),
                  min: 0.5,
                  max: 4.0,
                  onChanged: (v) =>
                      notifier.updateScene3d((s) => s.copyWith(guideRadius: v)),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          sectionHeading(
            '3D Reference Image',
            trailing: '${scene3d.referencePlanes.length}',
          ),
          UiButton(
            key: const ValueKey('inline-studio-3d-add-ref-btn'),
            size: UiButtonSize.xs,
            variant: UiButtonVariant.outline,
            prefix: const Icon(shadcn.LucideIcons.imagePlus, size: 12),
            onPressed: () => _import3DReferencePlane(context, notifier),
            child: const Text('+ Add 3D Reference Plane'),
          ),
          for (final refPlane in scene3d.referencePlanes)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      refPlane.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: tokens.text),
                    ),
                  ),
                  SizedBox(
                    width: 68,
                    child: UiSlider(
                      value: refPlane.opacity,
                      min: 0.1,
                      max: 1.0,
                      onChanged: (v) => notifier.updateScene3d(
                        (s) => s.copyWith(
                          referencePlanes: [
                            for (final p in s.referencePlanes)
                              if (p.id == refPlane.id)
                                p.copyWith(opacity: v)
                              else
                                p,
                          ],
                        ),
                      ),
                    ),
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.trash2,
                    tooltip: 'Remove reference',
                    size: UiButtonSize.xs,
                    variant: UiButtonVariant.ghost,
                    onPressed: () =>
                        notifier.removeFeather3dReferencePlane(refPlane.id),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          sectionHeading(
            'Camera Sequence',
            trailing: '${scene3d.sequenceShots.length} shots',
          ),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              UiButton(
                key: const ValueKey('inline-studio-3d-add-shot-btn'),
                size: UiButtonSize.xs,
                variant: UiButtonVariant.outline,
                prefix: const Icon(shadcn.LucideIcons.camera, size: 12),
                onPressed: notifier.captureCameraShot3d,
                child: const Text('+ Shot'),
              ),
              for (var i = 0; i < scene3d.sequenceShots.length; i++)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    UiButton(
                      key: ValueKey(
                        'inline-studio-3d-shot-${scene3d.sequenceShots[i].id}',
                      ),
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.outline,
                      onPressed: () => notifier.updateScene3d(
                        (s) =>
                            s.copyWith(camera: scene3d.sequenceShots[i].camera),
                      ),
                      child: Text(scene3d.sequenceShots[i].label),
                    ),
                    UiIconButton(
                      icon: shadcn.LucideIcons.x,
                      tooltip: 'Delete shot',
                      size: UiButtonSize.xs,
                      variant: UiButtonVariant.ghost,
                      onPressed: () => notifier.removeCameraShot3d(
                        scene3d.sequenceShots[i].id,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
        divider(),

        // 1. Paper & View
        sectionHeading(
          'Paper & View',
          trailing: '${(state.viewZoom * 100).round()}%',
        ),
        Container(
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: colorScheme.muted.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Row(
            children: [
              Icon(shadcn.LucideIcons.fileText, size: 15, color: tokens.accent),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      state.payload.presetName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${state.payload.pixelWidth.toInt()}×${state.payload.pixelHeight.toInt()} px · ${state.payload.dpi.toInt()} DPI',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.textMuted,
                        fontSize: 10.5,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              UiIconButton(
                key: const ValueKey('inline-studio-fit-paper-btn'),
                icon: shadcn.LucideIcons.scan,
                tooltip: 'Fit paper to screen',
                size: UiButtonSize.xs,
                onPressed: onFitPaper ?? notifier.resetView,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            UiButton(
              key: const ValueKey('inline-studio-paper-controls-btn'),
              size: UiButtonSize.sm,
              variant: UiButtonVariant.outline,
              prefix: const Icon(
                shadcn.LucideIcons.slidersHorizontal,
                size: 13,
              ),
              onPressed: () => showUiDialog<void>(
                context: context,
                builder: (_) =>
                    StudioCanvasControlsDialog(initialPayload: initialPayload),
              ),
              child: const Text('Grid & Pressure'),
            ),
            UiButton(
              key: const ValueKey('inline-studio-resize-canvas-btn'),
              size: UiButtonSize.sm,
              variant: UiButtonVariant.outline,
              prefix: const Icon(shadcn.LucideIcons.crop, size: 13),
              onPressed: () => showStudioCanvasResizeDialog(
                context,
                initialPayload: initialPayload,
              ),
              child: const Text('Crop & Resize'),
            ),
            UiButton(
              key: const ValueKey('inline-studio-flip-btn'),
              size: UiButtonSize.sm,
              variant: state.canvasFlippedH
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              prefix: const Icon(shadcn.LucideIcons.flipHorizontal2, size: 13),
              onPressed: notifier.toggleCanvasFlipH,
              child: const Text('Flip H'),
            ),
            UiButton(
              key: const ValueKey('inline-studio-reference-pip-btn'),
              size: UiButtonSize.sm,
              variant: state.payload.referenceConfig.visible
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              prefix: const Icon(shadcn.LucideIcons.image, size: 13),
              onPressed: () => notifier.updateReferenceConfig(
                state.payload.referenceConfig.copyWith(
                  visible: !state.payload.referenceConfig.visible,
                ),
              ),
              child: const Text('Ref Photo'),
            ),
            UiButton(
              key: const ValueKey('inline-studio-palm-rejection'),
              size: UiButtonSize.sm,
              variant: state.stylusSettings.palmRejection
                  ? UiButtonVariant.primary
                  : UiButtonVariant.outline,
              prefix: Icon(
                state.stylusSettings.palmRejection
                    ? shadcn.LucideIcons.penTool
                    : shadcn.LucideIcons.hand,
                size: 13,
              ),
              onPressed: () => notifier.updateStylusSettings(
                state.stylusSettings.copyWith(
                  palmRejection: !state.stylusSettings.palmRejection,
                ),
              ),
              child: Text(
                state.stylusSettings.palmRejection
                    ? 'Stylus Only'
                    : 'Touch + Pen',
              ),
            ),
          ],
        ),
        if (availablePapers.isNotEmpty || onCreatePaperNode != null) ...[
          const SizedBox(height: AppSpacing.sm),
          sectionHeading(
            'Papers on Canvas',
            trailing: '${availablePapers.length}',
          ),
          Wrap(
            key: const ValueKey('inline-studio-paper-switcher'),
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (int i = 0; i < availablePapers.length; i++)
                UiButton(
                  key: ValueKey(
                    'inline-studio-paper-chip-${availablePapers[i].nodeId}',
                  ),
                  size: UiButtonSize.xs,
                  variant: availablePapers[i].nodeId == activePaperNodeId
                      ? UiButtonVariant.primary
                      : UiButtonVariant.outline,
                  onPressed: availablePapers[i].nodeId == activePaperNodeId
                      ? null
                      : () =>
                            onSelectPaperNode?.call(availablePapers[i].nodeId),
                  child: Text('${i + 1}. ${availablePapers[i].label}'),
                ),
              if (onCreatePaperNode != null)
                UiButton(
                  key: const ValueKey('inline-studio-new-paper-btn'),
                  size: UiButtonSize.xs,
                  variant: UiButtonVariant.secondary,
                  prefix: const Icon(shadcn.LucideIcons.plus, size: 12),
                  onPressed: onCreatePaperNode,
                  child: const Text('New Paper'),
                ),
            ],
          ),
        ],

        divider(),

        // 2. Guides, Filters & QuickMenu
        sectionHeading('Guides & Adjustments'),
        actionRow(
          key: const ValueKey('inline-studio-symmetry-toggle'),
          icon: shadcn.LucideIcons.columns2,
          label: hasSymmetryGuide
              ? 'Symmetry Guide (Active)'
              : 'Enable Vertical Symmetry',
          active: hasSymmetryGuide,
          onTap: () {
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
        const SizedBox(height: AppSpacing.xs),
        actionRow(
          key: const ValueKey('inline-studio-filters-btn'),
          icon: shadcn.LucideIcons.slidersHorizontal,
          label: 'Filters & Color Adjustments',
          onTap: () =>
              showStudioFilterDialog(context, initialPayload: initialPayload),
        ),
        const SizedBox(height: AppSpacing.xs),
        actionRow(
          key: const ValueKey('inline-studio-quickmenu-btn'),
          icon: shadcn.LucideIcons.compass,
          label: 'Radial QuickMenu (Q)',
          onTap: () => showStudioQuickMenu(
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

        divider(),

        // 3. Animation & Timelapse
        sectionHeading('Animation & Replay'),
        actionRow(
          key: const ValueKey('inline-studio-animation-btn'),
          icon: shadcn.LucideIcons.film,
          label: state.animationAssistEnabled
              ? 'Animation Assist (Active)'
              : 'Animation Assist & Onion Skin',
          active: state.animationAssistEnabled,
          onTap: notifier.toggleAnimationAssist,
        ),
        const SizedBox(height: AppSpacing.xs),
        actionRow(
          key: const ValueKey('inline-studio-timelapse-btn'),
          icon: shadcn.LucideIcons.video,
          label: 'Time-lapse Playback',
          onTap: () => showUiDialog<void>(
            context: context,
            builder: (_) =>
                TimelapsePlaybackDialog(initialPayload: initialPayload),
          ),
        ),

        divider(),

        // 4. Export & Community
        sectionHeading('Export & Publish'),
        if (scene3d.enabled) ...[
          UiButton(
            key: const ValueKey('inline-studio-3d-pbr-preview-btn'),
            size: UiButtonSize.xs,
            variant: UiButtonVariant.primary,
            prefix: const Icon(shadcn.LucideIcons.sparkles, size: 12),
            onPressed: () => showFeather3DPbrPreviewDialog(
              context,
              scene: scene3d,
              visibleLayerIds: {
                for (final l in state.payload.layers)
                  if (l.visible) l.id,
              },
            ),
            child: const Text('PBR 3D Preview (three_js WebGL)'),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            UiButton(
              key: const ValueKey('inline-studio-export-glb-btn'),
              size: UiButtonSize.xs,
              variant: UiButtonVariant.primary,
              prefix: const Icon(shadcn.LucideIcons.box, size: 12),
              onPressed: () => _exportArtwork(context, 'export_glb', state),
              child: const Text('GLB 3D'),
            ),
            UiButton(
              key: const ValueKey('inline-studio-export-obj-btn'),
              size: UiButtonSize.xs,
              variant: UiButtonVariant.outline,
              onPressed: () => _exportArtwork(context, 'export_obj', state),
              child: const Text('OBJ 3D'),
            ),
            UiButton(
              key: const ValueKey('inline-studio-export-stl-btn'),
              size: UiButtonSize.xs,
              variant: UiButtonVariant.outline,
              onPressed: () => _exportArtwork(context, 'export_stl', state),
              child: const Text('STL 3D'),
            ),
            UiButton(
              size: UiButtonSize.xs,
              variant: UiButtonVariant.outline,
              onPressed: () =>
                  _exportArtwork(context, 'export_png_opaque', state),
              child: const Text('PNG'),
            ),
            UiButton(
              size: UiButtonSize.xs,
              variant: UiButtonVariant.outline,
              onPressed: () =>
                  _exportArtwork(context, 'export_png_transparent', state),
              child: const Text('PNG Alpha'),
            ),
            UiButton(
              size: UiButtonSize.xs,
              variant: UiButtonVariant.outline,
              onPressed: () => _exportArtwork(context, 'export_jpeg', state),
              child: const Text('JPEG'),
            ),
            UiButton(
              size: UiButtonSize.xs,
              variant: UiButtonVariant.outline,
              onPressed: () => _exportArtwork(context, 'export_psd', state),
              child: const Text('PSD Layers'),
            ),
            UiButton(
              size: UiButtonSize.xs,
              variant: UiButtonVariant.outline,
              onPressed: () => _exportArtwork(context, 'export_cmyk', state),
              child: const Text('CMYK'),
            ),
            UiButton(
              key: const ValueKey('inline-studio-export-gif-btn'),
              size: UiButtonSize.xs,
              variant: UiButtonVariant.outline,
              onPressed: () => _exportArtwork(context, 'export_gif', state),
              child: const Text('GIF'),
            ),
            UiButton(
              key: const ValueKey('inline-studio-export-sprite-btn'),
              size: UiButtonSize.xs,
              variant: UiButtonVariant.outline,
              onPressed: () => _exportArtwork(context, 'export_sprite', state),
              child: const Text('Sprite PNG'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        actionRow(
          key: const ValueKey('inline-studio-import-psd-btn'),
          icon: shadcn.LucideIcons.fileUp,
          label: 'Import Photoshop (.psd)',
          onTap: () => _importPsd(context, notifier),
        ),
        const SizedBox(height: AppSpacing.xs),
        actionRow(
          key: const ValueKey('inline-studio-shortcuts-btn'),
          icon: shadcn.LucideIcons.keyboard,
          label: 'Shortcuts & Touch Gestures (?)',
          onTap: () => showStudioShortcutsDialog(context),
        ),
        const SizedBox(height: AppSpacing.sm),
        actionRow(
          key: const ValueKey('inline-studio-publish-btn'),
          icon: shadcn.LucideIcons.globe,
          label: 'Publish Artwork to Community',
          onTap: () =>
              showPublishArtworkDialog(context, initialPayload: initialPayload),
        ),
        const SizedBox(height: AppSpacing.xs),
        actionRow(
          key: const ValueKey('inline-studio-gallery-btn'),
          icon: shadcn.LucideIcons.layoutGrid,
          label: 'Community Artwork Gallery',
          onTap: () => showCommunityArtworkGallery(context),
        ),
        if (onExitToInfiniteCanvas != null) ...[
          divider(),
          actionRow(
            key: const ValueKey('inline-studio-view-on-canvas'),
            icon: shadcn.LucideIcons.layoutGrid,
            label: 'View as Paper on Infinite Canvas',
            onTap: onExitToInfiniteCanvas,
          ),
        ],
      ],
    );
  }

  Future<void> _exportArtwork(
    BuildContext context,
    String action,
    DrawingStudioState state,
  ) async {
    final saver = ExportFileSaver();
    try {
      if (action == 'export_glb' ||
          action == 'export_obj' ||
          action == 'export_stl') {
        final visibleIds = {
          for (final layer in state.payload.layers)
            if (layer.visible) layer.id,
        };
        final scene = state.payload.scene3d;
        final Uint8List bytes;
        final String fileName;
        final String mimeType;
        if (action == 'export_glb') {
          bytes = Feather3DExporter.exportGlb(
            scene,
            visibleLayerIds: visibleIds,
          );
          fileName = 'varian_3d_drawing.glb';
          mimeType = 'model/gltf-binary';
        } else if (action == 'export_obj') {
          bytes = Feather3DExporter.exportObj(
            scene,
            visibleLayerIds: visibleIds,
          );
          fileName = 'varian_3d_drawing.obj';
          mimeType = 'text/plain';
        } else {
          bytes = Feather3DExporter.exportStl(
            scene,
            visibleLayerIds: visibleIds,
          );
          fileName = 'varian_3d_drawing.stl';
          mimeType = 'model/stl';
        }
        final outcome = await saver.save(
          fileName: fileName,
          bytes: bytes,
          mimeType: mimeType,
          dialogTitle: 'Export 3D Model',
        );
        if (!context.mounted) return;
        if (outcome == ExportSaveOutcome.saved) {
          showUiToast(context, 'Exported $fileName');
        }
        return;
      }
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

      if (action == 'export_gif' || action == 'export_sprite') {
        final asGif = action == 'export_gif';
        final animBytes = asGif
            ? AnimationExportService.exportAnimatedGif(
                state.payload,
                fps: state.animationFps,
              )
            : AnimationExportService.exportSpriteSheetPng(state.payload);
        if (!context.mounted) return;
        if (animBytes == null || animBytes.isEmpty) {
          showUiToast(
            context,
            'Could not encode animation frames.',
            variant: UiToastVariant.error,
          );
          return;
        }
        final outcome = await saver.save(
          fileName: asGif
              ? 'drawing-animation.gif'
              : 'drawing-sprite-sheet.png',
          bytes: animBytes,
          mimeType: asGif ? 'image/gif' : 'image/png',
          dialogTitle: asGif
              ? 'Export Animated GIF'
              : 'Export PNG Sprite Sheet',
        );
        if (!context.mounted) return;
        showUiToast(
          context,
          outcome == ExportSaveOutcome.saved
              ? 'Saved ${asGif ? 'drawing-animation.gif' : 'drawing-sprite-sheet.png'} (${animBytes.length} bytes).'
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

      final Uint8List? pngBytes;
      if (state.payload.scene3d.enabled &&
          (action == 'export_png_opaque' ||
              action == 'export_png_transparent')) {
        pngBytes = await Feather3DScenePainter.renderHighResPng(
          state.payload.scene3d,
          transparentBackground: action == 'export_png_transparent',
          visibleLayerIds: {
            for (final l in state.payload.layers)
              if (l.visible) l.id,
          },
          layerOpacities: {
            for (final l in state.payload.layers) l.id: l.opacity,
          },
        );
      } else {
        final targetPayload = action == 'export_png_transparent'
            ? state.payload.copyWith(paperColor: const Color(0x00000000))
            : state.payload;
        pngBytes = await DrawingPaperRenderer.renderPng(
          targetPayload,
          maxDimension: null,
        );
      }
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

  Future<void> _import3DReferencePlane(
    BuildContext context,
    DrawingStudioNotifier notifier,
  ) async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final file = files.first;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return;
    notifier.addFeather3dReferencePlane(
      Feather3DReferencePlane(
        id: 'ref_${const Uuid().v4()}',
        label: file.name,
        imageBase64: base64Encode(bytes),
      ),
    );
    if (!context.mounted) return;
    showUiToast(context, 'Added "${file.name}" as 3D Reference Plane.');
  }

  Future<void> _importPsd(
    BuildContext context,
    DrawingStudioNotifier notifier,
  ) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['psd'],
    );
    if (files.isEmpty) return;
    final file = files.first;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return;
    final imported = PsdImportService.importFromPsdBinary(
      bytes,
      documentName: file.name,
    );
    if (!context.mounted) return;
    if (imported == null) {
      showUiToast(
        context,
        'Could not parse "${file.name}" as an 8-bit RGB PSD.',
        variant: UiToastVariant.error,
      );
      return;
    }
    notifier.applyImportedPsdPayload(imported);
    showUiToast(
      context,
      'Imported "${file.name}" (${imported.layers.length} layers).',
      variant: UiToastVariant.success,
    );
  }
}
