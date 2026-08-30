import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';
import '../../domain/services/flood_fill_service.dart';
import '../../domain/services/stroke_stabilizer.dart';
import '../../state/drawing_paper_provider.dart';
import 'painters/studio_canvas_painter.dart';
import 'widgets/reference_window.dart';
import 'widgets/studio_brush_settings_bar.dart';
import 'widgets/studio_color_panel.dart';
import 'widgets/studio_layer_panel.dart';
import 'widgets/studio_left_toolbar.dart';
import 'widgets/studio_top_bar.dart';

class DrawingStudioScreen extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;
  final Function(DrawingPaperPayload updatedPayload) onSaveAndExit;

  const DrawingStudioScreen({
    super.key,
    required this.initialPayload,
    required this.onSaveAndExit,
  });

  @override
  ConsumerState<DrawingStudioScreen> createState() =>
      _DrawingStudioScreenState();
}

class _DrawingStudioScreenState extends ConsumerState<DrawingStudioScreen> {
  final List<DrawingStrokePoint> _activePoints = [];
  final StrokeStabilizer _stabilizer = StrokeStabilizer();
  bool _isDrawing = false;
  bool _isPanning = false;
  bool _isSelecting = false;
  bool _spacePressed = false;
  List<Offset> _selectionPoints = [];
  Offset? _shapeStartPos;

  bool _initializedFit = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    final isDown = event is KeyDownEvent;
    if (event.logicalKey == LogicalKeyboardKey.space) {
      if (_spacePressed != isDown) {
        setState(() => _spacePressed = isDown);
      }
    }

    if (!isDown) return false;
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );

    if (event.logicalKey == LogicalKeyboardKey.keyH) {
      notifier.setTool(StudioTool.hand);
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.keyB) {
      notifier.setTool(StudioTool.brush);
      return true;
    } else if (event.logicalKey == LogicalKeyboardKey.keyE) {
      notifier.setTool(StudioTool.eraser);
      return true;
    }

    return false;
  }

  Offset _screenToPaperCoord(
    Offset screenPos,
    Size viewportSize,
    double zoom,
    double rotation,
    Offset pan,
    Size paperPixelSize,
  ) {
    // Inverse matrix of center transform:
    // Screen = center + pan + (Paper - paperPixelSize/2) * zoom
    // -> Paper = (Screen - center - pan) / zoom + paperPixelSize/2
    final center = Offset(viewportSize.width / 2, viewportSize.height / 2);
    final relative = screenPos - center - pan;
    final unzoomed = relative / zoom;
    return unzoomed +
        Offset(paperPixelSize.width / 2, paperPixelSize.height / 2);
  }

  void _showAddTextDialog(
    BuildContext context,
    DrawingStudioNotifier notifier,
    Offset pos,
    DrawingStudioState state,
  ) {
    final controller = TextEditingController(text: 'Text');
    showUiDialog(
      context: context,
      builder: (dialogContext) {
        final tokens = dialogContext.theme.appTokens;
        return FDialog(
          semanticsLabel: 'Add text object',
          builder: (context, style) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Add Text Object', style: style.titleTextStyle),
                const SizedBox(height: 16),
                UiTextField(
                  controller: controller,
                  hint: 'Enter text...',
                  autofocus: true,
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    UiButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      variant: FButtonVariant.ghost,
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    UiButton(
                      onPressed: () {
                        if (controller.text.trim().isNotEmpty) {
                          final txtObj = TextObjectData(
                            id: 'text_${DateTime.now().microsecondsSinceEpoch}',
                            text: controller.text,
                            x: pos.dx,
                            y: pos.dy,
                            color: state.primaryColor,
                            fontFamily: state.activeFontFamily,
                            fontSize: state.activeFontSize,
                            isVertical: state.activeTextVertical,
                            outlineColor: state.activeTextOutlineColor,
                            outlineWidth: state.activeTextOutlineWidth,
                          );
                          notifier.addTextToActiveLayer(txtObj);
                        }
                        Navigator.pop(dialogContext);
                      },
                      prefix: Icon(Icons.add, color: tokens.handle),
                      child: const Text('Add'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(controller.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );

    return FScaffold(
      childPad: false,
      child: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // Top Bar
                StudioTopBar(
                  initialPayload: widget.initialPayload,
                  onExit: () {
                    widget.onSaveAndExit(state.payload);
                    Navigator.of(context).pop();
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
                      Expanded(
                        child: LayoutBuilder(
                          builder: (ctx, constraints) {
                            final viewportSize = Size(
                              constraints.maxWidth,
                              constraints.maxHeight,
                            );

                            if (!_initializedFit &&
                                viewportSize.width > 0 &&
                                viewportSize.height > 0) {
                              _initializedFit = true;
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                notifier.resetView(
                                  viewportSize: viewportSize,
                                  paperSize: state.payload.pixelSize,
                                );
                              });
                            }

                            return Listener(
                              onPointerSignal: (pointerSignal) {
                                if (pointerSignal is PointerScrollEvent) {
                                  final zoomDelta =
                                      pointerSignal.scrollDelta.dy < 0
                                      ? 1.1
                                      : 0.9;
                                  notifier.zoomBy(
                                    zoomDelta,
                                    pointerSignal.localPosition,
                                    viewportSize,
                                    state.payload.pixelSize,
                                  );
                                }
                              },
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onPanStart: (details) {
                                  if (_spacePressed ||
                                      state.activeTool == StudioTool.hand) {
                                    _isPanning = true;
                                    return;
                                  }

                                  final paperPos = _screenToPaperCoord(
                                    details.localPosition,
                                    viewportSize,
                                    state.viewZoom,
                                    state.viewRotation,
                                    state.viewPan,
                                    state.payload.pixelSize,
                                  );

                                  if (state.activeTool ==
                                      StudioTool.selection) {
                                    _isSelecting = true;
                                    _selectionPoints = [paperPos];
                                    return;
                                  }

                                  if (state.activeTool == StudioTool.shapes) {
                                    _shapeStartPos = paperPos;
                                    return;
                                  }

                                  if (state.activeTool == StudioTool.text) {
                                    _showAddTextDialog(
                                      context,
                                      notifier,
                                      paperPos,
                                      state,
                                    );
                                    return;
                                  }

                                  if (state.activeTool ==
                                      StudioTool.bucketFill) {
                                    final fillStroke =
                                        FloodFillService.createFilledAreaStroke(
                                          seedPoint: paperPos,
                                          fillColor: state.primaryColor,
                                          canvasSize: state.payload.pixelSize,
                                          existingStrokes:
                                              state.activeLayer?.strokes ?? [],
                                        );
                                    notifier.addStrokeToActiveLayer(fillStroke);
                                    return;
                                  }

                                  _isDrawing = true;
                                  _stabilizer.reset();
                                  _activePoints.clear();

                                  final rawPt = DrawingStrokePoint(
                                    x: paperPos.dx,
                                    y: paperPos.dy,
                                    pressure: 1.0,
                                    timestamp:
                                        DateTime.now().millisecondsSinceEpoch,
                                  );
                                  final stabilized = _stabilizer.addPoint(
                                    rawPt,
                                  );
                                  setState(() => _activePoints.add(stabilized));
                                },
                                onPanUpdate: (details) {
                                  if (_spacePressed ||
                                      state.activeTool == StudioTool.hand ||
                                      _isPanning) {
                                    notifier.panBy(
                                      details.delta.dx,
                                      details.delta.dy,
                                      viewportSize: viewportSize,
                                      paperSize: state.payload.pixelSize,
                                    );
                                    return;
                                  }

                                  final paperPos = _screenToPaperCoord(
                                    details.localPosition,
                                    viewportSize,
                                    state.viewZoom,
                                    state.viewRotation,
                                    state.viewPan,
                                    state.payload.pixelSize,
                                  );

                                  if (_isSelecting) {
                                    setState(() {
                                      _selectionPoints.add(paperPos);
                                    });
                                    return;
                                  }

                                  if (!_isDrawing) return;

                                  final rawPt = DrawingStrokePoint(
                                    x: paperPos.dx,
                                    y: paperPos.dy,
                                    pressure: 1.0,
                                    timestamp:
                                        DateTime.now().millisecondsSinceEpoch,
                                  );
                                  final stabilized = _stabilizer.addPoint(
                                    rawPt,
                                  );
                                  setState(() => _activePoints.add(stabilized));
                                },
                                onPanEnd: (details) {
                                  _isPanning = false;

                                  if (_isSelecting &&
                                      _selectionPoints.length >= 2) {
                                    _isSelecting = false;
                                    notifier.setSelection(
                                      SelectionMask(
                                        toolType: state.activeSelectionTool,
                                        outlinePoints: List.of(
                                          _selectionPoints,
                                        ),
                                        boundingBox: SelectionMask.boundsOf(
                                          _selectionPoints,
                                        ),
                                      ),
                                    );
                                    setState(() => _selectionPoints.clear());
                                    return;
                                  }

                                  if (_shapeStartPos != null) {
                                    final paperPos = _screenToPaperCoord(
                                      details.localPosition,
                                      viewportSize,
                                      state.viewZoom,
                                      state.viewRotation,
                                      state.viewPan,
                                      state.payload.pixelSize,
                                    );
                                    final shapeObj = VectorShapeObject(
                                      id: 'shape_${DateTime.now().microsecondsSinceEpoch}',
                                      kind: state.activeShapeKind,
                                      points: [_shapeStartPos!, paperPos],
                                      fill: state.shapeFillColor,
                                      stroke: state.shapeStrokeColor,
                                      strokeWidth: state.shapeStrokeWidth,
                                      toneType: state.activeScreenTone,
                                      toneFrequency: state.screenToneFrequency,
                                      toneAngle: state.screenToneAngle,
                                    );
                                    notifier.addShapeToActiveLayer(shapeObj);
                                    _shapeStartPos = null;
                                    return;
                                  }

                                  if (!_isDrawing) return;
                                  _isDrawing = false;

                                  if (_activePoints.length >= 2) {
                                    final finalPoints = state.enableTaper
                                        ? StrokeStabilizer.applyTaper(
                                            _activePoints,
                                          )
                                        : List<DrawingStrokePoint>.from(
                                            _activePoints,
                                          );

                                    final newStroke = DrawingStroke(
                                      id: 'stroke_${DateTime.now().microsecondsSinceEpoch}',
                                      brush: state.activeBrush,
                                      color: state.primaryColor,
                                      size: state.brushSize,
                                      opacity: state.brushOpacity,
                                      points: finalPoints,
                                      isEraser:
                                          state.activeTool ==
                                              StudioTool.eraser ||
                                          state.activeBrush.name.contains(
                                            'eraser',
                                          ),
                                      toneType: state.activeScreenTone,
                                      toneFrequency: state.screenToneFrequency,
                                      toneAngle: state.screenToneAngle,
                                    );
                                    notifier.addStrokeToActiveLayer(newStroke);
                                  }
                                  setState(() => _activePoints.clear());
                                },
                                child: ClipRect(
                                  child: CustomPaint(
                                    size: Size.infinite,
                                    painter: StudioCanvasPainter(
                                      payload: state.payload,
                                      activePoints: _activePoints,
                                      activeBrush: state.activeBrush,
                                      activeColor: state.primaryColor,
                                      activeSize: state.brushSize,
                                      activeOpacity: state.brushOpacity,
                                      isEraser:
                                          state.activeTool == StudioTool.eraser,
                                      selection: state.selection,
                                      rulers: state.rulers,
                                      mangaStructure:
                                          state.payload.mangaStructure,
                                      zoom: state.viewZoom,
                                      rotation: state.viewRotation,
                                      pan: state.viewPan,
                                      canvasPixelSize: state.payload.pixelSize,
                                      activeLayerIndex: state.activeLayerIndex,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                      // Right Panel: Color Studio + Layers
                      if (MediaQuery.sizeOf(context).width >= 760) ...[
                        StudioColorPanel(initialPayload: widget.initialPayload),
                        StudioLayerPanel(initialPayload: widget.initialPayload),
                      ],
                    ],
                  ),
                ),
              ],
            ),

            // Reference PiP floating overlay on top of the canvas
            ReferenceWindowView(initialPayload: widget.initialPayload),
          ],
        ),
      ),
    );
  }
}
