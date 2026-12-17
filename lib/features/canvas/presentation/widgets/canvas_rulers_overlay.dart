import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:uuid/uuid.dart';

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/viewport.dart' as canvas_model;
import '../../domain/canvas_precision.dart';
import '../../state/canvas_precision_provider.dart';
import '../painters/grid_painter.dart';

/// Interactive CAD/Figma-style canvas rulers, live cursor crosshair guides,
/// point-to-point engineering caliper, and draggable full-span guides.
///
/// - Drag downward from the top ruler to pull out a horizontal guide, or
///   double-click the top/left ruler strip to drop a guide at that tick.
/// - Toggle vertical & horizontal cursor crosshair guides to project live
///   coordinates across both rulers anywhere on the canvas.
/// - Switch engineering units (`px`, `mm`, `cm`, `m`, `ft`), drawing scales
///   (`1:20`, `1:50`, `1:100`, `1:200`, ...), datum origin `(0,0)`, or
///   point-to-point measure mode directly from the ruler HUD or corner menu.
class CanvasRulersAndGuidesOverlay extends ConsumerStatefulWidget {
  static const double rulerSize = 26.0;
  static const Color guideAccentColor = Color(0xFFD946EF);

  final String projectId;
  final canvas_model.Viewport viewport;
  final Size canvasSize;
  final bool readOnly;
  final double topInset;
  final double leftInset;
  final ValueListenable<Offset?>? cursorScreenPositionListenable;
  final Rect? selectionWorldBounds;
  final VoidCallback onOpenPrecisionSettings;

  const CanvasRulersAndGuidesOverlay({
    super.key,
    required this.projectId,
    required this.viewport,
    required this.canvasSize,
    required this.readOnly,
    required this.onOpenPrecisionSettings,
    this.topInset = 0.0,
    this.leftInset = 0.0,
    this.cursorScreenPositionListenable,
    this.selectionWorldBounds,
  });

  @override
  ConsumerState<CanvasRulersAndGuidesOverlay> createState() =>
      _CanvasRulersAndGuidesOverlayState();
}

class _CanvasRulersAndGuidesOverlayState
    extends ConsumerState<CanvasRulersAndGuidesOverlay> {
  final GlobalKey _overlayKey = GlobalKey();
  late final ValueNotifier<Offset?> _fallbackCursorNotifier =
      ValueNotifier<Offset?>(null);

  CanvasGuide? _draggingGuide;
  bool _isDraggingNewGuide = false;
  bool _isDeletingDrag = false;
  Offset? _lastTapDownLocal;
  bool _measureModeActive = false;
  Offset? _measureAnchorWorld;

  ValueListenable<Offset?> get _cursorListenable =>
      widget.cursorScreenPositionListenable ?? _fallbackCursorNotifier;

  @override
  void dispose() {
    _fallbackCursorNotifier.dispose();
    super.dispose();
  }

  Offset _toOverlayLocal(Offset globalPosition) {
    final renderBox =
        _overlayKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return globalPosition;
    return renderBox.globalToLocal(globalPosition);
  }

  double _worldForAxis(CanvasGuideAxis axis, Offset localPos) {
    final vp = widget.viewport;
    final zoom = vp.zoom <= 0 ? 1.0 : vp.zoom;
    return axis == CanvasGuideAxis.vertical
        ? (localPos.dx - vp.x) / zoom
        : (localPos.dy - vp.y) / zoom;
  }

  Offset _toWorld(Offset localPos) {
    final vp = widget.viewport;
    final zoom = vp.zoom <= 0 ? 1.0 : vp.zoom;
    return Offset((localPos.dx - vp.x) / zoom, (localPos.dy - vp.y) / zoom);
  }

  bool _isOverRuler(CanvasGuideAxis axis, Offset localPos) {
    return axis == CanvasGuideAxis.vertical
        ? localPos.dx <=
              widget.leftInset + CanvasRulersAndGuidesOverlay.rulerSize
        : localPos.dy <=
              widget.topInset + CanvasRulersAndGuidesOverlay.rulerSize;
  }

  void _startNewGuideDrag(CanvasGuideAxis axis, Offset globalPosition) {
    if (widget.readOnly) return;
    final local = _toOverlayLocal(globalPosition);
    setState(() {
      _isDraggingNewGuide = true;
      _isDeletingDrag = _isOverRuler(axis, local);
      _draggingGuide = CanvasGuide(
        id: const Uuid().v4(),
        axis: axis,
        position: _worldForAxis(axis, local),
      );
    });
  }

  void _startExistingGuideDrag(CanvasGuide guide, Offset globalPosition) {
    if (widget.readOnly || guide.locked) return;
    final local = _toOverlayLocal(globalPosition);
    setState(() {
      _isDraggingNewGuide = false;
      _isDeletingDrag = _isOverRuler(guide.axis, local);
      _draggingGuide = guide.copyWith(
        position: _worldForAxis(guide.axis, local),
      );
    });
  }

  void _updateGuideDrag(Offset globalPosition) {
    final current = _draggingGuide;
    if (current == null) return;
    final local = _toOverlayLocal(globalPosition);
    setState(() {
      _isDeletingDrag = _isOverRuler(current.axis, local);
      _draggingGuide = current.copyWith(
        position: _worldForAxis(current.axis, local),
      );
    });
  }

  void _finishGuideDrag() {
    final current = _draggingGuide;
    if (current == null) return;
    final notifier = ref.read(
      canvasPrecisionProvider(widget.projectId).notifier,
    );
    if (_isDeletingDrag) {
      if (!_isDraggingNewGuide) {
        notifier.removeGuide(current.id);
      }
    } else if (_isDraggingNewGuide) {
      if (!ref.read(canvasPrecisionProvider(widget.projectId)).guidesVisible) {
        notifier.setGuidesVisible(true);
      }
      notifier.addGuide(current);
    } else {
      notifier.updateGuide(current);
    }
    setState(() {
      _draggingGuide = null;
      _isDraggingNewGuide = false;
      _isDeletingDrag = false;
    });
  }

  void _cancelGuideDrag() {
    if (_draggingGuide == null) return;
    setState(() {
      _draggingGuide = null;
      _isDraggingNewGuide = false;
      _isDeletingDrag = false;
    });
  }

  void _dropGuideAtRulerTap(CanvasGuideAxis axis) {
    if (widget.readOnly || _lastTapDownLocal == null) return;
    final notifier = ref.read(
      canvasPrecisionProvider(widget.projectId).notifier,
    );
    final precision = ref.read(canvasPrecisionProvider(widget.projectId));
    if (!precision.guidesVisible) {
      notifier.setGuidesVisible(true);
    }
    notifier.addGuide(
      CanvasGuide(
        id: const Uuid().v4(),
        axis: axis == CanvasGuideAxis.horizontal
            ? CanvasGuideAxis.vertical
            : CanvasGuideAxis.horizontal,
        position: _worldForAxis(
          axis == CanvasGuideAxis.horizontal
              ? CanvasGuideAxis.vertical
              : CanvasGuideAxis.horizontal,
          _lastTapDownLocal!,
        ),
      ),
    );
  }

  void _toggleMeasureMode() {
    setState(() {
      _measureModeActive = !_measureModeActive;
      if (!_measureModeActive) {
        _measureAnchorWorld = null;
      }
    });
  }

  void _handleFallbackPointer(PointerEvent event) {
    if (widget.cursorScreenPositionListenable != null) return;
    _fallbackCursorNotifier.value = _toOverlayLocal(event.position);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final precision = ref.watch(canvasPrecisionProvider(widget.projectId));
    final showGuides = precision.guidesVisible || _draggingGuide != null;
    final showRulers = precision.rulersVisible;
    final showCrosshair =
        (showRulers && precision.cursorGuidesEnabled) ||
        _measureAnchorWorld != null ||
        _measureModeActive;

    if (!showGuides && !showRulers && !showCrosshair) {
      return const SizedBox.shrink();
    }

    const rSize = CanvasRulersAndGuidesOverlay.rulerSize;
    final topEdge = widget.topInset;
    final leftEdge = widget.leftInset;
    final stripBottom = topEdge + rSize;
    final stripRight = leftEdge + rSize;
    final vp = widget.viewport;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerHover: _handleFallbackPointer,
      onPointerMove: _handleFallbackPointer,
      child: Stack(
        key: _overlayKey,
        fit: StackFit.expand,
        children: [
          // 1. Edge-to-edge user/structural guide lines painter
          IgnorePointer(
            child: CustomPaint(
              painter: CanvasGuidesPainter(
                guides: precision.guides,
                viewport: vp,
                visible: precision.guidesVisible,
                color: CanvasRulersAndGuidesOverlay.guideAccentColor,
                activeGuide: _draggingGuide,
                isDeletingActiveGuide: _isDeletingDrag,
                rulerOriginX: precision.rulerOriginX,
                rulerOriginY: precision.rulerOriginY,
                unit: precision.measurementUnit,
                scaleDenominator: precision.drawingScaleDenominator,
                topInset: topEdge,
                leftInset: leftEdge,
                rulerSize: rSize,
                showLabels: showRulers,
              ),
              size: Size.infinite,
            ),
          ),

          // 2. Live cursor crosshair guides & point-to-point engineering span painter
          if (showCrosshair)
            IgnorePointer(
              child: CustomPaint(
                key: const ValueKey('canvas-cursor-crosshair-paint'),
                painter: CanvasCursorCrosshairPainter(
                  cursorScreenListenable: _cursorListenable,
                  viewport: vp,
                  crosshairEnabled: precision.cursorGuidesEnabled && showRulers,
                  rulersVisible: showRulers,
                  topInset: topEdge,
                  leftInset: leftEdge,
                  rulerSize: rSize,
                  originX: precision.rulerOriginX,
                  originY: precision.rulerOriginY,
                  unit: precision.measurementUnit,
                  scaleDenominator: precision.drawingScaleDenominator,
                  accentColor: tokens.accent,
                  measureAnchorWorld: _measureAnchorWorld,
                ),
                size: Size.infinite,
              ),
            ),

          // 3. Interactive measure caliper tap surface when Measure mode is toggled ON
          if (showRulers && _measureModeActive)
            Positioned(
              left: stripRight,
              top: stripBottom,
              right: 0,
              bottom: 0,
              child: MouseRegion(
                cursor: SystemMouseCursors.precise,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    if (event.buttons == kSecondaryMouseButton) {
                      setState(() {
                        _measureAnchorWorld = null;
                        _measureModeActive = false;
                      });
                      return;
                    }
                    final local = _toOverlayLocal(event.position);
                    final world = _toWorld(local);
                    setState(() {
                      if (_measureAnchorWorld == null) {
                        _measureAnchorWorld = world;
                      } else {
                        _measureAnchorWorld = null;
                      }
                    });
                  },
                ),
              ),
            ),

          // 4. Interactive hit strips for existing unlocked guide lines
          if (precision.guidesVisible &&
              !widget.readOnly &&
              !_measureModeActive)
            for (final guide in precision.guides)
              if (!guide.locked)
                _buildGuideHitStrip(guide, vp, topEdge, leftEdge, rSize),

          // 5. Top & left rulers visual painter (with live cursor needles & selection band)
          if (showRulers)
            IgnorePointer(
              child: CustomPaint(
                key: const ValueKey('canvas-rulers-paint'),
                painter: CanvasRulersPainter(
                  viewport: vp,
                  visible: true,
                  backgroundColor: tokens.panelElevated.withValues(alpha: 0.96),
                  foregroundColor: tokens.textMuted,
                  borderColor: tokens.panelBorder,
                  accentColor: tokens.accent,
                  rulerSize: rSize,
                  topInset: topEdge,
                  leftInset: leftEdge,
                  originX: precision.rulerOriginX,
                  originY: precision.rulerOriginY,
                  unit: precision.measurementUnit,
                  scaleDenominator: precision.drawingScaleDenominator,
                  selectionWorldBounds: widget.selectionWorldBounds,
                  cursorScreenListenable: precision.cursorGuidesEnabled
                      ? _cursorListenable
                      : null,
                ),
                size: Size.infinite,
              ),
            ),

          // 6. Top horizontal ruler drag zone -> pulls out horizontal guide (double-tap drops vertical axis)
          if (showRulers && !widget.readOnly)
            Positioned(
              left: stripRight,
              right: 0,
              top: topEdge,
              height: rSize,
              child: Tooltip(
                message:
                    'Drag down for horizontal guide; double-click to drop vertical axis',
                waitDuration: const Duration(milliseconds: 600),
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeRow,
                  child: GestureDetector(
                    key: const ValueKey('canvas-top-ruler-drag-zone'),
                    behavior: HitTestBehavior.opaque,
                    onDoubleTapDown: (details) => _lastTapDownLocal =
                        _toOverlayLocal(details.globalPosition),
                    onDoubleTap: () =>
                        _dropGuideAtRulerTap(CanvasGuideAxis.horizontal),
                    onPanStart: (details) => _startNewGuideDrag(
                      CanvasGuideAxis.horizontal,
                      details.globalPosition,
                    ),
                    onPanUpdate: (details) =>
                        _updateGuideDrag(details.globalPosition),
                    onPanEnd: (_) => _finishGuideDrag(),
                    onPanCancel: _cancelGuideDrag,
                  ),
                ),
              ),
            ),

          // 7. Left vertical ruler drag zone -> pulls out vertical guide (double-tap drops horizontal axis)
          if (showRulers && !widget.readOnly)
            Positioned(
              left: leftEdge,
              top: stripBottom,
              bottom: 0,
              width: rSize,
              child: Tooltip(
                message:
                    'Drag right for vertical guide; double-click to drop horizontal axis',
                waitDuration: const Duration(milliseconds: 600),
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeColumn,
                  child: GestureDetector(
                    key: const ValueKey('canvas-left-ruler-drag-zone'),
                    behavior: HitTestBehavior.opaque,
                    onDoubleTapDown: (details) => _lastTapDownLocal =
                        _toOverlayLocal(details.globalPosition),
                    onDoubleTap: () =>
                        _dropGuideAtRulerTap(CanvasGuideAxis.vertical),
                    onPanStart: (details) => _startNewGuideDrag(
                      CanvasGuideAxis.vertical,
                      details.globalPosition,
                    ),
                    onPanUpdate: (details) =>
                        _updateGuideDrag(details.globalPosition),
                    onPanEnd: (_) => _finishGuideDrag(),
                    onPanCancel: _cancelGuideDrag,
                  ),
                ),
              ),
            ),

          // 8. Top-left ruler corner settings menu (inset cleanly inside active bezels)
          if (showRulers)
            Positioned(
              left: leftEdge,
              top: topEdge,
              width: rSize,
              height: rSize,
              child: _buildCornerSettingsButton(context, tokens, precision),
            ),

          // 9. Compact engineering ruler HUD bar (unit, scale, live coords, selection m2, caliper)
          if (showRulers && widget.canvasSize.width > stripRight + 220)
            Positioned(
              left: stripRight + AppSpacing.sm,
              top: stripBottom + AppSpacing.xs,
              child: _buildEngineeringHud(context, tokens, precision, vp),
            ),
        ],
      ),
    );
  }

  Widget _buildEngineeringHud(
    BuildContext context,
    AppTokens tokens,
    CanvasPrecisionState precision,
    canvas_model.Viewport vp,
  ) {
    final notifier = ref.read(
      canvasPrecisionProvider(widget.projectId).notifier,
    );
    final compactHud = widget.canvasSize.width < 680;
    final unitScaleText = precision.measurementUnit.usesArchitecturalScale
        ? '${precision.measurementUnit.shortLabel} 1:${precision.drawingScaleDenominator}'
        : precision.measurementUnit.shortLabel;
    final selection = widget.selectionWorldBounds;
    final selectionSummary = selection == null
        ? null
        : '${CanvasPrecisionMath.formatMeasurement(selection.width, unit: precision.measurementUnit, scaleDenominator: precision.drawingScaleDenominator)} x '
              '${CanvasPrecisionMath.formatMeasurement(selection.height, unit: precision.measurementUnit, scaleDenominator: precision.drawingScaleDenominator)} '
              '(${CanvasPrecisionMath.formatArea(selection.width, selection.height, unit: precision.measurementUnit, scaleDenominator: precision.drawingScaleDenominator)})';

    return DecoratedBox(
      key: const ValueKey('canvas-ruler-engineering-hud'),
      decoration: BoxDecoration(
        color: tokens.panelElevated.withValues(alpha: 0.94),
        border: Border.all(color: tokens.panelBorder),
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: 2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            UiMenuButton<({CanvasMeasurementUnit unit, int scale})>(
              buttonKey: const ValueKey('canvas-ruler-unit-scale'),
              tooltip: 'Engineering unit and drawing scale',
              trigger: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: 4,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.ruler, size: 13, color: tokens.accent),
                    const SizedBox(width: 4),
                    Text(
                      unitScaleText,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              onSelected: (choice) {
                notifier.setMeasurementUnit(choice.unit);
                notifier.setDrawingScaleDenominator(choice.scale);
              },
              items: const [
                UiMenuAction(
                  value: (unit: CanvasMeasurementUnit.m, scale: 100),
                  label: 'Meters (m)  1:100 Architectural',
                  icon: LucideIcons.building2,
                ),
                UiMenuAction(
                  value: (unit: CanvasMeasurementUnit.m, scale: 50),
                  label: 'Meters (m)  1:50 Interior Detail',
                  icon: LucideIcons.ruler,
                ),
                UiMenuAction(
                  value: (unit: CanvasMeasurementUnit.m, scale: 200),
                  label: 'Meters (m)  1:200 Site Plan',
                  icon: LucideIcons.map,
                ),
                UiMenuAction(
                  value: (unit: CanvasMeasurementUnit.cm, scale: 50),
                  label: 'Centimeters (cm)  1:50 Section',
                  icon: LucideIcons.ruler,
                ),
                UiMenuAction(
                  value: (unit: CanvasMeasurementUnit.mm, scale: 20),
                  label: 'Millimeters (mm)  1:20 Rebar / Joinery',
                  icon: LucideIcons.ruler,
                ),
                UiMenuAction(
                  value: (unit: CanvasMeasurementUnit.ft, scale: 100),
                  label: 'Feet (ft)  1:100 Imperial Plan',
                  icon: LucideIcons.ruler,
                ),
                UiMenuAction(
                  value: (unit: CanvasMeasurementUnit.px, scale: 1),
                  label: 'Pixels (px)  1:1 Canvas Grid',
                  icon: LucideIcons.grid3x3,
                ),
              ],
            ),
            if (!compactHud) ...[
              Container(
                width: 1,
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                color: tokens.panelBorder,
              ),
              ValueListenableBuilder<Offset?>(
                valueListenable: _cursorListenable,
                builder: (context, cursor, _) {
                  final zoom = vp.zoom <= 0 ? 1.0 : vp.zoom;
                  final wx = cursor == null
                      ? 0.0
                      : (cursor.dx - vp.x) / zoom - precision.rulerOriginX;
                  final wy = cursor == null
                      ? 0.0
                      : (cursor.dy - vp.y) / zoom - precision.rulerOriginY;
                  final xStr = CanvasPrecisionMath.formatNumberForUnit(
                    CanvasPrecisionMath.worldToDisplay(
                      wx,
                      unit: precision.measurementUnit,
                      scaleDenominator: precision.drawingScaleDenominator,
                    ),
                    precision.measurementUnit,
                  );
                  final yStr = CanvasPrecisionMath.formatNumberForUnit(
                    CanvasPrecisionMath.worldToDisplay(
                      wy,
                      unit: precision.measurementUnit,
                      scaleDenominator: precision.drawingScaleDenominator,
                    ),
                    precision.measurementUnit,
                  );
                  return Text(
                    cursor == null
                        ? 'X -  Y -'
                        : 'X $xStr  Y $yStr ${precision.measurementUnit.shortLabel}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  );
                },
              ),
            ],
            if (!compactHud && selectionSummary != null) ...[
              Container(
                width: 1,
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: tokens.panelBorder,
              ),
              Text(
                selectionSummary,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.accent,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
            Container(
              width: 1,
              height: 16,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: tokens.panelBorder,
            ),
            Tooltip(
              message: _measureModeActive
                  ? 'Exit point-to-point distance caliper'
                  : 'Measure distance, slope & area between two points',
              child: InkWell(
                key: const ValueKey('canvas-ruler-measure-toggle'),
                borderRadius: BorderRadius.circular(AppRadius.control - 2),
                onTap: _toggleMeasureMode,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _measureModeActive
                        ? tokens.accent
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.control - 2),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.pencilRuler,
                        size: 13,
                        color: _measureModeActive
                            ? tokens.accentForeground
                            : tokens.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _measureModeActive ? 'Measuring' : 'Measure',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: _measureModeActive
                              ? tokens.accentForeground
                              : tokens.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGuideHitStrip(
    CanvasGuide guide,
    canvas_model.Viewport vp,
    double topEdge,
    double leftEdge,
    double rSize,
  ) {
    const stripThickness = 10.0;
    final notifier = ref.read(
      canvasPrecisionProvider(widget.projectId).notifier,
    );
    if (guide.axis == CanvasGuideAxis.vertical) {
      final screenX = guide.position * vp.zoom + vp.x;
      if (screenX < leftEdge + rSize || screenX > widget.canvasSize.width) {
        return const SizedBox.shrink();
      }
      return Positioned(
        left: screenX - stripThickness / 2,
        top: topEdge + rSize,
        bottom: 0,
        width: stripThickness,
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeColumn,
          child: GestureDetector(
            key: ValueKey('canvas-guide-hit-${guide.id}'),
            behavior: HitTestBehavior.translucent,
            onDoubleTap: () => notifier.removeGuide(guide.id),
            onPanStart: (details) =>
                _startExistingGuideDrag(guide, details.globalPosition),
            onPanUpdate: (details) => _updateGuideDrag(details.globalPosition),
            onPanEnd: (_) => _finishGuideDrag(),
            onPanCancel: _cancelGuideDrag,
          ),
        ),
      );
    } else {
      final screenY = guide.position * vp.zoom + vp.y;
      if (screenY < topEdge + rSize || screenY > widget.canvasSize.height) {
        return const SizedBox.shrink();
      }
      return Positioned(
        left: leftEdge + rSize,
        right: 0,
        top: screenY - stripThickness / 2,
        height: stripThickness,
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeRow,
          child: GestureDetector(
            key: ValueKey('canvas-guide-hit-${guide.id}'),
            behavior: HitTestBehavior.translucent,
            onDoubleTap: () => notifier.removeGuide(guide.id),
            onPanStart: (details) =>
                _startExistingGuideDrag(guide, details.globalPosition),
            onPanUpdate: (details) => _updateGuideDrag(details.globalPosition),
            onPanEnd: (_) => _finishGuideDrag(),
            onPanCancel: _cancelGuideDrag,
          ),
        ),
      );
    }
  }

  Widget _buildCornerSettingsButton(
    BuildContext context,
    AppTokens tokens,
    CanvasPrecisionState precision,
  ) {
    final notifier = ref.read(
      canvasPrecisionProvider(widget.projectId).notifier,
    );
    final hasCustomOrigin =
        precision.rulerOriginX != 0.0 || precision.rulerOriginY != 0.0;
    return UiMenuButton<String>(
      buttonKey: const ValueKey('canvas-ruler-corner-settings'),
      tooltip: 'Rulers, Crosshair & Engineering Settings (Shift+R)',
      trigger: SizedBox.square(
        dimension: AppControlSize.minimumHitTarget,
        child: Center(
          child: Icon(
            LucideIcons.slidersHorizontal,
            size: AppIconSize.compact,
            color: hasCustomOrigin ? tokens.accent : tokens.textMuted,
          ),
        ),
      ),
      onSelected: (action) {
        switch (action) {
          case 'toggle_rulers':
            notifier.toggleRulers();
          case 'toggle_cursor_crosshair':
            notifier.setCursorGuidesEnabled(!precision.cursorGuidesEnabled);
          case 'toggle_guides':
            notifier.setGuidesVisible(!precision.guidesVisible);
          case 'toggle_snap':
            notifier.setSnapMode(
              precision.snapMode == CanvasSnapMode.off
                  ? CanvasSnapMode.all
                  : CanvasSnapMode.off,
            );
          case 'set_origin_center':
            final vp = widget.viewport;
            final zoom = vp.zoom <= 0 ? 1.0 : vp.zoom;
            final centerWorld = Offset(
              (widget.canvasSize.width / 2 - vp.x) / zoom,
              (widget.canvasSize.height / 2 - vp.y) / zoom,
            );
            notifier.setRulerOrigin(centerWorld);
          case 'reset_origin':
            notifier.resetRulerOrigin();
          case 'add_structural_grid':
            if (precision.measurementUnit == CanvasMeasurementUnit.px) {
              notifier.setMeasurementUnit(CanvasMeasurementUnit.m);
              notifier.setDrawingScaleDenominator(100);
            }
            notifier.addStructuralGrid(
              columns: 4,
              rows: 3,
              bayWidthDisplay: 4.0,
              bayDepthDisplay: 4.0,
            );
          case 'clear_guides':
            notifier.clearGuides();
          case 'open_precision':
            widget.onOpenPrecisionSettings();
        }
      },
      items: [
        _checkMenuAction(
          value: 'toggle_rulers',
          label: 'Show Rulers (Shift+R)',
          checked: precision.rulersVisible,
        ),
        _checkMenuAction(
          value: 'toggle_cursor_crosshair',
          label: 'Cursor Crosshair Guides',
          checked: precision.cursorGuidesEnabled,
        ),
        _checkMenuAction(
          value: 'toggle_guides',
          label: 'Show Guides',
          checked: precision.guidesVisible,
        ),
        _checkMenuAction(
          value: 'toggle_snap',
          label: 'Snap to Guides & Grid',
          checked: precision.snapMode != CanvasSnapMode.off,
        ),
        const UiMenuAction<String>(
          value: 'set_origin_center',
          label: 'Set Datum (0,0) at Center',
          icon: LucideIcons.crosshair,
          height: AppControlSize.minimumHitTarget,
          separatorBefore: true,
        ),
        if (hasCustomOrigin)
          const UiMenuAction<String>(
            value: 'reset_origin',
            label: 'Reset Datum Origin (0,0)',
            icon: LucideIcons.rotateCcw,
            height: AppControlSize.minimumHitTarget,
          ),
        if (!widget.readOnly)
          const UiMenuAction<String>(
            value: 'add_structural_grid',
            label: 'Add Structural Bay Grid (4x3 @ 4m)',
            icon: LucideIcons.grid3x3,
            height: AppControlSize.minimumHitTarget,
          ),
        if (precision.guides.isNotEmpty)
          UiMenuAction<String>(
            value: 'clear_guides',
            label: 'Clear Guides (${precision.guides.length})',
            icon: LucideIcons.layers,
            height: AppControlSize.minimumHitTarget,
          ),
        const UiMenuAction<String>(
          value: 'open_precision',
          label: 'Rulers & Grid Settings...',
          icon: LucideIcons.slidersHorizontal,
          height: AppControlSize.minimumHitTarget,
          separatorBefore: true,
        ),
      ],
    );
  }

  UiMenuAction<String> _checkMenuAction({
    required String value,
    required String label,
    required bool checked,
  }) => UiMenuAction<String>(
    value: value,
    label: label,
    icon: checked ? LucideIcons.squareCheckBig : LucideIcons.square,
    height: AppControlSize.minimumHitTarget,
    child: Row(
      children: [
        Icon(
          checked ? LucideIcons.squareCheckBig : LucideIcons.square,
          size: 16,
        ),
        const SizedBox(width: 8),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ],
    ),
  );
}
