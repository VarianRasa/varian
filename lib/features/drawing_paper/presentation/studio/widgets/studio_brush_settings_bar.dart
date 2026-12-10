import 'dart:math' as math;

import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/responsive.dart';
import 'package:flutter/material.dart';
import 'package:mix/mix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';
import 'package:varian/features/drawing_paper/domain/models/ruler_guide.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

class StudioBrushSettingsBar extends ConsumerWidget {
  final DrawingPaperPayload initialPayload;

  const StudioBrushSettingsBar({super.key, required this.initialPayload});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(drawingStudioProviderFamily(initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(initialPayload).notifier,
    );
    final tokens = context.appTokens;
    final compact = AppResponsive.isCompact(context);
    final hasLabeledSelect =
        state.activeTool == StudioTool.shapes ||
        state.activeTool == StudioTool.selection ||
        state.activeTool == StudioTool.ruler ||
        state.activeTool == StudioTool.speechBalloon;

    return MixScope.inherit(
      colors: AppMixTokens.colors(tokens),
      child: SizedBox(
        height: hasLabeledSelect ? 72 : 60,
        child: Box(
          style: BoxStyler()
              .color(AppMixTokens.panelElevated())
              .borderBottom(color: tokens.panelBorder, width: AppBorder.thin),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              children: [
                _StudioBrushPreviewPicker(
                  activeBrush: state.activeBrush,
                  inkColor: state.primaryColor,
                  brushSize: state.brushSize,
                  width: compact ? 136 : 164,
                  onSelected: notifier.setBrush,
                ),
                _StudioDivider(color: tokens.panelBorder),
                if (state.activeTool == StudioTool.shapes) ...[
                  SizedBox(
                    width: compact ? 128 : 150,
                    child: UiSelect<ShapeKind>(
                      items: const {
                        'Line': ShapeKind.line,
                        'Rectangle': ShapeKind.rectangle,
                        'Rounded Rectangle': ShapeKind.roundedRectangle,
                        'Ellipse': ShapeKind.ellipse,
                        'Polygon': ShapeKind.polygon,
                        'Star': ShapeKind.star,
                        'Arrow': ShapeKind.arrow,
                      },
                      value: state.activeShapeKind,
                      label: 'SHAPE',
                      onChanged: (kind) {
                        if (kind != null) notifier.setShapeKind(kind);
                      },
                    ),
                  ),
                  _StudioDivider(color: tokens.panelBorder),
                ],
                if (state.activeTool == StudioTool.selection) ...[
                  SizedBox(
                    width: compact ? 108 : 125,
                    child: UiSelect<SelectionToolType>(
                      items: const {
                        'Rectangle': SelectionToolType.rectangle,
                        'Ellipse': SelectionToolType.ellipse,
                        'Lasso': SelectionToolType.lasso,
                      },
                      value: state.activeSelectionTool,
                      label: 'SELECT',
                      onChanged: (tool) {
                        if (tool != null) notifier.setSelectionTool(tool);
                      },
                    ),
                  ),
                  SizedBox(
                    width: compact ? 96 : 110,
                    child: UiSelect<SelectionOperation>(
                      items: const {
                        'Replace': SelectionOperation.replace,
                        'Add': SelectionOperation.add,
                        'Subtract': SelectionOperation.subtract,
                        'Intersect': SelectionOperation.intersect,
                      },
                      value: state.activeSelectionOp,
                      label: 'MODE',
                      onChanged: (mode) {
                        if (mode != null) notifier.setSelectionOperation(mode);
                      },
                    ),
                  ),
                  _StudioDivider(color: tokens.panelBorder),
                ],
                if (state.activeTool == StudioTool.itemSelection) ...[
                  UiIconButton(
                    icon: shadcn.LucideIcons.crosshair,
                    tooltip: 'Select all items',
                    onPressed: notifier.selectAllItems,
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.copy,
                    tooltip: 'Copy selected items',
                    onPressed: notifier.copySelectedItems,
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.scissors,
                    tooltip: 'Cut selected items',
                    onPressed: notifier.cutSelectedItems,
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.chevronUp,
                    tooltip: 'Duplicate selected items',
                    onPressed: notifier.duplicateSelectedItems,
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.clipboard,
                    tooltip: 'Paste items',
                    onPressed: state.itemClipboard.isEmpty
                        ? null
                        : notifier.pasteSelectedItems,
                  ),
                  UiIconButton(
                    icon: shadcn.LucideIcons.trash2,
                    tooltip: 'Delete selected items',
                    onPressed: notifier.deleteSelectedItems,
                  ),
                  _StudioDivider(color: tokens.panelBorder),
                ],
                if (state.activeTool == StudioTool.ruler) ...[
                  SizedBox(
                    width: compact ? 128 : 150,
                    child: UiSelect<RulerType>(
                      items: const {
                        'Straight': RulerType.straight,
                        'Circular': RulerType.circular,
                        'Radial Focus': RulerType.radialFocus,
                        'Symmetry': RulerType.symmetryMirror,
                        '1-Point Perspective': RulerType.perspective1Point,
                        '2-Point Perspective': RulerType.perspective2Point,
                        '3-Point Perspective': RulerType.perspective3Point,
                      },
                      value: state.activeRulerType,
                      label: 'RULER',
                      onChanged: (type) {
                        if (type != null) notifier.setRulerType(type);
                      },
                    ),
                  ),
                  _StudioDivider(color: tokens.panelBorder),
                ],
                if (state.activeTool == StudioTool.speechBalloon) ...[
                  SizedBox(
                    width: compact ? 116 : 135,
                    child: UiSelect<SpeechBalloonType>(
                      items: const {
                        'Speech Oval': SpeechBalloonType.speechOval,
                        'Thought Cloud': SpeechBalloonType.thoughtCloud,
                        'Shout': SpeechBalloonType.shoutExplosion,
                        'Whisper': SpeechBalloonType.squareWhisper,
                      },
                      value: state.activeBalloonType,
                      label: 'BALLOON',
                      onChanged: (type) {
                        if (type != null) notifier.setBalloonType(type);
                      },
                    ),
                  ),
                  _StudioDivider(color: tokens.panelBorder),
                ],
                _StudioSlider(
                  label: 'Size',
                  valueLabel: '${state.brushSize.toInt()}px',
                  value: state.brushSize,
                  min: 1,
                  max: 120,
                  color: tokens.accent,
                  width: compact ? 84 : 100,
                  onChanged: notifier.setBrushSize,
                ),
                _StudioSlider(
                  label: 'Opacity',
                  valueLabel: '${(state.brushOpacity * 100).toInt()}%',
                  value: state.brushOpacity,
                  min: 0.05,
                  max: 1,
                  color: tokens.accent,
                  width: compact ? 68 : 80,
                  onChanged: notifier.setBrushOpacity,
                ),
                _StudioSlider(
                  label: 'Stabilizer',
                  valueLabel: '${(state.stabilizer * 100).toInt()}%',
                  value: state.stabilizer,
                  min: 0,
                  max: 1,
                  color: tokens.info,
                  width: compact ? 68 : 80,
                  onChanged: notifier.setStabilizer,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StudioDivider extends StatelessWidget {
  final Color color;

  const _StudioDivider({required this.color});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.sm + AppSpacing.xxs,
    ),
    child: SizedBox(
      height: AppSpacing.xl,
      child: VerticalDivider(color: color, thickness: AppBorder.thin),
    ),
  );
}

class _StudioSlider extends StatelessWidget {
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final Color color;
  final double width;
  final ValueChanged<double> onChanged;

  const _StudioSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.color,
    required this.width,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.md),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label:',
            style: Theme.of(
              context,
            ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
          ),
          SizedBox(
            width: width,
            child: UiSlider(
              semanticsLabel: label,
              semanticValueFormatterCallback: (_) => valueLabel,
              value: max == min
                  ? 0.0
                  : ((value.clamp(min, max) - min) / (max - min)),
              onChanged: (next) => onChanged(min + next * (max - min)),
            ),
          ),
          Text(
            valueLabel,
            style: Theme.of(context).textTheme.labelSmall!.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _StudioBrushPreviewPicker extends StatefulWidget {
  final StudioBrushCategory activeBrush;
  final Color inkColor;
  final double brushSize;
  final double width;
  final ValueChanged<StudioBrushCategory> onSelected;

  const _StudioBrushPreviewPicker({
    required this.activeBrush,
    required this.inkColor,
    required this.brushSize,
    required this.width,
    required this.onSelected,
  });

  static const _brushEntries = <(StudioBrushCategory, String)>[
    (StudioBrushCategory.gPen, 'G-Pen (Manga)'),
    (StudioBrushCategory.maruPen, 'Maru-Pen (Fine Line)'),
    (StudioBrushCategory.inkPen, 'Ink Pen'),
    (StudioBrushCategory.fudeBrush, 'Fude Brush'),
    (StudioBrushCategory.marker, 'Marker'),
    (StudioBrushCategory.airbrush, 'Soft Airbrush'),
    (StudioBrushCategory.pencilRough, 'Rough Pencil'),
    (StudioBrushCategory.oilPastel, 'Oil Pastel'),
    (StudioBrushCategory.watercolor, 'Watercolor Wash'),
    (StudioBrushCategory.screentoneBrush, 'Screen Tone'),
    (StudioBrushCategory.specialPen, 'Special Pen'),
    (StudioBrushCategory.eraserHard, 'Hard Eraser'),
    (StudioBrushCategory.eraserSoft, 'Soft Eraser'),
    (StudioBrushCategory.eraserVector, 'Vector Eraser'),
    (StudioBrushCategory.smudge, 'Smudge Tool'),
    (StudioBrushCategory.blurTool, 'Blur Tool'),
    (StudioBrushCategory.bucketFill, 'Bucket Fill'),
    (StudioBrushCategory.lassoFill, 'Lasso Fill'),
  ];

  static String labelFor(StudioBrushCategory brush) {
    for (final entry in _brushEntries) {
      if (entry.$1 == brush) return entry.$2;
    }
    return brush.name;
  }

  static bool isEraserBrush(StudioBrushCategory brush) =>
      brush == StudioBrushCategory.eraserHard ||
      brush == StudioBrushCategory.eraserSoft ||
      brush == StudioBrushCategory.eraserVector;

  @override
  State<_StudioBrushPreviewPicker> createState() =>
      _StudioBrushPreviewPickerState();
}

class _StudioBrushPreviewPickerState extends State<_StudioBrushPreviewPicker> {
  final OverlayPortalController _overlayController = OverlayPortalController();
  final LayerLink _layerLink = LayerLink();

  Color _resolvePreviewColor(Color ink, Color background, Color fallback) {
    final bgLum = background.computeLuminance();
    final inkLum = ink.computeLuminance();
    final contrast =
        (math.max(bgLum, inkLum) + 0.05) / (math.min(bgLum, inkLum) + 0.05);
    return contrast >= 2.2 ? ink : fallback;
  }

  void _toggleMenu() {
    setState(() {
      if (_overlayController.isShowing) {
        _overlayController.hide();
      } else {
        _overlayController.show();
      }
    });
  }

  void _closeMenu() {
    if (!_overlayController.isShowing) return;
    setState(() => _overlayController.hide());
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isOpen = _overlayController.isShowing;
    final previewColor = _resolvePreviewColor(
      widget.inkColor,
      tokens.panel,
      tokens.text,
    );
    final activeLabel = _StudioBrushPreviewPicker.labelFor(widget.activeBrush);

    return OverlayPortal(
      controller: _overlayController,
      overlayChildBuilder: (overlayContext) {
        final overlayTokens = overlayContext.appTokens;
        final isDark = Theme.of(overlayContext).brightness == Brightness.dark;
        final menuColor = _resolvePreviewColor(
          widget.inkColor,
          overlayTokens.panelElevated,
          overlayTokens.text,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _closeMenu,
              ),
            ),
            CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              targetAnchor: Alignment.bottomLeft,
              followerAnchor: Alignment.topLeft,
              offset: const Offset(0, 6),
              child: UiFollowerSafeScope(
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    key: const ValueKey('studio-brush-preview-popover'),
                    width: 216,
                    constraints: const BoxConstraints(maxHeight: 380),
                    decoration: BoxDecoration(
                      color: overlayTokens.panelElevated,
                      borderRadius: BorderRadius.circular(
                        overlayTokens.panelRadius,
                      ),
                      border: Border.all(
                        color: overlayTokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                      boxShadow: AppShadows.dock(overlayTokens, dark: isDark),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(
                        overlayTokens.panelRadius,
                      ),
                      child: ListView.separated(
                        padding: const EdgeInsets.all(6),
                        shrinkWrap: true,
                        itemCount:
                            _StudioBrushPreviewPicker._brushEntries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 3),
                        itemBuilder: (itemContext, index) {
                          final (brush, label) =
                              _StudioBrushPreviewPicker._brushEntries[index];
                          final isSelected = brush == widget.activeBrush;
                          final isEraser =
                              _StudioBrushPreviewPicker.isEraserBrush(brush);
                          final accentColor = isEraser
                              ? overlayTokens.danger
                              : overlayTokens.accent;
                          final strokeColor = isEraser
                              ? overlayTokens.danger
                              : menuColor;
                          return UiFollowerSafeTooltip(
                            message: label,
                            waitDuration: const Duration(milliseconds: 220),
                            child: Semantics(
                              button: true,
                              selected: isSelected,
                              label: label,
                              child: UiPressable(
                                key: ValueKey(
                                  'studio-brush-option-${brush.name}',
                                ),
                                borderRadius: BorderRadius.circular(
                                  overlayTokens.controlRadius,
                                ),
                                onTap: () {
                                  widget.onSelected(brush);
                                  _closeMenu();
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? accentColor.withValues(alpha: 0.18)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(
                                      overlayTokens.controlRadius,
                                    ),
                                    border: Border.all(
                                      color: isSelected
                                          ? accentColor.withValues(alpha: 0.55)
                                          : Colors.transparent,
                                      width: AppBorder.thin,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        children: [
                                          if (isSelected)
                                            Icon(
                                              shadcn.LucideIcons.check,
                                              size: 13,
                                              color: accentColor,
                                            ),
                                          const Spacer(),
                                          Text(
                                            label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(itemContext)
                                                .textTheme
                                                .labelSmall!
                                                .copyWith(
                                                  fontSize: AppTypography
                                                      .metadataSize,
                                                  color: isEraser
                                                      ? overlayTokens.danger
                                                      : (isSelected
                                                            ? overlayTokens.text
                                                            : overlayTokens
                                                                  .textMuted),
                                                  fontWeight: isSelected
                                                      ? FontWeight.w600
                                                      : FontWeight.w500,
                                                ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      SizedBox(
                                        height: 22,
                                        child: CustomPaint(
                                          painter: _StudioBrushPreviewPainter(
                                            brush: brush,
                                            color: strokeColor,
                                            strokeWidth: 4.5,
                                          ),
                                        ),
                                      ),
                                    ],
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
              ),
            ),
          ],
        );
      },
      child: CompositedTransformTarget(
        link: _layerLink,
        child: Tooltip(
          message: activeLabel,
          child: Semantics(
            button: true,
            label: 'Brush: $activeLabel',
            child: UiPressable(
              key: const ValueKey('studio-brush-preview-trigger'),
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              onTap: _toggleMenu,
              child: Container(
                width: widget.width,
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: isOpen ? tokens.accent : tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 24,
                        child: CustomPaint(
                          painter: _StudioBrushPreviewPainter(
                            brush: widget.activeBrush,
                            color:
                                _StudioBrushPreviewPicker.isEraserBrush(
                                  widget.activeBrush,
                                )
                                ? tokens.danger
                                : previewColor,
                            strokeWidth: widget.brushSize.clamp(2.5, 9.0),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      isOpen
                          ? shadcn.LucideIcons.chevronUp
                          : shadcn.LucideIcons.chevronDown,
                      size: 16,
                      color: tokens.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StudioBrushPreviewPainter extends CustomPainter {
  final StudioBrushCategory brush;
  final Color color;
  final double strokeWidth;

  const _StudioBrushPreviewPainter({
    required this.brush,
    required this.color,
    required this.strokeWidth,
  });

  Path _buildCurve(Size size) {
    final left = 4.0;
    final right = size.width - 4.0;
    return Path()
      ..moveTo(left, size.height * 0.66)
      ..cubicTo(
        size.width * 0.28,
        size.height * 0.12,
        size.width * 0.68,
        size.height * 0.90,
        right,
        size.height * 0.34,
      );
  }

  void _paintTaperedStroke(
    Canvas canvas,
    Path path, {
    required double maxWidth,
    required double minWidth,
    required Color paintColor,
    MaskFilter? maskFilter,
    double taperPower = 1.0,
  }) {
    final metrics = path.computeMetrics();
    final dotPaint = Paint()
      ..color = paintColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true
      ..maskFilter = maskFilter;

    for (final metric in metrics) {
      if (metric.length <= 0.0) continue;
      final steps = (metric.length / 0.85).ceil().clamp(64, 220);
      for (int i = 0; i <= steps; i++) {
        final t = i / steps;
        final tangent = metric.getTangentForOffset(metric.length * t);
        if (tangent == null) continue;
        final envelope = math.pow(math.sin(t * math.pi), taperPower).toDouble();
        final radius = (minWidth + (maxWidth - minWidth) * envelope) / 2.0;
        canvas.drawCircle(tangent.position, math.max(0.4, radius), dotPaint);
      }
    }
  }

  void _paintDashedPath(
    Canvas canvas,
    Path path,
    Paint paint, {
    double dash = 5.5,
    double gap = 4.5,
  }) {
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final next = math.min(dist + dash, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist += dash + gap;
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildCurve(size);
    final baseWidth = strokeWidth.clamp(2.5, 7.0);

    switch (brush) {
      case StudioBrushCategory.gPen:
        _paintTaperedStroke(
          canvas,
          path,
          maxWidth: baseWidth * 1.15,
          minWidth: 0.9,
          paintColor: color,
          taperPower: 0.75,
        );
        break;

      case StudioBrushCategory.maruPen:
        _paintTaperedStroke(
          canvas,
          path,
          maxWidth: 2.0,
          minWidth: 0.55,
          paintColor: color,
          taperPower: 0.9,
        );
        break;

      case StudioBrushCategory.inkPen:
        final paint = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = baseWidth * 0.95
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(path, paint);
        break;

      case StudioBrushCategory.fudeBrush:
        _paintTaperedStroke(
          canvas,
          path,
          maxWidth: math.max(baseWidth * 1.85, 8.5),
          minWidth: 0.65,
          paintColor: color,
          taperPower: 1.25,
        );
        final dryTip = Paint()
          ..color = color.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(path.shift(const Offset(1.5, 2.2)), dryTip);
        break;

      case StudioBrushCategory.marker:
        final paint = Paint()
          ..color = color.withValues(alpha: 0.78)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(baseWidth * 1.4, 6.5)
          ..strokeCap = StrokeCap.square
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(path, paint);
        break;

      case StudioBrushCategory.airbrush:
        final paint = Paint()
          ..color = color.withValues(alpha: 0.62)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(baseWidth * 1.6, 7.5)
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.2);
        canvas.drawPath(path, paint);
        break;

      case StudioBrushCategory.pencilRough:
        final core = Paint()
          ..color = color.withValues(alpha: 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(path, core);
        final grainPaint = Paint()
          ..color = color.withValues(alpha: 0.45)
          ..style = PaintingStyle.fill;
        for (final metric in path.computeMetrics()) {
          const dots = 36;
          for (int i = 0; i <= dots; i++) {
            final t = i / dots;
            final tangent = metric.getTangentForOffset(metric.length * t);
            if (tangent == null) continue;
            final jitterX = ((i * 19) % 5 - 2) * 0.65;
            final jitterY = ((i * 31) % 5 - 2) * 0.75;
            canvas.drawCircle(
              tangent.position + Offset(jitterX, jitterY),
              (i % 3 == 0) ? 1.15 : 0.75,
              grainPaint,
            );
          }
        }
        break;

      case StudioBrushCategory.oilPastel:
        final body = Paint()
          ..color = color.withValues(alpha: 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.2
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(path, body);
        final wax = Paint()
          ..color = color.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.square;
        canvas.drawPath(path.shift(const Offset(0, -1.8)), wax);
        canvas.drawPath(path.shift(const Offset(1.0, 2.0)), wax);
        break;

      case StudioBrushCategory.watercolor:
        final washOuter = Paint()
          ..color = color.withValues(alpha: 0.26)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10.5
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4);
        final washInner = Paint()
          ..color = color.withValues(alpha: 0.34)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.5
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.0);
        canvas.drawPath(path, washOuter);
        canvas.drawPath(path.shift(const Offset(0, 0.8)), washInner);
        break;

      case StudioBrushCategory.screentoneBrush:
        final dotPaint = Paint()
          ..color = color.withValues(alpha: 0.88)
          ..style = PaintingStyle.fill;
        for (final metric in path.computeMetrics()) {
          const steps = 22;
          for (int i = 0; i <= steps; i++) {
            final t = i / steps;
            final tangent = metric.getTangentForOffset(metric.length * t);
            if (tangent == null) continue;
            final p = tangent.position;
            canvas.drawCircle(p + const Offset(0, -2.2), 1.1, dotPaint);
            canvas.drawCircle(p + const Offset(1.8, 0), 1.25, dotPaint);
            canvas.drawCircle(p + const Offset(0, 2.2), 1.1, dotPaint);
          }
        }
        break;

      case StudioBrushCategory.specialPen:
        final main = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round;
        final accent = Paint()
          ..color = color.withValues(alpha: 0.48)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(path, main);
        canvas.drawPath(path.shift(const Offset(0, -3.2)), accent);
        canvas.drawPath(path.shift(const Offset(0, 3.2)), accent);
        break;

      case StudioBrushCategory.eraserHard:
        final paint = Paint()
          ..color = color.withValues(alpha: 0.8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round;
        _paintDashedPath(canvas, path, paint, dash: 5.5, gap: 4.5);
        break;

      case StudioBrushCategory.eraserSoft:
        final paint = Paint()
          ..color = color.withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.2
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2);
        _paintDashedPath(canvas, path, paint, dash: 6.0, gap: 5.0);
        break;

      case StudioBrushCategory.eraserVector:
        final paint = Paint()
          ..color = color.withValues(alpha: 0.78)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.square;
        _paintDashedPath(canvas, path, paint, dash: 4.0, gap: 4.0);
        final nodePaint = Paint()
          ..color = color
          ..style = PaintingStyle.fill;
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(4.5, size.height * 0.66),
            width: 4.5,
            height: 4.5,
          ),
          nodePaint,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(size.width - 4.5, size.height * 0.34),
            width: 4.5,
            height: 4.5,
          ),
          nodePaint,
        );
        break;

      case StudioBrushCategory.smudge:
        for (final metric in path.computeMetrics()) {
          const steps = 28;
          for (int i = 0; i <= steps; i++) {
            final t = i / steps;
            final tangent = metric.getTangentForOffset(metric.length * t);
            if (tangent == null) continue;
            final alpha = (1.0 - t * 0.82).clamp(0.1, 0.95);
            final p = Paint()
              ..color = color.withValues(alpha: alpha)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.6 + t * 3.0);
            canvas.drawCircle(tangent.position, 2.2 + t * 2.4, p);
          }
        }
        break;

      case StudioBrushCategory.blurTool:
        for (final metric in path.computeMetrics()) {
          const steps = 18;
          for (int i = 0; i <= steps; i++) {
            final t = i / steps;
            final tangent = metric.getTangentForOffset(metric.length * t);
            if (tangent == null) continue;
            final p = Paint()
              ..color = color.withValues(alpha: 0.75 - t * 0.35)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.4 + t * 4.2);
            canvas.drawCircle(tangent.position, 2.6 + t * 2.0, p);
          }
        }
        break;

      case StudioBrushCategory.bucketFill:
        final blob = Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset(size.width * 0.5, size.height * 0.5),
                width: size.width * 0.58,
                height: size.height * 0.58,
              ),
              const Radius.circular(6),
            ),
          );
        canvas.drawPath(
          blob,
          Paint()
            ..color = color.withValues(alpha: 0.85)
            ..style = PaintingStyle.fill,
        );
        break;

      case StudioBrushCategory.lassoFill:
        final ovalRect = Rect.fromCenter(
          center: Offset(size.width * 0.5, size.height * 0.5),
          width: size.width * 0.62,
          height: size.height * 0.62,
        );
        final oval = Path()..addOval(ovalRect);
        canvas.drawPath(
          oval,
          Paint()
            ..color = color.withValues(alpha: 0.35)
            ..style = PaintingStyle.fill,
        );
        _paintDashedPath(
          canvas,
          oval,
          Paint()
            ..color = color.withValues(alpha: 0.9)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
          dash: 4.0,
          gap: 3.0,
        );
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _StudioBrushPreviewPainter oldDelegate) =>
      oldDelegate.brush != brush ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}
