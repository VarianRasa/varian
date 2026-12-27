import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/krita_brush_catalog.dart';
import 'package:varian/features/drawing_paper/domain/models/manga_frame.dart';
import 'package:varian/features/drawing_paper/domain/models/raster_edit_operation.dart';
import 'package:varian/features/drawing_paper/domain/models/ruler_guide.dart';
import 'package:varian/features/drawing_paper/domain/models/selection_mask.dart';
import 'package:varian/features/drawing_paper/domain/models/studio_item_selection.dart';
import 'package:varian/features/drawing_paper/domain/services/adjustment_filter_service.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/native_bridge/native_engine_runtime.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/unified_brush_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/saier_capy_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_paper_renderer.dart';
import 'package:varian/features/drawing_paper/domain/services/flood_fill_service.dart';
import 'package:varian/features/drawing_paper/domain/services/my_paint_brush_catalog.dart';
import 'package:varian/features/drawing_paper/domain/services/ruler_assist_service.dart';
import 'package:varian/features/drawing_paper/domain/services/studio_filter_service.dart';
import 'package:varian/features/drawing_paper/domain/services/studio_item_selection_service.dart';
import 'package:varian/features/drawing_paper/domain/services/raster_canvas_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/tiled_raster_surface.dart';
import 'package:varian/features/drawing_paper/domain/services/timelapse_recorder.dart';
import 'package:varian/features/drawing_paper/domain/services/transform_warp_service.dart';

/// Per-tool remembered brush configuration (size, opacity, preset) so switching
/// between Brush, Eraser, Smudge, and Blur preserves artist preferences.
class ToolBrushMemory {
  final StudioBrushCategory brush;
  final BrushStudioConfig? engineConfig;
  final double size;
  final double opacity;

  const ToolBrushMemory({
    required this.brush,
    this.engineConfig,
    required this.size,
    required this.opacity,
  });
}

enum StudioTool {
  brush,
  eraser,
  bucketFill,
  gradient,
  lassoFill,
  smudge,
  blur,
  liquify,
  selection,
  itemSelection,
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

bool _isLayerEditable(DrawingPaperPayload payload, DrawingLayer layer) =>
    FocusStudioItemCatalog.isLayerEditable(payload, layer);

({RasterSurface surface, double scale}) _buildPreviewRaster(
  DrawingPaperPayload payload,
) => DrawingPaperRenderer.buildRasterPreview(payload, maxDimension: null);

class DrawingStudioState {
  static const Object _unset = Object();

  final DrawingPaperPayload payload;
  final RasterSurface? rasterSurface;
  final double rasterPreviewScale;
  final StudioTool activeTool;
  final StudioBrushCategory activeBrush;
  final BrushStudioConfig? activeEngineConfig;
  final List<BrushStudioConfig> customBrushPresets;
  final StudioStylusSettings stylusSettings;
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
  final List<FocusStudioItemReference> selectedItems;
  final List<FocusStudioClipboardItem> itemClipboard;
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
  final RulerType activeRulerType;
  final SpeechBalloonType activeBalloonType;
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
  final bool valueCheckEnabled;
  final bool canvasFlippedH;
  final bool cmykSoftProof;
  final bool editingMask;
  final double selectionTolerance;
  final int symmetrySlices;
  final Map<StudioTool, ToolBrushMemory> toolBrushMemory;
  final List<String> favoriteBrushIds;
  final List<String> recentBrushIds;
  final bool gradientRadial;
  final bool gradientToTransparent;
  final LiquifyBrushMode liquifyMode;
  final double liquifyStrength;
  final bool animationAssistEnabled;
  final bool onionSkinEnabled;
  final int animationFps;
  final bool showSideSliders;
  final bool quickShapeEnabled;

  const DrawingStudioState({
    required this.payload,
    this.rasterSurface,
    this.rasterPreviewScale = 1.0,
    this.activeTool = StudioTool.brush,
    this.activeBrush = StudioBrushCategory.gPen,
    this.activeEngineConfig,
    this.customBrushPresets = const [],
    this.stylusSettings = const StudioStylusSettings(),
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
    this.selectedItems = const [],
    this.itemClipboard = const [],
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
    this.activeRulerType = RulerType.straight,
    this.activeBalloonType = SpeechBalloonType.speechOval,
    this.activeScreenTone = ScreenToneType.none,
    this.screenToneFrequency = 24.0,
    this.screenToneAngle = 45.0,
    this.transformMode = StudioTransformMode.free,
    this.transformBounds,
    this.transformRotation = 0.0,
    this.shapeFillColor = const Color(0xFFFFFFFF),
    this.shapeStrokeColor = const Color(0xFF000000),
    this.shapeStrokeWidth = 3.0,
    this.activeFontFamily = 'Roboto',
    this.activeFontSize = 24.0,
    this.activeTextVertical = false,
    this.activeTextOutlineColor = Colors.transparent,
    this.activeTextOutlineWidth = 0.0,
    this.valueCheckEnabled = false,
    this.canvasFlippedH = false,
    this.cmykSoftProof = false,
    this.editingMask = false,
    this.selectionTolerance = 32.0,
    this.symmetrySlices = 2,
    this.toolBrushMemory = const {},
    this.favoriteBrushIds = const [],
    this.recentBrushIds = const [],
    this.gradientRadial = false,
    this.gradientToTransparent = false,
    this.liquifyMode = LiquifyBrushMode.push,
    this.liquifyStrength = 0.65,
    this.animationAssistEnabled = false,
    this.onionSkinEnabled = true,
    this.animationFps = 12,
    this.showSideSliders = true,
    this.quickShapeEnabled = true,
  });

  DrawingLayer? get activeLayer {
    if (payload.layers.isEmpty) return null;
    final idx = activeLayerIndex.clamp(0, payload.layers.length - 1);
    return payload.layers[idx];
  }

  DrawingStudioState copyWith({
    DrawingPaperPayload? payload,
    RasterSurface? rasterSurface,
    double? rasterPreviewScale,
    StudioTool? activeTool,
    StudioBrushCategory? activeBrush,
    Object? activeEngineConfig = _unset,
    List<BrushStudioConfig>? customBrushPresets,
    StudioStylusSettings? stylusSettings,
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
    Object? selection = _unset,
    List<FocusStudioItemReference>? selectedItems,
    List<FocusStudioClipboardItem>? itemClipboard,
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
    RulerType? activeRulerType,
    SpeechBalloonType? activeBalloonType,
    ScreenToneType? activeScreenTone,
    double? screenToneFrequency,
    double? screenToneAngle,
    StudioTransformMode? transformMode,
    Object? transformBounds = _unset,
    double? transformRotation,
    Color? shapeFillColor,
    Color? shapeStrokeColor,
    double? shapeStrokeWidth,
    String? activeFontFamily,
    double? activeFontSize,
    bool? activeTextVertical,
    Color? activeTextOutlineColor,
    double? activeTextOutlineWidth,
    bool? valueCheckEnabled,
    bool? canvasFlippedH,
    bool? cmykSoftProof,
    bool? editingMask,
    double? selectionTolerance,
    int? symmetrySlices,
    Map<StudioTool, ToolBrushMemory>? toolBrushMemory,
    List<String>? favoriteBrushIds,
    List<String>? recentBrushIds,
    bool? gradientRadial,
    bool? gradientToTransparent,
    LiquifyBrushMode? liquifyMode,
    double? liquifyStrength,
    bool? animationAssistEnabled,
    bool? onionSkinEnabled,
    int? animationFps,
    bool? showSideSliders,
    bool? quickShapeEnabled,
  }) {
    return DrawingStudioState(
      payload: payload ?? this.payload,
      rasterSurface: rasterSurface ?? this.rasterSurface,
      rasterPreviewScale: rasterPreviewScale ?? this.rasterPreviewScale,
      activeTool: activeTool ?? this.activeTool,
      activeBrush: activeBrush ?? this.activeBrush,
      activeEngineConfig: activeEngineConfig == _unset
          ? this.activeEngineConfig
          : activeEngineConfig as BrushStudioConfig?,
      customBrushPresets: customBrushPresets ?? this.customBrushPresets,
      stylusSettings: stylusSettings ?? this.stylusSettings,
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
      selection: selection == _unset
          ? this.selection
          : selection as SelectionMask?,
      selectedItems: selectedItems ?? this.selectedItems,
      itemClipboard: itemClipboard ?? this.itemClipboard,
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
      activeRulerType: activeRulerType ?? this.activeRulerType,
      activeBalloonType: activeBalloonType ?? this.activeBalloonType,
      activeScreenTone: activeScreenTone ?? this.activeScreenTone,
      screenToneFrequency: screenToneFrequency ?? this.screenToneFrequency,
      screenToneAngle: screenToneAngle ?? this.screenToneAngle,
      transformMode: transformMode ?? this.transformMode,
      transformBounds: transformBounds == _unset
          ? this.transformBounds
          : transformBounds as Rect?,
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
      valueCheckEnabled: valueCheckEnabled ?? this.valueCheckEnabled,
      canvasFlippedH: canvasFlippedH ?? this.canvasFlippedH,
      cmykSoftProof: cmykSoftProof ?? this.cmykSoftProof,
      editingMask: editingMask ?? this.editingMask,
      selectionTolerance: selectionTolerance ?? this.selectionTolerance,
      symmetrySlices: symmetrySlices ?? this.symmetrySlices,
      toolBrushMemory: toolBrushMemory ?? this.toolBrushMemory,
      favoriteBrushIds: favoriteBrushIds ?? this.favoriteBrushIds,
      recentBrushIds: recentBrushIds ?? this.recentBrushIds,
      gradientRadial: gradientRadial ?? this.gradientRadial,
      gradientToTransparent:
          gradientToTransparent ?? this.gradientToTransparent,
      liquifyMode: liquifyMode ?? this.liquifyMode,
      liquifyStrength: liquifyStrength ?? this.liquifyStrength,
      animationAssistEnabled:
          animationAssistEnabled ?? this.animationAssistEnabled,
      onionSkinEnabled: onionSkinEnabled ?? this.onionSkinEnabled,
      animationFps: animationFps ?? this.animationFps,
      showSideSliders: showSideSliders ?? this.showSideSliders,
      quickShapeEnabled: quickShapeEnabled ?? this.quickShapeEnabled,
    );
  }
}

class DrawingStudioNotifier extends StateNotifier<DrawingStudioState> {
  final List<DrawingPaperPayload> _undoStack = [];
  final List<DrawingPaperPayload> _redoStack = [];
  final List<RasterSurface?> _undoRasterStack = [];
  final List<RasterSurface?> _redoRasterStack = [];
  final TimelapseRecorder timelapseRecorder = TimelapseRecorder();
  DrawingPaperPayload? _itemGestureInitialPayload;
  RasterSurface? _itemGestureInitialRaster;
  RasterSurface? _liquifyPreStrokeRaster;
  TiledRasterSurface? _tiledCache;
  bool _itemGestureChanged = false;
  bool _itemGestureAffectsRaster = false;
  int _itemIdSeed = 0;
  int _incrementalCompositeCount = 0;

  /// Number of strokes composited via the O(1) incremental raster fast-path.
  int get incrementalCompositeCount => _incrementalCompositeCount;

  /// Returns the sparse 64x64 dirty-tile cache aligned to the current raster
  /// preview surface so edits only re-composite mutated tiles.
  TiledRasterSurface? get tiledSurfaceCache {
    final surf = state.rasterSurface;
    if (surf == null) return null;
    if (_tiledCache == null ||
        _tiledCache!.width != surf.width ||
        _tiledCache!.height != surf.height) {
      _tiledCache = TiledRasterSurface.fromRasterSurface(surf);
    }
    return _tiledCache;
  }

  DrawingStudioNotifier(DrawingPaperPayload initialPayload)
    : super(
        (() {
          final pagePayload = initialPayload.copyWith(studioPages: const []);
          final preview = _buildPreviewRaster(pagePayload);
          return DrawingStudioState(
            payload: pagePayload,
            rasterSurface: preview.surface,
            rasterPreviewScale: preview.scale,
            activeLayerIndex: pagePayload.activeLayerIndex,
            rulers: pagePayload.rulers,
            selection: pagePayload.activeSelection,
            selectedItems: const [],
            stabilizer: pagePayload.stabilizerStrength,
            enableTaper: pagePayload.enableTaper,
          );
        })(),
      ) {
    timelapseRecorder.start();
    timelapseRecorder.captureStep(
      action: 'Initial Open',
      layers: state.payload.layers,
    );
  }

  void replacePayload(DrawingPaperPayload nextPayload) {
    final pagePayload = nextPayload.copyWith(studioPages: const []);
    final preview = _buildPreviewRaster(pagePayload);
    _undoStack.clear();
    _redoStack.clear();
    _undoRasterStack.clear();
    _redoRasterStack.clear();
    state = state.copyWith(
      payload: pagePayload,
      rasterSurface: preview.surface,
      rasterPreviewScale: preview.scale,
      activeLayerIndex: _normalizeLayerIndex(
        pagePayload,
        pagePayload.activeLayerIndex,
      ),
      selection: pagePayload.activeSelection,
      selectedItems: const [],
      itemClipboard: const [],
      rulers: pagePayload.rulers,
      stabilizer: pagePayload.stabilizerStrength,
      enableTaper: pagePayload.enableTaper,
      undoCount: 0,
      redoCount: 0,
    );
    timelapseRecorder.captureStep(
      action: 'Switch Focus Studio Page',
      layers: state.payload.layers,
    );
  }

  void _recordHistory(String action) {
    _undoStack.add(state.payload.clone());
    _undoRasterStack.add(state.rasterSurface?.clone());
    if (_undoStack.length > 50) {
      _undoStack.removeAt(0);
      _undoRasterStack.removeAt(0);
    }
    _redoStack.clear();
    _redoRasterStack.clear();

    timelapseRecorder.captureStep(action: action, layers: state.payload.layers);

    state = state.copyWith(
      undoCount: _undoStack.length,
      redoCount: _redoStack.length,
    );
  }

  void undo() {
    if (_undoStack.isEmpty) return;
    final prev = _undoStack.removeLast();
    final prevRaster = _undoRasterStack.isNotEmpty
        ? _undoRasterStack.removeLast()
        : null;
    _redoStack.add(state.payload.clone());
    _redoRasterStack.add(state.rasterSurface?.clone());
    state = state.copyWith(
      payload: prev,
      rasterSurface: prevRaster,
      activeLayerIndex: _normalizeLayerIndex(prev, prev.activeLayerIndex),
      selectedItems: _validItemSelection(prev, state.selectedItems),
      undoCount: _undoStack.length,
      redoCount: _redoStack.length,
    );
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    final next = _redoStack.removeLast();
    final nextRaster = _redoRasterStack.isNotEmpty
        ? _redoRasterStack.removeLast()
        : null;
    _undoStack.add(state.payload.clone());
    _undoRasterStack.add(state.rasterSurface?.clone());
    state = state.copyWith(
      payload: next,
      rasterSurface: nextRaster,
      activeLayerIndex: _normalizeLayerIndex(next, next.activeLayerIndex),
      selectedItems: _validItemSelection(next, state.selectedItems),
      undoCount: _undoStack.length,
      redoCount: _redoStack.length,
    );
  }

  int _normalizeLayerIndex(DrawingPaperPayload payload, int index) {
    if (payload.layers.isEmpty) return 0;
    return index.clamp(0, payload.layers.length - 1).toInt();
  }

  List<FocusStudioItemReference> _validItemSelection(
    DrawingPaperPayload payload,
    Iterable<FocusStudioItemReference> references,
  ) {
    final allowed = FocusStudioItemCatalog.editable(
      payload,
    ).map((entry) => entry.reference).toSet();
    return references.where(allowed.contains).toList();
  }

  static const _paintMemoryTools = {
    StudioTool.brush,
    StudioTool.eraser,
    StudioTool.smudge,
    StudioTool.blur,
  };

  // --- Tools & Colors ---
  void setTool(StudioTool tool) {
    final memory = Map<StudioTool, ToolBrushMemory>.from(state.toolBrushMemory);
    if (_paintMemoryTools.contains(state.activeTool)) {
      memory[state.activeTool] = ToolBrushMemory(
        brush: state.activeBrush,
        engineConfig: state.activeEngineConfig,
        size: state.brushSize,
        opacity: state.brushOpacity,
      );
    }
    final restored = memory[tool];
    state = state.copyWith(
      activeTool: tool,
      toolBrushMemory: memory,
      activeBrush: restored?.brush ?? state.activeBrush,
      activeEngineConfig: restored != null
          ? restored.engineConfig
          : state.activeEngineConfig,
      brushSize: restored?.size ?? state.brushSize,
      brushOpacity: restored?.opacity ?? state.brushOpacity,
      selectedItems: tool == StudioTool.itemSelection
          ? state.selectedItems
          : const [],
    );
  }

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
    final tool = switch (brush) {
      StudioBrushCategory.bucketFill => StudioTool.bucketFill,
      StudioBrushCategory.lassoFill => StudioTool.lassoFill,
      StudioBrushCategory.blurTool => StudioTool.blur,
      StudioBrushCategory.smudge ||
      StudioBrushCategory.blenderRake ||
      StudioBrushCategory.blenderSmear ||
      StudioBrushCategory.blenderKnife ||
      StudioBrushCategory.blenderTissue => StudioTool.smudge,
      StudioBrushCategory.eraserHard ||
      StudioBrushCategory.eraserSoft ||
      StudioBrushCategory.eraserKneaded ||
      StudioBrushCategory.eraserVector => StudioTool.eraser,
      _ => StudioTool.brush,
    };
    state = state.copyWith(
      activeBrush: brush,
      activeEngineConfig: null,
      activeTool: tool,
      selectedItems: const [],
    );
  }

  void setEngineConfig(BrushStudioConfig config) {
    unawaited(NativeBrushEngineRuntime.warmup(config.engine));
    final recents = [
      'engine-${config.id}',
      ...state.recentBrushIds.where((id) => id != 'engine-${config.id}'),
    ].take(20).toList(growable: false);
    final updatedMemory =
        Map<StudioTool, ToolBrushMemory>.from(state.toolBrushMemory)
          ..[StudioTool.brush] = ToolBrushMemory(
            brush: StudioBrushCategory.gPen,
            engineConfig: config,
            size: state.brushSize,
            opacity: state.brushOpacity,
          );
    state = state.copyWith(
      activeEngineConfig: config,
      activeBrush: StudioBrushCategory.gPen,
      activeTool: StudioTool.brush,
      selectedItems: const [],
      recentBrushIds: recents,
      toolBrushMemory: updatedMemory,
    );
  }

  void adjustBrushSizeBy(double delta) =>
      setBrushSize((state.brushSize + delta).clamp(1.0, 200.0));

  void setGradientRadial(bool radial) =>
      state = state.copyWith(gradientRadial: radial);

  void setGradientToTransparent(bool toTransparent) =>
      state = state.copyWith(gradientToTransparent: toTransparent);

  void setLiquifyMode(LiquifyBrushMode mode) =>
      state = state.copyWith(liquifyMode: mode, activeTool: StudioTool.liquify);

  void setLiquifyStrength(double strength) =>
      state = state.copyWith(liquifyStrength: strength.clamp(0.05, 1.0));

  void toggleAnimationAssist() => state = state.copyWith(
    animationAssistEnabled: !state.animationAssistEnabled,
  );

  void toggleOnionSkin() =>
      state = state.copyWith(onionSkinEnabled: !state.onionSkinEnabled);

  void setAnimationFps(int fps) =>
      state = state.copyWith(animationFps: fps.clamp(1, 60));

  void toggleSideSliders() =>
      state = state.copyWith(showSideSliders: !state.showSideSliders);

  void addAnimationFrame() {
    final frameNumber =
        state.payload.layers.where((l) => l.type == LayerType.raster).length +
        1;
    _recordHistory('Add Frame $frameNumber');
    final layer = DrawingLayer(
      id: 'frame_${DateTime.now().microsecondsSinceEpoch}',
      name: 'Frame $frameNumber',
      type: LayerType.raster,
    );
    final layers = List<DrawingLayer>.from(state.payload.layers)
      ..insert(0, layer);
    state = state.copyWith(
      payload: state.payload.copyWith(layers: layers),
      activeLayerIndex: 0,
    );
  }

  /// Imports a PNG/JPEG/WebP image directly onto a new movable raster layer,
  /// fitted cleanly inside the canvas dimensions while preserving aspect ratio.
  bool importImageAsLayer(Uint8List bytes, {required String name}) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
      return false;
    }
    final canvasW = state.payload.pixelWidth;
    final canvasH = state.payload.pixelHeight;
    final scale = min(canvasW / decoded.width, canvasH / decoded.height);
    final drawW = decoded.width * scale;
    final drawH = decoded.height * scale;
    final bounds = Rect.fromLTWH(
      (canvasW - drawW) / 2.0,
      (canvasH - drawH) / 2.0,
      drawW,
      drawH,
    );
    _recordHistory('Import Image Layer');
    final layer = DrawingLayer(
      id: 'img_${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'Imported Image' : name.trim(),
      type: LayerType.raster,
      imageDataBase64: base64Encode(bytes),
      imageBounds: bounds,
    );
    final layers = List<DrawingLayer>.from(state.payload.layers)
      ..insert(0, layer);
    state = state.copyWith(
      payload: state.payload.copyWith(
        layers: layers,
        rasterRevision: state.payload.rasterRevision + 1,
      ),
      activeLayerIndex: 0,
    );
    _tiledCache = null;
    _rebuildRasterPreview();
    return true;
  }

  /// Reference-aware flood fill honoring any layer flagged `isReference`.
  int applyReferenceBucketFill(Offset paperPos) {
    final sampleSurface = _referenceCompositeSurface() ?? state.rasterSurface;
    final targetSurface = state.rasterSurface?.clone();
    if (sampleSurface == null || targetSurface == null) return 0;
    final scale = state.rasterPreviewScale > 0 ? state.rasterPreviewScale : 1.0;
    final scaledSeed = Offset(paperPos.dx * scale, paperPos.dy * scale);
    final filled = FloodFillService.fillRegionPixels(
      sampleSurface: sampleSurface,
      targetSurface: targetSurface,
      seed: scaledSeed,
      fillColor: state.primaryColor,
      tolerance: state.selectionTolerance,
      opacity: state.brushOpacity,
    );
    if (filled <= 0) return 0;
    _recordHistory('Reference Bucket Fill');
    _tiledCache = TiledRasterSurface.fromRasterSurface(targetSurface);
    final op = RasterEditOperation.bucketFill(
      seedPoint: paperPos,
      color: state.primaryColor,
      selection: state.selection,
    );
    state = state.copyWith(
      rasterSurface: targetSurface,
      payload: state.payload.copyWith(
        rasterOperations: List<RasterEditOperation>.from(
          state.payload.rasterOperations,
        )..add(op),
        rasterRevision: state.payload.rasterRevision + 1,
      ),
    );
    return filled;
  }

  /// Adds a lossless linear or radial gradient to the active layer.
  void addGradientToActiveLayer(StudioGradientFill gradient) {
    if (state.payload.layers.isEmpty) return;
    final idx = _normalizeLayerIndex(state.payload, state.activeLayerIndex);
    final target = state.payload.layers[idx];
    if (target.type == LayerType.folder ||
        !_isLayerEditable(state.payload, target)) {
      return;
    }
    _recordHistory(gradient.isRadial ? 'Radial Gradient' : 'Linear Gradient');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[idx] = target.copyWith(
      gradients: List<StudioGradientFill>.from(target.gradients)..add(gradient),
    );
    state = state.copyWith(
      payload: state.payload.copyWith(
        layers: layers,
        rasterRevision: state.payload.rasterRevision + 1,
      ),
    );
    _tiledCache = null;
    _rebuildRasterPreview();
  }

  /// Fills the active selection mask outline cleanly with `primaryColor`.
  void fillActiveSelection() {
    final mask = state.selection;
    if (mask == null || mask.isEmpty) return;
    final pts = mask.outlinePoints.isNotEmpty
        ? mask.outlinePoints
        : (mask.boundingBox != null
              ? [
                  mask.boundingBox!.topLeft,
                  mask.boundingBox!.topRight,
                  mask.boundingBox!.bottomRight,
                  mask.boundingBox!.bottomLeft,
                ]
              : const <Offset>[]);
    if (pts.length < 3) return;
    final stroke = FloodFillService.createLassoFilledStroke(
      lassoPoints: pts,
      fillColor: state.primaryColor,
      opacity: state.brushOpacity,
    );
    addStrokeToActiveLayer(stroke);
  }

  /// Interactive on-canvas Liquify brush lifecycle.
  void beginLiquifyStroke() {
    _liquifyPreStrokeRaster = state.rasterSurface?.clone();
    if (_liquifyPreStrokeRaster != null) {
      _recordHistory('Liquify: ${state.liquifyMode.label}');
    }
  }

  void applyLiquifyStep(Offset paperPos, Offset delta) {
    final current = state.rasterSurface;
    if (current == null) return;
    final scale = state.rasterPreviewScale > 0 ? state.rasterPreviewScale : 1.0;
    final updated = TransformWarpService.applyLiquifyDab(
      current,
      mode: state.liquifyMode,
      center: paperPos * scale,
      delta: delta * scale,
      radius: max(10.0, state.brushSize * 2.2 * scale),
      strength: state.liquifyStrength,
      originalSnapshot: _liquifyPreStrokeRaster,
    );
    _tiledCache = TiledRasterSurface.fromRasterSurface(updated);
    state = state.copyWith(
      rasterSurface: updated,
      payload: state.payload.copyWith(
        rasterRevision: state.payload.rasterRevision + 1,
      ),
    );
  }

  void commitLiquifyStroke() {
    _liquifyPreStrokeRaster = null;
  }

  /// Commits a Perspective 4-corner or 3x3 Mesh Warp transform onto the active layer.
  void applyTransformWarp({
    required Rect sourceBounds,
    required List<Offset> cagePoints,
    required bool isMesh,
  }) {
    if (state.payload.layers.isEmpty) return;
    final idx = _normalizeLayerIndex(state.payload, state.activeLayerIndex);
    final target = state.payload.layers[idx];
    if (target.type == LayerType.folder ||
        !_isLayerEditable(state.payload, target)) {
      return;
    }
    _recordHistory(isMesh ? 'Mesh Warp Layer' : 'Perspective Transform');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[idx] = TransformWarpService.warpLayer(
      target,
      sourceBounds: sourceBounds,
      cagePoints: cagePoints,
      isMesh: isMesh,
    );
    state = state.copyWith(
      payload: state.payload.copyWith(
        layers: layers,
        rasterRevision: state.payload.rasterRevision + 1,
      ),
    );
    _tiledCache = null;
    _rebuildRasterPreview();
  }

  void flipActiveLayer({required bool horizontal}) {
    final bounds = activeLayerBounds;
    if (bounds == null || bounds.isEmpty) return;
    final quad = horizontal
        ? [
            bounds.topRight,
            bounds.topLeft,
            bounds.bottomLeft,
            bounds.bottomRight,
          ]
        : [
            bounds.bottomLeft,
            bounds.bottomRight,
            bounds.topRight,
            bounds.topLeft,
          ];
    applyTransformWarp(sourceBounds: bounds, cagePoints: quad, isMesh: false);
  }

  void setTransformMode(StudioTransformMode mode) => state = state.copyWith(
    transformMode: mode,
    activeTool: StudioTool.transform,
  );

  void toggleValueCheck() =>
      state = state.copyWith(valueCheckEnabled: !state.valueCheckEnabled);

  void toggleCanvasFlipH() =>
      state = state.copyWith(canvasFlippedH: !state.canvasFlippedH);

  void toggleCmykSoftProof() =>
      state = state.copyWith(cmykSoftProof: !state.cmykSoftProof);

  void setEditingMask(bool editing) =>
      state = state.copyWith(editingMask: editing);

  void setSelectionTolerance(double tolerance) =>
      state = state.copyWith(selectionTolerance: tolerance.clamp(1.0, 200.0));

  void setSelectionFeather(double radius) {
    if (state.selection == null) return;
    setSelection(
      state.selection!.copyWith(featherRadius: radius.clamp(0.0, 64.0)),
    );
  }

  void toggleFavoriteBrush(String brushId) {
    final next = List<String>.from(state.favoriteBrushIds);
    if (next.contains(brushId)) {
      next.remove(brushId);
    } else {
      next.insert(0, brushId);
    }
    state = state.copyWith(favoriteBrushIds: next);
  }

  void recordRecentBrush(String brushId) {
    final next = [
      brushId,
      ...state.recentBrushIds.where((id) => id != brushId),
    ].take(20).toList(growable: false);
    state = state.copyWith(recentBrushIds: next);
  }

  void addAdjustmentLayer(AdjustmentFilterType filterType) {
    _recordHistory('Add ${AdjustmentFilterService.labelFor(filterType)}');
    final layer = DrawingLayer(
      id: 'adj_${DateTime.now().microsecondsSinceEpoch}',
      name: AdjustmentFilterService.labelFor(filterType),
      type: LayerType.adjustment,
      adjustmentFilter: filterType,
      adjustmentParams: AdjustmentFilterService.defaultParams(filterType),
    );
    final layers = List<DrawingLayer>.from(state.payload.layers)
      ..insert(0, layer);
    state = state.copyWith(
      payload: state.payload.copyWith(layers: layers),
      activeLayerIndex: 0,
      editingMask: false,
    );
    _rebuildRasterPreview();
  }

  void toggleReferenceLayer(int index) {
    if (index < 0 || index >= state.payload.layers.length) return;
    _recordHistory('Toggle Reference Layer');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[index] = layers[index].copyWith(
      isReference: !layers[index].isReference,
    );
    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
  }

  void toggleLayerMask(int index) {
    if (index < 0 || index >= state.payload.layers.length) return;
    _recordHistory('Add Layer Mask');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    final layer = layers[index];
    if (!layer.hasMask) {
      layers[index] = layer.copyWith(hasMask: true, maskEnabled: true);
      state = state.copyWith(
        payload: state.payload.copyWith(layers: layers),
        activeLayerIndex: index,
        editingMask: true,
      );
    } else {
      layers[index] = layer.copyWith(maskEnabled: !layer.maskEnabled);
      state = state.copyWith(payload: state.payload.copyWith(layers: layers));
    }
    _rebuildRasterPreview();
  }

  void invertLayerMask(int index) {
    if (index < 0 || index >= state.payload.layers.length) return;
    final layer = state.payload.layers[index];
    if (!layer.hasMask) return;
    _recordHistory('Invert Layer Mask');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[index] = layer.copyWith(maskInverted: !layer.maskInverted);
    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
    _rebuildRasterPreview();
  }

  void removeLayerMask(int index) {
    if (index < 0 || index >= state.payload.layers.length) return;
    _recordHistory('Remove Layer Mask');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[index] = layers[index].copyWith(
      hasMask: false,
      maskEnabled: true,
      maskInverted: false,
      maskStrokes: const [],
    );
    state = state.copyWith(
      payload: state.payload.copyWith(layers: layers),
      editingMask: state.activeLayerIndex == index ? false : state.editingMask,
    );
    _rebuildRasterPreview();
  }

  void moveLayer(int fromIndex, int toIndex) {
    final layers = List<DrawingLayer>.from(state.payload.layers);
    if (fromIndex < 0 ||
        fromIndex >= layers.length ||
        toIndex < 0 ||
        toIndex >= layers.length ||
        fromIndex == toIndex) {
      return;
    }
    _recordHistory('Reorder Layer');
    final moved = layers.removeAt(fromIndex);
    layers.insert(toIndex, moved);
    state = state.copyWith(
      payload: state.payload.copyWith(layers: layers),
      activeLayerIndex: toIndex,
    );
    _rebuildRasterPreview();
  }

  void renameLayer(int index, String name) {
    if (index < 0 || index >= state.payload.layers.length) return;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _recordHistory('Rename Layer');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[index] = layers[index].copyWith(name: trimmed);
    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
  }

  void flattenVisibleLayers() {
    final visible = state.payload.layers
        .where((l) => l.visible && l.type != LayerType.folder)
        .toList();
    if (visible.length <= 1) return;
    _recordHistory('Flatten Visible Layers');
    final mergedStrokes = <DrawingStroke>[];
    final mergedShapes = <VectorShapeObject>[];
    final mergedTexts = <TextObjectData>[];
    for (int i = visible.length - 1; i >= 0; i--) {
      final layer = visible[i];
      if (layer.type == LayerType.adjustment) continue;
      mergedStrokes.addAll(layer.strokes);
      mergedShapes.addAll(layer.shapes);
      mergedTexts.addAll(layer.texts);
    }
    final flattened = DrawingLayer(
      id: 'layer_flat_${DateTime.now().microsecondsSinceEpoch}',
      name: 'Flattened Layer',
      type: LayerType.raster,
      strokes: mergedStrokes,
      shapes: mergedShapes,
      texts: mergedTexts,
    );
    state = state.copyWith(
      payload: state.payload.copyWith(layers: [flattened]),
      activeLayerIndex: 0,
      editingMask: false,
    );
    _rebuildRasterPreview();
  }

  void updateSymmetrySlices(int slices) {
    final clamped = slices.clamp(2, 16);
    final updatedRulers = state.rulers
        .map(
          (r) => r.type == RulerType.symmetryMirror
              ? r.copyWith(symmetrySlices: clamped)
              : r,
        )
        .toList(growable: false);
    state = state.copyWith(
      symmetrySlices: clamped,
      rulers: updatedRulers,
      payload: state.payload.copyWith(rulers: updatedRulers),
    );
  }

  /// Selects a contiguous pixel-tolerance region using real flood-fill tracing.
  void applyMagicWandAt(Offset seedPoint) {
    final surface = _referenceCompositeSurface() ?? state.rasterSurface;
    if (surface == null) return;
    _recordHistory('Magic Wand Selection');
    final mask = FloodFillService.magicWandSelect(
      surface: surface,
      seedPoint: seedPoint,
      surfaceScale: state.rasterPreviewScale,
      tolerance: state.selectionTolerance,
    );
    setSelection(mask);
  }

  /// Builds a temporary raster surface containing only `isReference` layers
  /// when any exist, allowing Bucket Fill and Magic Wand to follow lineart.
  RasterSurface? _referenceCompositeSurface() {
    final refLayers = state.payload.layers
        .where((l) => l.isReference && l.visible)
        .toList(growable: false);
    if (refLayers.isEmpty) return null;
    final refPayload = state.payload.copyWith(
      layers: refLayers,
      paperColor: Colors.white,
    );
    return DrawingPaperRenderer.buildRasterPreview(
      refPayload,
      scale: state.rasterPreviewScale,
    ).surface;
  }

  /// Applies a real pixel filter (blur, sharpen, noise, halftone, liquify, etc.)
  /// onto the active raster surface preview and records undo history.
  void applyRasterFilter(
    StudioRasterFilterKind kind, {
    double strength = 0.5,
    double radius = 4.0,
    double angleDeg = 0.0,
    Offset? liquifyCenter,
    Offset liquifyDelta = Offset.zero,
  }) {
    final current = state.rasterSurface;
    if (current == null) return;
    _recordHistory('Filter: ${kind.label}');
    final filtered = StudioFilterService.apply(
      current,
      kind,
      strength: strength,
      radius: radius,
      angleDeg: angleDeg,
      liquifyCenter: liquifyCenter,
      liquifyDelta: liquifyDelta,
    );
    state = state.copyWith(
      rasterSurface: filtered,
      payload: state.payload.copyWith(
        rasterRevision: state.payload.rasterRevision + 1,
      ),
    );
  }

  void clearEngineConfig() {
    state = state.copyWith(activeEngineConfig: null);
  }

  void saveCustomBrushPreset(BrushStudioConfig config) {
    final trimmedName = config.name.trim().isEmpty
        ? 'Custom Brush'
        : config.name.trim();
    final saved = config.copyWith(name: trimmedName);
    final next = [
      for (final existing in state.customBrushPresets)
        if (existing.id != saved.id) existing,
      saved,
    ];
    state = state.copyWith(customBrushPresets: next, activeEngineConfig: saved);
  }

  void deleteCustomBrushPreset(String id) {
    final next = state.customBrushPresets
        .where((preset) => preset.id != id)
        .toList(growable: false);
    state = state.copyWith(
      customBrushPresets: next,
      activeEngineConfig: state.activeEngineConfig?.id == id
          ? null
          : state.activeEngineConfig,
    );
  }

  void updateStylusSettings(StudioStylusSettings next) {
    state = state.copyWith(stylusSettings: next);
  }

  void swapColors() => state = state.copyWith(
    primaryColor: state.secondaryColor,
    secondaryColor: state.primaryColor,
  );

  void setShapeKind(ShapeKind kind) => state = state.copyWith(
    activeShapeKind: kind,
    activeTool: StudioTool.shapes,
  );

  void setShapeFillColor(Color color) =>
      state = state.copyWith(shapeFillColor: color);

  void setShapeStrokeColor(Color color) =>
      state = state.copyWith(shapeStrokeColor: color);

  void setShapeStrokeWidth(double width) =>
      state = state.copyWith(shapeStrokeWidth: width.clamp(0.0, 80.0));

  void setRulerType(RulerType type) => state = state.copyWith(
    activeRulerType: type,
    activeTool: StudioTool.ruler,
  );

  void setBalloonType(SpeechBalloonType type) => state = state.copyWith(
    activeBalloonType: type,
    activeTool: StudioTool.speechBalloon,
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
    if (state.activeTool == StudioTool.itemSelection) {
      copySelectedItems();
      return;
    }
    final layer = state.activeLayer;
    if (layer == null) return;
    state = state.copyWith(
      strokeClipboard: List.of(layer.strokes),
      shapeClipboard: List.of(layer.shapes),
      textClipboard: List.of(layer.texts),
    );
  }

  void cutSelection() {
    if (state.activeTool == StudioTool.itemSelection) {
      cutSelectedItems();
      return;
    }
    copySelection();
    clearActiveLayer();
  }

  void pasteClipboard() {
    if (state.activeTool == StudioTool.itemSelection) {
      pasteSelectedItems();
      return;
    }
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
    final idx = _normalizeLayerIndex(state.payload, state.activeLayerIndex);
    final target = state.payload.layers[idx];
    if (target.type == LayerType.folder ||
        !_isLayerEditable(state.payload, target)) {
      return;
    }
    _recordHistory('Add Vector Shape');

    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[idx] = target.copyWith(
      shapes: List<VectorShapeObject>.from(target.shapes)..add(shape),
    );
    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
  }

  void addTextToActiveLayer(TextObjectData textObj) {
    if (state.payload.layers.isEmpty) return;
    final idx = _normalizeLayerIndex(state.payload, state.activeLayerIndex);
    final target = state.payload.layers[idx];
    if (target.type == LayerType.folder ||
        !_isLayerEditable(state.payload, target)) {
      return;
    }
    _recordHistory('Add Text');

    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[idx] = target.copyWith(
      texts: List<TextObjectData>.from(target.texts)..add(textObj),
    );
    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
  }

  void updateTextObject(TextObjectData updated) {
    final layers = List<DrawingLayer>.from(state.payload.layers);
    for (var layerIndex = 0; layerIndex < layers.length; layerIndex++) {
      final layer = layers[layerIndex];
      final textIndex = layer.texts.indexWhere((text) => text.id == updated.id);
      if (textIndex == -1 ||
          layer.locked ||
          !layer.visible ||
          layer.type == LayerType.folder) {
        continue;
      }
      _recordHistory('Edit Text');
      final texts = List<TextObjectData>.from(layer.texts);
      texts[textIndex] = updated;
      layers[layerIndex] = layer.copyWith(texts: texts);
      state = state.copyWith(payload: state.payload.copyWith(layers: layers));
      return;
    }
  }

  void duplicateActiveLayer() => duplicateLayer(state.activeLayerIndex);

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
  void panBy(double dx, double dy, {Size? viewportSize, Size? workspaceSize}) {
    double newPanX = state.viewPan.dx + dx;
    double newPanY = state.viewPan.dy + dy;

    if (viewportSize != null && workspaceSize != null) {
      final scaledW = workspaceSize.width * state.viewZoom;
      final scaledH = workspaceSize.height * state.viewZoom;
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
    Size workspaceSize,
  ) {
    final oldZoom = state.viewZoom;
    final newZoom = (oldZoom * delta).clamp(0.15, 10.0);
    if (oldZoom == newZoom) return;

    final center = Offset(viewportSize.width / 2, viewportSize.height / 2);
    final focusFromCenter = focalPoint - center;
    final newPan =
        focusFromCenter -
        (focusFromCenter - state.viewPan) * (newZoom / oldZoom);

    final scaledW = workspaceSize.width * newZoom;
    final scaledH = workspaceSize.height * newZoom;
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
  void resetView({
    Size? viewportSize,
    Size? workspaceSize,
    Size? paperSize,
    EdgeInsets contentPadding = const EdgeInsets.all(40),
  }) {
    final fitSize = workspaceSize ?? paperSize;
    double initialZoom = 1.0;
    Offset initialPan = Offset.zero;
    if (viewportSize != null && fitSize != null) {
      final availW = max(120.0, viewportSize.width - contentPadding.horizontal);
      final availH = max(120.0, viewportSize.height - contentPadding.vertical);
      final scaleX = availW / fitSize.width;
      final scaleY = availH / fitSize.height;
      initialZoom = (scaleX < scaleY ? scaleX : scaleY).clamp(0.12, 2.0);
      initialPan = Offset(
        (contentPadding.left - contentPadding.right) / 2,
        (contentPadding.top - contentPadding.bottom) / 2,
      );
    }
    state = state.copyWith(
      viewZoom: initialZoom,
      viewRotation: 0.0,
      viewPan: initialPan,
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
          return pt.copyWith(x: np.dx, y: np.dy);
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

  Rect? get activeLayerBounds {
    final layer = state.activeLayer;
    return layer == null ? null : _layerBounds(layer);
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
  DrawingStroke _snapStrokeToRuler(DrawingStroke stroke) {
    if (state.rulers.isEmpty || stroke.points.isEmpty) return stroke;
    return RulerAssistService.snapStroke(stroke, state.rulers);
  }

  void addStrokeToActiveLayer(DrawingStroke stroke) {
    if (state.payload.layers.isEmpty) return;
    final idx = _normalizeLayerIndex(state.payload, state.activeLayerIndex);
    final target = state.payload.layers[idx];
    if (target.type == LayerType.folder ||
        !_isLayerEditable(state.payload, target)) {
      return;
    }

    // Route strokes to the layer mask when mask-editing mode is active.
    if (state.editingMask && target.hasMask) {
      final snappedMask = _snapStrokeToRuler(stroke);
      final expandedMask = RulerAssistService.expandSymmetryStrokes(
        snappedMask,
        state.rulers,
      );
      _recordHistory('Paint Layer Mask');
      final layers = List<DrawingLayer>.from(state.payload.layers);
      layers[idx] = target.copyWith(
        maskStrokes: List<DrawingStroke>.from(target.maskStrokes)
          ..addAll(expandedMask),
      );
      state = state.copyWith(
        payload: state.payload.copyWith(
          layers: layers,
          rasterRevision: state.payload.rasterRevision + 1,
        ),
      );
      _rebuildRasterPreview();
      return;
    }

    var snappedStroke = _snapStrokeToRuler(stroke);
    final engineConfig = BrushStudioConfig.fromStoredStroke(
      snappedStroke.engineConfigJson,
    );
    if (engineConfig?.engine == BrushEngineKind.saier &&
        engineConfig!.saier.recordSemanticStroke) {
      snappedStroke = snappedStroke.copyWith(
        semanticRecordJson: SaierStrokeCodec.encodeSemanticStroke(
          snappedStroke,
          engineConfig,
          layerId: target.id,
        ),
      );
    }

    final committedStrokes = RulerAssistService.expandSymmetryStrokes(
      snappedStroke,
      state.rulers,
    );

    final canIncremental = _canIncrementallyCompositeStroke(
      idx,
      target,
      snappedStroke,
    );

    _recordHistory('Draw Stroke');

    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[idx] = target.copyWith(
      strokes: List<DrawingStroke>.from(target.strokes)
        ..addAll(committedStrokes),
    );
    final nextPayload = state.payload.copyWith(
      layers: layers,
      rasterRevision: state.payload.rasterRevision + 1,
    );

    RasterSurface? raster;
    double previewScale = state.rasterPreviewScale;
    if (canIncremental) {
      raster = state.rasterSurface!.clone();
      for (final committedStroke in committedStrokes) {
        final config = engineConfig;
        if (config != null) {
          final scaledStroke = committedStroke.copyWith(
            points: committedStroke.points
                .map(
                  (point) => point.copyWith(
                    x: point.x * previewScale,
                    y: point.y * previewScale,
                  ),
                )
                .toList(),
            size: committedStroke.size * previewScale,
          );
          UnifiedBrushEngine.rasterizeStroke(
            raster,
            scaledStroke,
            config,
            layerOpacity: target.opacity,
          );
        } else {
          RasterCanvasEngine(raster).drawStroke(
            points: committedStroke.points
                .map((point) => point.offset * previewScale)
                .toList(),
            pressures: committedStroke.points
                .map((point) => point.pressure)
                .toList(),
            color: committedStroke.color,
            size: committedStroke.size * previewScale,
            opacity: committedStroke.opacity * target.opacity,
            eraser: committedStroke.isEraser,
            soft: KritaBrushCatalog.isSoftRasterBrush(committedStroke.brush),
            brush: committedStroke.brush,
            selection: state.selection,
          );
        }
      }
      _incrementalCompositeCount++;
      if (_tiledCache != null &&
          _tiledCache!.width == raster.width &&
          _tiledCache!.height == raster.height) {
        _tiledCache = TiledRasterSurface.fromRasterSurface(raster);
      }
    } else {
      final rebuilt = _buildPreviewRaster(nextPayload);
      raster = rebuilt.surface;
      previewScale = rebuilt.scale;
      _tiledCache = null;
    }

    state = state.copyWith(
      payload: nextPayload,
      rasterSurface: raster,
      rasterPreviewScale: previewScale,
    );
  }

  bool _canIncrementallyCompositeStroke(
    int layerIndex,
    DrawingLayer target,
    DrawingStroke stroke,
  ) {
    if (state.rasterSurface == null) return false;
    if (target.blendMode != BlendMode.srcOver ||
        target.alphaLocked ||
        target.clipToBelow ||
        (target.hasMask && target.maskEnabled) ||
        target.effects.isActive) {
      return false;
    }
    // Eraser strokes on a multi-layer stack need layer-aware recomposition so
    // underlying layers remain intact instead of punching through to paper.
    if (stroke.isEraser && state.payload.layers.length > 1) {
      return false;
    }
    // Ensure no visible non-folder layer sits above this layer (indices 0..layerIndex-1).
    for (int i = 0; i < layerIndex; i++) {
      final above = state.payload.layers[i];
      if (above.visible && above.type != LayerType.folder) {
        return false;
      }
    }
    return true;
  }

  int applyRasterOperation(RasterEditOperation operation) {
    if (state.payload.layers.isEmpty) return 0;
    final layer = state.activeLayer;
    if (layer == null ||
        layer.type == LayerType.folder ||
        !_isLayerEditable(state.payload, layer)) {
      return 0;
    }
    final raster = state.rasterSurface?.clone();
    if (raster == null) return 0;

    final engine = RasterCanvasEngine(raster);
    final scaledSelection = _scaleSelection(
      operation.selection,
      state.rasterPreviewScale,
    );
    final changed = switch (operation.kind) {
      RasterEditKind.bucketFill => engine.bucketFill(
        seedPoint: operation.seedPoint * state.rasterPreviewScale,
        color: operation.color,
        tolerance: operation.tolerance,
        selection: scaledSelection,
      ),
      RasterEditKind.smudge => engine.smudge(
        points: operation.points
            .map((point) => point * state.rasterPreviewScale)
            .toList(),
        radius: operation.radius * state.rasterPreviewScale,
        strength: operation.strength,
        selection: scaledSelection,
      ),
      RasterEditKind.blur => engine.blur(
        points: operation.points
            .map((point) => point * state.rasterPreviewScale)
            .toList(),
        radius: operation.radius * state.rasterPreviewScale,
        strength: operation.strength,
        selection: scaledSelection,
      ),
      RasterEditKind.transform => engine.transform(
        bounds: _scaleRect(operation.bounds!, state.rasterPreviewScale),
        translation: operation.translation * state.rasterPreviewScale,
        scale: operation.scale,
        rotation: operation.rotation,
        flipH: operation.flipH,
        flipV: operation.flipV,
        selection: scaledSelection,
      ),
    };
    if (changed == 0) return 0;

    _recordHistory('Raster ${operation.kind.name}');
    state = state.copyWith(
      payload: state.payload.copyWith(
        rasterRevision: state.payload.rasterRevision + 1,
        rasterOperations: [...state.payload.rasterOperations, operation],
      ),
      rasterSurface: raster,
    );
    return changed;
  }

  SelectionMask? _scaleSelection(SelectionMask? selection, double scale) {
    if (selection == null) return null;
    return selection.copyWith(
      outlinePoints: selection.outlinePoints
          .map((point) => point * scale)
          .toList(),
      boundingBox: selection.boundingBox == null
          ? null
          : _scaleRect(selection.boundingBox!, scale),
    );
  }

  Rect _scaleRect(Rect rect, double scale) => Rect.fromLTWH(
    rect.left * scale,
    rect.top * scale,
    rect.width * scale,
    rect.height * scale,
  );

  void _rebuildRasterPreview() {
    final preview = _buildPreviewRaster(state.payload);
    state = state.copyWith(
      rasterSurface: preview.surface,
      rasterPreviewScale: preview.scale,
    );
  }

  void addLayer({String? name, LayerType type = LayerType.raster}) {
    _recordHistory('Add Layer');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    final active = state.activeLayer;
    final parentFolderId = active?.type == LayerType.folder
        ? active?.id
        : active?.parentFolderId;
    final newId = 'layer_${DateTime.now().microsecondsSinceEpoch}';
    final newLayer = DrawingLayer(
      id: newId,
      name: name ?? 'Layer ${layers.length + 1}',
      type: type,
      parentFolderId: parentFolderId,
    );
    layers.insert(0, newLayer);
    state = state.copyWith(
      payload: state.payload.copyWith(layers: layers),
      activeLayerIndex: 0,
    );
    _rebuildRasterPreview();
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
    _rebuildRasterPreview();
  }

  void reorderLayers(int oldIndex, int newIndex) {
    _recordHistory('Reorder Layers');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    final item = layers.removeAt(oldIndex);
    layers.insert(newIndex > oldIndex ? newIndex - 1 : newIndex, item);
    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
    _rebuildRasterPreview();
  }

  void setActiveLayerIndex(int index) {
    state = state.copyWith(
      activeLayerIndex: index.clamp(0, state.payload.layers.length - 1),
    );
  }

  void updateLayerAt(int index, DrawingLayer Function(DrawingLayer) updater) {
    if (index < 0 || index >= state.payload.layers.length) return;
    _recordHistory('Update Layer');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[index] = updater(layers[index]);
    state = state.copyWith(payload: state.payload.copyWith(layers: layers));
    _rebuildRasterPreview();
  }

  void updateActiveLayer(DrawingLayer Function(DrawingLayer) updater) {
    updateLayerAt(state.activeLayerIndex, updater);
  }

  void duplicateLayer(int index) {
    if (index < 0 || index >= state.payload.layers.length) return;
    _recordHistory('Duplicate Layer');
    final source = state.payload.layers[index].clone();
    final duplicate = source.copyWith(
      id: 'layer_${DateTime.now().microsecondsSinceEpoch}',
      name: '${source.name} Copy',
    );
    final layers = List<DrawingLayer>.from(state.payload.layers)
      ..insert(index, duplicate);
    state = state.copyWith(
      payload: state.payload.copyWith(layers: layers),
      activeLayerIndex: index,
    );
    _rebuildRasterPreview();
  }

  void clearLayerAt(int index) {
    if (index < 0 || index >= state.payload.layers.length) return;
    _recordHistory('Clear Layer');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[index] = layers[index].copyWith(strokes: [], shapes: [], texts: []);
    state = state.copyWith(
      payload: state.payload.copyWith(
        layers: layers,
        rasterRevision: state.payload.rasterRevision + 1,
        rasterOperations: const [],
      ),
    );
    _rebuildRasterPreview();
  }

  void mergeLayerDown(int index) {
    if (index >= state.payload.layers.length - 1) return;
    _recordHistory('Merge Layer Down');
    final layers = List<DrawingLayer>.from(state.payload.layers);
    final upper = layers[index];
    final lower = layers[index + 1];

    final mergedStrokes = List<DrawingStroke>.from(lower.strokes)
      ..addAll(upper.strokes);
    final mergedShapes = List<VectorShapeObject>.from(lower.shapes)
      ..addAll(upper.shapes);
    final mergedTexts = List<TextObjectData>.from(lower.texts)
      ..addAll(upper.texts);
    layers[index + 1] = lower.copyWith(
      strokes: mergedStrokes,
      shapes: mergedShapes,
      texts: mergedTexts,
    );
    layers.removeAt(index);

    state = state.copyWith(
      payload: state.payload.copyWith(layers: layers),
      activeLayerIndex: index.clamp(0, layers.length - 1),
    );
    _rebuildRasterPreview();
  }

  void clearActiveLayer() => clearLayerAt(state.activeLayerIndex);

  // --- Manga & Comic Panels ---
  void setMangaStructure(MangaStructure structure) {
    _recordHistory('Update Manga Layout');
    state = state.copyWith(
      payload: state.payload.copyWith(mangaStructure: structure),
    );
  }

  void addMangaPanel(MangaPanelCut panel) {
    _recordHistory('Add Manga Panel');
    final struct = state.payload.mangaStructure ?? const MangaStructure();
    final updated = struct.copyWith(panels: List.of(struct.panels)..add(panel));
    state = state.copyWith(
      payload: state.payload.copyWith(mangaStructure: updated),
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

  void updateSpeechBalloon(SpeechBalloon updatedBalloon) {
    final structure = state.payload.mangaStructure;
    if (structure == null) return;
    final index = structure.balloons.indexWhere(
      (balloon) => balloon.id == updatedBalloon.id,
    );
    if (index == -1) return;
    _recordHistory('Edit Speech Balloon');
    final balloons = List<SpeechBalloon>.from(structure.balloons);
    balloons[index] = updatedBalloon;
    state = state.copyWith(
      payload: state.payload.copyWith(
        mangaStructure: structure.copyWith(balloons: balloons),
      ),
    );
  }

  // --- Item selection ---
  List<FocusStudioItemEntry> get selectedItemEntries {
    final selected = state.selectedItems.toSet();
    return FocusStudioItemCatalog.editable(
      state.payload,
    ).where((entry) => selected.contains(entry.reference)).toList();
  }

  Rect? get selectedItemsBounds {
    Rect? bounds;
    for (final entry in selectedItemEntries) {
      final itemBounds = FocusStudioItemGeometry.boundsOf(entry.item);
      if (itemBounds == null) continue;
      bounds = bounds == null ? itemBounds : bounds.expandToInclude(itemBounds);
    }
    return bounds;
  }

  void selectItems(
    Iterable<FocusStudioItemReference> references, {
    bool additive = false,
  }) {
    final allowed = FocusStudioItemCatalog.editable(
      state.payload,
    ).map((entry) => entry.reference).toSet();
    final next = additive
        ? <FocusStudioItemReference>{...state.selectedItems}
        : <FocusStudioItemReference>{};
    for (final reference in references) {
      if (allowed.contains(reference)) next.add(reference);
    }
    state = state.copyWith(selectedItems: next.toList());
  }

  void toggleItemSelection(FocusStudioItemReference reference) {
    final selected = <FocusStudioItemReference>{...state.selectedItems};
    if (selected.contains(reference)) {
      selected.remove(reference);
    } else {
      final allowed = FocusStudioItemCatalog.editable(
        state.payload,
      ).any((entry) => entry.reference == reference);
      if (!allowed) return;
      selected.add(reference);
    }
    state = state.copyWith(selectedItems: selected.toList());
  }

  void clearItemSelection() => state = state.copyWith(selectedItems: const []);

  void selectAllItems() {
    state = state.copyWith(
      activeTool: StudioTool.itemSelection,
      selectedItems: FocusStudioItemCatalog.editable(
        state.payload,
      ).map((entry) => entry.reference).toList(),
    );
  }

  void moveSelectedItems(Offset delta) {
    if (delta == Offset.zero) return;
    final updates = <FocusStudioItemReference, Object>{};
    for (final entry in selectedItemEntries) {
      updates[entry.reference] = FocusStudioItemCatalog.translate(
        entry.item,
        delta,
      );
    }
    _applyItemUpdates(updates, action: 'Move Items');
  }

  void resizeSelectedItems(Rect targetBounds) {
    final sourceBounds = selectedItemsBounds;
    if (sourceBounds == null || sourceBounds == targetBounds) return;
    _resizeItemsFrom(
      sourceBounds: sourceBounds,
      targetBounds: targetBounds,
      entries: selectedItemEntries,
    );
  }

  void resizeSelectedItemsFromGesture(Rect targetBounds) {
    final initialPayload = _itemGestureInitialPayload;
    if (initialPayload == null) {
      resizeSelectedItems(targetBounds);
      return;
    }
    final selected = state.selectedItems.toSet();
    final entries = FocusStudioItemCatalog.editable(
      initialPayload,
    ).where((entry) => selected.contains(entry.reference)).toList();
    Rect? sourceBounds;
    for (final entry in entries) {
      final itemBounds = FocusStudioItemGeometry.boundsOf(entry.item);
      if (itemBounds == null) continue;
      sourceBounds = sourceBounds == null
          ? itemBounds
          : sourceBounds.expandToInclude(itemBounds);
    }
    if (sourceBounds == null || sourceBounds == targetBounds) return;
    _resizeItemsFrom(
      sourceBounds: sourceBounds,
      targetBounds: targetBounds,
      entries: entries,
    );
  }

  void _resizeItemsFrom({
    required Rect sourceBounds,
    required Rect targetBounds,
    required List<FocusStudioItemEntry> entries,
  }) {
    final updates = <FocusStudioItemReference, Object>{};
    for (final entry in entries) {
      updates[entry.reference] = FocusStudioItemCatalog.scale(
        entry.item,
        sourceBounds,
        targetBounds,
      );
    }
    _applyItemUpdates(updates, action: 'Resize Items');
  }

  void rotateSelectedItems(double angle, {Offset? pivot}) {
    if (angle == 0.0) return;
    final actualPivot = pivot ?? selectedItemsBounds?.center;
    if (actualPivot == null) return;
    final updates = <FocusStudioItemReference, Object>{};
    for (final entry in selectedItemEntries) {
      updates[entry.reference] = FocusStudioItemCatalog.rotate(
        entry.item,
        angle,
        actualPivot,
      );
    }
    _applyItemUpdates(updates, action: 'Rotate Items');
  }

  void deleteSelectedItems() {
    final entries = selectedItemEntries;
    final references = entries.map((entry) => entry.reference).toSet();
    if (references.isEmpty) return;
    final affectsRaster = _containsRasterItems(
      entries.map((entry) => entry.item),
    );
    final rebuildRaster = affectsRaster;
    _recordHistory('Delete Items');
    final nextPayload = FocusStudioItemCatalog.remove(state.payload, references)
        .copyWith(
          rasterRevision: rebuildRaster
              ? state.payload.rasterRevision + 1
              : state.payload.rasterRevision,
        );
    state = state.copyWith(payload: nextPayload, selectedItems: const []);
    if (rebuildRaster) _rebuildRasterPreview();
  }

  void copySelectedItems() {
    final clipboard = selectedItemEntries
        .map(
          (entry) => FocusStudioClipboardItem(
            reference: entry.reference,
            item: FocusStudioItemCatalog.clone(entry.item),
          ),
        )
        .toList();
    if (clipboard.isEmpty) return;
    state = state.copyWith(itemClipboard: clipboard);
  }

  void cutSelectedItems() {
    copySelectedItems();
    deleteSelectedItems();
  }

  void duplicateSelectedItems() {
    final entries = selectedItemEntries;
    if (entries.isEmpty) return;
    const offset = Offset(24, 24);
    final duplicated = <FocusStudioClipboardItem>[];
    final newReferences = <FocusStudioItemReference>[];
    for (final entry in entries) {
      final id = _nextItemId(entry.reference.kind);
      final item = FocusStudioItemCatalog.translate(
        FocusStudioItemCatalog.withId(
          FocusStudioItemCatalog.clone(entry.item),
          id,
        ),
        offset,
      );
      final reference = _referenceFor(
        entry.reference.kind,
        id,
        entry.reference.layerId,
      );
      duplicated.add(
        FocusStudioClipboardItem(reference: reference, item: item),
      );
      newReferences.add(reference);
    }
    final affectsRaster = _containsRasterItems(
      duplicated.map((entry) => entry.item),
    );
    final rebuildRaster = affectsRaster;
    _recordHistory('Duplicate Items');
    final nextPayload =
        FocusStudioItemCatalog.addClipboardItems(
          state.payload,
          duplicated,
        ).copyWith(
          rasterRevision: rebuildRaster
              ? state.payload.rasterRevision + 1
              : state.payload.rasterRevision,
        );
    state = state.copyWith(payload: nextPayload, selectedItems: newReferences);
    if (rebuildRaster) _rebuildRasterPreview();
  }

  void pasteSelectedItems() {
    if (state.itemClipboard.isEmpty) return;
    final activeLayer = state.activeLayer;
    final activeLayerId =
        activeLayer != null && _isLayerEditable(state.payload, activeLayer)
        ? activeLayer.id
        : null;
    const offset = Offset(24, 24);
    final pasted = <FocusStudioClipboardItem>[];
    final references = <FocusStudioItemReference>[];
    for (final entry in state.itemClipboard) {
      final sourceLayerId = entry.reference.layerId;
      final layerId = sourceLayerId == null ? null : activeLayerId;
      if (sourceLayerId != null && layerId == null) continue;
      final id = _nextItemId(entry.reference.kind);
      final item = FocusStudioItemCatalog.translate(
        FocusStudioItemCatalog.withId(
          FocusStudioItemCatalog.clone(entry.item),
          id,
        ),
        offset,
      );
      final reference = _referenceFor(entry.reference.kind, id, layerId);
      pasted.add(FocusStudioClipboardItem(reference: reference, item: item));
      references.add(reference);
    }
    if (pasted.isEmpty) return;
    final affectsRaster = _containsRasterItems(
      pasted.map((entry) => entry.item),
    );
    final rebuildRaster = affectsRaster;
    _recordHistory('Paste Items');
    final nextPayload =
        FocusStudioItemCatalog.addClipboardItems(
          state.payload,
          pasted,
        ).copyWith(
          rasterRevision: rebuildRaster
              ? state.payload.rasterRevision + 1
              : state.payload.rasterRevision,
        );
    state = state.copyWith(payload: nextPayload, selectedItems: references);
    if (rebuildRaster) _rebuildRasterPreview();
  }

  void beginItemTransform() {
    if (_itemGestureInitialPayload != null || state.selectedItems.isEmpty) {
      return;
    }
    _itemGestureInitialPayload = state.payload.clone();
    _itemGestureInitialRaster = state.rasterSurface?.clone();
    _itemGestureChanged = false;
  }

  void endItemTransform() {
    if (_itemGestureChanged &&
        _itemGestureAffectsRaster &&
        state.payload.rasterOperations.isEmpty) {
      state = state.copyWith(
        payload: state.payload.copyWith(
          rasterRevision: state.payload.rasterRevision + 1,
        ),
      );
      _rebuildRasterPreview();
    }
    _itemGestureInitialPayload = null;
    _itemGestureInitialRaster = null;
    _itemGestureChanged = false;
    _itemGestureAffectsRaster = false;
  }

  void _applyItemUpdates(
    Map<FocusStudioItemReference, Object> updates, {
    required String action,
  }) {
    if (updates.isEmpty) return;
    final affectsRaster = _containsRasterItems(updates.values);
    final rebuildRaster =
        affectsRaster &&
        (state.payload.rasterOperations.isNotEmpty ||
            _itemGestureInitialPayload == null);
    _recordItemHistory(action);
    final nextPayload =
        FocusStudioItemCatalog.applyUpdates(state.payload, updates).copyWith(
          rasterRevision: rebuildRaster
              ? state.payload.rasterRevision + 1
              : state.payload.rasterRevision,
        );
    state = state.copyWith(payload: nextPayload);
    if (rebuildRaster) _rebuildRasterPreview();
    _itemGestureAffectsRaster =
        _itemGestureAffectsRaster ||
        (affectsRaster && _itemGestureInitialPayload != null);
  }

  bool _containsRasterItems(Iterable<Object> items) =>
      items.any((item) => item is DrawingStroke);

  void _recordItemHistory(String action) {
    final initialPayload = _itemGestureInitialPayload;
    if (initialPayload == null) {
      _recordHistory(action);
      return;
    }
    if (_itemGestureChanged) return;
    _undoStack.add(initialPayload);
    _undoRasterStack.add(_itemGestureInitialRaster?.clone());
    if (_undoStack.length > 50) {
      _undoStack.removeAt(0);
      _undoRasterStack.removeAt(0);
    }
    _redoStack.clear();
    _redoRasterStack.clear();
    timelapseRecorder.captureStep(action: action, layers: state.payload.layers);
    _itemGestureChanged = true;
    state = state.copyWith(
      undoCount: _undoStack.length,
      redoCount: _redoStack.length,
    );
  }

  FocusStudioItemReference _referenceFor(
    FocusStudioItemKind kind,
    String objectId,
    String? layerId,
  ) {
    return switch (kind) {
      FocusStudioItemKind.drawingStroke =>
        FocusStudioItemReference.drawingStroke(
          layerId: layerId!,
          objectId: objectId,
        ),
      FocusStudioItemKind.vectorShapeObject =>
        FocusStudioItemReference.vectorShapeObject(
          layerId: layerId!,
          objectId: objectId,
        ),
      FocusStudioItemKind.textObject => FocusStudioItemReference.textObject(
        layerId: layerId!,
        objectId: objectId,
      ),
      FocusStudioItemKind.mangaPanelCut =>
        FocusStudioItemReference.mangaPanelCut(objectId: objectId),
      FocusStudioItemKind.speechBalloon =>
        FocusStudioItemReference.speechBalloon(objectId: objectId),
    };
  }

  String _nextItemId(FocusStudioItemKind kind) {
    final prefix = switch (kind) {
      FocusStudioItemKind.drawingStroke => 'stroke',
      FocusStudioItemKind.vectorShapeObject => 'shape',
      FocusStudioItemKind.textObject => 'text',
      FocusStudioItemKind.mangaPanelCut => 'panel',
      FocusStudioItemKind.speechBalloon => 'balloon',
    };
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_itemIdSeed++}';
  }

  // --- Rulers & Guides ---
  void addRuler(RulerGuide ruler) {
    _recordHistory('Add Ruler');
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

  /// Expands or contracts the active selection bounding box and polygon points
  /// by [deltaPx] (positive expands, negative contracts) so flat-coloring under
  /// lineart avoids crisp white halo seams.
  void expandSelection(double deltaPx) {
    final current = state.selection;
    if (current == null || current.isEmpty) return;
    _recordHistory(deltaPx >= 0 ? 'Expand Selection' : 'Contract Selection');
    final maxW = state.payload.pixelWidth;
    final maxH = state.payload.pixelHeight;

    Rect? nextBounds;
    if (current.boundingBox != null) {
      final b = current.boundingBox!;
      final inflated = b.inflate(deltaPx);
      final left = inflated.left.clamp(0.0, maxW);
      final top = inflated.top.clamp(0.0, maxH);
      final right = inflated.right.clamp(left + 1.0, maxW);
      final bottom = inflated.bottom.clamp(top + 1.0, maxH);
      nextBounds = Rect.fromLTRB(left, top, right, bottom);
    }

    var nextPoints = current.outlinePoints;
    if (nextPoints.length >= 3) {
      final center = SelectionMask.boundsOf(nextPoints)?.center ?? Offset.zero;
      nextPoints = nextPoints
          .map((pt) {
            final v = pt - center;
            final dist = v.distance;
            if (dist < 1e-4) return pt;
            final nextDist = max(1.0, dist + deltaPx);
            final moved = center + (v / dist) * nextDist;
            return Offset(moved.dx.clamp(0.0, maxW), moved.dy.clamp(0.0, maxH));
          })
          .toList(growable: false);
      nextBounds = SelectionMask.boundsOf(nextPoints) ?? nextBounds;
    }

    setSelection(
      current.copyWith(outlinePoints: nextPoints, boundingBox: nextBounds),
    );
  }

  void contractSelection(double deltaPx) => expandSelection(-deltaPx.abs());

  // --- QuickShape & ColorDrop ---
  void toggleQuickShape() {
    state = state.copyWith(quickShapeEnabled: !state.quickShapeEnabled);
  }

  /// Procreate-style ColorDrop: sets [color] as primary and executes a
  /// reference-aware flood fill at [paperPos], undoable in one step.
  bool applyColorDropAt(Offset paperPos, Color color) {
    if (paperPos.dx < 0 ||
        paperPos.dy < 0 ||
        paperPos.dx > state.payload.pixelWidth ||
        paperPos.dy > state.payload.pixelHeight) {
      return false;
    }
    setPrimaryColor(color);
    final hasReference = state.payload.layers.any(
      (l) => l.isReference && l.visible,
    );
    if (hasReference) {
      applyReferenceBucketFill(paperPos);
    } else {
      applyRasterOperation(
        RasterEditOperation.bucketFill(
          seedPoint: paperPos,
          color: color,
          selection: state.selection,
        ),
      );
    }
    return true;
  }

  // --- In-Place Crop & Resize Canvas ---
  /// Resizes or crops the paper artboard in place with full Undo support.
  ///
  /// When [resample] is true, existing strokes/shapes/texts/images scale
  /// proportionally into the new dimensions. When false (Crop / Extend), content
  /// retains 1:1 scale anchored by [anchor] (e.g. `Alignment.center`).
  void resizeCanvas({
    required double width,
    required double height,
    double? dpi,
    String? presetName,
    bool resample = false,
    Alignment anchor = Alignment.center,
  }) {
    final targetW = width.clamp(64.0, 8192.0);
    final targetH = height.clamp(64.0, 8192.0);
    final oldW = state.payload.pixelWidth;
    final oldH = state.payload.pixelHeight;
    final sx = resample ? targetW / max(1.0, oldW) : 1.0;
    final sy = resample ? targetH / max(1.0, oldH) : 1.0;
    final avgScale = (sx + sy) * 0.5;
    final dx = resample ? 0.0 : ((targetW - oldW) * ((anchor.x + 1.0) / 2.0));
    final dy = resample ? 0.0 : ((targetH - oldH) * ((anchor.y + 1.0) / 2.0));

    Offset mapOffset(Offset p) => Offset(p.dx * sx + dx, p.dy * sy + dy);
    Rect mapRect(Rect r) => Rect.fromLTWH(
      r.left * sx + dx,
      r.top * sy + dy,
      r.width * sx,
      r.height * sy,
    );
    DrawingStroke mapStroke(DrawingStroke s) => s.copyWith(
      size: max(0.5, s.size * avgScale),
      points: s.points
          .map((pt) => pt.copyWith(x: pt.x * sx + dx, y: pt.y * sy + dy))
          .toList(growable: false),
    );

    _recordHistory(resample ? 'Resize Canvas' : 'Crop Canvas');
    final nextLayers = state.payload.layers
        .map(
          (layer) => layer.copyWith(
            strokes: layer.strokes.map(mapStroke).toList(growable: false),
            maskStrokes: layer.maskStrokes
                .map(mapStroke)
                .toList(growable: false),
            gradients: layer.gradients
                .map(
                  (g) => StudioGradientFill(
                    id: g.id,
                    start: mapOffset(g.start),
                    end: mapOffset(g.end),
                    startColor: g.startColor,
                    endColor: g.endColor,
                    isRadial: g.isRadial,
                    opacity: g.opacity,
                    blendMode: g.blendMode,
                  ),
                )
                .toList(growable: false),
            shapes: layer.shapes
                .map(
                  (sh) => sh.copyWith(
                    points: sh.points.map(mapOffset).toList(growable: false),
                    strokeWidth: max(0.5, sh.strokeWidth * avgScale),
                  ),
                )
                .toList(growable: false),
            texts: layer.texts
                .map((t) {
                  final pos = mapOffset(Offset(t.x, t.y));
                  return t.copyWith(
                    x: pos.dx,
                    y: pos.dy,
                    width: max(20.0, t.width * sx),
                    fontSize: max(6.0, t.fontSize * avgScale),
                  );
                })
                .toList(growable: false),
            imageBounds: layer.imageBounds != null
                ? mapRect(layer.imageBounds!)
                : null,
          ),
        )
        .toList(growable: false);

    final nextPayload = state.payload.copyWith(
      presetName: presetName ?? state.payload.presetName,
      pixelWidth: targetW,
      pixelHeight: targetH,
      dpi: dpi ?? state.payload.dpi,
      layers: nextLayers,
      rasterRevision: state.payload.rasterRevision + 1,
      activeSelection: null,
    );
    final preview = _buildPreviewRaster(nextPayload);
    state = state.copyWith(
      payload: nextPayload,
      rasterSurface: preview.surface,
      rasterPreviewScale: preview.scale,
      selection: null,
    );
  }

  /// Replaces the active document with layers imported from a binary `.psd`.
  void applyImportedPsdPayload(DrawingPaperPayload imported) {
    _recordHistory('Import PSD');
    final nextPayload = imported.copyWith(
      rasterRevision: state.payload.rasterRevision + 1,
    );
    final preview = _buildPreviewRaster(nextPayload);
    state = state.copyWith(
      payload: nextPayload,
      rasterSurface: preview.surface,
      rasterPreviewScale: preview.scale,
      activeLayerIndex: 0,
      selection: null,
    );
  }
}

/// Cached catalog of all 196 MyPaint v2.0.2 `.myb` brushes for both
/// libmypaint and Hokusai runtimes, shared across Canvas and Drawing Studio.
final sharedMyPaintBrushPresetsProvider =
    FutureProvider<List<BrushStudioConfig>>(
      (ref) => MyPaintBrushCatalog.load(),
    );

final drawingStudioProviderFamily = StateNotifierProvider.autoDispose
    .family<DrawingStudioNotifier, DrawingStudioState, DrawingPaperPayload>((
      ref,
      payload,
    ) {
      return DrawingStudioNotifier(payload);
    });
