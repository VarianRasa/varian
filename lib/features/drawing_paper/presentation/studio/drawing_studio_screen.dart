import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_tool_cursor.dart';
import 'package:varian/features/canvas/presentation/widgets/workspace_studio_switcher.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';
import 'package:varian/features/drawing_paper/domain/models/raster_edit_operation.dart';
import 'package:varian/features/drawing_paper/domain/models/ruler_guide.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';
import 'package:varian/features/drawing_paper/domain/models/studio_item_selection.dart';
import 'package:varian/features/drawing_paper/domain/services/color_harmony_service.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_paint_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/quick_shape_recognizer.dart';
import 'package:varian/features/drawing_paper/domain/services/raster_canvas_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/studio_item_selection_service.dart';
import 'package:varian/features/drawing_paper/domain/services/stylus_input_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/transform_warp_service.dart';
import '../../domain/services/stroke_stabilizer.dart';
import '../../state/drawing_paper_provider.dart';
import 'feather_3d_canvas.dart';
import 'painters/studio_brush_cursor_painter.dart';
import 'painters/studio_workspace_painter.dart';
import 'widgets/animation_assist_bar.dart';
import 'widgets/brush_studio_dialog.dart';
import 'widgets/publish_artwork_dialog.dart';
import 'widgets/reference_window.dart';
import 'widgets/studio_brush_settings_bar.dart';
import 'widgets/studio_canvas_side_sliders.dart';
import 'widgets/studio_color_panel.dart';
import 'widgets/studio_filter_dialog.dart';
import 'widgets/studio_layer_panel.dart';
import 'widgets/studio_left_toolbar.dart';
import 'widgets/studio_quick_menu_overlay.dart';
import 'widgets/studio_shortcuts_dialog.dart';
import 'widgets/studio_top_bar.dart';

enum _ItemTransformHandle {
  topLeft,
  top,
  topRight,
  left,
  right,
  bottomLeft,
  bottom,
  bottomRight,
  rotation,
}

class DrawingStudioScreen extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;
  final Function(DrawingPaperPayload updatedPayload) onSaveAndExit;
  final ValueChanged<VoidCallback?>? onRegisterDraftFlush;
  final ValueChanged<DrawingPaperPayload>? onLiveDraftChanged;
  final bool embeddedInWorkspace;
  final bool inlineCanvasMode;
  final double leftContentInset;
  final double topContentInset;
  final double bottomContentInset;
  final double rightContentInset;
  final VoidCallback? onExitToInfiniteCanvas;
  final ValueChanged<WorkspaceStudioMode>? onStudioModeChanged;

  const DrawingStudioScreen({
    super.key,
    required this.initialPayload,
    required this.onSaveAndExit,
    this.onRegisterDraftFlush,
    this.onLiveDraftChanged,
    this.embeddedInWorkspace = false,
    this.inlineCanvasMode = false,
    this.leftContentInset = 0.0,
    this.topContentInset = 0.0,
    this.bottomContentInset = 0.0,
    this.rightContentInset = 0.0,
    this.onExitToInfiniteCanvas,
    this.onStudioModeChanged,
  });

  @override
  ConsumerState<DrawingStudioScreen> createState() =>
      _DrawingStudioScreenState();
}

class _DrawingStudioScreenState extends ConsumerState<DrawingStudioScreen> {
  final List<DrawingStrokePoint> _activePoints = [];
  StrokeStabilizer _stabilizer = StrokeStabilizer();
  int? _brushPointer;
  String? _brushStrokeId;
  DrawingStudioState? _brushStrokeState;
  bool _brushIsEraser = false;
  bool _isDrawing = false;
  bool _isPanning = false;
  bool _isSelecting = false;
  bool _spacePressed = false;
  List<Offset> _selectionPoints = [];
  late final List<DrawingPaperPage> _pages;
  late String _activePageId;
  final Map<String, ui.Image> _rasterImages = {};
  final Map<String, double> _rasterImageScales = {};
  final Map<String, int> _decodedRasterRevisions = {};
  final Set<String> _rasterDecodePending = {};
  String? _gesturePageId;
  Offset? _shapeStartPos;
  bool _isTransforming = false;
  Offset? _transformStartPos;
  Offset? _transformCurrentPos;
  Rect? _transformBounds;
  List<Offset>? _transformCagePoints;
  int? _activeCageHandleIndex;
  Offset? _gradientStartPos;
  Offset? _gradientEndPos;
  bool _isLiquifying = false;
  Offset? _liquifyLastPos;
  bool _isItemMarquee = false;
  bool _isItemMoving = false;
  bool _isItemResizing = false;
  bool _isItemRotating = false;
  Offset? _itemMarqueeStart;
  Offset? _itemMarqueeCurrent;
  Offset? _itemDragStart;
  Offset _itemDragDelta = Offset.zero;
  Rect? _itemInitialBounds;
  _ItemTransformHandle? _itemTransformHandle;
  double? _itemLastRotationAngle;
  bool _shiftPressed = false;
  bool _itemGestureAdditive = false;
  final TextEditingController _textController = TextEditingController();
  final FocusNode _textFocusNode = FocusNode();
  TextObjectData? _editingTextObject;
  SpeechBalloon? _editingBalloon;
  bool _editingNewText = false;
  final StylusInputEngine _stylusEngine = StylusInputEngine();
  StylusSample? _lastStylusSample;
  PointerDeviceKind _activePointerKind = PointerDeviceKind.mouse;
  bool _invertedEraserActive = false;
  final Map<int, Offset> _activeTouchPositions = {};
  bool _multiTouchActive = false;
  double _multiTouchLastSpan = 0.0;
  double _multiTouchLastAngle = 0.0;
  Offset _multiTouchLastMidpoint = Offset.zero;
  int _multiTouchMaxCount = 0;
  int _multiTouchStartTimeMs = 0;
  bool _multiTouchMoved = false;
  double _threeFingerScrubDistance = 0.0;
  bool _threeFingerScrubTriggered = false;
  Timer? _quickShapeTimer;
  bool _quickShapeSnapped = false;
  String? _quickShapeToastLabel;
  Offset? _quickShapeAnchorScreenPos;
  final GlobalKey _viewportKey = GlobalKey();
  Offset? _lastPointerPosition;
  Offset? _brushCursorPosition;
  Offset? _pointerDownScreenPosition;

  bool _initializedFit = false;
  Timer? _liveDraftTimer;
  bool _syncingFromCanvasBrush = false;
  final FocusNode _studioKeyboardFocusNode = FocusNode(
    debugLabel: 'Drawing studio shortcuts',
  );

  @override
  void initState() {
    super.initState();
    _pages = DrawingPaperRenderer.workspacePages(widget.initialPayload);
    _activePageId = _pages.first.id;
    widget.onRegisterDraftFlush?.call(_flushDraft);
    if (widget.inlineCanvasMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _syncCanvasBrushToStudio(ref.read(activeBrushConfigProvider));
        _syncCanvasToolToStudio(ref.read(activeToolProvider));
      });
    }
  }

  StudioBrushCategory _studioBrushForCanvasType(BrushType type) {
    final directMatch = StudioBrushCategory.values
        .where((candidate) => candidate.name == type.name)
        .firstOrNull;
    if (directMatch != null) return directMatch;
    return switch (type) {
      BrushType.ink => StudioBrushCategory.inkPen,
      BrushType.pencil => StudioBrushCategory.pencilRough,
      BrushType.highlighter => StudioBrushCategory.highlighter,
      BrushType.calligraphy => StudioBrushCategory.calligraphyNib,
      BrushType.screentone => StudioBrushCategory.screentoneBrush,
      BrushType.eraser => StudioBrushCategory.eraserHard,
      _ => StudioBrushCategory.gPen,
    };
  }

  void _syncCanvasBrushToStudio(
    BrushConfig config, {
    bool activateBrushToolIfSelecting = false,
  }) {
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );
    final current = ref.read(
      drawingStudioProviderFamily(widget.initialPayload),
    );
    _syncingFromCanvasBrush = true;
    try {
      if (current.primaryColor.toARGB32() != config.color.toARGB32()) {
        notifier.setPrimaryColor(config.color);
      }
      if ((current.brushSize - config.strokeWidth).abs() > 0.05) {
        notifier.setBrushSize(config.strokeWidth.clamp(1.0, 200.0));
      }
      if ((current.brushOpacity - config.opacity).abs() > 0.005) {
        notifier.setBrushOpacity(config.opacity.clamp(0.05, 1.0));
      }
      if (config.paintModeActive && !current.payload.scene3d.enabled) {
        switch (config.paintMode) {
          case Feather3DPaintMode.bucketFill:
            notifier.setTool(StudioTool.bucketFill);
          case Feather3DPaintMode.gradient:
            notifier.setTool(StudioTool.gradient);
          case Feather3DPaintMode.wetSmudge:
            notifier.setTool(StudioTool.smudge);
          default:
            notifier.setTool(StudioTool.brush);
            final mappedPaintBrush = switch (config.paintMode) {
              Feather3DPaintMode.oilWet => StudioBrushCategory.wetPaintPlus,
              Feather3DPaintMode.watercolor => StudioBrushCategory.watercolor,
              Feather3DPaintMode.gouache => StudioBrushCategory.bristlesFlat,
              Feather3DPaintMode.acrylic =>
                StudioBrushCategory.bristlesLargeSmooth,
              Feather3DPaintMode.airbrush => StudioBrushCategory.airbrush,
              Feather3DPaintMode.dodgeLight => StudioBrushCategory.fxGlow,
              Feather3DPaintMode.burnShadow => StudioBrushCategory.charcoalSoft,
              Feather3DPaintMode.colorize => StudioBrushCategory.bristlesGlaze,
              _ => StudioBrushCategory.rgbaImpasto,
            };
            if (current.activeEngineConfig != null ||
                current.activeBrush != mappedPaintBrush) {
              notifier.setBrush(mappedPaintBrush);
            }
        }
      } else if (config.engineConfig != null) {
        if (current.activeEngineConfig != config.engineConfig) {
          notifier.setEngineConfig(config.engineConfig!);
        }
      } else {
        final mapped = _studioBrushForCanvasType(config.brushType);
        if (current.activeEngineConfig != null ||
            current.activeBrush != mapped) {
          notifier.setBrush(mapped);
        }
      }
      if (activateBrushToolIfSelecting) {
        final canvasTool = ref.read(activeToolProvider);
        if (canvasTool == CanvasTool.select &&
            ref
                    .read(drawingStudioProviderFamily(widget.initialPayload))
                    .activeTool ==
                StudioTool.brush) {
          ref.read(activeToolProvider.notifier).setTool(CanvasTool.brush);
        }
      }
    } finally {
      _syncingFromCanvasBrush = false;
    }
  }

  void _syncCanvasToolToStudio(CanvasTool tool) {
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );
    final StudioTool? mapped = switch (tool) {
      CanvasTool.brush || CanvasTool.highlight => StudioTool.brush,
      CanvasTool.eraser => StudioTool.eraser,
      CanvasTool.hand => StudioTool.hand,
      CanvasTool.select => StudioTool.itemSelection,
      _ => null,
    };
    if (mapped != null) {
      notifier.setTool(mapped);
    }
    if (tool == CanvasTool.highlight) {
      notifier.setBrush(StudioBrushCategory.highlighter);
    }
  }

  void _scheduleLiveDraftEmit(DrawingStudioState state) {
    if (widget.onLiveDraftChanged == null) return;
    _liveDraftTimer?.cancel();
    _liveDraftTimer = Timer(const Duration(milliseconds: 550), () {
      if (!mounted) return;
      final latest = ref.read(
        drawingStudioProviderFamily(widget.initialPayload),
      );
      _commitActivePage(latest);
      final pages = _pages
          .skip(1)
          .map(
            (page) => page.copyWith(
              payload: page.payload.copyWith(studioPages: const []),
            ),
          )
          .toList();
      final rootPayload = _pages.first.payload.copyWith(studioPages: pages);
      widget.onLiveDraftChanged?.call(rootPayload);
    });
  }

  @override
  void didUpdateWidget(covariant DrawingStudioScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.onRegisterDraftFlush != widget.onRegisterDraftFlush) {
      oldWidget.onRegisterDraftFlush?.call(null);
      widget.onRegisterDraftFlush?.call(_flushDraft);
    }
  }

  void _flushDraft() {
    if (!mounted) return;
    _liveDraftTimer?.cancel();
    _saveWorkspace(
      ref.read(drawingStudioProviderFamily(widget.initialPayload)),
    );
  }

  @override
  void dispose() {
    _liveDraftTimer?.cancel();
    _quickShapeTimer?.cancel();
    widget.onRegisterDraftFlush?.call(null);
    for (final image in _rasterImages.values) {
      image.dispose();
    }
    _textController.dispose();
    _textFocusNode.dispose();
    _studioKeyboardFocusNode.dispose();
    super.dispose();
  }

  void _syncRasterImages(DrawingStudioState state) {
    for (final page in _pages) {
      final revision = page.id == _activePageId
          ? state.payload.rasterRevision
          : page.payload.rasterRevision;
      if (_rasterDecodePending.contains(page.id) ||
          _decodedRasterRevisions[page.id] == revision) {
        continue;
      }

      final isActive = page.id == _activePageId;
      final payload = isActive ? state.payload : page.payload;
      final hasEngineStrokes = DrawingPaperRenderer.hasBrushStudioStrokes(
        payload,
      );
      final hasEmbeddedImages = payload.layers.any(
        (l) => l.visible && (l.imageDataBase64?.isNotEmpty ?? false),
      );
      final hasLayerEffects = payload.layers.any(
        (l) => l.visible && l.effects.isActive,
      );
      if (payload.rasterOperations.isEmpty &&
          !hasEngineStrokes &&
          !hasEmbeddedImages &&
          !hasLayerEffects) {
        continue;
      }
      final preview = isActive
          ? (surface: state.rasterSurface, scale: state.rasterPreviewScale)
          : DrawingPaperRenderer.buildRasterPreview(payload);
      _rasterDecodePending.add(page.id);
      unawaited(
        _decodePageRaster(
          page.id,
          revision,
          payload,
          preview.surface,
          preview.scale,
        ),
      );
    }
  }

  Future<void> _decodePageRaster(
    String pageId,
    int revision,
    DrawingPaperPayload payload,
    RasterSurface? fallback,
    double scale,
  ) async {
    try {
      final RasterSurface? surface;
      if (DrawingPaperRenderer.hasBrushStudioStrokes(payload)) {
        surface = (await DrawingPaperRenderer.buildRenderedRasterPreview(
          payload,
          scale: scale,
        )).surface;
      } else {
        surface = fallback;
      }
      if (surface == null || !mounted) return;
      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        Uint8List.fromList(surface.pixels),
        surface.width,
        surface.height,
        ui.PixelFormat.rgba8888,
        completer.complete,
      );
      final image = await completer.future;
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        _rasterImages[pageId]?.dispose();
        _rasterImages[pageId] = image;
        _rasterImageScales[pageId] = scale;
        _decodedRasterRevisions[pageId] = revision;
      });
    } finally {
      _rasterDecodePending.remove(pageId);
    }
  }

  void _capturePointer(PointerEvent event, {bool resetStroke = false}) {
    final state = ref.read(drawingStudioProviderFamily(widget.initialPayload));
    final activeEngine = (_brushStrokeState ?? state).activeEngineConfig;
    if (resetStroke) {
      _stylusEngine.resetStroke();
    }
    final sample = _stylusEngine.capture(
      event,
      settings: state.stylusSettings,
      fineSlowness:
          activeEngine?.myPaint.valueOf(MyPaintSetting.speed1Slowness) ?? 0.04,
      grossSlowness:
          activeEngine?.myPaint.valueOf(MyPaintSetting.speed2Slowness) ?? 0.8,
      directionFilter:
          activeEngine?.myPaint.valueOf(MyPaintSetting.directionFilter) ?? 2.0,
      updateKinematics: event is! PointerHoverEvent,
    );
    _lastStylusSample = sample;
    _activePointerKind = sample.deviceKind;
    _invertedEraserActive = sample.shouldAutoErase;
  }

  DrawingStrokePoint _buildStrokePoint(Offset paperPos) {
    final state = ref.read(drawingStudioProviderFamily(widget.initialPayload));
    return _lastStylusSample?.toStrokePoint(
          paperPos,
          viewRotation: state.viewRotation,
          zoom: state.viewZoom,
        ) ??
        DrawingStrokePoint(x: paperPos.dx, y: paperPos.dy);
  }

  bool _isInkTool(StudioTool tool) =>
      tool == StudioTool.brush || tool == StudioTool.eraser;

  void _startBrushStroke(
    PointerDownEvent event,
    Size viewportSize,
    DrawingStudioState state,
    DrawingStudioNotifier notifier,
  ) {
    if (_spacePressed ||
        !_isInkTool(state.activeTool) ||
        _multiTouchActive ||
        (event.buttons != 0 &&
            (event.buttons & kPrimaryButton) == 0 &&
            !_invertedEraserActive) ||
        !StylusInputEngine.canDrawWithDevice(
          event.kind,
          state.stylusSettings,
        )) {
      return;
    }
    final workspacePos = _screenToWorkspaceCoord(
      event.localPosition,
      viewportSize,
      state,
    );
    final page = _pageAt(workspacePos);
    if (page == null) return;
    if (page.id != _activePageId) _focusPage(page, state, notifier);

    final strokeState = ref.read(
      drawingStudioProviderFamily(widget.initialPayload),
    );
    final point = _buildStrokePoint(workspacePos - page.position);
    _stabilizer = StrokeStabilizer(
      strength: strokeState.activeEngineConfig?.streamline ?? 0.5,
    );
    setState(() {
      _brushPointer = event.pointer;
      _brushStrokeId = 'stroke_${DateTime.now().microsecondsSinceEpoch}';
      _brushStrokeState = strokeState;
      _brushIsEraser =
          _invertedEraserActive ||
          strokeState.activeTool == StudioTool.eraser ||
          strokeState.activeBrush.name.contains('eraser');
      _quickShapeTimer?.cancel();
      _quickShapeSnapped = false;
      _quickShapeToastLabel = null;
      _quickShapeAnchorScreenPos = event.localPosition;
      _activePoints
        ..clear()
        ..add(_stabilizer.addPoint(point));
    });
  }

  void _scheduleQuickShapeDwell(Offset screenPos) {
    final strokeState = _brushStrokeState;
    if (_brushIsEraser ||
        _quickShapeSnapped ||
        strokeState == null ||
        !strokeState.quickShapeEnabled) {
      return;
    }
    if (_quickShapeAnchorScreenPos == null ||
        (screenPos - _quickShapeAnchorScreenPos!).distance > 6.0) {
      _quickShapeAnchorScreenPos = screenPos;
      _quickShapeTimer?.cancel();
      _quickShapeTimer = Timer(const Duration(milliseconds: 420), () {
        if (!mounted || _brushPointer == null || _quickShapeSnapped) return;
        final result = QuickShapeRecognizer.recognize(_activePoints);
        if (result == null) return;
        setState(() {
          _activePoints
            ..clear()
            ..addAll(result.points);
          _quickShapeSnapped = true;
          _quickShapeToastLabel = 'QuickShape · ${result.label}';
        });
      });
    }
  }

  void _finishBrushStroke(
    DrawingStudioNotifier notifier, {
    bool cancel = false,
  }) {
    _quickShapeTimer?.cancel();
    final state = _brushStrokeState;
    if (state == null) return;
    final wasSnapped = _quickShapeSnapped;
    if (!cancel && _activePoints.isNotEmpty) {
      final points = List<DrawingStrokePoint>.of(_activePoints);
      notifier.addStrokeToActiveLayer(
        DrawingStroke(
          id: _brushStrokeId!,
          brush: state.activeBrush,
          color: state.primaryColor,
          size: state.brushSize,
          opacity: state.brushOpacity,
          points: (!wasSnapped && state.enableTaper)
              ? StrokeStabilizer.applyTaper(points)
              : points,
          isEraser: _brushIsEraser,
          toneType: state.activeScreenTone,
          toneFrequency: state.screenToneFrequency,
          toneAngle: state.screenToneAngle,
          engineConfigJson: _brushIsEraser
              ? null
              : state.activeEngineConfig?.toJson(),
        ),
      );
    }
    setState(() {
      _brushPointer = null;
      _brushStrokeId = null;
      _brushStrokeState = null;
      _brushIsEraser = false;
      _quickShapeSnapped = false;
      _quickShapeToastLabel = null;
      _quickShapeAnchorScreenPos = null;
      _activePoints.clear();
    });
  }

  void _handleMultiTouchDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch) return;
    _activeTouchPositions[event.pointer] = event.localPosition;
    final count = _activeTouchPositions.length;
    if (count == 1) {
      _multiTouchMaxCount = 1;
      _multiTouchMoved = false;
      _threeFingerScrubDistance = 0.0;
      _threeFingerScrubTriggered = false;
      _multiTouchStartTimeMs = DateTime.now().millisecondsSinceEpoch;
      return;
    }
    // Second (or third) finger landed: cancel any active single-finger stroke
    // cleanly so pinch/zoom/rotate never leaves stray ink dots.
    _multiTouchActive = true;
    _multiTouchMaxCount = max(_multiTouchMaxCount, count);
    if (_isDrawing) {
      _isDrawing = false;
      setState(() => _activePoints.clear());
    }
    _rebaseMultiTouch();
  }

  void _rebaseMultiTouch() {
    final pts = _activeTouchPositions.values.take(2).toList(growable: false);
    if (pts.length >= 2) {
      _multiTouchLastSpan = (pts[1] - pts[0]).distance;
      _multiTouchLastAngle = atan2(
        pts[1].dy - pts[0].dy,
        pts[1].dx - pts[0].dx,
      );
      _multiTouchLastMidpoint = (pts[0] + pts[1]) * 0.5;
    }
  }

  void _handleMultiTouchMove(
    PointerMoveEvent event,
    DrawingStudioNotifier notifier,
    Size viewportSize,
  ) {
    if (event.kind != PointerDeviceKind.touch ||
        !_activeTouchPositions.containsKey(event.pointer)) {
      return;
    }
    _activeTouchPositions[event.pointer] = event.localPosition;
    if (!_multiTouchActive || _activeTouchPositions.length < 2) return;

    final pts = _activeTouchPositions.values.toList(growable: false);
    final span = (pts[1] - pts[0]).distance;
    final angle = atan2(pts[1].dy - pts[0].dy, pts[1].dx - pts[0].dx);
    final midpoint = (pts[0] + pts[1]) * 0.5;
    final panDelta = midpoint - _multiTouchLastMidpoint;

    if (panDelta.distance > 1.5 || (span - _multiTouchLastSpan).abs() > 2.5) {
      _multiTouchMoved = true;
    }

    // 3-finger horizontal scrub clears the active layer (Procreate-style).
    if (_activeTouchPositions.length >= 3) {
      if (!_threeFingerScrubTriggered &&
          panDelta.dx.abs() > panDelta.dy.abs() * 1.15) {
        _threeFingerScrubDistance += panDelta.dx.abs();
        if (_threeFingerScrubDistance >= 110.0) {
          final currentState = ref.read(
            drawingStudioProviderFamily(widget.initialPayload),
          );
          if (currentState.stylusSettings.twoFingerUndoEnabled) {
            _threeFingerScrubTriggered = true;
            notifier.clearLayerAt(currentState.activeLayerIndex);
            if (mounted) {
              showUiToast(
                context,
                'Active layer cleared (2-finger tap to undo).',
              );
            }
          }
        }
      }
      _multiTouchLastSpan = span;
      _multiTouchLastAngle = angle;
      _multiTouchLastMidpoint = midpoint;
      return;
    }

    if (panDelta != Offset.zero) {
      notifier.panBy(
        panDelta.dx,
        panDelta.dy,
        viewportSize: viewportSize,
        workspaceSize: _workspaceBounds().size,
      );
    }
    if (_multiTouchLastSpan > 12.0 && span > 12.0) {
      final zoomFactor = (span / _multiTouchLastSpan).clamp(0.7, 1.4);
      if ((zoomFactor - 1.0).abs() > 0.005) {
        notifier.zoomBy(
          zoomFactor,
          midpoint,
          viewportSize,
          _workspaceBounds().size,
        );
      }
    }
    var angleDelta = angle - _multiTouchLastAngle;
    while (angleDelta > pi) {
      angleDelta -= pi * 2;
    }
    while (angleDelta < -pi) {
      angleDelta += pi * 2;
    }
    if (angleDelta.abs() > 0.01) {
      final currentRot = ref
          .read(drawingStudioProviderFamily(widget.initialPayload))
          .viewRotation;
      notifier.setViewRotation(currentRot + angleDelta);
    }

    _multiTouchLastSpan = span;
    _multiTouchLastAngle = angle;
    _multiTouchLastMidpoint = midpoint;
  }

  void _handleMultiTouchUp(
    PointerEvent event,
    DrawingStudioNotifier notifier,
    DrawingStudioState state,
  ) {
    if (event.kind != PointerDeviceKind.touch) return;
    if (_activeTouchPositions.remove(event.pointer) == null) return;
    if (event is PointerCancelEvent) _multiTouchMoved = true;
    if (_activeTouchPositions.isNotEmpty) {
      _rebaseMultiTouch();
      return;
    }

    final elapsedMs =
        DateTime.now().millisecondsSinceEpoch - _multiTouchStartTimeMs;
    if (_multiTouchActive &&
        !_multiTouchMoved &&
        !_threeFingerScrubTriggered &&
        elapsedMs < 320 &&
        state.stylusSettings.twoFingerUndoEnabled) {
      if (_multiTouchMaxCount == 2) {
        notifier.undo();
      } else if (_multiTouchMaxCount >= 3) {
        notifier.redo();
      }
    }
    _multiTouchActive = false;
    _multiTouchMoved = false;
    _threeFingerScrubDistance = 0.0;
    _threeFingerScrubTriggered = false;
  }

  bool _usesCustomBrushCursor(StudioTool tool) => switch (tool) {
    StudioTool.brush ||
    StudioTool.eraser ||
    StudioTool.bucketFill ||
    StudioTool.lassoFill ||
    StudioTool.smudge ||
    StudioTool.blur => true,
    _ => false,
  };

  void _updateBrushCursor(Offset position, DrawingStudioState state) {
    _lastPointerPosition = position;
    if (!_usesCustomBrushCursor(state.activeTool)) {
      if (_brushCursorPosition != null) {
        setState(() => _brushCursorPosition = null);
      }
      return;
    }
    if (_brushCursorPosition == position) return;
    setState(() => _brushCursorPosition = position);
  }

  void _clearBrushCursor() {
    _lastPointerPosition = null;
    if (_brushCursorPosition == null) return;
    setState(() => _brushCursorPosition = null);
  }

  KeyEventResult _handleFocusedKeyEvent(FocusNode node, KeyEvent event) =>
      _handleKeyEvent(event) ? KeyEventResult.handled : KeyEventResult.ignored;

  bool _handleKeyEvent(KeyEvent event) {
    final isDown = event is KeyDownEvent;
    final isPressed = isDown || event is KeyRepeatEvent;
    if (event.logicalKey == LogicalKeyboardKey.space) {
      if (_spacePressed != isPressed) {
        setState(() => _spacePressed = isPressed);
      }
    }
    if (event.logicalKey == LogicalKeyboardKey.shiftLeft ||
        event.logicalKey == LogicalKeyboardKey.shiftRight) {
      _shiftPressed = isPressed;
    }

    final isArrowRepeat =
        event is KeyRepeatEvent &&
        (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
            event.logicalKey == LogicalKeyboardKey.arrowRight ||
            event.logicalKey == LogicalKeyboardKey.arrowUp ||
            event.logicalKey == LogicalKeyboardKey.arrowDown);
    if (!isDown && !isArrowRepeat) return false;
    final provider = drawingStudioProviderFamily(widget.initialPayload);
    final currentState = ref.read(provider);
    final notifier = ref.read(provider.notifier);

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      final wasEditing = _editingTextObject != null || _editingBalloon != null;
      if (_editingTextObject != null) {
        _finishInlineTextEdit(notifier, cancel: true);
      } else if (_editingBalloon != null) {
        _finishInlineBalloonEdit(notifier, cancel: true);
      }
      if (wasEditing) return true;
      if (_hasEditableFocus()) return false;
      if (currentState.activeTool == StudioTool.itemSelection) {
        notifier.clearItemSelection();
        return true;
      }
      return false;
    }

    if (_editingTextObject != null || _editingBalloon != null) return false;
    if (_hasEditableFocus()) return false;

    final pressedKeys = HardwareKeyboard.instance.logicalKeysPressed;
    final hasCommandModifier =
        pressedKeys.contains(LogicalKeyboardKey.controlLeft) ||
        pressedKeys.contains(LogicalKeyboardKey.controlRight) ||
        pressedKeys.contains(LogicalKeyboardKey.metaLeft) ||
        pressedKeys.contains(LogicalKeyboardKey.metaRight);
    final hasShiftModifier =
        _shiftPressed ||
        pressedKeys.contains(LogicalKeyboardKey.shiftLeft) ||
        pressedKeys.contains(LogicalKeyboardKey.shiftRight);

    if (hasCommandModifier && event.logicalKey == LogicalKeyboardKey.keyA) {
      notifier.selectAllItems();
      return true;
    }
    if (hasCommandModifier && event.logicalKey == LogicalKeyboardKey.keyC) {
      if (currentState.activeTool == StudioTool.itemSelection) {
        notifier.copySelectedItems();
      } else {
        notifier.copySelection();
      }
      return true;
    }
    if (hasCommandModifier && event.logicalKey == LogicalKeyboardKey.keyX) {
      if (currentState.activeTool == StudioTool.itemSelection) {
        notifier.cutSelectedItems();
      } else {
        notifier.cutSelection();
      }
      return true;
    }
    if (hasCommandModifier && event.logicalKey == LogicalKeyboardKey.keyV) {
      if (currentState.activeTool == StudioTool.itemSelection) {
        notifier.pasteSelectedItems();
      } else {
        notifier.pasteClipboard();
      }
      return true;
    }
    if (hasCommandModifier && event.logicalKey == LogicalKeyboardKey.keyD) {
      if (currentState.activeTool == StudioTool.itemSelection) {
        notifier.duplicateSelectedItems();
        return true;
      }
    }
    if (hasCommandModifier && event.logicalKey == LogicalKeyboardKey.keyZ) {
      if (hasShiftModifier) {
        notifier.redo();
      } else {
        notifier.undo();
      }
      return true;
    }
    if (hasCommandModifier && event.logicalKey == LogicalKeyboardKey.keyY) {
      notifier.redo();
      return true;
    }
    if (currentState.activeTool == StudioTool.itemSelection &&
        (event.logicalKey == LogicalKeyboardKey.delete ||
            event.logicalKey == LogicalKeyboardKey.backspace)) {
      notifier.deleteSelectedItems();
      return true;
    }
    if (currentState.activeTool == StudioTool.itemSelection &&
        currentState.selectedItems.isNotEmpty) {
      final step = hasShiftModifier ? 10.0 : 1.0;
      final delta = switch (event.logicalKey) {
        LogicalKeyboardKey.arrowLeft => Offset(-step, 0),
        LogicalKeyboardKey.arrowRight => Offset(step, 0),
        LogicalKeyboardKey.arrowUp => Offset(0, -step),
        LogicalKeyboardKey.arrowDown => Offset(0, step),
        _ => null,
      };
      if (delta != null) {
        notifier.moveSelectedItems(delta);
        return true;
      }
    }

    if (event.logicalKey == LogicalKeyboardKey.keyV) {
      notifier.setTool(StudioTool.itemSelection);
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyH) {
      notifier.setTool(StudioTool.hand);
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.keyB) {
      notifier.setTool(StudioTool.brush);
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.keyE) {
      notifier.setTool(StudioTool.eraser);
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.keyM) {
      notifier.toggleCanvasFlipH();
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.keyX) {
      notifier.swapColors();
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.keyI) {
      notifier.setTool(StudioTool.eyedropper);
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.keyG) {
      notifier.setTool(StudioTool.gradient);
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.keyL) {
      notifier.setTool(StudioTool.liquify);
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.bracketLeft) {
      notifier.adjustBrushSizeBy(-4.0);
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.bracketRight) {
      notifier.adjustBrushSizeBy(4.0);
      return true;
    } else if (HardwareKeyboard.instance.isAltPressed &&
        event.logicalKey == LogicalKeyboardKey.backspace) {
      notifier.fillActiveSelection();
      return true;
    } else if (event.character == '?' ||
        (hasShiftModifier && event.logicalKey == LogicalKeyboardKey.slash)) {
      unawaited(showStudioShortcutsDialog(context));
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.keyQ) {
      final liveState = ref.read(
        drawingStudioProviderFamily(widget.initialPayload),
      );
      unawaited(
        showStudioQuickMenu(
          context,
          actions: [
            QuickMenuAction(
              label: 'Value',
              icon: shadcn.LucideIcons.contrast,
              active: liveState.valueCheckEnabled,
              onSelect: notifier.toggleValueCheck,
            ),
            QuickMenuAction(
              label: 'Flip H',
              icon: shadcn.LucideIcons.flipHorizontal2,
              active: liveState.canvasFlippedH,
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
                initialPayload: widget.initialPayload,
              ),
            ),
            QuickMenuAction(
              label: 'Filters',
              icon: shadcn.LucideIcons.slidersHorizontal,
              onSelect: () => showStudioFilterDialog(
                context,
                initialPayload: widget.initialPayload,
              ),
            ),
            QuickMenuAction(
              label: 'Publish',
              icon: shadcn.LucideIcons.globe,
              onSelect: () => showPublishArtworkDialog(
                context,
                initialPayload: widget.initialPayload,
              ),
            ),
          ],
        ),
      );
      return true;
    }

    return false;
  }

  bool _hasEditableFocus() =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorStateOfType<EditableTextState>() !=
      null;

  Rect _workspaceBounds() =>
      DrawingPaperRenderer.workspaceBoundsForPages(_pages);

  Offset _screenToWorkspaceCoord(
    Offset screenPos,
    Size viewportSize,
    DrawingStudioState state,
  ) {
    final center = Offset(viewportSize.width / 2, viewportSize.height / 2);
    final relative = screenPos - center - state.viewPan;
    final unrotated = Offset(
      relative.dx * cos(state.viewRotation) +
          relative.dy * sin(state.viewRotation),
      -relative.dx * sin(state.viewRotation) +
          relative.dy * cos(state.viewRotation),
    );
    return unrotated / state.viewZoom + _workspaceBounds().center;
  }

  Offset _screenDeltaToPaperDelta(
    Offset screenDelta,
    DrawingStudioState state,
  ) {
    final unrotated = Offset(
      screenDelta.dx * cos(state.viewRotation) +
          screenDelta.dy * sin(state.viewRotation),
      -screenDelta.dx * sin(state.viewRotation) +
          screenDelta.dy * cos(state.viewRotation),
    );
    return unrotated / state.viewZoom;
  }

  Offset _workspaceToScreenCoord(
    Offset workspacePos,
    Size viewportSize,
    DrawingStudioState state,
  ) {
    final center = Offset(viewportSize.width / 2, viewportSize.height / 2);
    final local = (workspacePos - _workspaceBounds().center) * state.viewZoom;
    final rotated = Offset(
      local.dx * cos(state.viewRotation) - local.dy * sin(state.viewRotation),
      local.dx * sin(state.viewRotation) + local.dy * cos(state.viewRotation),
    );
    return center + state.viewPan + rotated;
  }

  DrawingPaperPage? _pageAt(Offset workspacePos) {
    for (final page in _pages.reversed) {
      final rect = Rect.fromLTWH(
        page.position.dx,
        page.position.dy,
        page.payload.pixelWidth,
        page.payload.pixelHeight,
      );
      if (rect.contains(workspacePos)) return page;
    }
    return null;
  }

  DrawingPaperPage get _activePage =>
      _pages.firstWhere((page) => page.id == _activePageId);

  DrawingPaperPage? _pageById(String? pageId) {
    if (pageId == null) return null;
    for (final page in _pages) {
      if (page.id == pageId) return page;
    }
    return null;
  }

  void _commitActivePage(DrawingStudioState state) {
    final index = _pages.indexWhere((page) => page.id == _activePageId);
    if (index == -1) return;
    _pages[index] = _pages[index].copyWith(
      payload: state.payload.copyWith(studioPages: const []),
    );
  }

  void _focusPage(
    DrawingPaperPage page,
    DrawingStudioState state,
    DrawingStudioNotifier notifier,
  ) {
    if (page.id == _activePageId) return;
    if (_editingTextObject != null) {
      _finishInlineTextEdit(notifier, cancel: true);
    }
    if (_editingBalloon != null) {
      _finishInlineBalloonEdit(notifier, cancel: true);
    }
    _commitActivePage(state);
    setState(() {
      _activePageId = page.id;
      _activePoints.clear();
      _selectionPoints.clear();
      _shapeStartPos = null;
      _isDrawing = false;
      _isSelecting = false;
      _isTransforming = false;
      _gesturePageId = page.id;
    });
    notifier.replacePayload(page.payload);
  }

  Rect _pageRect(DrawingPaperPage page) => Rect.fromLTWH(
    page.position.dx,
    page.position.dy,
    page.payload.pixelWidth,
    page.payload.pixelHeight,
  );

  DrawingPaperPage _pageForWorkspaceSide(Offset direction, Rect bounds) {
    final edgePages = _pages.where((page) {
      final rect = _pageRect(page);
      return direction.dx > 0
          ? (rect.right - bounds.right).abs() <= 0.5
          : direction.dx < 0
          ? (rect.left - bounds.left).abs() <= 0.5
          : direction.dy > 0
          ? (rect.bottom - bounds.bottom).abs() <= 0.5
          : (rect.top - bounds.top).abs() <= 0.5;
    }).toList();
    if (edgePages.isEmpty) return _pages.first;

    edgePages.sort((a, b) {
      final aCenter = _pageRect(a).center;
      final bCenter = _pageRect(b).center;
      final aDistance = direction.dx != 0
          ? (aCenter.dy - bounds.center.dy).abs()
          : (aCenter.dx - bounds.center.dx).abs();
      final bDistance = direction.dx != 0
          ? (bCenter.dy - bounds.center.dy).abs()
          : (bCenter.dx - bounds.center.dx).abs();
      return aDistance.compareTo(bDistance);
    });
    return edgePages.first;
  }

  Offset _workspaceSideAnchor(Rect bounds, Offset direction) => Offset(
    direction.dx > 0
        ? bounds.right + 16
        : direction.dx < 0
        ? bounds.left - 16
        : bounds.center.dx,
    direction.dy > 0
        ? bounds.bottom + 16
        : direction.dy < 0
        ? bounds.top - 16
        : bounds.center.dy,
  );

  DrawingPaperPayload _newStudioPagePayload(DrawingPaperPayload source) {
    return source.copyWith(
      rasterDocumentId: const Uuid().v4(),
      rasterRevision: 0,
      compositePreviewRef: null,
      rasterOperations: const [],
      layers: const [DrawingLayer(id: 'layer_1', name: 'Background Layer')],
      activeLayerIndex: 0,
      activeSelection: null,
      rulers: const [],
      mangaStructure: null,
      studioPages: const [],
    );
  }

  void _addAdjacentPage(
    DrawingPaperPage source,
    Offset direction,
    DrawingStudioState state,
    DrawingStudioNotifier notifier,
  ) {
    _commitActivePage(state);
    final oldWorkspaceBounds = _workspaceBounds();
    final sourcePage = _pageById(source.id) ?? source;
    final size = sourcePage.payload.pixelSize;
    final position = Offset(
      sourcePage.position.dx +
          (direction.dx > 0
              ? size.width
              : direction.dx < 0
              ? -size.width
              : 0),
      sourcePage.position.dy +
          (direction.dy > 0
              ? size.height
              : direction.dy < 0
              ? -size.height
              : 0),
    );
    final page = DrawingPaperPage(
      id: const Uuid().v4(),
      position: position,
      payload: _newStudioPagePayload(sourcePage.payload),
    );
    _pages.add(page);
    final newWorkspaceBounds = _workspaceBounds();
    final panAdjustment =
        (newWorkspaceBounds.center - oldWorkspaceBounds.center) *
        state.viewZoom;
    setState(() {
      _activePageId = page.id;
      _activePoints.clear();
      _gesturePageId = page.id;
    });
    notifier.replacePayload(page.payload);
    notifier.setViewPan(state.viewPan + panAdjustment);
  }

  void _saveWorkspace(DrawingStudioState state) {
    _commitActivePage(state);
    final pages = _pages
        .skip(1)
        .map(
          (page) => page.copyWith(
            payload: page.payload.copyWith(studioPages: const []),
          ),
        )
        .toList();
    final rootPayload = _pages.first.payload.copyWith(studioPages: pages);
    widget.onSaveAndExit(rootPayload);
  }

  List<Widget> _buildPageControls(
    Size viewportSize,
    DrawingStudioState state,
    DrawingStudioNotifier notifier,
  ) {
    const directions = <Offset>[
      Offset(1, 0),
      Offset(-1, 0),
      Offset(0, -1),
      Offset(0, 1),
    ];
    final workspaceBounds = _workspaceBounds();
    return [
      for (final direction in directions)
        _buildPageControl(
          _pageForWorkspaceSide(direction, workspaceBounds),
          direction,
          _workspaceSideAnchor(workspaceBounds, direction),
          viewportSize,
          state,
          notifier,
        ),
    ];
  }

  Widget _buildPageControl(
    DrawingPaperPage page,
    Offset direction,
    Offset anchor,
    Size viewportSize,
    DrawingStudioState state,
    DrawingStudioNotifier notifier,
  ) {
    final screenAnchor = _workspaceToScreenCoord(anchor, viewportSize, state);
    return Positioned(
      left: screenAnchor.dx - AppControlSize.minimumHitTarget / 2,
      top: screenAnchor.dy - AppControlSize.minimumHitTarget / 2,
      child: UiIconButton(
        icon: shadcn.LucideIcons.plus,
        tooltip: 'Add same-size paper',
        size: UiButtonSize.sm,
        onPressed: () => _addAdjacentPage(page, direction, state, notifier),
      ),
    );
  }

  TextObjectData? _textAt(DrawingStudioState state, Offset paperPos) {
    for (final entry in FocusStudioItemCatalog.all(state.payload)) {
      final item = entry.item;
      if (item is TextObjectData &&
          FocusStudioItemGeometry.hitTest(item, paperPos, tolerance: 4.0)) {
        return item;
      }
    }
    return null;
  }

  SpeechBalloon? _balloonAt(DrawingStudioState state, Offset paperPos) {
    for (final entry in FocusStudioItemCatalog.all(state.payload)) {
      final item = entry.item;
      if (item is SpeechBalloon &&
          FocusStudioItemGeometry.hitTest(item, paperPos, tolerance: 4.0)) {
        return item;
      }
    }
    return null;
  }

  void _beginInlineBalloonEdit(SpeechBalloon balloon) {
    _textController.value = TextEditingValue(
      text: balloon.text,
      selection: TextSelection.collapsed(offset: balloon.text.length),
    );
    setState(() => _editingBalloon = balloon);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editingBalloon?.id == balloon.id) {
        _textFocusNode.requestFocus();
      }
    });
  }

  void _finishInlineBalloonEdit(
    DrawingStudioNotifier notifier, {
    bool cancel = false,
  }) {
    final balloon = _editingBalloon;
    if (balloon == null) return;
    if (!cancel && _textController.text.trim().isNotEmpty) {
      notifier.updateSpeechBalloon(
        balloon.copyWith(text: _textController.text),
      );
    }
    setState(() => _editingBalloon = null);
    _textFocusNode.unfocus();
  }

  void _beginInlineTextEdit(Offset paperPos, DrawingStudioState state) {
    final existing = _textAt(state, paperPos);
    final object =
        existing ??
        TextObjectData(
          id: 'text_${DateTime.now().microsecondsSinceEpoch}',
          x: paperPos.dx,
          y: paperPos.dy,
          color: state.primaryColor,
          fontFamily: state.activeFontFamily,
          fontSize: state.activeFontSize,
          isVertical: state.activeTextVertical,
          outlineColor: state.activeTextOutlineColor,
          outlineWidth: state.activeTextOutlineWidth,
        );
    _textController.value = TextEditingValue(
      text: object.text,
      selection: TextSelection.collapsed(offset: object.text.length),
    );
    setState(() {
      _editingTextObject = object;
      _editingNewText = existing == null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editingTextObject?.id == object.id) {
        _textFocusNode.requestFocus();
      }
    });
  }

  void _finishInlineTextEdit(
    DrawingStudioNotifier notifier, {
    bool cancel = false,
  }) {
    final object = _editingTextObject;
    if (object == null) return;
    final text = _textController.text;
    if (!cancel && text.trim().isNotEmpty) {
      final updated = object.copyWith(text: text);
      if (_editingNewText) {
        notifier.addTextToActiveLayer(updated);
      } else {
        notifier.updateTextObject(updated);
      }
    }
    setState(() {
      _editingTextObject = null;
      _editingNewText = false;
    });
    _textFocusNode.unfocus();
  }

  Widget _buildInlineTextEditor(
    TextObjectData object,
    Size viewportSize,
    DrawingStudioState state,
    DrawingStudioNotifier notifier,
  ) {
    final position = _workspaceToScreenCoord(
      _activePage.position + Offset(object.x, object.y),
      viewportSize,
      state,
    );
    final width = max(120.0, object.width * state.viewZoom);
    final height = max(48.0, object.bounds.height * state.viewZoom + 16.0);

    return Positioned(
      left: position.dx,
      top: position.dy,
      width: width,
      height: height,
      child: Transform.rotate(
        angle: state.viewRotation,
        alignment: Alignment.topLeft,
        child: TapRegion(
          onTapOutside: (_) => _finishInlineTextEdit(notifier),
          child: shadcn.TextField(
            key: const ValueKey('drawing-studio-inline-text-editor'),
            controller: _textController,
            focusNode: _textFocusNode,
            autofocus: true,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            maxLines: null,
            expands: true,
            style: TextStyle(
              color: object.color,
              fontFamily: object.fontFamily,
              fontSize: object.fontSize * state.viewZoom,
              fontWeight: object.fontWeight,
            ),
            placeholder: const Text('Type text'),
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: context.appTokens.panel,
              border: Border.all(color: object.color),
            ),
            onSubmitted: (_) => _finishInlineTextEdit(notifier),
          ),
        ),
      ),
    );
  }

  Widget _buildInlineBalloonEditor(
    SpeechBalloon balloon,
    Size viewportSize,
    DrawingStudioState state,
    DrawingStudioNotifier notifier,
  ) {
    final position = _workspaceToScreenCoord(
      _activePage.position + balloon.position,
      viewportSize,
      state,
    );
    return Positioned(
      left: position.dx,
      top: position.dy,
      width: max(64.0, balloon.size.width * state.viewZoom),
      height: max(48.0, balloon.size.height * state.viewZoom),
      child: Transform.rotate(
        angle: state.viewRotation,
        alignment: Alignment.topLeft,
        child: TapRegion(
          onTapOutside: (_) => _finishInlineBalloonEdit(notifier),
          child: shadcn.TextField(
            key: const ValueKey('drawing-studio-inline-balloon-editor'),
            controller: _textController,
            focusNode: _textFocusNode,
            autofocus: true,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            maxLines: null,
            expands: true,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: balloon.textColor,
              fontSize: balloon.fontSize * state.viewZoom,
              fontWeight: FontWeight.bold,
            ),
            placeholder: const Text('Balloon text'),
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: balloon.balloonColor.withValues(alpha: 0.94),
              border: Border.all(color: balloon.borderColor),
            ),
            onSubmitted: (_) => _finishInlineBalloonEdit(notifier),
          ),
        ),
      ),
    );
  }

  FocusStudioItemReference? _itemAt(DrawingStudioState state, Offset paperPos) {
    const hitTolerance = 6.0;
    for (final entry in FocusStudioItemCatalog.editable(state.payload)) {
      if (FocusStudioItemGeometry.hitTest(
        entry.item,
        paperPos,
        tolerance: hitTolerance / state.viewZoom,
      )) {
        return entry.reference;
      }
    }
    return null;
  }

  _ItemTransformHandle? _itemHandleAt(
    Rect bounds,
    Offset paperPos,
    double zoom,
  ) {
    final tolerance = 10.0 / zoom;
    final points = <_ItemTransformHandle, Offset>{
      _ItemTransformHandle.topLeft: bounds.topLeft,
      _ItemTransformHandle.top: Offset(bounds.center.dx, bounds.top),
      _ItemTransformHandle.topRight: bounds.topRight,
      _ItemTransformHandle.left: Offset(bounds.left, bounds.center.dy),
      _ItemTransformHandle.right: Offset(bounds.right, bounds.center.dy),
      _ItemTransformHandle.bottomLeft: bounds.bottomLeft,
      _ItemTransformHandle.bottom: Offset(bounds.center.dx, bounds.bottom),
      _ItemTransformHandle.bottomRight: bounds.bottomRight,
      _ItemTransformHandle.rotation: Offset(
        bounds.center.dx,
        bounds.top - 28.0 / zoom,
      ),
    };
    for (final entry in points.entries) {
      if ((entry.value - paperPos).distance <= tolerance) return entry.key;
    }
    return null;
  }

  Rect _resizeItemBounds(
    Rect initial,
    _ItemTransformHandle handle,
    Offset delta,
  ) {
    var left = initial.left;
    var top = initial.top;
    var right = initial.right;
    var bottom = initial.bottom;
    switch (handle) {
      case _ItemTransformHandle.topLeft:
        left += delta.dx;
        top += delta.dy;
        break;
      case _ItemTransformHandle.top:
        top += delta.dy;
        break;
      case _ItemTransformHandle.topRight:
        right += delta.dx;
        top += delta.dy;
        break;
      case _ItemTransformHandle.left:
        left += delta.dx;
        break;
      case _ItemTransformHandle.right:
        right += delta.dx;
        break;
      case _ItemTransformHandle.bottomLeft:
        left += delta.dx;
        bottom += delta.dy;
        break;
      case _ItemTransformHandle.bottom:
        bottom += delta.dy;
        break;
      case _ItemTransformHandle.bottomRight:
        right += delta.dx;
        bottom += delta.dy;
        break;
      case _ItemTransformHandle.rotation:
        return initial;
    }
    const minimumSize = 2.0;
    if (right - left < minimumSize) {
      if (handle == _ItemTransformHandle.left ||
          handle == _ItemTransformHandle.topLeft ||
          handle == _ItemTransformHandle.bottomLeft) {
        left = right - minimumSize;
      } else {
        right = left + minimumSize;
      }
    }
    if (bottom - top < minimumSize) {
      if (handle == _ItemTransformHandle.top ||
          handle == _ItemTransformHandle.topLeft ||
          handle == _ItemTransformHandle.topRight) {
        top = bottom - minimumSize;
      } else {
        bottom = top + minimumSize;
      }
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }

  double _angleFromCenter(Offset point, Offset center) =>
      atan2(point.dy - center.dy, point.dx - center.dx);

  double _normalizedAngleDelta(double angle) {
    var value = angle;
    while (value > pi) {
      value -= 2 * pi;
    }
    while (value < -pi) {
      value += 2 * pi;
    }
    return value;
  }

  void _beginItemGesture(
    Offset paperPos,
    DrawingStudioState state,
    DrawingStudioNotifier notifier,
  ) {
    _itemMarqueeStart = null;
    _itemMarqueeCurrent = null;
    _itemDragStart = paperPos;
    _itemDragDelta = Offset.zero;
    _itemInitialBounds = notifier.selectedItemsBounds;
    _itemTransformHandle = _itemInitialBounds == null
        ? null
        : _itemHandleAt(_itemInitialBounds!, paperPos, state.viewZoom);
    _itemLastRotationAngle = null;
    _isItemMarquee = false;
    _isItemMoving = false;
    _isItemResizing = false;
    _isItemRotating = false;
    _shiftPressed =
        HardwareKeyboard.instance.logicalKeysPressed.contains(
          LogicalKeyboardKey.shiftLeft,
        ) ||
        HardwareKeyboard.instance.logicalKeysPressed.contains(
          LogicalKeyboardKey.shiftRight,
        );
    _itemGestureAdditive = _shiftPressed;

    if (_itemTransformHandle == _ItemTransformHandle.rotation &&
        _itemInitialBounds != null) {
      _isItemRotating = true;
      _itemLastRotationAngle = _angleFromCenter(
        paperPos,
        _itemInitialBounds!.center,
      );
      notifier.beginItemTransform();
      return;
    }
    if (_itemTransformHandle != null &&
        _itemTransformHandle != _ItemTransformHandle.rotation) {
      _isItemResizing = true;
      notifier.beginItemTransform();
      return;
    }
    final reference = _itemAt(state, paperPos);
    if (reference != null) {
      final alreadySelected = state.selectedItems.contains(reference);
      if (_shiftPressed) {
        notifier.toggleItemSelection(reference);
        return;
      }
      if (!alreadySelected) {
        notifier.selectItems([reference]);
      }
      _isItemMoving = true;
      _itemInitialBounds = notifier.selectedItemsBounds;
      notifier.beginItemTransform();
      return;
    }

    if (!_shiftPressed) notifier.clearItemSelection();
    _isItemMarquee = true;
    _itemMarqueeStart = paperPos;
    _itemMarqueeCurrent = paperPos;
  }

  void _finishItemGesture(DrawingStudioNotifier notifier) {
    notifier.endItemTransform();
    _isItemMarquee = false;
    _isItemMoving = false;
    _isItemResizing = false;
    _isItemRotating = false;
    _itemMarqueeStart = null;
    _itemMarqueeCurrent = null;
    _itemDragStart = null;
    _itemInitialBounds = null;
    _itemTransformHandle = null;
    _itemLastRotationAngle = null;
    _itemGestureAdditive = false;
  }

  void _handleTapUp(
    TapUpDetails details,
    Size viewportSize,
    DrawingStudioState state,
    DrawingStudioNotifier notifier,
  ) {
    if (_spacePressed ||
        _isInkTool(state.activeTool) ||
        (details.kind == PointerDeviceKind.touch && _multiTouchMaxCount > 1)) {
      return;
    }
    final workspacePos = _screenToWorkspaceCoord(
      details.localPosition,
      viewportSize,
      state,
    );
    final page = _pageAt(workspacePos);
    if (page == null) return;
    if (page.id != _activePageId) {
      _focusPage(page, state, notifier);
    }
    final effectiveState = ref.read(
      drawingStudioProviderFamily(widget.initialPayload),
    );

    final paperPos = workspacePos - page.position;

    switch (effectiveState.activeTool) {
      case StudioTool.itemSelection:
        final reference = _itemAt(effectiveState, paperPos);
        if (reference == null) {
          if (!_shiftPressed) notifier.clearItemSelection();
        } else if (_shiftPressed) {
          notifier.toggleItemSelection(reference);
        } else if (!effectiveState.selectedItems.contains(reference)) {
          notifier.selectItems([reference]);
        }
        break;
      case StudioTool.text:
        _beginInlineTextEdit(paperPos, effectiveState);
        break;
      case StudioTool.bucketFill:
        final hasReference = effectiveState.payload.layers.any(
          (l) => l.isReference && l.visible,
        );
        if (hasReference) {
          notifier.applyReferenceBucketFill(paperPos);
        } else {
          notifier.applyRasterOperation(
            RasterEditOperation.bucketFill(
              seedPoint: paperPos,
              color: effectiveState.primaryColor,
              selection: effectiveState.selection,
            ),
          );
        }
        break;
      case StudioTool.speechBalloon:
        final balloon = _balloonAt(effectiveState, paperPos);
        if (balloon != null) {
          _beginInlineBalloonEdit(balloon);
        }
        break;
      case StudioTool.brush:
      case StudioTool.eraser:
        break;
      case StudioTool.eyedropper:
        final surface = effectiveState.rasterSurface;
        if (surface != null) {
          notifier.setPrimaryColor(
            surface.sample(paperPos * effectiveState.rasterPreviewScale),
          );
          notifier.setTool(StudioTool.brush);
        }
        break;
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = drawingStudioProviderFamily(widget.initialPayload);
    if (widget.inlineCanvasMode) {
      ref.listen<BrushConfig>(activeBrushConfigProvider, (prev, next) {
        if (prev == next) return;
        _syncCanvasBrushToStudio(next, activateBrushToolIfSelecting: true);
      });
      ref.listen<CanvasTool>(activeToolProvider, (prev, next) {
        if (prev == next) return;
        _syncCanvasToolToStudio(next);
      });
      ref.listen<DrawingStudioState>(provider, (prev, next) {
        if (!_syncingFromCanvasBrush &&
            prev?.primaryColor.toARGB32() != next.primaryColor.toARGB32()) {
          final canvasColor = ref.read(activeBrushConfigProvider).color;
          if (canvasColor.toARGB32() != next.primaryColor.toARGB32()) {
            ref
                .read(activeBrushConfigProvider.notifier)
                .setColor(next.primaryColor);
          }
        }
        if (prev != null && !identical(prev.payload, next.payload)) {
          _scheduleLiveDraftEmit(next);
        }
      });
    }
    final state = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    _syncRasterImages(state);

    final tokens = context.appTokens;
    final colorScheme = shadcn.Theme.of(context).colorScheme;
    final inlineMode = widget.inlineCanvasMode;
    final inlineBackdrop = Color.lerp(colorScheme.muted, tokens.canvas, 0.35)!;

    final interactiveCanvasViewport = LayoutBuilder(
      builder: (ctx, constraints) {
        final viewportSize = Size(constraints.maxWidth, constraints.maxHeight);

        if (!_initializedFit &&
            viewportSize.width > 0 &&
            viewportSize.height > 0) {
          _initializedFit = true;
          final showHud = inlineMode && MediaQuery.sizeOf(context).width >= 820;
          final fitPadding = inlineMode
              ? EdgeInsets.fromLTRB(
                  widget.leftContentInset + (showHud ? 68.0 : 24.0),
                  widget.topContentInset + 24.0,
                  widget.rightContentInset + 24.0,
                  widget.bottomContentInset + 28.0,
                )
              : const EdgeInsets.all(40);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            notifier.resetView(
              viewportSize: viewportSize,
              workspaceSize: _workspaceBounds().size,
              contentPadding: fitPadding,
            );
          });
        }

        return DragTarget<Color>(
          key: const ValueKey('studio-colordrop-target'),
          onAcceptWithDetails: (details) {
            final renderBox =
                _viewportKey.currentContext?.findRenderObject() as RenderBox?;
            if (renderBox == null) return;
            final localOffset = renderBox.globalToLocal(details.offset);
            final liveState = ref.read(provider);
            final workspacePos = _screenToWorkspaceCoord(
              localOffset,
              viewportSize,
              liveState,
            );
            final page = _pageAt(workspacePos) ?? _activePage;
            if (page.id != _activePageId) {
              _focusPage(page, liveState, notifier);
            }
            final paperPos = workspacePos - page.position;
            final applied = notifier.applyColorDropAt(paperPos, details.data);
            if (mounted && applied) {
              showUiToast(context, 'ColorDrop fill applied.');
            }
          },
          builder: (context, candidateData, rejectedData) => Stack(
            key: _viewportKey,
            fit: StackFit.expand,
            children: [
              Listener(
                onPointerDown: (event) {
                  if (_brushPointer != null) {
                    if (_activePointerKind != PointerDeviceKind.touch ||
                        event.kind != PointerDeviceKind.touch) {
                      return;
                    }
                    _finishBrushStroke(notifier, cancel: true);
                  }
                  _handleMultiTouchDown(event);
                  if (_multiTouchActive) return;
                  _pointerDownScreenPosition = event.localPosition;
                  final previousFocus = FocusManager.instance.primaryFocus;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted || _hasEditableFocus()) {
                      return;
                    }
                    final currentFocus = FocusManager.instance.primaryFocus;
                    if (currentFocus != null &&
                        currentFocus != previousFocus &&
                        currentFocus != _studioKeyboardFocusNode) {
                      return;
                    }
                    _studioKeyboardFocusNode.requestFocus();
                  });
                  _capturePointer(event, resetStroke: true);
                  _startBrushStroke(
                    event,
                    viewportSize,
                    ref.read(provider),
                    notifier,
                  );
                  _updateBrushCursor(event.localPosition, state);
                },
                onPointerMove: (event) {
                  _handleMultiTouchMove(event, notifier, viewportSize);
                  if (_multiTouchActive ||
                      (_brushPointer != null &&
                          _brushPointer != event.pointer)) {
                    return;
                  }
                  _capturePointer(event);
                  if (_brushPointer == event.pointer) {
                    if (!_quickShapeSnapped) {
                      final workspacePos = _screenToWorkspaceCoord(
                        event.localPosition,
                        viewportSize,
                        ref.read(provider),
                      );
                      final point = _buildStrokePoint(
                        workspacePos - _activePage.position,
                      );
                      setState(
                        () => _activePoints.add(_stabilizer.addPoint(point)),
                      );
                      _scheduleQuickShapeDwell(event.localPosition);
                    }
                  }
                  _updateBrushCursor(event.localPosition, state);
                },
                onPointerUp: (event) {
                  if (_brushPointer == event.pointer) {
                    _finishBrushStroke(notifier);
                  }
                  _handleMultiTouchUp(event, notifier, ref.read(provider));
                },
                onPointerCancel: (event) {
                  if (_brushPointer == event.pointer) {
                    _finishBrushStroke(notifier, cancel: true);
                  }
                  _handleMultiTouchUp(event, notifier, ref.read(provider));
                  if (_isDrawing) {
                    _isDrawing = false;
                    setState(() => _activePoints.clear());
                  }
                },
                onPointerSignal: (pointerSignal) {
                  if (pointerSignal is PointerScrollEvent) {
                    final zoomDelta = pointerSignal.scrollDelta.dy < 0
                        ? 1.1
                        : 0.9;
                    notifier.zoomBy(
                      zoomDelta,
                      pointerSignal.localPosition,
                      viewportSize,
                      _workspaceBounds().size,
                    );
                  }
                },
                child: GestureDetector(
                  key: const ValueKey('drawing-studio-canvas'),
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (details) {
                    if (_brushPointer != null ||
                        (details.kind == PointerDeviceKind.touch &&
                            _multiTouchMaxCount > 1)) {
                      return;
                    }
                    if (_spacePressed || state.activeTool == StudioTool.hand) {
                      if (!_isPanning) {
                        setState(() => _isPanning = true);
                      }
                      return;
                    }
                    if (_isInkTool(state.activeTool)) return;

                    final workspacePos = _screenToWorkspaceCoord(
                      _pointerDownScreenPosition ?? details.localPosition,
                      viewportSize,
                      state,
                    );
                    final page = _pageAt(workspacePos);
                    if (page == null) return;
                    var gestureState = ref.read(provider);
                    if (page.id != _activePageId) {
                      _focusPage(page, state, notifier);
                      gestureState = ref.read(provider);
                    }
                    _gesturePageId = page.id;
                    final paperPos = workspacePos - page.position;

                    if (gestureState.activeTool == StudioTool.itemSelection) {
                      _beginItemGesture(paperPos, gestureState, notifier);
                      return;
                    }

                    if (gestureState.activeTool == StudioTool.selection) {
                      if (gestureState.activeSelectionTool ==
                          SelectionToolType.magicWand) {
                        notifier.applyMagicWandAt(paperPos);
                        return;
                      }
                      _isSelecting = true;
                      _selectionPoints = [paperPos];
                      return;
                    }

                    if (gestureState.activeTool == StudioTool.gradient) {
                      setState(() {
                        _gradientStartPos = paperPos;
                        _gradientEndPos = paperPos;
                      });
                      return;
                    }

                    if (gestureState.activeTool == StudioTool.liquify) {
                      _isLiquifying = true;
                      _liquifyLastPos = paperPos;
                      notifier.beginLiquifyStroke();
                      return;
                    }

                    if (gestureState.activeTool == StudioTool.transform) {
                      final bounds =
                          gestureState.selection?.boundingBox ??
                          notifier.activeLayerBounds;
                      if (bounds != null) {
                        final isWarpMode =
                            gestureState.transformMode ==
                                StudioTransformMode.perspective ||
                            gestureState.transformMode ==
                                StudioTransformMode.meshWarp;
                        if (isWarpMode) {
                          final isMesh =
                              gestureState.transformMode ==
                              StudioTransformMode.meshWarp;
                          final cage =
                              (_transformCagePoints != null &&
                                  _transformCagePoints!.length ==
                                      (isMesh ? 9 : 4))
                              ? _transformCagePoints!
                              : (isMesh
                                    ? TransformWarpService.mesh3x3For(bounds)
                                    : TransformWarpService.quadCageFor(bounds));
                          var nearestIdx = 0;
                          var bestDist = double.infinity;
                          for (int i = 0; i < cage.length; i++) {
                            final d = (paperPos - cage[i]).distance;
                            if (d < bestDist) {
                              bestDist = d;
                              nearestIdx = i;
                            }
                          }
                          setState(() {
                            _transformBounds = bounds;
                            _transformCagePoints = List.of(cage);
                            _activeCageHandleIndex = nearestIdx;
                            _isTransforming = true;
                          });
                          return;
                        }
                        if (bounds.contains(paperPos)) {
                          _isTransforming = true;
                          _transformStartPos = paperPos;
                          _transformCurrentPos = paperPos;
                          _transformBounds = bounds;
                        }
                      }
                      return;
                    }

                    if (gestureState.activeTool == StudioTool.ruler ||
                        gestureState.activeTool == StudioTool.mangaPanel ||
                        gestureState.activeTool == StudioTool.speechBalloon ||
                        gestureState.activeTool == StudioTool.shapes) {
                      _shapeStartPos = paperPos;
                      return;
                    }

                    if (gestureState.activeTool == StudioTool.text ||
                        gestureState.activeTool == StudioTool.bucketFill ||
                        gestureState.activeTool == StudioTool.eyedropper) {
                      return;
                    }

                    if (_multiTouchActive ||
                        !StylusInputEngine.canDrawWithDevice(
                          _activePointerKind,
                          gestureState.stylusSettings,
                        )) {
                      return;
                    }

                    _isDrawing = true;
                    _stabilizer.reset();
                    _activePoints.clear();

                    final rawPt = _buildStrokePoint(paperPos);
                    final stabilized = _stabilizer.addPoint(rawPt);
                    setState(() => _activePoints.add(stabilized));
                  },
                  onPanUpdate: (details) {
                    if (_brushPointer != null || _multiTouchActive) {
                      return;
                    }
                    if (_spacePressed ||
                        state.activeTool == StudioTool.hand ||
                        _isPanning) {
                      notifier.panBy(
                        details.delta.dx,
                        details.delta.dy,
                        viewportSize: viewportSize,
                        workspaceSize: _workspaceBounds().size,
                      );
                      return;
                    }
                    if (_isInkTool(state.activeTool)) return;

                    final workspacePos = _screenToWorkspaceCoord(
                      details.localPosition,
                      viewportSize,
                      state,
                    );
                    final gesturePage =
                        _pageById(_gesturePageId) ?? _activePage;
                    final paperPos = workspacePos - gesturePage.position;
                    final paperDelta = _screenDeltaToPaperDelta(
                      details.delta,
                      state,
                    );
                    _itemDragDelta += paperDelta;

                    if (_isItemMarquee) {
                      setState(() => _itemMarqueeCurrent = paperPos);
                      return;
                    }
                    if (_isItemMoving) {
                      notifier.moveSelectedItems(paperDelta);
                      return;
                    }
                    if (_isItemResizing) {
                      final bounds = _itemInitialBounds;
                      final handle = _itemTransformHandle;
                      if (bounds != null && handle != null) {
                        notifier.resizeSelectedItemsFromGesture(
                          _resizeItemBounds(bounds, handle, _itemDragDelta),
                        );
                      }
                      return;
                    }
                    if (_isItemRotating) {
                      final bounds = _itemInitialBounds;
                      final previous = _itemLastRotationAngle;
                      if (bounds != null &&
                          previous != null &&
                          _itemDragStart != null) {
                        final current = _angleFromCenter(
                          _itemDragStart! + _itemDragDelta,
                          bounds.center,
                        );
                        notifier.rotateSelectedItems(
                          _normalizedAngleDelta(current - previous),
                          pivot: bounds.center,
                        );
                        _itemLastRotationAngle = current;
                      }
                      return;
                    }

                    if (_gradientStartPos != null) {
                      setState(() => _gradientEndPos = paperPos);
                      return;
                    }

                    if (_isLiquifying) {
                      final delta = _liquifyLastPos == null
                          ? Offset.zero
                          : paperPos - _liquifyLastPos!;
                      _liquifyLastPos = paperPos;
                      notifier.applyLiquifyStep(paperPos, delta);
                      return;
                    }

                    if (_isTransforming) {
                      if (_transformCagePoints != null &&
                          _activeCageHandleIndex != null) {
                        setState(() {
                          _transformCagePoints![_activeCageHandleIndex!] =
                              paperPos;
                        });
                        return;
                      }
                      setState(() => _transformCurrentPos = paperPos);
                      return;
                    }

                    if (_isSelecting) {
                      setState(() {
                        _selectionPoints.add(paperPos);
                      });
                      return;
                    }

                    if (!_isDrawing || _multiTouchActive) {
                      return;
                    }

                    final rawPt = _buildStrokePoint(paperPos);
                    final stabilized = _stabilizer.addPoint(rawPt);
                    setState(() => _activePoints.add(stabilized));
                  },
                  onPanEnd: (details) {
                    if (_isPanning) {
                      setState(() => _isPanning = false);
                    }
                    final currentState = ref.read(provider);

                    if (currentState.activeTool == StudioTool.itemSelection) {
                      if (_isItemMarquee &&
                          _itemMarqueeStart != null &&
                          _itemMarqueeCurrent != null) {
                        final marquee = Rect.fromPoints(
                          _itemMarqueeStart!,
                          _itemMarqueeCurrent!,
                        );
                        if (marquee.width > 2 && marquee.height > 2) {
                          final references =
                              FocusStudioItemCatalog.editable(
                                    currentState.payload,
                                  )
                                  .where(
                                    (entry) =>
                                        FocusStudioItemGeometry.intersectsMarquee(
                                          entry.item,
                                          marquee,
                                        ),
                                  )
                                  .map((entry) => entry.reference);
                          notifier.selectItems(
                            references,
                            additive: _itemGestureAdditive,
                          );
                        }
                      }
                      _finishItemGesture(notifier);
                      setState(() {});
                      return;
                    }

                    if (_gradientStartPos != null && _gradientEndPos != null) {
                      final start = _gradientStartPos!;
                      final end = _gradientEndPos!;
                      setState(() {
                        _gradientStartPos = null;
                        _gradientEndPos = null;
                      });
                      if ((end - start).distance >= 4.0) {
                        notifier.addGradientToActiveLayer(
                          StudioGradientFill(
                            id: 'grad_${DateTime.now().microsecondsSinceEpoch}',
                            start: start,
                            end: end,
                            startColor: currentState.primaryColor,
                            endColor: currentState.gradientToTransparent
                                ? currentState.primaryColor.withValues(
                                    alpha: 0.0,
                                  )
                                : currentState.secondaryColor,
                            isRadial: currentState.gradientRadial,
                            opacity: currentState.brushOpacity,
                          ),
                        );
                      }
                      return;
                    }

                    if (_isLiquifying) {
                      _isLiquifying = false;
                      _liquifyLastPos = null;
                      notifier.commitLiquifyStroke();
                      return;
                    }

                    if (_isTransforming) {
                      if (_transformCagePoints != null &&
                          _transformBounds != null) {
                        final isMesh = _transformCagePoints!.length == 9;
                        notifier.applyTransformWarp(
                          sourceBounds: _transformBounds!,
                          cagePoints: List.of(_transformCagePoints!),
                          isMesh: isMesh,
                        );
                        _isTransforming = false;
                        _transformCagePoints = null;
                        _activeCageHandleIndex = null;
                        _transformBounds = null;
                        setState(() {});
                        return;
                      }
                      final bounds = _transformBounds;
                      final start = _transformStartPos;
                      final end = _transformCurrentPos;
                      if (bounds != null && start != null && end != null) {
                        final translation = end - start;
                        final current =
                            currentState.selection ??
                            SelectionMask(
                              toolType: SelectionToolType.rectangle,
                              boundingBox: bounds,
                            );
                        final changed = notifier.applyRasterOperation(
                          RasterEditOperation.transform(
                            bounds: bounds,
                            translation: translation,
                            selection: current,
                          ),
                        );
                        if (changed > 0) {
                          notifier.setSelection(
                            current.copyWith(
                              outlinePoints: current.outlinePoints
                                  .map((point) => point + translation)
                                  .toList(),
                              boundingBox: current.boundingBox?.shift(
                                translation,
                              ),
                            ),
                          );
                        }
                      }
                      _isTransforming = false;
                      _transformStartPos = null;
                      _transformCurrentPos = null;
                      _transformBounds = null;
                      setState(() {});
                      return;
                    }

                    if (_isSelecting && _selectionPoints.length >= 2) {
                      _isSelecting = false;
                      final selectionTool = currentState.activeSelectionTool;
                      final selectionPoints =
                          selectionTool == SelectionToolType.rectangle ||
                              selectionTool == SelectionToolType.ellipse
                          ? const <Offset>[]
                          : List.of(_selectionPoints);
                      notifier.setSelection(
                        SelectionMask(
                          toolType: selectionTool,
                          outlinePoints: selectionPoints,
                          boundingBox: SelectionMask.boundsOf(_selectionPoints),
                        ),
                      );
                      setState(() => _selectionPoints.clear());
                      return;
                    }

                    if (_shapeStartPos != null) {
                      final rawWorkspacePos = _screenToWorkspaceCoord(
                        details.localPosition,
                        viewportSize,
                        currentState,
                      );
                      final gesturePage =
                          _pageById(_gesturePageId) ?? _activePage;
                      final rawPaperPos =
                          rawWorkspacePos - gesturePage.position;
                      final paperPos = Offset(
                        rawPaperPos.dx
                            .clamp(0.0, currentState.payload.pixelWidth)
                            .toDouble(),
                        rawPaperPos.dy
                            .clamp(0.0, currentState.payload.pixelHeight)
                            .toDouble(),
                      );
                      final start = _shapeStartPos!;
                      final bounds = Rect.fromPoints(start, paperPos);
                      switch (currentState.activeTool) {
                        case StudioTool.shapes:
                          notifier.addShapeToActiveLayer(
                            VectorShapeObject(
                              id: 'shape_${DateTime.now().microsecondsSinceEpoch}',
                              kind: currentState.activeShapeKind,
                              points: [start, paperPos],
                              fill: currentState.shapeFillColor,
                              stroke: currentState.shapeStrokeColor,
                              strokeWidth: currentState.shapeStrokeWidth,
                              toneType: currentState.activeScreenTone,
                              toneFrequency: currentState.screenToneFrequency,
                              toneAngle: currentState.screenToneAngle,
                            ),
                          );
                          break;
                        case StudioTool.ruler:
                          final ruler = switch (currentState.activeRulerType) {
                            RulerType.straight => RulerGuide(
                              id: 'ruler_${DateTime.now().microsecondsSinceEpoch}',
                              type: RulerType.straight,
                              origin: start,
                              target: paperPos,
                            ),
                            RulerType.circular => RulerGuide(
                              id: 'ruler_${DateTime.now().microsecondsSinceEpoch}',
                              type: RulerType.circular,
                              origin: start,
                              radius: (paperPos - start).distance,
                            ),
                            RulerType.radialFocus => RulerGuide(
                              id: 'ruler_${DateTime.now().microsecondsSinceEpoch}',
                              type: RulerType.radialFocus,
                              origin: start,
                              target: paperPos,
                            ),
                            RulerType.symmetryMirror => RulerGuide(
                              id: 'ruler_${DateTime.now().microsecondsSinceEpoch}',
                              type: RulerType.symmetryMirror,
                              origin: start,
                              target: paperPos,
                              symmetrySlices: currentState.symmetrySlices,
                            ),
                            RulerType.perspective1Point => RulerGuide(
                              id: 'ruler_${DateTime.now().microsecondsSinceEpoch}',
                              type: RulerType.perspective1Point,
                              origin: start,
                              target: paperPos,
                              vanishingPoints: [start],
                            ),
                            RulerType.perspective2Point => RulerGuide(
                              id: 'ruler_${DateTime.now().microsecondsSinceEpoch}',
                              type: RulerType.perspective2Point,
                              origin: start,
                              target: paperPos,
                              vanishingPoints: [start, paperPos],
                            ),
                            RulerType.perspective3Point => RulerGuide(
                              id: 'ruler_${DateTime.now().microsecondsSinceEpoch}',
                              type: RulerType.perspective3Point,
                              origin: start,
                              target: paperPos,
                              vanishingPoints: [start, paperPos, bounds.center],
                            ),
                          };
                          notifier.addRuler(ruler);
                          break;
                        case StudioTool.mangaPanel:
                          if (bounds.width >= 8 && bounds.height >= 8) {
                            notifier.addMangaPanel(
                              MangaPanelCut(
                                id: 'panel_${DateTime.now().microsecondsSinceEpoch}',
                                rect: bounds,
                                borderWidth: currentState.shapeStrokeWidth,
                                borderColor: currentState.shapeStrokeColor,
                              ),
                            );
                          }
                          break;
                        case StudioTool.speechBalloon:
                          if (bounds.width >= 8 && bounds.height >= 8) {
                            notifier.addSpeechBalloon(
                              SpeechBalloon(
                                id: 'balloon_${DateTime.now().microsecondsSinceEpoch}',
                                position: bounds.topLeft,
                                size: bounds.size,
                                tailTarget: Offset(
                                  bounds.center.dx,
                                  min(
                                    currentState.payload.pixelHeight,
                                    bounds.bottom + 32,
                                  ),
                                ),
                                type: currentState.activeBalloonType,
                                fontSize: currentState.activeFontSize,
                                textColor: currentState.primaryColor,
                                borderColor: currentState.shapeStrokeColor,
                              ),
                            );
                          }
                          break;
                        default:
                          break;
                      }
                      _shapeStartPos = null;
                      return;
                    }

                    if (!_isDrawing) return;
                    _isDrawing = false;

                    if (currentState.activeTool == StudioTool.smudge ||
                        currentState.activeTool == StudioTool.blur) {
                      if (_activePoints.isNotEmpty) {
                        final effectPoints = _activePoints
                            .map((point) => point.offset)
                            .toList();
                        final operation =
                            currentState.activeTool == StudioTool.smudge
                            ? RasterEditOperation.smudge(
                                points: effectPoints,
                                radius: currentState.brushSize,
                                strength: currentState.brushOpacity,
                                selection: currentState.selection,
                              )
                            : RasterEditOperation.blur(
                                points: effectPoints,
                                radius: currentState.brushSize,
                                strength: currentState.brushOpacity,
                                selection: currentState.selection,
                              );
                        notifier.applyRasterOperation(operation);
                      }
                      setState(() => _activePoints.clear());
                      return;
                    }

                    setState(() => _activePoints.clear());
                  },
                  onTapUp: (details) =>
                      _handleTapUp(details, viewportSize, state, notifier),
                  child: MouseRegion(
                    key: const ValueKey('drawing-studio-pointer-surface'),
                    cursor: CanvasCursorResolver.resolveDrawingStudio(
                      activeTool: state.activeTool,
                      transformMode: state.transformMode,
                      usesCustomBrushCursor: _usesCustomBrushCursor(
                        state.activeTool,
                      ),
                      isPanning: _isPanning,
                      isSpacePressed: _spacePressed,
                      isTransforming: _isTransforming,
                    ),
                    onHover: (event) {
                      if (_brushPointer != null) return;
                      if (event.kind == PointerDeviceKind.mouse ||
                          state.stylusSettings.hoverCursorEnabled) {
                        _capturePointer(event);
                        _updateBrushCursor(event.localPosition, state);
                      }
                    },
                    onExit: (_) => _clearBrushCursor(),
                    child: ClipRect(
                      child: Transform.flip(
                        flipX: state.canvasFlippedH,
                        child: ColorFiltered(
                          colorFilter: state.valueCheckEnabled
                              ? ColorHarmonyService.grayscaleValueCheckFilter
                              : (state.cmykSoftProof
                                    ? const ColorFilter.matrix(<double>[
                                        0.90,
                                        0.04,
                                        0.03,
                                        0,
                                        8,
                                        0.03,
                                        0.89,
                                        0.04,
                                        0,
                                        8,
                                        0.02,
                                        0.05,
                                        0.87,
                                        0,
                                        10,
                                        0,
                                        0,
                                        0,
                                        1,
                                        0,
                                      ])
                                    : const ColorFilter.mode(
                                        Colors.transparent,
                                        BlendMode.dst,
                                      )),
                          child: CustomPaint(
                            size: Size.infinite,
                            painter: StudioWorkspacePainter(
                              pages: _pages
                                  .map(
                                    (page) => StudioPageRenderData(
                                      page: page.id == _activePageId
                                          ? page.copyWith(
                                              payload: state.payload,
                                            )
                                          : page,
                                      rasterImage: _rasterImages[page.id],
                                      rasterImageScale:
                                          _rasterImageScales[page.id] ?? 1.0,
                                    ),
                                  )
                                  .toList(),
                              activePageId: _activePageId,
                              workspaceCenter: _workspaceBounds().center,
                              activePoints: _activePoints,
                              activeStrokeId: _brushStrokeId,
                              activeBrush:
                                  (_brushStrokeState ?? state).activeBrush,
                              activeEngineConfig: (_brushStrokeState ?? state)
                                  .activeEngineConfig,
                              activeColor:
                                  (_brushStrokeState ?? state).primaryColor,
                              activeSize:
                                  (_brushStrokeState ?? state).brushSize,
                              activeOpacity:
                                  (_brushStrokeState ?? state).brushOpacity,
                              isEraser: _brushIsEraser,
                              selection: state.selection,
                              selectedItems: notifier.selectedItemEntries,
                              itemMarquee:
                                  _itemMarqueeStart != null &&
                                      _itemMarqueeCurrent != null
                                  ? Rect.fromPoints(
                                      _itemMarqueeStart!,
                                      _itemMarqueeCurrent!,
                                    )
                                  : null,
                              rulers: state.rulers,
                              zoom: state.viewZoom,
                              rotation: state.viewRotation,
                              pan: state.viewPan,
                              activeLayerIndex: state.activeLayerIndex,
                              animationAssistEnabled:
                                  state.animationAssistEnabled,
                              onionSkinEnabled: state.onionSkinEnabled,
                              gradientPreviewStart: _gradientStartPos,
                              gradientPreviewEnd: _gradientEndPos,
                              gradientPreviewRadial: state.gradientRadial,
                              gradientSecondaryColor:
                                  state.gradientToTransparent
                                  ? state.primaryColor.withValues(alpha: 0.0)
                                  : state.secondaryColor,
                              transformCagePoints: _transformCagePoints,
                              transformCageIsMesh:
                                  state.transformMode ==
                                  StudioTransformMode.meshWarp,
                              freeTransformBounds:
                                  state.activeTool == StudioTool.transform
                                  ? ((_transformBounds ??
                                            state.selection?.boundingBox ??
                                            notifier.activeLayerBounds)
                                        ?.shift(
                                          (_isTransforming &&
                                                  _transformStartPos != null &&
                                                  _transformCurrentPos != null)
                                              ? (_transformCurrentPos! -
                                                    _transformStartPos!)
                                              : Offset.zero,
                                        ))
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: StudioBrushCursorPainter(
                    position: _usesCustomBrushCursor(state.activeTool)
                        ? (_brushCursorPosition ?? _lastPointerPosition)
                        : null,
                    brush: state.activeBrush,
                    tool: state.activeTool,
                    color: state.primaryColor,
                    brushSize: state.brushSize,
                    zoom: state.viewZoom,
                  ),
                ),
              ),
              ..._buildPageControls(viewportSize, state, notifier),
              if (_editingTextObject != null)
                _buildInlineTextEditor(
                  _editingTextObject!,
                  viewportSize,
                  state,
                  notifier,
                ),
              if (_editingBalloon != null)
                _buildInlineBalloonEditor(
                  _editingBalloon!,
                  viewportSize,
                  state,
                  notifier,
                ),
              if (MediaQuery.sizeOf(context).width >= AppBreakpoints.medium &&
                  !inlineMode)
                Positioned(
                  left: AppSpacing.md,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: StudioCanvasSideSliders(
                      initialPayload: widget.initialPayload,
                    ),
                  ),
                ),
              if (_quickShapeToastLabel != null)
                Positioned(
                  top:
                      (inlineMode ? widget.topContentInset : 0.0) +
                      AppSpacing.md,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        key: const ValueKey('studio-quickshape-badge'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.panelElevated,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(
                            color: tokens.accent,
                            width: AppBorder.thin,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              shadcn.LucideIcons.sparkles,
                              size: 13,
                              color: tokens.accent,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              _quickShapeToastLabel!,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: tokens.text,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (state.viewRotation.abs() > 0.01)
                Positioned(
                  top:
                      (inlineMode ? widget.topContentInset : 0.0) +
                      (_quickShapeToastLabel != null ? 48.0 : AppSpacing.md),
                  left: 0,
                  right: 0,
                  child: Center(
                    child: UiSurface(
                      key: const ValueKey('studio-rotation-reset-pill'),
                      color: tokens.panelElevated,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xxs,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            shadcn.LucideIcons.rotateCcw,
                            size: 13,
                            color: tokens.textMuted,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            '${(state.viewRotation * 180 / pi).round()}°',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: tokens.text,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          UiButton(
                            size: UiButtonSize.sm,
                            variant: UiButtonVariant.ghost,
                            onPressed: () => notifier.setViewRotation(0.0),
                            child: const Text('Reset'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (candidateData.isNotEmpty)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: candidateData.first ?? tokens.accent,
                          width: 2.5,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );

    final Widget studioContent;
    if (inlineMode) {
      final showInlineSideSliders = MediaQuery.sizeOf(context).width >= 820;
      final useFeather3dCanvas = state.payload.scene3d.enabled;
      studioContent = ColoredBox(
        key: const ValueKey('drawing-studio-inline-canvas-workspace'),
        color: inlineBackdrop,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (useFeather3dCanvas)
              Transform.flip(
                flipX: state.canvasFlippedH,
                child: ColorFiltered(
                  colorFilter: state.valueCheckEnabled
                      ? ColorHarmonyService.grayscaleValueCheckFilter
                      : (state.cmykSoftProof
                            ? const ColorFilter.matrix(<double>[
                                0.90,
                                0.05,
                                0.05,
                                0,
                                4,
                                0.03,
                                0.91,
                                0.06,
                                0,
                                4,
                                0.05,
                                0.07,
                                0.84,
                                0,
                                6,
                                0,
                                0,
                                0,
                                1,
                                0,
                              ])
                            : const ColorFilter.mode(
                                Colors.transparent,
                                BlendMode.dst,
                              )),
                  child: Feather3DCanvasWidget(
                    initialPayload: widget.initialPayload,
                    leftInset:
                        widget.leftContentInset +
                        (showInlineSideSliders ? 56.0 : 0.0),
                    topInset: widget.topContentInset,
                    rightInset: widget.rightContentInset,
                    bottomInset: widget.bottomContentInset,
                    onSceneMutated: () =>
                        _scheduleLiveDraftEmit(ref.read(provider)),
                  ),
                ),
              )
            else
              interactiveCanvasViewport,

            // Procreate-style slim Vertical Size & Opacity HUD positioned safely
            // clear of the left canvas bezel pocket.
            if (showInlineSideSliders)
              Positioned(
                left: widget.leftContentInset + AppSpacing.sm,
                top: widget.topContentInset + AppSpacing.md,
                bottom: widget.bottomContentInset + AppSpacing.md,
                child: Center(
                  child: StudioCanvasSideSliders(
                    initialPayload: widget.initialPayload,
                  ),
                ),
              ),

            // Animation Assist & Onion Skinning strip docked cleanly above bottom dock
            if (state.animationAssistEnabled)
              Positioned(
                left:
                    widget.leftContentInset +
                    (showInlineSideSliders ? 60.0 : AppSpacing.md),
                right: AppSpacing.md + widget.rightContentInset,
                bottom: widget.bottomContentInset + AppSpacing.xs,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.panel),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.panel),
                    ),
                    child: AnimationAssistBar(
                      initialPayload: widget.initialPayload,
                      onSentToMotion: () => _saveWorkspace(state),
                    ),
                  ),
                ),
              ),

            // Reference PiP floating overlay
            ReferenceWindowView(initialPayload: widget.initialPayload),
          ],
        ),
      );
    } else {
      studioContent = SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // Top Bar
                StudioTopBar(
                  initialPayload: widget.initialPayload,
                  onFlushDraft: () => _saveWorkspace(state),
                  onExit: () {
                    _saveWorkspace(state);
                    if (widget.embeddedInWorkspace) {
                      widget.onStudioModeChanged?.call(
                        WorkspaceStudioMode.canvas,
                      );
                    } else {
                      Navigator.of(context).pop();
                    }
                  },
                ),

                // Brush Settings Sub-bar
                StudioBrushSettingsBar(initialPayload: widget.initialPayload),

                // Center Workspace with Left Toolbar & Right Panels
                Expanded(
                  child: Row(
                    children: [
                      // Left Tools
                      StudioLeftToolbar(initialPayload: widget.initialPayload),

                      // Interactive Drawing Canvas Area
                      Expanded(child: interactiveCanvasViewport),

                      // Right Panel: Color Studio + Layers
                      if (MediaQuery.sizeOf(context).width >=
                          AppBreakpoints.medium) ...[
                        StudioColorPanel(initialPayload: widget.initialPayload),
                        StudioLayerPanel(initialPayload: widget.initialPayload),
                      ],
                    ],
                  ),
                ),
                AnimationAssistBar(
                  initialPayload: widget.initialPayload,
                  onSentToMotion: () => _saveWorkspace(state),
                ),
              ],
            ),

            // Reference PiP floating overlay on top of the canvas
            ReferenceWindowView(initialPayload: widget.initialPayload),
            if (widget.embeddedInWorkspace)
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
                      modes: const [
                        WorkspaceStudioMode.canvas,
                        WorkspaceStudioMode.drawing,
                        WorkspaceStudioMode.motion,
                        WorkspaceStudioMode.dev,
                        WorkspaceStudioMode.decks,
                      ],
                      selectedMode: WorkspaceStudioMode.drawing,
                      compact:
                          MediaQuery.sizeOf(context).width <
                          AppBreakpoints.medium,
                      onSelected: (nextMode) {
                        if (nextMode == WorkspaceStudioMode.drawing) return;
                        _saveWorkspace(state);
                        if (widget.onStudioModeChanged != null) {
                          widget.onStudioModeChanged!(nextMode);
                        } else {
                          ref.read(workspaceStudioModeProvider.notifier).state =
                              nextMode;
                        }
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Focus(
      focusNode: _studioKeyboardFocusNode,
      autofocus: !inlineMode,
      onKeyEvent: _handleFocusedKeyEvent,
      child: inlineMode
          ? studioContent
          : widget.embeddedInWorkspace
          ? ColoredBox(
              key: const ValueKey('drawing-studio-embedded-workspace'),
              color: tokens.canvas,
              child: studioContent,
            )
          : UiPageScaffold(
              title: const SizedBox.shrink(),
              showHeader: false,
              child: studioContent,
            ),
    );
  }
}
