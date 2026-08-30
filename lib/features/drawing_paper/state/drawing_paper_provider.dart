import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';
import 'package:varian/features/drawing_paper/domain/models/ruler_guide.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';
import 'package:varian/features/drawing_paper/domain/services/timelapse_recorder.dart';

enum StudioTool {
  brush,
  eraser,
  bucketFill,
  lassoFill,
  smudge,
  blur,
  selection,
  transform,
  shapes,
  mangaPanel,
  speechBalloon,
  text,
  eyedropper,
  ruler,
  hand,
}

enum StudioTransformMode {
  free,
  scale,
  rotate,
  flipH,
  flipV,
  perspective,
  meshWarp,
}

class DrawingStudioState {
  final DrawingPaperPayload payload;
  final StudioTool activeTool;
  final StudioBrushCategory activeBrush;
  final Color primaryColor;
  final Color secondaryColor;
  final double brushSize;
  final double brushOpacity;
  final double stabilizer;
  final bool enableTaper;
  final double viewZoom;
  final double viewRotation; // radians
  final Offset viewPan;
  final int activeLayerIndex;
  final SelectionMask? selection;
  final List<RulerGuide> rulers;
  final bool isRecordingTimelapse;
  final int undoCount;
  final int redoCount;
  final SelectionToolType activeSelectionTool;
  final SelectionOperation activeSelectionOp;
  final List<DrawingStroke> strokeClipboard;
  final List<VectorShapeObject> shapeClipboard;
  final List<TextObjectData> textClipboard;
  final ShapeKind activeShapeKind;
  final ScreenToneType activeScreenTone;
  final double screenToneFrequency;
  final double screenToneAngle;
  final StudioTransformMode transformMode;
  final Rect? transformBounds;
  final double transformRotation;
  final Color shapeFillColor;
  final Color shapeStrokeColor;
  final double shapeStrokeWidth;
  final String activeFontFamily;
  final double activeFontSize;
  final bool activeTextVertical;
  final Color activeTextOutlineColor;
  final double activeTextOutlineWidth;

  const DrawingStudioState({
    required this.payload,
    this.activeTool = StudioTool.brush,
    this.activeBrush = StudioBrushCategory.gPen,
    this.primaryColor = const Color(0xFF000000),
    this.secondaryColor = const Color(0xFFFFFFFF),
    this.brushSize = 6.0,
    this.brushOpacity = 1.0,
    this.stabilizer = 0.4,
    this.enableTaper = true,
    this.viewZoom = 1.0,
    this.viewRotation = 0.0,
    this.viewPan = Offset.zero,
    this.activeLayerIndex = 0,
    this.selection,
    this.rulers = const [],
    this.isRecordingTimelapse = true,
    this.undoCount = 0,
    this.redoCount = 0,
    this.activeSelectionTool = SelectionToolType.lasso,
    this.activeSelectionOp = SelectionOperation.replace,
    this.strokeClipboard = const [],
    this.shapeClipboard = const [],
    this.textClipboard = const [],
    this.activeShapeKind = ShapeKind.rectangle,
    this.activeScreenTone = ScreenToneType.none,
    this.screenToneFrequency = 24.0,
    this.screenToneAngle = 45.0,
    this.transformMode = StudioTransformMode.free,
    this.transformBounds,
    this.transformRotation = 0.0,
    this.shapeFillColor = const Color(0x00000000),
    this.shapeStrokeColor = const Color(0xFF000000),
    this.shapeStrokeWidth = 3.0,
    this.activeFontFamily = 'Roboto',
    this.activeFontSize = 24.0,
    this.activeTextVertical = false,
    this.activeTextOutlineColor = Colors.transparent,
    this.activeTextOutlineWidth = 0.0,
  });

  DrawingLayer? get activeLayer {
    if (payload.layers.isEmpty) return null;
    final idx = activeLayerIndex.clamp(0, payload.layers.length - 1);
    return payload.layers[idx];
  }

  DrawingStudioState copyWith({
    DrawingPaperPayload? payload,
    StudioTool? activeTool,
    StudioBrushCategory? activeBrush,
    Color? primaryColor,
    Color? secondaryColor,
    double? brushSize,
    double? brushOpacity,
    double? stabilizer,
    bool? enableTaper,
    double? viewZoom,
    double? viewRotation,
    Offset? viewPan,
    int? activeLayerIndex,
    SelectionMask? selection,
    List<RulerGuide>? rulers,
    bool? isRecordingTimelapse,
    int? undoCount,
    int? redoCount,
    SelectionToolType? activeSelectionTool,
    SelectionOperation? activeSelectionOp,
    List<DrawingStroke>? strokeClipboard,
    List<VectorShapeObject>? shapeClipboard,
    List<TextObjectData>? textClipboard,
    ShapeKind? activeShapeKind,
    ScreenToneType? activeScreenTone,
    double? screenToneFrequency,
    double? screenToneAngle,
    StudioTransformMode? transformMode,
    Rect? transformBounds,
    double? transformRotation,
    Color? shapeFillColor,
    Color? shapeStrokeColor,
    double? shapeStrokeWidth,
    String? activeFontFamily,
    double? activeFontSize,
    bool? activeTextVertical,
    Color? activeTextOutlineColor,
    double? activeTextOutlineWidth,
  }) {
    return DrawingStudioState(
      payload: payload ?? this.payload,
      activeTool: activeTool ?? this.activeTool,
      activeBrush: activeBrush ?? this.activeBrush,
      primaryColor: primaryColor ?? this.primaryColor,
      secondaryColor: secondaryColor ?? this.secondaryColor,
      brushSize: brushSize ?? this.brushSize,
      brushOpacity: brushOpacity ?? this.brushOpacity,
      stabilizer: stabilizer ?? this.stabilizer,
      enableTaper: enableTaper ?? this.enableTaper,
      viewZoom: viewZoom ?? this.viewZoom,
      viewRotation: viewRotation ?? this.viewRotation,
      viewPan: viewPan ?? this.viewPan,
      activeLayerIndex: activeLayerIndex ?? this.activeLayerIndex,
      selection: selection ?? this.selection,
      rulers: rulers ?? this.rulers,
      isRecordingTimelapse: isRecordingTimelapse ?? this.isRecordingTimelapse,
      undoCount: undoCount ?? this.undoCount,
      redoCount: redoCount ?? this.redoCount,
      activeSelectionTool: activeSelectionTool ?? this.activeSelectionTool,
      activeSelectionOp: activeSelectionOp ?? this.activeSelectionOp,
      strokeClipboard: strokeClipboard ?? this.strokeClipboard,
      shapeClipboard: shapeClipboard ?? this.shapeClipboard,
      textClipboard: textClipboard ?? this.textClipboard,
      activeShapeKind: activeShapeKind ?? this.activeShapeKind,
      activeScreenTone: activeScreenTone ?? this.activeScreenTone,
      screenToneFrequency: screenToneFrequency ?? this.screenToneFrequency,
      screenToneAngle: screenToneAngle ?? this.screenToneAngle,
      transformMode: transformMode ?? this.transformMode,
      transformBounds: transformBounds ?? this.transformBounds,
      transformRotation: transformRotation ?? this.transformRotation,
      shapeFillColor: shapeFillColor ?? this.shapeFillColor,
      shapeStrokeColor: shapeStrokeColor ?? this.shapeStrokeColor,
      shapeStrokeWidth: shapeStrokeWidth ?? this.shapeStrokeWidth,
      activeFontFamily: activeFontFamily ?? this.activeFontFamily,
      activeFontSize: activeFontSize ?? this.activeFontSize,
      activeTextVertical: activeTextVertical ?? this.activeTextVertical,
      activeTextOutlineColor:
          activeTextOutlineColor ?? this.activeTextOutlineColor,
      activeTextOutlineWidth:
          activeTextOutlineWidth ?? this.activeTextOutlineWidth,
    );
  }
}

class DrawingStudioNotifier extends StateNotifier<DrawingStudioState> {
  final List<DrawingPaperPayload> _undoStack = [];
  final List<DrawingPaperPayload> _redoStack = [];
  final TimelapseRecorder timelapseRecorder = TimelapseRecorder();

  DrawingStudioNotifier(DrawingPaperPayload initialPayload)
    : super(
        DrawingStudioState(
          payload: initialPayload,
          activeLayerIndex: initialPayload.activeLayerIndex,
          rulers: initialPayload.rulers,
          selection: initialPayload.activeSelection,
          stabilizer: initialPayload.stabilizerStrength,
          enableTaper: initialPayload.enableTaper,
        ),
      ) {
    timelapseRecorder.start();
    timelapseRecorder.captureStep(
      action: 'Initial Open',
      layers: initialPayload.layers,
    );
  }

  void _recordHistory(String action) {
    _undoStack.add(state.payload.clone());
    if (_undoStack.length > 50) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();

    timelapseRecorder.captureStep(action: action, layers: state.payload.layers);

    state = state.copyWith(
      undoCount: _undoStack.length,
      redoCount: _redoStack.length,
    );
  }

  void undo() {
    if (_undoStack.isEmpty) return;
    final prev = _undoStack.removeLast();
    _redoStack.add(state.payload.clone());
    state = state.copyWith(
      payload: prev,
      activeLayerIndex: prev.activeLayerIndex.clamp(0, prev.layers.length - 1),
      undoCount: _undoStack.length,
      redoCount: _redoStack.length,
    );
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    final next = _redoStack.removeLast();
    _undoStack.add(state.payload.clone());
    state = state.copyWith(
      payload: next,
      activeLayerIndex: next.activeLayerIndex.clamp(0, next.layers.length - 1),
      undoCount: _undoStack.length,
      redoCount: _redoStack.length,
    );
  }

  // --- Tools & Colors ---
  void setTool(StudioTool tool) => state = state.copyWith(activeTool: tool);

  void setPrimaryColor(Color color) {
    final hex =
        '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
    final history = List<String>.from(state.payload.colorHistory);
    if (!history.contains(hex)) {
      history.insert(0, hex);
      if (history.length > 16) history.removeLast();
    }
    state = state.copyWith(
      primaryColor: color,
      payload: state.payload.copyWith(colorHistory: history),
    );
  }

  void setSecondaryColor(Color color) {
    state = state.copyWith(secondaryColor: color);
  }

  void setBrush(StudioBrushCategory brush) {
    state = state.copyWith(
      activeBrush: brush,
      activeTool: brush.name.contains('eraser')
          ? StudioTool.eraser
          : (brush == StudioBrushCategory.smudge
                ? StudioTool.smudge
                : (brush == StudioBrushCategory.blurTool
                      ? StudioTool.blur
                      : StudioTool.brush)),
    );
  }

  void swapColors() => state = state.copyWith(
    primaryColor: state.secondaryColor,
    secondaryColor: state.primaryColor,
  );

  void setSelectionTool(SelectionToolType tool) =>
      state = state.copyWith(activeSelectionTool: tool);
  void setSelectionOperation(SelectionOperation op) =>
      state = state.copyWith(activeSelectionOp: op);

  void invertSelection() {
    if (state.selection == null) return;
    _recordHistory('Invert Selection');
    final inv = state.selection!.copyWith(inverted: !state.selection!.inverted);
    setSelection(inv);
  }

  void copySelection() {
    final layer = state.activeLayer;
    if (layer == null) return;
    state = state.copyWith(
      strokeClipboard: List.of(layer.strokes),
      shapeClipboard: List.of(layer.shapes),
      textClipboard: List.of(layer.texts),
    );
  }

  void cutSelection() {
    copySelection();
    clearActiveLayer();
  }

  void pasteClipboard() {
    if (state.strokeClipboard.isEmpty &&
        state.shapeClipboard.isEmpty &&
        state.textClipboard.isEmpty) {
      return;
    }
    _recordHistory('Paste Selection');

    final layer = state.activeLayer;
    if (layer == null) return;

    final newStrokes = List<DrawingStroke>.from(layer.strokes)
      ..addAll(
        state.strokeClipboard.map(
          (s) =>
              s.copyWith(id: 'stroke_${DateTime.now().microsecondsSinceEpoch}'),
        ),
      );
    final newShapes = List<VectorShapeObject>.from(layer.shapes)
      ..addAll(
        state.shapeClipboard.map(
          (s) =>
              s.copyWith(id: 'shape_${DateTime.now().microsecondsSinceEpoch}'),
        ),
      );
    final newTexts = List<TextObjectData>.from(layer.texts)
      ..addAll(
        state.textClipboard.map(
          (t) =>
              t.copyWith(id: 'text_${DateTime.now().microsecondsSinceEpoch}'),
        ),
      );

    updateActiveLayer(
      (l) =>
          l.copyWith(strokes: newStrokes, shapes: newShapes, texts: newTexts),
    );
  }

  void addShapeToActiveLayer(VectorShapeObject shape) {
    if (state.payload.layers.isEmpty) return;
    _recordHistory('Add Vector Shape');

    final layers = List<DrawingLayer>.from(state.payload.layers);
    final idx = state.activeLayerIndex.clamp(0, layers.length - 1);
    final target = layers[idx];

    if (target.locked || !target.visible) return;

    final newShapes = List<VectorShapeObject>.from(target.shapes)..add(shape);
    layers[idx] = target.copyWith(shapes: newShapes);

    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
  }

  void addTextToActiveLayer(TextObjectData textObj) {
    if (state.payload.layers.isEmpty) return;
    _recordHistory('Add Text');

    final layers = List<DrawingLayer>.from(state.payload.layers);
    final idx = state.activeLayerIndex.clamp(0, layers.length - 1);
    final target = layers[idx];

    if (target.locked || !target.visible) return;

    final newTexts = List<TextObjectData>.from(target.texts)..add(textObj);
    layers[idx] = target.copyWith(texts: newTexts);

    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
  }

  void duplicateActiveLayer() {
    final layer = state.activeLayer;
    if (layer == null) return;
    _recordHistory('Duplicate Layer');

    final layers = List<DrawingLayer>.from(state.payload.layers);
    final dup = layer.copyWith(
      id: 'layer_${DateTime.now().microsecondsSinceEpoch}',
      name: '${layer.name} Copy',
      strokes: List.of(layer.strokes),
      shapes: List.of(layer.shapes),
      texts: List.of(layer.texts),
    );

    layers.insert(state.activeLayerIndex, dup);
    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
  }

  void addFolderLayer({String? name}) {
    addLayer(name: name ?? 'Folder Group', type: LayerType.folder);
  }

  void toggleGrid() => state = state.copyWith(
    payload: state.payload.copyWith(showGrid: !state.payload.showGrid),
  );
  void togglePixelGrid() => state = state.copyWith(
    payload: state.payload.copyWith(
      showPixelGrid: !state.payload.showPixelGrid,
    ),
  );
  void toggleMangaBleed() => state = state.copyWith(
    payload: state.payload.copyWith(
      showMangaBleed: !state.payload.showMangaBleed,
    ),
  );
  void updateReferenceConfig(ReferenceImageConfig config) {
    state = state.copyWith(
      payload: state.payload.copyWith(referenceConfig: config),
    );
  }

  void setBrushSize(double size) =>
      state = state.copyWith(brushSize: size.clamp(1.0, 300.0));
  void setBrushOpacity(double opacity) =>
      state = state.copyWith(brushOpacity: opacity.clamp(0.01, 1.0));
  void setStabilizer(double val) =>
      state = state.copyWith(stabilizer: val.clamp(0.0, 1.0));
  void setEnableTaper(bool val) => state = state.copyWith(enableTaper: val);

  // --- View Manipulation ---
  void panBy(double dx, double dy, {Size? viewportSize, Size? paperSize}) {
    double newPanX = state.viewPan.dx + dx;
    double newPanY = state.viewPan.dy + dy;

    if (viewportSize != null && paperSize != null) {
      // Hitung batas maksimum geser agar kertas tidak hilang dari layar
      final scaledW = paperSize.width * state.viewZoom;
      final scaledH = paperSize.height * state.viewZoom;
      final maxPanX = (viewportSize.width / 2) + (scaledW / 2) - 60;
      final maxPanY = (viewportSize.height / 2) + (scaledH / 2) - 60;

      newPanX = newPanX.clamp(-maxPanX, maxPanX);
      newPanY = newPanY.clamp(-maxPanY, maxPanY);
    }

    state = state.copyWith(viewPan: Offset(newPanX, newPanY));
  }

  void zoomBy(
    double delta,
    Offset focalPoint,
    Size viewportSize,
    Size paperSize,
  ) {
    final oldZoom = state.viewZoom;
    final newZoom = (oldZoom * delta).clamp(0.15, 10.0);
    if (oldZoom == newZoom) return;

    // Zoom terhadap focalPoint mouse cursor
    final center = Offset(viewportSize.width / 2, viewportSize.height / 2);
    final focusFromCenter = focalPoint - center;
    final newPan =
        focusFromCenter -
        (focusFromCenter - state.viewPan) * (newZoom / oldZoom);

    final scaledW = paperSize.width * newZoom;
    final scaledH = paperSize.height * newZoom;
    final maxPanX = (viewportSize.width / 2) + (scaledW / 2) - 60;
    final maxPanY = (viewportSize.height / 2) + (scaledH / 2) - 60;

    state = state.copyWith(
      viewZoom: newZoom,
      viewPan: Offset(
        newPan.dx.clamp(-maxPanX, maxPanX),
        newPan.dy.clamp(-maxPanY, maxPanY),
      ),
    );
  }

  void setViewZoom(double zoom) =>
      state = state.copyWith(viewZoom: zoom.clamp(0.15, 10.0));
  void setViewRotation(double rot) => state = state.copyWith(viewRotation: rot);
  void setViewPan(Offset pan) => state = state.copyWith(viewPan: pan);
  void resetView({Size? viewportSize, Size? paperSize}) {
    double initialZoom = 1.0;
    if (viewportSize != null && paperSize != null) {
      final padW = viewportSize.width - 80;
      final padH = viewportSize.height - 80;
      final scaleX = padW / paperSize.width;
      final scaleY = padH / paperSize.height;
      initialZoom = (scaleX < scaleY ? scaleX : scaleY).clamp(0.15, 2.0);
    }
    state = state.copyWith(
      viewZoom: initialZoom,
      viewRotation: 0.0,
      viewPan: Offset.zero,
    );
  }

  // --- Selection & Transform Engine ---
  void applyTransformToActiveLayer({
    Offset? translation,
    double scale = 1.0,
    double rotation = 0.0,
    bool flipH = false,
    bool flipV = false,
    Offset? pivot,
  }) {
    final layer = state.activeLayer;
    if (layer == null) return;
    _recordHistory('Transform Layer');

    final bounds = _layerBounds(layer);
    if (bounds == null) return;

    final center = pivot ?? bounds.center;
    Offset local(Offset p) {
      var pt = p;
      if (translation != null) pt = pt + translation;
      // Scale relative to center
      pt = Offset(
        center.dx + (pt.dx - center.dx) * scale,
        center.dy + (pt.dy - center.dy) * scale,
      );
      // Flip
      if (flipH) pt = Offset(2 * center.dx - pt.dx, pt.dy);
      if (flipV) pt = Offset(pt.dx, 2 * center.dy - pt.dy);
      // Rotate
      if (rotation != 0.0) {
        final cosA = cos(rotation);
        final sinA = sin(rotation);
        final dx = pt.dx - center.dx;
        final dy = pt.dy - center.dy;
        pt = Offset(
          center.dx + dx * cosA - dy * sinA,
          center.dy + dx * sinA + dy * cosA,
        );
      }
      return pt;
    }

    final newStrokes = layer.strokes.map((s) {
      return s.copyWith(
        points: s.points.map((pt) {
          final np = local(pt.offset);
          return DrawingStrokePoint(
            x: np.dx,
            y: np.dy,
            pressure: pt.pressure,
            tilt: pt.tilt,
            timestamp: pt.timestamp,
          );
        }).toList(),
      );
    }).toList();

    final newShapes = layer.shapes.map((s) {
      return s.copyWith(
        points: s.points.map(local).toList(),
        rotation: s.rotation + (rotation != 0.0 ? rotation : 0.0),
      );
    }).toList();

    final newTexts = layer.texts.map((t) {
      final np = local(Offset(t.x, t.y));
      return t.copyWith(
        x: np.dx,
        y: np.dy,
        width: t.width * (flipH ? -1 : 1).abs(),
      );
    }).toList();

    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[state.activeLayerIndex] = layer.copyWith(
      strokes: newStrokes,
      shapes: newShapes,
      texts: newTexts,
    );
    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
  }

  Rect? _layerBounds(DrawingLayer layer) {
    Rect? result;
    void expandRect(Rect? r) {
      if (r == null) return;
      if (result == null) {
        result = r;
      } else {
        result = result!.expandToInclude(r);
      }
    }

    for (final s in layer.strokes) {
      if (s.points.isEmpty) continue;
      expandRect(
        DrawingStroke.boundsOf(s.points.map((p) => p.offset).toList()),
      );
    }
    for (final s in layer.shapes) {
      expandRect(s.bounds);
    }
    for (final t in layer.texts) {
      expandRect(
        Rect.fromLTWH(t.x - 4, t.y - t.fontSize, t.width + 8, t.fontSize * 2),
      );
    }
    return result;
  }

  // --- Stroke & Layer Editing ---
  void addStrokeToActiveLayer(DrawingStroke stroke) {
    if (state.payload.layers.isEmpty) return;
    _recordHistory('Draw Stroke');

    final layers = List<DrawingLayer>.from(state.payload.layers);
    final idx = state.activeLayerIndex.clamp(0, layers.length - 1);
    final target = layers[idx];

    if (target.locked || !target.visible) return;

    final newStrokes = List<DrawingStroke>.from(target.strokes)..add(stroke);
    layers[idx] = target.copyWith(strokes: newStrokes);

    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
  }

  void addLayer({String? name, LayerType type = LayerType.raster}) {
    _recordHistory('Add Layer');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    final newId = 'layer_${DateTime.now().microsecondsSinceEpoch}';
    final newLayer = DrawingLayer(
      id: newId,
      name: name ?? 'Layer ${layers.length + 1}',
      type: type,
    );
    layers.insert(0, newLayer);
    state = state.copyWith(
      payload: state.payload.copyWith(layers: layers),
      activeLayerIndex: 0,
    );
  }

  void removeLayer(int index) {
    if (state.payload.layers.length <= 1) return;
    _recordHistory('Delete Layer');
    final layers = List<DrawingLayer>.from(state.payload.layers)
      ..removeAt(index);
    final nextIdx = index.clamp(0, layers.length - 1);
    state = state.copyWith(
      payload: state.payload.copyWith(layers: layers),
      activeLayerIndex: nextIdx,
    );
  }

  void reorderLayers(int oldIndex, int newIndex) {
    _recordHistory('Reorder Layers');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    final item = layers.removeAt(oldIndex);
    layers.insert(newIndex > oldIndex ? newIndex - 1 : newIndex, item);
    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
  }

  void setActiveLayerIndex(int index) {
    state = state.copyWith(
      activeLayerIndex: index.clamp(0, state.payload.layers.length - 1),
    );
  }

  void updateActiveLayer(DrawingLayer Function(DrawingLayer) updater) {
    if (state.payload.layers.isEmpty) return;
    _recordHistory('Update Layer');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    final idx = state.activeLayerIndex.clamp(0, layers.length - 1);
    layers[idx] = updater(layers[idx]);
    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
  }

  void mergeLayerDown(int index) {
    if (index >= state.payload.layers.length - 1) return;
    _recordHistory('Merge Layer Down');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    final upper = layers[index];
    final lower = layers[index + 1];

    final mergedStrokes = List<DrawingStroke>.from(lower.strokes)
      ..addAll(upper.strokes);
    layers[index + 1] = lower.copyWith(strokes: mergedStrokes);
    layers.removeAt(index);

    state = state.copyWith(
      payload: state.payload.copyWith(layers: layers),
      activeLayerIndex: index.clamp(0, layers.length - 1),
    );
  }

  void clearActiveLayer() {
    if (state.payload.layers.isEmpty) return;
    _recordHistory('Clear Layer');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    final idx = state.activeLayerIndex.clamp(0, layers.length - 1);
    layers[idx] = layers[idx].copyWith(strokes: []);
    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
  }

  // --- Manga & Comic Panels ---
  void setMangaStructure(MangaStructure structure) {
    _recordHistory('Update Manga Layout');
    state = state.copyWith(
      payload: state.payload.copyWith(mangaStructure: structure),
    );
  }

  void addSpeechBalloon(SpeechBalloon balloon) {
    _recordHistory('Add Speech Balloon');
    final struct = state.payload.mangaStructure ?? const MangaStructure();
    final updated = struct.copyWith(
      balloons: List.of(struct.balloons)..add(balloon),
    );
    state = state.copyWith(
      payload: state.payload.copyWith(mangaStructure: updated),
    );
  }

  // --- Rulers & Guides ---
  void addRuler(RulerGuide ruler) {
    final list = List<RulerGuide>.from(state.rulers)..add(ruler);
    state = state.copyWith(
      rulers: list,
      payload: state.payload.copyWith(rulers: list),
    );
  }

  void toggleRuler(String id) {
    final list = state.rulers
        .map((r) => r.id == id ? r.copyWith(active: !r.active) : r)
        .toList();
    state = state.copyWith(
      rulers: list,
      payload: state.payload.copyWith(rulers: list),
    );
  }

  void clearRulers() {
    state = state.copyWith(
      rulers: [],
      payload: state.payload.copyWith(rulers: []),
    );
  }

  // --- Selection ---
  void setSelection(SelectionMask? mask) {
    state = state.copyWith(
      selection: mask,
      payload: state.payload.copyWith(activeSelection: mask),
    );
  }

  void clearSelection() => setSelection(null);
}

final drawingStudioProviderFamily = StateNotifierProvider.autoDispose
    .family<DrawingStudioNotifier, DrawingStudioState, DrawingPaperPayload>((
      ref,
      payload,
    ) {
      return DrawingStudioNotifier(payload);
    });
