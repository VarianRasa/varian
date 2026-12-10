import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/viewport.dart' as canvas_model;
import '../../domain/canvas_precision.dart';
import '../../state/canvas_precision_provider.dart';
import '../painters/grid_painter.dart';

/// Interactive Figma/Wonder-style canvas rulers and draggable full-span guides.
///
/// - Drag downward from the top ruler to pull out a full-span horizontal guide.
/// - Drag rightward from the left ruler to pull out a full-span vertical guide.
/// - Drag any existing unlocked guide line to reposition it, or drag it back
///   onto its ruler (or double-click it) to remove it.
/// - Click the top-left corner icon for quick ruler/guide settings.
class CanvasRulersAndGuidesOverlay extends ConsumerStatefulWidget {
  static const double rulerSize = 24.0;
  static const Color guideAccentColor = Color(0xFFD946EF);

  final String projectId;
  final canvas_model.Viewport viewport;
  final Size canvasSize;
  final bool readOnly;
  final VoidCallback onOpenPrecisionSettings;

  const CanvasRulersAndGuidesOverlay({
    super.key,
    required this.projectId,
    required this.viewport,
    required this.canvasSize,
    required this.readOnly,
    required this.onOpenPrecisionSettings,
  });

  @override
  ConsumerState<CanvasRulersAndGuidesOverlay> createState() =>
      _CanvasRulersAndGuidesOverlayState();
}

class _CanvasRulersAndGuidesOverlayState
    extends ConsumerState<CanvasRulersAndGuidesOverlay> {
  final GlobalKey _overlayKey = GlobalKey();
  CanvasGuide? _draggingGuide;
  bool _isDraggingNewGuide = false;
  bool _isDeletingDrag = false;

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

  bool _isOverRuler(CanvasGuideAxis axis, Offset localPos) {
    return axis == CanvasGuideAxis.vertical
        ? localPos.dx <= CanvasRulersAndGuidesOverlay.rulerSize
        : localPos.dy <= CanvasRulersAndGuidesOverlay.rulerSize;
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

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final precision = ref.watch(canvasPrecisionProvider(widget.projectId));
    final showGuides = precision.guidesVisible || _draggingGuide != null;
    final showRulers = precision.rulersVisible;

    if (!showGuides && !showRulers) {
      return const SizedBox.shrink();
    }

    const rSize = CanvasRulersAndGuidesOverlay.rulerSize;
    final vp = widget.viewport;

    return Stack(
      key: _overlayKey,
      fit: StackFit.expand,
      children: [
        // 1. Edge-to-edge guide lines painter
        IgnorePointer(
          child: CustomPaint(
            painter: CanvasGuidesPainter(
              guides: precision.guides,
              viewport: vp,
              visible: precision.guidesVisible,
              color: CanvasRulersAndGuidesOverlay.guideAccentColor,
              activeGuide: _draggingGuide,
              isDeletingActiveGuide: _isDeletingDrag,
            ),
            size: Size.infinite,
          ),
        ),

        // 2. Interactive hit strips for existing unlocked guide lines
        if (precision.guidesVisible && !widget.readOnly)
          for (final guide in precision.guides)
            if (!guide.locked) _buildGuideHitStrip(guide, vp, rSize),

        // 3. Top & left rulers visual painter
        if (showRulers)
          IgnorePointer(
            child: CustomPaint(
              painter: CanvasRulersPainter(
                viewport: vp,
                visible: true,
                backgroundColor: tokens.panelElevated.withValues(alpha: 0.94),
                foregroundColor: tokens.textMuted,
                borderColor: tokens.panelBorder,
                rulerSize: rSize,
              ),
              size: Size.infinite,
            ),
          ),

        // 4. Top horizontal ruler drag zone -> pulls out horizontal guide
        if (showRulers && !widget.readOnly)
          Positioned(
            left: rSize,
            right: 0,
            top: 0,
            height: rSize,
            child: Tooltip(
              message: 'Drag down to create horizontal guide',
              waitDuration: const Duration(milliseconds: 600),
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeRow,
                child: GestureDetector(
                  key: const ValueKey('canvas-top-ruler-drag-zone'),
                  behavior: HitTestBehavior.opaque,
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

        // 5. Left vertical ruler drag zone -> pulls out vertical guide
        if (showRulers && !widget.readOnly)
          Positioned(
            left: 0,
            top: rSize,
            bottom: 0,
            width: rSize,
            child: Tooltip(
              message: 'Drag right to create vertical guide',
              waitDuration: const Duration(milliseconds: 600),
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: GestureDetector(
                  key: const ValueKey('canvas-left-ruler-drag-zone'),
                  behavior: HitTestBehavior.opaque,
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

        // 6. Top-left ruler corner settings menu
        if (showRulers)
          Positioned(
            left: 0,
            top: 0,
            width: rSize,
            height: rSize,
            child: _buildCornerSettingsButton(context, tokens, precision),
          ),
      ],
    );
  }

  Widget _buildGuideHitStrip(
    CanvasGuide guide,
    canvas_model.Viewport vp,
    double rSize,
  ) {
    const stripThickness = 10.0;
    final notifier = ref.read(
      canvasPrecisionProvider(widget.projectId).notifier,
    );
    if (guide.axis == CanvasGuideAxis.vertical) {
      final screenX = guide.position * vp.zoom + vp.x;
      if (screenX < rSize || screenX > widget.canvasSize.width) {
        return const SizedBox.shrink();
      }
      return Positioned(
        left: screenX - stripThickness / 2,
        top: rSize,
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
      if (screenY < rSize || screenY > widget.canvasSize.height) {
        return const SizedBox.shrink();
      }
      return Positioned(
        left: rSize,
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
    return UiMenuButton<String>(
      buttonKey: const ValueKey('canvas-ruler-corner-settings'),
      tooltip: 'Rulers & Guides Settings (Shift+R)',
      trigger: SizedBox.square(
        dimension: AppControlSize.minimumHitTarget,
        child: Center(
          child: Icon(
            LucideIcons.slidersHorizontal,
            size: AppIconSize.compact,
            color: tokens.textMuted,
          ),
        ),
      ),
      onSelected: (action) {
        switch (action) {
          case 'toggle_rulers':
            notifier.toggleRulers();
          case 'toggle_guides':
            notifier.setGuidesVisible(!precision.guidesVisible);
          case 'toggle_snap':
            notifier.setSnapMode(
              precision.snapMode == CanvasSnapMode.off
                  ? CanvasSnapMode.all
                  : CanvasSnapMode.off,
            );
          case 'clear_guides':
            notifier.clearGuides();
          case 'open_precision':
            widget.onOpenPrecisionSettings();
        }
      },
      items: [
        UiMenuAction<String>(
          value: 'toggle_rulers',
          label: 'Show Rulers (Shift+R)',
          icon: precision.rulersVisible
              ? LucideIcons.squareCheckBig
              : LucideIcons.square,
          height: AppControlSize.minimumHitTarget,
          child: Row(
            children: [
              Icon(
                precision.rulersVisible
                    ? LucideIcons.squareCheckBig
                    : LucideIcons.square,
                size: 16,
              ),
              const SizedBox(width: 8),
              const Flexible(
                child: Text(
                  'Show Rulers (Shift+R)',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        UiMenuAction<String>(
          value: 'toggle_guides',
          label: 'Show Guides',
          icon: precision.guidesVisible
              ? LucideIcons.squareCheckBig
              : LucideIcons.square,
          height: AppControlSize.minimumHitTarget,
          child: Row(
            children: [
              Icon(
                precision.guidesVisible
                    ? LucideIcons.squareCheckBig
                    : LucideIcons.square,
                size: 16,
              ),
              const SizedBox(width: 8),
              const Flexible(
                child: Text('Show Guides', overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
        UiMenuAction<String>(
          value: 'toggle_snap',
          label: 'Snap to Guides & Grid',
          icon: precision.snapMode != CanvasSnapMode.off
              ? LucideIcons.squareCheckBig
              : LucideIcons.square,
          height: AppControlSize.minimumHitTarget,
          child: Row(
            children: [
              Icon(
                precision.snapMode != CanvasSnapMode.off
                    ? LucideIcons.squareCheckBig
                    : LucideIcons.square,
                size: 16,
              ),
              const SizedBox(width: 8),
              const Flexible(
                child: Text(
                  'Snap to Guides & Grid',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        if (precision.guides.isNotEmpty)
          UiMenuAction<String>(
            value: 'clear_guides',
            label: 'Clear Guides (${precision.guides.length})',
            icon: LucideIcons.layers,
            height: AppControlSize.minimumHitTarget,
            child: Row(
              children: [
                const Icon(LucideIcons.layers, size: 16),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Clear Guides (${precision.guides.length})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        UiMenuAction<String>(
          value: 'open_precision',
          label: 'Rulers & Grid Settings...',
          icon: LucideIcons.slidersHorizontal,
          height: AppControlSize.minimumHitTarget,
          separatorBefore: true,
          child: Row(
            children: [
              Icon(LucideIcons.slidersHorizontal, size: 16),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Rulers & Grid Settings...',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
