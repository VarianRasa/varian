import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';
import 'package:varian/features/drawing_paper/domain/models/raster_edit_operation.dart';
import 'package:varian/features/drawing_paper/domain/models/ruler_guide.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';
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
  ui.Image? _rasterImage;
  int _decodedRasterRevision = -1;
  bool _rasterDecodePending = false;
  Offset? _shapeStartPos;
  bool _isTransforming = false;
  Offset? _transformStartPos;
  Offset? _transformCurrentPos;
  Rect? _transformBounds;
  final TextEditingController _textController = TextEditingController();
  final FocusNode _textFocusNode = FocusNode();
  TextObjectData? _editingTextObject;
  SpeechBalloon? _editingBalloon;
  bool _editingNewText = false;
  double _pointerPressure = 1.0;
  double _pointerTilt = 0.0;

  bool _initializedFit = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    _rasterImage?.dispose();
    _textController.dispose();
    _textFocusNode.dispose();
    super.dispose();
  }

  void _syncRasterImage(DrawingStudioState state) {
    final surface = state.rasterSurface;
    final revision = state.payload.rasterRevision;
    if (surface == null ||
        _rasterDecodePending ||
        _decodedRasterRevision == revision) {
      return;
    }

    _rasterDecodePending = true;
    final pixels = Uint8List.fromList(surface.pixels);
    ui.decodeImageFromPixels(
      pixels,
      surface.width,
      surface.height,
      ui.PixelFormat.rgba8888,
      (image) {
        _rasterDecodePending = false;
        if (!mounted) {
          image.dispose();
          return;
        }
        final oldImage = _rasterImage;
        _rasterImage = image;
        _decodedRasterRevision = revision;
        oldImage?.dispose();
        setState(() {});
      },
    );
  }

  void _capturePointer(PointerEvent event) {
    final pressure = event.pressure;
    _pointerPressure = pressure.isFinite && pressure > 0
        ? pressure.clamp(0.0, 1.0).toDouble()
        : 1.0;
    _pointerTilt = event.tilt.isFinite ? event.tilt : 0.0;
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

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      final wasEditing = _editingTextObject != null || _editingBalloon != null;
      if (_editingTextObject != null) {
        _finishInlineTextEdit(notifier, cancel: true);
      } else if (_editingBalloon != null) {
        _finishInlineBalloonEdit(notifier, cancel: true);
      }
      return wasEditing;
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
    final unrotated = Offset(
      relative.dx * cos(rotation) + relative.dy * sin(rotation),
      -relative.dx * sin(rotation) + relative.dy * cos(rotation),
    );
    final unzoomed = unrotated / zoom;
    return unzoomed +
        Offset(paperPixelSize.width / 2, paperPixelSize.height / 2);
  }

  Offset _paperToScreenCoord(
    Offset paperPos,
    Size viewportSize,
    double zoom,
    double rotation,
    Offset pan,
    Size paperPixelSize,
  ) {
    final center = Offset(viewportSize.width / 2, viewportSize.height / 2);
    final local =
        (paperPos -
            Offset(paperPixelSize.width / 2, paperPixelSize.height / 2)) *
        zoom;
    final rotated = Offset(
      local.dx * cos(rotation) - local.dy * sin(rotation),
      local.dx * sin(rotation) + local.dy * cos(rotation),
    );
    return center + pan + rotated;
  }

  TextObjectData? _textAt(DrawingStudioState state, Offset paperPos) {
    for (final layer in state.payload.layers) {
      if (!layer.visible || layer.type == LayerType.folder) continue;
      for (final text in layer.texts.reversed) {
        if (text.bounds.contains(paperPos)) return text;
      }
    }
    return null;
  }

  SpeechBalloon? _balloonAt(DrawingStudioState state, Offset paperPos) {
    final balloons = state.payload.mangaStructure?.balloons ?? const [];
    for (final balloon in balloons.reversed) {
      final rect = Rect.fromLTWH(
        balloon.position.dx,
        balloon.position.dy,
        balloon.size.width,
        balloon.size.height,
      );
      if (rect.contains(paperPos)) return balloon;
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
    final position = _paperToScreenCoord(
      Offset(object.x, object.y),
      viewportSize,
      state.viewZoom,
      state.viewRotation,
      state.viewPan,
      state.payload.pixelSize,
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
          child: Material(
            color: Colors.transparent,
            child: TextField(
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
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.92),
                hintText: 'Type text',
                contentPadding: const EdgeInsets.all(8),
                border: OutlineInputBorder(
                  borderSide: BorderSide(color: object.color),
                ),
              ),
              onSubmitted: (_) => _finishInlineTextEdit(notifier),
            ),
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
    final position = _paperToScreenCoord(
      balloon.position,
      viewportSize,
      state.viewZoom,
      state.viewRotation,
      state.viewPan,
      state.payload.pixelSize,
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
          child: Material(
            color: Colors.transparent,
            child: TextField(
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
              decoration: InputDecoration(
                filled: true,
                fillColor: balloon.balloonColor.withValues(alpha: 0.94),
                hintText: 'Balloon text',
                contentPadding: const EdgeInsets.all(8),
                border: OutlineInputBorder(
                  borderSide: BorderSide(color: balloon.borderColor),
                ),
              ),
              onSubmitted: (_) => _finishInlineBalloonEdit(notifier),
            ),
          ),
        ),
      ),
    );
  }

  void _handleTapUp(
    TapUpDetails details,
    Size viewportSize,
    DrawingStudioState state,
    DrawingStudioNotifier notifier,
  ) {
    final paperPos = _screenToPaperCoord(
      details.localPosition,
      viewportSize,
      state.viewZoom,
      state.viewRotation,
      state.viewPan,
      Size(
        state.payload.pixelWidth.toDouble(),
        state.payload.pixelHeight.toDouble(),
      ),
    );
    final paperSize = Size(
      state.payload.pixelWidth.toDouble(),
      state.payload.pixelHeight.toDouble(),
    );
    if (!Rect.fromLTWH(
      0,
      0,
      paperSize.width,
      paperSize.height,
    ).contains(paperPos)) {
      return;
    }

    switch (state.activeTool) {
      case StudioTool.text:
        _beginInlineTextEdit(paperPos, state);
        break;
      case StudioTool.bucketFill:
        notifier.applyRasterOperation(
          RasterEditOperation.bucketFill(
            seedPoint: paperPos,
            color: state.primaryColor,
            selection: state.selection,
          ),
        );
        break;
      case StudioTool.speechBalloon:
        final balloon = _balloonAt(state, paperPos);
        if (balloon != null) {
          _beginInlineBalloonEdit(balloon);
        }
        break;
      case StudioTool.eyedropper:
        final surface = state.rasterSurface;
        if (surface != null) {
          notifier.setPrimaryColor(
            surface.sample(paperPos * state.rasterPreviewScale),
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
    final state = ref.watch(drawingStudioProviderFamily(widget.initialPayload));
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );
    _syncRasterImage(state);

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

                            return Stack(
                              fit: StackFit.expand,
                              children: [
                                Listener(
                                  onPointerDown: _capturePointer,
                                  onPointerMove: _capturePointer,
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
                                    key: const ValueKey(
                                      'drawing-studio-canvas',
                                    ),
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

                                      if (state.activeTool ==
                                          StudioTool.transform) {
                                        final bounds =
                                            state.selection?.boundingBox ??
                                            notifier.activeLayerBounds;
                                        if (bounds != null &&
                                            bounds.contains(paperPos)) {
                                          _isTransforming = true;
                                          _transformStartPos = paperPos;
                                          _transformCurrentPos = paperPos;
                                          _transformBounds = bounds;
                                        }
                                        return;
                                      }

                                      if (state.activeTool ==
                                              StudioTool.ruler ||
                                          state.activeTool ==
                                              StudioTool.mangaPanel ||
                                          state.activeTool ==
                                              StudioTool.speechBalloon ||
                                          state.activeTool ==
                                              StudioTool.shapes) {
                                        _shapeStartPos = paperPos;
                                        return;
                                      }

                                      if (state.activeTool == StudioTool.text ||
                                          state.activeTool ==
                                              StudioTool.bucketFill ||
                                          state.activeTool ==
                                              StudioTool.eyedropper) {
                                        return;
                                      }

                                      _isDrawing = true;
                                      _stabilizer.reset();
                                      _activePoints.clear();

                                      final rawPt = DrawingStrokePoint(
                                        x: paperPos.dx,
                                        y: paperPos.dy,
                                        pressure: _pointerPressure,
                                        tilt: _pointerTilt,
                                        timestamp: DateTime.now()
                                            .millisecondsSinceEpoch,
                                      );
                                      final stabilized = _stabilizer.addPoint(
                                        rawPt,
                                      );
                                      setState(
                                        () => _activePoints.add(stabilized),
                                      );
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

                                      if (_isTransforming) {
                                        setState(
                                          () => _transformCurrentPos = paperPos,
                                        );
                                        return;
                                      }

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
                                        pressure: _pointerPressure,
                                        tilt: _pointerTilt,
                                        timestamp: DateTime.now()
                                            .millisecondsSinceEpoch,
                                      );
                                      final stabilized = _stabilizer.addPoint(
                                        rawPt,
                                      );
                                      setState(
                                        () => _activePoints.add(stabilized),
                                      );
                                    },
                                    onPanEnd: (details) {
                                      _isPanning = false;

                                      if (_isTransforming) {
                                        final bounds = _transformBounds;
                                        final start = _transformStartPos;
                                        final end = _transformCurrentPos;
                                        if (bounds != null &&
                                            start != null &&
                                            end != null) {
                                          final translation = end - start;
                                          final current =
                                              state.selection ??
                                              SelectionMask(
                                                toolType:
                                                    SelectionToolType.rectangle,
                                                boundingBox: bounds,
                                              );
                                          final changed = notifier
                                              .applyRasterOperation(
                                                RasterEditOperation.transform(
                                                  bounds: bounds,
                                                  translation: translation,
                                                  selection: current,
                                                ),
                                              );
                                          if (changed > 0) {
                                            notifier.setSelection(
                                              current.copyWith(
                                                outlinePoints: current
                                                    .outlinePoints
                                                    .map(
                                                      (point) =>
                                                          point + translation,
                                                    )
                                                    .toList(),
                                                boundingBox: current.boundingBox
                                                    ?.shift(translation),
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

                                      if (_isSelecting &&
                                          _selectionPoints.length >= 2) {
                                        _isSelecting = false;
                                        final selectionTool =
                                            state.activeSelectionTool;
                                        final selectionPoints =
                                            selectionTool ==
                                                    SelectionToolType
                                                        .rectangle ||
                                                selectionTool ==
                                                    SelectionToolType.ellipse
                                            ? const <Offset>[]
                                            : List.of(_selectionPoints);
                                        notifier.setSelection(
                                          SelectionMask(
                                            toolType: selectionTool,
                                            outlinePoints: selectionPoints,
                                            boundingBox: SelectionMask.boundsOf(
                                              _selectionPoints,
                                            ),
                                          ),
                                        );
                                        setState(
                                          () => _selectionPoints.clear(),
                                        );
                                        return;
                                      }

                                      if (_shapeStartPos != null) {
                                        final rawPaperPos = _screenToPaperCoord(
                                          details.localPosition,
                                          viewportSize,
                                          state.viewZoom,
                                          state.viewRotation,
                                          state.viewPan,
                                          state.payload.pixelSize,
                                        );
                                        final paperPos = Offset(
                                          rawPaperPos.dx
                                              .clamp(
                                                0.0,
                                                state.payload.pixelWidth,
                                              )
                                              .toDouble(),
                                          rawPaperPos.dy
                                              .clamp(
                                                0.0,
                                                state.payload.pixelHeight,
                                              )
                                              .toDouble(),
                                        );
                                        final start = _shapeStartPos!;
                                        final bounds = Rect.fromPoints(
                                          start,
                                          paperPos,
                                        );
                                        switch (state.activeTool) {
                                          case StudioTool.shapes:
                                            notifier.addShapeToActiveLayer(
                                              VectorShapeObject(
                                                id: 'shape_${DateTime.now().microsecondsSinceEpoch}',
                                                kind: state.activeShapeKind,
                                                points: [start, paperPos],
                                                fill: state.shapeFillColor,
                                                stroke: state.shapeStrokeColor,
                                                strokeWidth:
                                                    state.shapeStrokeWidth,
                                                toneType:
                                                    state.activeScreenTone,
                                                toneFrequency:
                                                    state.screenToneFrequency,
                                                toneAngle:
                                                    state.screenToneAngle,
                                              ),
                                            );
                                            break;
                                          case StudioTool.ruler:
                                            final ruler = switch (state
                                                .activeRulerType) {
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
                                                radius:
                                                    (paperPos - start).distance,
                                              ),
                                              RulerType.radialFocus => RulerGuide(
                                                id: 'ruler_${DateTime.now().microsecondsSinceEpoch}',
                                                type: RulerType.radialFocus,
                                                origin: start,
                                                target: paperPos,
                                              ),
                                              RulerType.symmetryMirror =>
                                                RulerGuide(
                                                  id: 'ruler_${DateTime.now().microsecondsSinceEpoch}',
                                                  type:
                                                      RulerType.symmetryMirror,
                                                  origin: start,
                                                  target: paperPos,
                                                ),
                                              RulerType.perspective1Point =>
                                                RulerGuide(
                                                  id: 'ruler_${DateTime.now().microsecondsSinceEpoch}',
                                                  type: RulerType
                                                      .perspective1Point,
                                                  origin: start,
                                                  target: paperPos,
                                                  vanishingPoints: [start],
                                                ),
                                              RulerType.perspective2Point =>
                                                RulerGuide(
                                                  id: 'ruler_${DateTime.now().microsecondsSinceEpoch}',
                                                  type: RulerType
                                                      .perspective2Point,
                                                  origin: start,
                                                  target: paperPos,
                                                  vanishingPoints: [
                                                    start,
                                                    paperPos,
                                                  ],
                                                ),
                                              RulerType.perspective3Point =>
                                                RulerGuide(
                                                  id: 'ruler_${DateTime.now().microsecondsSinceEpoch}',
                                                  type: RulerType
                                                      .perspective3Point,
                                                  origin: start,
                                                  target: paperPos,
                                                  vanishingPoints: [
                                                    start,
                                                    paperPos,
                                                    bounds.center,
                                                  ],
                                                ),
                                            };
                                            notifier.addRuler(ruler);
                                            break;
                                          case StudioTool.mangaPanel:
                                            if (bounds.width >= 8 &&
                                                bounds.height >= 8) {
                                              notifier.addMangaPanel(
                                                MangaPanelCut(
                                                  id: 'panel_${DateTime.now().microsecondsSinceEpoch}',
                                                  rect: bounds,
                                                  borderWidth:
                                                      state.shapeStrokeWidth,
                                                  borderColor:
                                                      state.shapeStrokeColor,
                                                ),
                                              );
                                            }
                                            break;
                                          case StudioTool.speechBalloon:
                                            if (bounds.width >= 8 &&
                                                bounds.height >= 8) {
                                              notifier.addSpeechBalloon(
                                                SpeechBalloon(
                                                  id: 'balloon_${DateTime.now().microsecondsSinceEpoch}',
                                                  position: bounds.topLeft,
                                                  size: bounds.size,
                                                  tailTarget: Offset(
                                                    bounds.center.dx,
                                                    min(
                                                      state.payload.pixelHeight,
                                                      bounds.bottom + 32,
                                                    ),
                                                  ),
                                                  type: state.activeBalloonType,
                                                  fontSize:
                                                      state.activeFontSize,
                                                  textColor: state.primaryColor,
                                                  borderColor:
                                                      state.shapeStrokeColor,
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

                                      if (state.activeTool ==
                                              StudioTool.smudge ||
                                          state.activeTool == StudioTool.blur) {
                                        if (_activePoints.isNotEmpty) {
                                          final effectPoints = _activePoints
                                              .map((point) => point.offset)
                                              .toList();
                                          final operation =
                                              state.activeTool ==
                                                  StudioTool.smudge
                                              ? RasterEditOperation.smudge(
                                                  points: effectPoints,
                                                  radius: state.brushSize,
                                                  strength: state.brushOpacity,
                                                  selection: state.selection,
                                                )
                                              : RasterEditOperation.blur(
                                                  points: effectPoints,
                                                  radius: state.brushSize,
                                                  strength: state.brushOpacity,
                                                  selection: state.selection,
                                                );
                                          notifier.applyRasterOperation(
                                            operation,
                                          );
                                        }
                                        setState(() => _activePoints.clear());
                                        return;
                                      }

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
                                          toneFrequency:
                                              state.screenToneFrequency,
                                          toneAngle: state.screenToneAngle,
                                        );
                                        notifier.addStrokeToActiveLayer(
                                          newStroke,
                                        );
                                      }
                                      setState(() => _activePoints.clear());
                                    },
                                    onTapUp: (details) => _handleTapUp(
                                      details,
                                      viewportSize,
                                      state,
                                      notifier,
                                    ),
                                    child: ClipRect(
                                      child: CustomPaint(
                                        size: Size.infinite,
                                        painter: StudioCanvasPainter(
                                          payload: state.payload,
                                          rasterImage: _rasterImage,
                                          rasterImageScale:
                                              state.rasterPreviewScale,
                                          activePoints: _activePoints,
                                          activeBrush: state.activeBrush,
                                          activeColor: state.primaryColor,
                                          activeSize: state.brushSize,
                                          activeOpacity: state.brushOpacity,
                                          isEraser:
                                              state.activeTool ==
                                              StudioTool.eraser,
                                          selection: state.selection,
                                          rulers: state.rulers,
                                          mangaStructure:
                                              state.payload.mangaStructure,
                                          zoom: state.viewZoom,
                                          rotation: state.viewRotation,
                                          pan: state.viewPan,
                                          canvasPixelSize:
                                              state.payload.pixelSize,
                                          activeLayerIndex:
                                              state.activeLayerIndex,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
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
                              ],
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
