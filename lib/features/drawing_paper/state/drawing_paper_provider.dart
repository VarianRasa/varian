import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';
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
import 'package:varian/features/drawing_paper/domain/services/feather_3d_paint_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/flood_fill_service.dart';
import 'package:varian/features/drawing_paper/domain/services/layer_compositor_service.dart';
import 'package:varian/features/drawing_paper/domain/services/my_paint_brush_catalog.dart';
import 'package:varian/features/drawing_paper/domain/services/raster_asset_store.dart';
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
  final bool paint3DModeActive;
  final Feather3DPaintMode paint3DMode;
  final Feather3DPaintBlendMode paint3DBlendMode;
  final Feather3DPbrChannel paint3DPbrChannel;
  final double paint3DPbrValue;
  final CapyPaperTexture paint3DGrain;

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
    this.paint3DModeActive = false,
    this.paint3DMode = Feather3DPaintMode.pigment,
    this.paint3DBlendMode = Feather3DPaintBlendMode.spectral,
    this.paint3DPbrChannel = Feather3DPbrChannel.albedo,
    this.paint3DPbrValue = 0.85,
    this.paint3DGrain = CapyPaperTexture.none,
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
    bool? paint3DModeActive,
    Feather3DPaintMode? paint3DMode,
    Feather3DPaintBlendMode? paint3DBlendMode,
    Feather3DPbrChannel? paint3DPbrChannel,
    double? paint3DPbrValue,
    CapyPaperTexture? paint3DGrain,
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
      paint3DModeActive: paint3DModeActive ?? this.paint3DModeActive,
      paint3DMode: paint3DMode ?? this.paint3DMode,
      paint3DBlendMode: paint3DBlendMode ?? this.paint3DBlendMode,
      paint3DPbrChannel: paint3DPbrChannel ?? this.paint3DPbrChannel,
      paint3DPbrValue: paint3DPbrValue ?? this.paint3DPbrValue,
      paint3DGrain: paint3DGrain ?? this.paint3DGrain,
    );
  }
}

class _LayerTileDiff {
  final String layerId;
  final int width;
  final int height;
  final Map<RasterTileKey, Uint8List?> beforeTiles;
  final Map<RasterTileKey, Uint8List?> afterTiles;

  const _LayerTileDiff({
    required this.layerId,
    required this.width,
    required this.height,
    required this.beforeTiles,
    required this.afterTiles,
  });

  int get tileCount => beforeTiles.length;
}

class _UndoHistoryEntry {
  final DrawingPaperPayload payload;
  final _LayerTileDiff? tileDiff;

  const _UndoHistoryEntry({required this.payload, this.tileDiff});
}

class DrawingStudioNotifier extends StateNotifier<DrawingStudioState> {
  final List<_UndoHistoryEntry> _undoEntries = [];
  final List<_UndoHistoryEntry> _redoEntries = [];
  final Map<String, TiledRasterSurface> _layerTiledSurfaces = {};
  final Map<String, String?> _layerBackingSignatures = {};
  final RasterAssetStore _rasterAssetStore;
  final TimelapseRecorder timelapseRecorder = TimelapseRecorder();
  DrawingPaperPayload? _itemGestureInitialPayload;
  String? _liquifyLayerId;
  DrawingPaperPayload? _liquifyBeforePayload;
  RasterSurface? _liquifyPreStrokeLayerSurface;
  RasterSurface? _liquifyWorkingLayerSurface;
  Map<RasterTileKey, Uint8List?> _liquifyBeforeTiles = {};
  Set<RasterTileKey> _liquifyDirtyTileKeys = {};
  List<Offset> _liquifyPoints = [];
  double _liquifyMaxRadius = 0.0;
  bool _liquifyChanged = false;
  TiledRasterSurface? _tiledCache;
  bool _itemGestureChanged = false;
  bool _itemGestureAffectsRaster = false;
  int _itemIdSeed = 0;
  int _incrementalCompositeCount = 0;

  /// Number of strokes composited via the O(1) incremental raster fast-path.
  int get incrementalCompositeCount => _incrementalCompositeCount;

  /// Per-layer sparse 64x64 tiled raster backing surfaces currently cached in memory.
  Map<String, TiledRasterSurface> get layerTiledSurfaces =>
      Map.unmodifiable(_layerTiledSurfaces);

  /// Returns the cached [TiledRasterSurface] for [layerId], if materialized.
  TiledRasterSurface? tiledSurfaceForLayer(String layerId) =>
      _layerTiledSurfaces[layerId];

  /// Number of undo stack entries storing sparse tile-diff snapshots.
  int get tileDiffUndoEntryCount =>
      _undoEntries.where((entry) => entry.tileDiff != null).length;

  /// Number of tiles recorded in the most recent undo entry (0 if non-tile-diff).
  int get lastUndoTileDiffCount =>
      _undoEntries.isEmpty ? 0 : (_undoEntries.last.tileDiff?.tileCount ?? 0);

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

  DrawingStudioNotifier(
    DrawingPaperPayload initialPayload, {
    RasterAssetStore? rasterAssetStore,
  }) : _rasterAssetStore = rasterAssetStore ?? createDefaultRasterAssetStore(),
       super(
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
    _undoEntries.clear();
    _redoEntries.clear();
    _layerTiledSurfaces.clear();
    _layerBackingSignatures.clear();
    _resetLiquifySession();
    _tiledCache = null;
    final preview = _buildPreviewRaster(pagePayload);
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

  /// Hydrates any layer whose durable pixels are stored by `rasterBackingRef`
  /// in [RasterAssetStore] without an inline `rasterBackingBase64`.
  Future<void> hydrateLayerRasterBackings() async {
    final scale = state.rasterPreviewScale > 0 ? state.rasterPreviewScale : 1.0;
    final w = max(1, (state.payload.pixelWidth * scale).round());
    final h = max(1, (state.payload.pixelHeight * scale).round());
    var hydratedAny = false;
    final updatedLayers = List<DrawingLayer>.from(state.payload.layers);
    for (int i = 0; i < updatedLayers.length; i++) {
      final layer = updatedLayers[i];
      if ((layer.rasterBackingBase64?.isNotEmpty ?? false) ||
          (layer.rasterBackingRef?.isEmpty ?? true)) {
        continue;
      }
      try {
        final bytes = await _rasterAssetStore.read(layer.rasterBackingRef!);
        if (bytes == null || bytes.isEmpty) continue;
        final decoded = LayerCompositorService.decodePngToSurface(bytes);
        if (decoded == null) continue;
        final RasterSurface aligned;
        if (decoded.width == w && decoded.height == h) {
          aligned = decoded;
        } else {
          aligned = RasterSurface(width: w, height: h);
          LayerCompositorService.paintRasterBacking(
            aligned,
            overrideSurface: decoded,
          );
        }
        final base64Png = base64Encode(bytes);
        _layerTiledSurfaces[layer.id] = TiledRasterSurface.fromRasterSurface(
          aligned,
        );
        _layerBackingSignatures[layer.id] = base64Png;
        updatedLayers[i] = layer.copyWith(rasterBackingBase64: base64Png);
        hydratedAny = true;
      } catch (_) {
        // Ignore missing or unreadable raster store entries safely.
      }
    }
    if (!hydratedAny) return;
    final nextPayload = state.payload.copyWith(
      layers: updatedLayers,
      rasterRevision: state.payload.rasterRevision + 1,
    );
    final preview = _compositePayload(nextPayload);
    _tiledCache = null;
    state = state.copyWith(
      payload: nextPayload,
      rasterSurface: preview.surface,
      rasterPreviewScale: preview.scale,
    );
  }

  void _recordHistory(
    String action, {
    DrawingPaperPayload? beforePayload,
    _LayerTileDiff? tileDiff,
  }) {
    _undoEntries.add(
      _UndoHistoryEntry(
        payload: (beforePayload ?? state.payload).clone(),
        tileDiff: tileDiff,
      ),
    );
    if (_undoEntries.length > 50) {
      _undoEntries.removeAt(0);
    }
    _redoEntries.clear();

    timelapseRecorder.captureStep(action: action, layers: state.payload.layers);

    state = state.copyWith(
      undoCount: _undoEntries.length,
      redoCount: _redoEntries.length,
    );
  }

  DrawingLayer? _findLayerById(DrawingPaperPayload payload, String layerId) {
    for (final layer in payload.layers) {
      if (layer.id == layerId) return layer;
    }
    return null;
  }

  void _syncLayerCachesWithPayload(DrawingPaperPayload target) {
    final ids = <String>{};
    for (final layer in target.layers) {
      ids.add(layer.id);
      if (_layerBackingSignatures.containsKey(layer.id) &&
          _layerBackingSignatures[layer.id] != layer.rasterBackingBase64) {
        _layerTiledSurfaces.remove(layer.id);
        _layerBackingSignatures.remove(layer.id);
      }
    }
    _layerTiledSurfaces.removeWhere((id, _) => !ids.contains(id));
    _layerBackingSignatures.removeWhere((id, _) => !ids.contains(id));
  }

  TiledRasterSurface _ensureLayerTiledSurface(
    DrawingLayer layer, {
    required int width,
    required int height,
    required double scale,
  }) {
    final existing = _layerTiledSurfaces[layer.id];
    final hasMatchingCache =
        existing != null &&
        existing.width == width &&
        existing.height == height &&
        _layerBackingSignatures[layer.id] == layer.rasterBackingBase64;
    final hasUnbakedContent =
        layer.strokes.isNotEmpty ||
        layer.gradients.isNotEmpty ||
        (layer.imageDataBase64?.isNotEmpty ?? false);
    if (hasMatchingCache && !hasUnbakedContent) {
      return existing;
    }
    final baseSurface = LayerCompositorService.renderLayerBaseToSurface(
      layer,
      width: width,
      height: height,
      scale: scale,
      overrideBackingSurface: hasMatchingCache ? existing.flatten() : null,
    );
    final tiled = TiledRasterSurface.fromRasterSurface(baseSurface);
    _layerTiledSurfaces[layer.id] = tiled;
    _layerBackingSignatures[layer.id] = layer.rasterBackingBase64;
    return tiled;
  }

  Iterable<RasterTileKey> _allTileKeys(int width, int height) sync* {
    const tileSize = TiledRasterSurface.tileSize;
    final tilesX = (width + tileSize - 1) ~/ tileSize;
    final tilesY = (height + tileSize - 1) ~/ tileSize;
    for (int ty = 0; ty < tilesY; ty++) {
      for (int tx = 0; tx < tilesX; tx++) {
        yield RasterTileKey(tx, ty);
      }
    }
  }

  Iterable<RasterTileKey> _tileKeysForRect(
    Rect rect,
    int width,
    int height,
  ) sync* {
    const tileSize = TiledRasterSurface.tileSize;
    final maxTx = (width - 1) ~/ tileSize;
    final maxTy = (height - 1) ~/ tileSize;
    final minTx = (rect.left.floor() ~/ tileSize).clamp(0, maxTx);
    final minTy = (rect.top.floor() ~/ tileSize).clamp(0, maxTy);
    final endTx = (rect.right.ceil() ~/ tileSize).clamp(0, maxTx);
    final endTy = (rect.bottom.ceil() ~/ tileSize).clamp(0, maxTy);
    for (int ty = minTy; ty <= endTy; ty++) {
      for (int tx = minTx; tx <= endTx; tx++) {
        yield RasterTileKey(tx, ty);
      }
    }
  }

  Uint8List? _extractTileBytes(RasterSurface surface, RasterTileKey key) {
    const tileSize = TiledRasterSurface.tileSize;
    const bpp = 4;
    final x0 = key.tx * tileSize;
    final y0 = key.ty * tileSize;
    final xEnd = min(x0 + tileSize, surface.width);
    final yEnd = min(y0 + tileSize, surface.height);
    final src = surface.pixels;
    final w = surface.width;

    var hasAlpha = false;
    for (int y = y0; y < yEnd && !hasAlpha; y++) {
      final rowStart = (y * w + x0) * bpp;
      for (int x = x0; x < xEnd; x++) {
        if (src[rowStart + (x - x0) * bpp + 3] != 0) {
          hasAlpha = true;
          break;
        }
      }
    }
    if (!hasAlpha) return null;

    final tile = Uint8List(tileSize * tileSize * bpp);
    final copyBytes = (xEnd - x0) * bpp;
    for (int y = y0; y < yEnd; y++) {
      final ly = y - y0;
      final srcRow = (y * w + x0) * bpp;
      final dstRow = ly * tileSize * bpp;
      tile.setRange(dstRow, dstRow + copyBytes, src, srcRow);
    }
    return tile;
  }

  bool _tileBytesEqual(Uint8List? a, Uint8List? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  ({
    Map<RasterTileKey, Uint8List?> beforeTiles,
    Map<RasterTileKey, Uint8List?> afterTiles,
  })
  _diffAndApplyToTiled(
    TiledRasterSurface tiled,
    RasterSurface nextSurface, {
    Iterable<RasterTileKey>? candidateKeys,
  }) {
    final keys = (candidateKeys ?? _allTileKeys(tiled.width, tiled.height))
        .toList(growable: false);
    final currentSnap = tiled.snapshotTiles(keys);
    final beforeTiles = <RasterTileKey, Uint8List?>{};
    final afterTiles = <RasterTileKey, Uint8List?>{};
    for (final key in keys) {
      final nextTile = _extractTileBytes(nextSurface, key);
      if (!_tileBytesEqual(currentSnap[key], nextTile)) {
        beforeTiles[key] = currentSnap[key];
        afterTiles[key] = nextTile;
      }
    }
    if (afterTiles.isNotEmpty) {
      tiled.restoreTiles(afterTiles);
      tiled.consumeDirtyTiles();
    }
    return (beforeTiles: beforeTiles, afterTiles: afterTiles);
  }

  DrawingLayer _bakeLayerTiledBacking(
    DrawingLayer layer,
    TiledRasterSurface tiled, {
    required int nextRevision,
  }) {
    final flattened = tiled.flatten();
    final pngBytes = LayerCompositorService.encodeSurfaceToPng(flattened);
    final base64Png = base64Encode(pngBytes);
    final docId = state.payload.rasterDocumentId.trim();
    final ref = docId.isEmpty
        ? null
        : 'raster://$docId/layer/${layer.id}/v$nextRevision';
    if (ref != null) {
      unawaited(_persistLayerRasterBytes(ref, pngBytes));
    }
    _layerBackingSignatures[layer.id] = base64Png;
    return layer.copyWith(
      rasterBackingRef: ref,
      rasterBackingBase64: base64Png,
      strokes: const [],
      gradients: const [],
      imageDataBase64: null,
      imageBounds: null,
    );
  }

  Future<void> _persistLayerRasterBytes(String ref, Uint8List pngBytes) async {
    try {
      await _rasterAssetStore.write(ref, pngBytes);
    } catch (_) {
      // Keep inline rasterBackingBase64 durable even if platform store fails.
    }
  }

  ({RasterSurface surface, double scale}) _compositePayload(
    DrawingPaperPayload payload, {
    Map<String, RasterSurface>? extraOverrides,
  }) {
    final overrides = <String, RasterSurface>{};
    for (final layer in payload.layers) {
      if (extraOverrides != null && extraOverrides.containsKey(layer.id)) {
        overrides[layer.id] = extraOverrides[layer.id]!;
        continue;
      }
      if (!layer.hasRasterBacking) continue;
      final cached = _layerTiledSurfaces[layer.id];
      if (cached != null &&
          _layerBackingSignatures[layer.id] == layer.rasterBackingBase64) {
        overrides[layer.id] = cached.flatten();
      }
    }
    return DrawingPaperRenderer.buildRasterPreview(
      payload,
      maxDimension: null,
      layerBackingOverrides: overrides.isEmpty ? null : overrides,
    );
  }

  void _resetLiquifySession() {
    _liquifyLayerId = null;
    _liquifyBeforePayload = null;
    _liquifyPreStrokeLayerSurface = null;
    _liquifyWorkingLayerSurface = null;
    _liquifyBeforeTiles = {};
    _liquifyDirtyTileKeys = {};
    _liquifyPoints = [];
    _liquifyMaxRadius = 0.0;
    _liquifyChanged = false;
  }

  void undo() {
    if (_undoEntries.isEmpty) return;
    _resetLiquifySession();
    final entry = _undoEntries.removeLast();
    final prev = entry.payload;
    final diff = entry.tileDiff;
    _redoEntries.add(
      _UndoHistoryEntry(payload: state.payload.clone(), tileDiff: diff),
    );
    if (diff != null) {
      final tiled = _layerTiledSurfaces.putIfAbsent(
        diff.layerId,
        () => TiledRasterSurface(width: diff.width, height: diff.height),
      );
      tiled.restoreTiles(diff.beforeTiles);
      tiled.consumeDirtyTiles();
      final prevLayer = _findLayerById(prev, diff.layerId);
      if (prevLayer != null && prevLayer.hasRasterBacking) {
        _layerBackingSignatures[diff.layerId] = prevLayer.rasterBackingBase64;
      } else {
        _layerBackingSignatures.remove(diff.layerId);
      }
    } else {
      _syncLayerCachesWithPayload(prev);
    }
    _tiledCache = null;
    final preview = _compositePayload(prev);
    state = state.copyWith(
      payload: prev,
      rasterSurface: preview.surface,
      rasterPreviewScale: preview.scale,
      activeLayerIndex: _normalizeLayerIndex(prev, prev.activeLayerIndex),
      selectedItems: _validItemSelection(prev, state.selectedItems),
      undoCount: _undoEntries.length,
      redoCount: _redoEntries.length,
    );
  }

  void redo() {
    if (_redoEntries.isEmpty) return;
    _resetLiquifySession();
    final entry = _redoEntries.removeLast();
    final next = entry.payload;
    final diff = entry.tileDiff;
    _undoEntries.add(
      _UndoHistoryEntry(payload: state.payload.clone(), tileDiff: diff),
    );
    if (diff != null) {
      final tiled = _layerTiledSurfaces.putIfAbsent(
        diff.layerId,
        () => TiledRasterSurface(width: diff.width, height: diff.height),
      );
      tiled.restoreTiles(diff.afterTiles);
      tiled.consumeDirtyTiles();
      final nextLayer = _findLayerById(next, diff.layerId);
      if (nextLayer != null && nextLayer.hasRasterBacking) {
        _layerBackingSignatures[diff.layerId] = nextLayer.rasterBackingBase64;
      } else {
        _layerBackingSignatures.remove(diff.layerId);
      }
    } else {
      _syncLayerCachesWithPayload(next);
    }
    _tiledCache = null;
    final preview = _compositePayload(next);
    state = state.copyWith(
      payload: next,
      rasterSurface: preview.surface,
      rasterPreviewScale: preview.scale,
      activeLayerIndex: _normalizeLayerIndex(next, next.activeLayerIndex),
      selectedItems: _validItemSelection(next, state.selectedItems),
      undoCount: _undoEntries.length,
      redoCount: _redoEntries.length,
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

  /// Reference-aware flood fill honoring any layer flagged `isReference`,
  /// baked into the active layer's durable tiled raster backing.
  int applyReferenceBucketFill(Offset paperPos) {
    if (state.payload.layers.isEmpty) return 0;
    final idx = _normalizeLayerIndex(state.payload, state.activeLayerIndex);
    final layer = state.payload.layers[idx];
    if (layer.type == LayerType.folder ||
        layer.type == LayerType.adjustment ||
        !_isLayerEditable(state.payload, layer)) {
      return 0;
    }
    final sampleSurface = _referenceCompositeSurface() ?? state.rasterSurface;
    final currentRaster = state.rasterSurface;
    if (sampleSurface == null || currentRaster == null) return 0;
    final scale = state.rasterPreviewScale > 0 ? state.rasterPreviewScale : 1.0;
    final layerTiled = _ensureLayerTiledSurface(
      layer,
      width: currentRaster.width,
      height: currentRaster.height,
      scale: scale,
    );
    final layerSurface = layerTiled.flatten();
    final scaledSeed = Offset(paperPos.dx * scale, paperPos.dy * scale);
    final filled = FloodFillService.fillRegionPixels(
      sampleSurface: sampleSurface,
      targetSurface: layerSurface,
      seed: scaledSeed,
      fillColor: state.primaryColor,
      tolerance: state.selectionTolerance,
      opacity: state.brushOpacity,
    );
    if (filled <= 0) return 0;

    final beforePayload = state.payload.clone();
    final diffResult = _diffAndApplyToTiled(layerTiled, layerSurface);
    final nextRevision = state.payload.rasterRevision + 1;
    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[idx] = _bakeLayerTiledBacking(
      layer,
      layerTiled,
      nextRevision: nextRevision,
    );
    final op = RasterEditOperation.bucketFill(
      layerId: layer.id,
      seedPoint: paperPos,
      color: state.primaryColor,
      selection: state.selection,
    );
    final nextPayload = state.payload.copyWith(
      layers: layers,
      rasterOperations: List<RasterEditOperation>.from(
        state.payload.rasterOperations,
      )..add(op),
      rasterRevision: nextRevision,
    );
    _recordHistory(
      'Reference Bucket Fill',
      beforePayload: beforePayload,
      tileDiff: _LayerTileDiff(
        layerId: layer.id,
        width: layerTiled.width,
        height: layerTiled.height,
        beforeTiles: diffResult.beforeTiles,
        afterTiles: diffResult.afterTiles,
      ),
    );
    final preview = _compositePayload(nextPayload);
    _tiledCache = null;
    state = state.copyWith(
      rasterSurface: preview.surface,
      rasterPreviewScale: preview.scale,
      payload: nextPayload,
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

  /// Interactive on-canvas Liquify brush lifecycle routed onto the active
  /// layer's sparse [TiledRasterSurface] with sparse tile-diff undo and
  /// durable per-layer PNG persistence on commit.
  void beginLiquifyStroke() {
    _resetLiquifySession();
    if (state.payload.layers.isEmpty || state.rasterSurface == null) return;
    final idx = _normalizeLayerIndex(state.payload, state.activeLayerIndex);
    final layer = state.payload.layers[idx];
    if (layer.type == LayerType.folder ||
        layer.type == LayerType.adjustment ||
        !_isLayerEditable(state.payload, layer)) {
      return;
    }
    final scale = state.rasterPreviewScale > 0 ? state.rasterPreviewScale : 1.0;
    final tiled = _ensureLayerTiledSurface(
      layer,
      width: state.rasterSurface!.width,
      height: state.rasterSurface!.height,
      scale: scale,
    );
    final flattened = tiled.flatten();
    _liquifyLayerId = layer.id;
    _liquifyBeforePayload = state.payload.clone();
    _liquifyWorkingLayerSurface = flattened;
    _liquifyPreStrokeLayerSurface = flattened.clone();
    _liquifyBeforeTiles = {};
    _liquifyDirtyTileKeys = {};
    _liquifyPoints = [];
    _liquifyMaxRadius = 0.0;
    _liquifyChanged = false;
  }

  void applyLiquifyStep(Offset paperPos, Offset delta) {
    if (_liquifyWorkingLayerSurface == null || _liquifyLayerId == null) {
      beginLiquifyStroke();
    }
    final layerId = _liquifyLayerId;
    final working = _liquifyWorkingLayerSurface;
    final tiled = layerId == null ? null : _layerTiledSurfaces[layerId];
    if (layerId == null || working == null || tiled == null) return;

    final scale = state.rasterPreviewScale > 0 ? state.rasterPreviewScale : 1.0;
    final center = paperPos * scale;
    final radius = max(10.0, state.brushSize * 2.2 * scale);
    final affectedKeys = _tileKeysForRect(
      Rect.fromCircle(center: center, radius: radius + 2.0),
      working.width,
      working.height,
    ).toList(growable: false);

    final missingKeys = affectedKeys
        .where((key) => !_liquifyBeforeTiles.containsKey(key))
        .toList(growable: false);
    if (missingKeys.isNotEmpty) {
      _liquifyBeforeTiles.addAll(tiled.snapshotTiles(missingKeys));
    }

    final updated = TransformWarpService.applyLiquifyDab(
      working,
      mode: state.liquifyMode,
      center: center,
      delta: delta * scale,
      radius: radius,
      strength: state.liquifyStrength,
      originalSnapshot: _liquifyPreStrokeLayerSurface,
    );
    final stepDiff = _diffAndApplyToTiled(
      tiled,
      updated,
      candidateKeys: affectedKeys,
    );
    _liquifyWorkingLayerSurface = updated;
    _liquifyPoints.add(paperPos);
    _liquifyMaxRadius = max(_liquifyMaxRadius, radius / scale);
    if (stepDiff.afterTiles.isNotEmpty) {
      _liquifyDirtyTileKeys.addAll(stepDiff.afterTiles.keys);
      _liquifyChanged = true;
    }

    final preview = _compositePayload(
      state.payload,
      extraOverrides: {layerId: updated},
    );
    _tiledCache = null;
    state = state.copyWith(
      rasterSurface: preview.surface,
      rasterPreviewScale: preview.scale,
      payload: state.payload.copyWith(
        rasterRevision: state.payload.rasterRevision + 1,
      ),
    );
  }

  void commitLiquifyStroke() {
    final layerId = _liquifyLayerId;
    final beforePayload = _liquifyBeforePayload;
    final dirtyKeys = Set<RasterTileKey>.of(_liquifyDirtyTileKeys);
    final allBeforeTiles = Map<RasterTileKey, Uint8List?>.of(
      _liquifyBeforeTiles,
    );
    final points = List<Offset>.of(_liquifyPoints);
    final maxRadius = _liquifyMaxRadius;
    final changed = _liquifyChanged;
    _resetLiquifySession();

    if (!changed ||
        layerId == null ||
        beforePayload == null ||
        dirtyKeys.isEmpty) {
      return;
    }
    final tiled = _layerTiledSurfaces[layerId];
    if (tiled == null) return;
    final idx = state.payload.layers.indexWhere((l) => l.id == layerId);
    if (idx == -1) return;

    final trimmedBeforeTiles = <RasterTileKey, Uint8List?>{
      for (final key in dirtyKeys) key: allBeforeTiles[key],
    };
    final afterTiles = tiled.snapshotTiles(dirtyKeys);
    final nextRevision = state.payload.rasterRevision + 1;
    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[idx] = _bakeLayerTiledBacking(
      layers[idx],
      tiled,
      nextRevision: nextRevision,
    );
    final op = RasterEditOperation.liquify(
      layerId: layerId,
      points: points,
      radius: maxRadius > 0 ? maxRadius : state.brushSize * 2.2,
      strength: state.liquifyStrength,
      selection: state.selection,
    );
    final nextPayload = state.payload.copyWith(
      layers: layers,
      rasterOperations: List<RasterEditOperation>.from(
        state.payload.rasterOperations,
      )..add(op),
      rasterRevision: nextRevision,
    );
    _recordHistory(
      'Liquify: ${state.liquifyMode.label}',
      beforePayload: beforePayload,
      tileDiff: _LayerTileDiff(
        layerId: layerId,
        width: tiled.width,
        height: tiled.height,
        beforeTiles: trimmedBeforeTiles,
        afterTiles: afterTiles,
      ),
    );
    final preview = _compositePayload(nextPayload);
    _tiledCache = null;
    state = state.copyWith(
      payload: nextPayload,
      rasterSurface: preview.surface,
      rasterPreviewScale: preview.scale,
    );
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
    final hasRasterData = visible.any(
      (l) =>
          l.hasRasterBacking ||
          (l.imageDataBase64?.isNotEmpty ?? false) ||
          l.gradients.isNotEmpty ||
          l.type == LayerType.adjustment,
    );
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
    final flatId = 'layer_flat_${DateTime.now().microsecondsSinceEpoch}';
    DrawingLayer flattened;
    if (hasRasterData && state.rasterSurface != null) {
      final baked = _compositePayload(
        state.payload.copyWith(paperColor: Colors.transparent),
      ).surface;
      final flatTiled = TiledRasterSurface.fromRasterSurface(baked);
      _layerTiledSurfaces
        ..clear()
        ..[flatId] = flatTiled;
      _layerBackingSignatures.clear();
      flattened = _bakeLayerTiledBacking(
        DrawingLayer(
          id: flatId,
          name: 'Flattened Layer',
          type: LayerType.raster,
          shapes: mergedShapes,
          texts: mergedTexts,
        ),
        flatTiled,
        nextRevision: state.payload.rasterRevision + 1,
      );
    } else {
      _layerTiledSurfaces.clear();
      _layerBackingSignatures.clear();
      flattened = DrawingLayer(
        id: flatId,
        name: 'Flattened Layer',
        type: LayerType.raster,
        strokes: mergedStrokes,
        shapes: mergedShapes,
        texts: mergedTexts,
      );
    }
    state = state.copyWith(
      payload: state.payload.copyWith(
        layers: [flattened],
        rasterRevision: state.payload.rasterRevision + 1,
      ),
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
  /// onto the active layer's sparse [TiledRasterSurface], persists the baked
  /// per-layer raster PNG into [DrawingLayer] (and [RasterAssetStore] when a
  /// `rasterDocumentId` exists), and records a sparse tile-diff undo entry.
  void applyRasterFilter(
    StudioRasterFilterKind kind, {
    double strength = 0.5,
    double radius = 4.0,
    double angleDeg = 0.0,
    Offset? liquifyCenter,
    Offset liquifyDelta = Offset.zero,
  }) {
    final current = state.rasterSurface;
    if (current == null || state.payload.layers.isEmpty) return;
    final idx = _normalizeLayerIndex(state.payload, state.activeLayerIndex);
    final target = state.payload.layers[idx];
    if (target.type == LayerType.folder ||
        target.type == LayerType.adjustment ||
        !_isLayerEditable(state.payload, target)) {
      return;
    }
    final scale = state.rasterPreviewScale > 0 ? state.rasterPreviewScale : 1.0;
    final tiled = _ensureLayerTiledSurface(
      target,
      width: current.width,
      height: current.height,
      scale: scale,
    );
    final beforeSurface = tiled.flatten();
    final filtered = StudioFilterService.apply(
      beforeSurface,
      kind,
      strength: strength,
      radius: radius,
      angleDeg: angleDeg,
      liquifyCenter: liquifyCenter == null ? null : liquifyCenter * scale,
      liquifyDelta: liquifyDelta * scale,
    );
    final diffResult = _diffAndApplyToTiled(tiled, filtered);
    if (diffResult.afterTiles.isEmpty) return;

    final beforePayload = state.payload.clone();
    final nextRevision = state.payload.rasterRevision + 1;
    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[idx] = _bakeLayerTiledBacking(
      target,
      tiled,
      nextRevision: nextRevision,
    );
    final op = RasterEditOperation.filter(
      layerId: target.id,
      radius: radius,
      strength: strength,
      rotation: angleDeg,
      selection: state.selection,
    );
    final nextPayload = state.payload.copyWith(
      layers: layers,
      rasterOperations: List<RasterEditOperation>.from(
        state.payload.rasterOperations,
      )..add(op),
      rasterRevision: nextRevision,
    );
    _recordHistory(
      'Filter: ${kind.label}',
      beforePayload: beforePayload,
      tileDiff: _LayerTileDiff(
        layerId: target.id,
        width: tiled.width,
        height: tiled.height,
        beforeTiles: diffResult.beforeTiles,
        afterTiles: diffResult.afterTiles,
      ),
    );
    final preview = _compositePayload(nextPayload);
    _tiledCache = null;
    state = state.copyWith(
      rasterSurface: preview.surface,
      rasterPreviewScale: preview.scale,
      payload: nextPayload,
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
    final idx = _normalizeLayerIndex(state.payload, state.activeLayerIndex);
    final layer = state.payload.layers[idx];
    if (layer.type == LayerType.folder ||
        layer.type == LayerType.adjustment ||
        !_isLayerEditable(state.payload, layer)) {
      return 0;
    }
    final compositeRaster = state.rasterSurface;
    if (compositeRaster == null) return 0;
    final scale = state.rasterPreviewScale > 0 ? state.rasterPreviewScale : 1.0;

    final tiled = _ensureLayerTiledSurface(
      layer,
      width: compositeRaster.width,
      height: compositeRaster.height,
      scale: scale,
    );
    final layerSurface = tiled.flatten();
    final layerEngine = RasterCanvasEngine(layerSurface);
    final scaledSelection = _scaleSelection(operation.selection, scale);

    late int changed;
    Iterable<RasterTileKey>? candidateKeys;
    switch (operation.kind) {
      case RasterEditKind.bucketFill:
        final workComposite = compositeRaster.clone();
        changed = RasterCanvasEngine(workComposite).bucketFill(
          seedPoint: operation.seedPoint * scale,
          color: operation.color,
          tolerance: operation.tolerance,
          selection: scaledSelection,
        );
        if (changed > 0) {
          final beforePx = compositeRaster.pixels;
          final afterPx = workComposite.pixels;
          final argb = operation.color.toARGB32();
          final fr = (argb >> 16) & 0xff;
          final fg = (argb >> 8) & 0xff;
          final fb = argb & 0xff;
          final fa = (argb >> 24) & 0xff;
          final dstPx = layerSurface.pixels;
          for (int i = 0; i < afterPx.length; i += 4) {
            if (afterPx[i] != beforePx[i] ||
                afterPx[i + 1] != beforePx[i + 1] ||
                afterPx[i + 2] != beforePx[i + 2] ||
                afterPx[i + 3] != beforePx[i + 3]) {
              dstPx[i] = fr;
              dstPx[i + 1] = fg;
              dstPx[i + 2] = fb;
              dstPx[i + 3] = fa;
            }
          }
        }
      case RasterEditKind.smudge:
        changed = layerEngine.smudge(
          points: operation.points.map((point) => point * scale).toList(),
          radius: operation.radius * scale,
          strength: operation.strength,
          selection: scaledSelection,
        );
        if (operation.points.isNotEmpty) {
          final pts = operation.points.map((p) => p * scale);
          final pad = operation.radius * scale + 4.0;
          var bounds = Rect.fromCircle(center: pts.first, radius: pad);
          for (final pt in pts.skip(1)) {
            bounds = bounds.expandToInclude(
              Rect.fromCircle(center: pt, radius: pad),
            );
          }
          candidateKeys = _tileKeysForRect(
            bounds,
            layerSurface.width,
            layerSurface.height,
          );
        }
      case RasterEditKind.blur:
        changed = layerEngine.blur(
          points: operation.points.map((point) => point * scale).toList(),
          radius: operation.radius * scale,
          strength: operation.strength,
          selection: scaledSelection,
        );
        if (operation.points.isNotEmpty) {
          final pts = operation.points.map((p) => p * scale);
          final pad = operation.radius * scale + 4.0;
          var bounds = Rect.fromCircle(center: pts.first, radius: pad);
          for (final pt in pts.skip(1)) {
            bounds = bounds.expandToInclude(
              Rect.fromCircle(center: pt, radius: pad),
            );
          }
          candidateKeys = _tileKeysForRect(
            bounds,
            layerSurface.width,
            layerSurface.height,
          );
        }
      case RasterEditKind.transform:
        if (operation.bounds == null) return 0;
        changed = layerEngine.transform(
          bounds: _scaleRect(operation.bounds!, scale),
          translation: operation.translation * scale,
          scale: operation.scale,
          rotation: operation.rotation,
          flipH: operation.flipH,
          flipV: operation.flipV,
          selection: scaledSelection,
        );
      case RasterEditKind.liquify:
        if (operation.points.length < 2) return 0;
        var current = layerSurface;
        final radius = max(10.0, operation.radius * scale);
        for (int i = 1; i < operation.points.length; i++) {
          final prevPt = operation.points[i - 1] * scale;
          final currPt = operation.points[i] * scale;
          current = TransformWarpService.applyLiquifyDab(
            current,
            mode: state.liquifyMode,
            center: currPt,
            delta: currPt - prevPt,
            radius: radius,
            strength: operation.strength,
          );
        }
        layerSurface.pixels.setAll(0, current.pixels);
        changed = operation.points.length;
      case RasterEditKind.filter:
        final filtered = StudioFilterService.apply(
          layerSurface,
          StudioRasterFilterKind.gaussianBlur,
          strength: operation.strength,
          radius: operation.radius,
          angleDeg: operation.rotation,
        );
        layerSurface.pixels.setAll(0, filtered.pixels);
        changed = 1;
    }
    if (changed == 0) return 0;

    final diffResult = _diffAndApplyToTiled(
      tiled,
      layerSurface,
      candidateKeys: candidateKeys,
    );
    final beforePayload = state.payload.clone();
    final nextRevision = state.payload.rasterRevision + 1;
    final layers = List<DrawingLayer>.from(state.payload.layers);
    layers[idx] = _bakeLayerTiledBacking(
      layer,
      tiled,
      nextRevision: nextRevision,
    );
    final taggedOperation = operation.layerId == layer.id
        ? operation
        : RasterEditOperation(
            id: operation.id,
            kind: operation.kind,
            layerId: layer.id,
            seedPoint: operation.seedPoint,
            points: operation.points,
            bounds: operation.bounds,
            color: operation.color,
            tolerance: operation.tolerance,
            radius: operation.radius,
            strength: operation.strength,
            scale: operation.scale,
            rotation: operation.rotation,
            flipH: operation.flipH,
            flipV: operation.flipV,
            selection: operation.selection,
          );
    final nextPayload = state.payload.copyWith(
      layers: layers,
      rasterRevision: nextRevision,
      rasterOperations: [...state.payload.rasterOperations, taggedOperation],
    );
    _recordHistory(
      'Raster ${operation.kind.name}',
      beforePayload: beforePayload,
      tileDiff: _LayerTileDiff(
        layerId: layer.id,
        width: tiled.width,
        height: tiled.height,
        beforeTiles: diffResult.beforeTiles,
        afterTiles: diffResult.afterTiles,
      ),
    );
    final preview = _compositePayload(nextPayload);
    _tiledCache = null;
    state = state.copyWith(
      payload: nextPayload,
      rasterSurface: preview.surface,
      rasterPreviewScale: preview.scale,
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
    final preview = _compositePayload(state.payload);
    _tiledCache = null;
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
    final layers = List<DrawingLayer>.from(state.payload.layers);
    final removed = layers.removeAt(index);
    _layerTiledSurfaces.remove(removed.id);
    _layerBackingSignatures.remove(removed.id);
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
    final duplicateId = 'layer_${DateTime.now().microsecondsSinceEpoch}';
    final duplicate = source.copyWith(
      id: duplicateId,
      name: '${source.name} Copy',
      rasterBackingRef: null,
    );
    final cached = _layerTiledSurfaces[source.id];
    if (cached != null) {
      _layerTiledSurfaces[duplicateId] = TiledRasterSurface.fromRasterSurface(
        cached.flatten(),
      );
      _layerBackingSignatures[duplicateId] = duplicate.rasterBackingBase64;
    }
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
    final clearedLayerId = layers[index].id;
    layers[index] = layers[index].copyWith(
      strokes: [],
      shapes: [],
      texts: [],
      gradients: [],
      imageDataBase64: null,
      imageBounds: null,
      rasterBackingRef: null,
      rasterBackingBase64: null,
    );
    _layerTiledSurfaces.remove(clearedLayerId);
    _layerBackingSignatures.remove(clearedLayerId);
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
    final hasRasterData =
        upper.hasRasterBacking ||
        lower.hasRasterBacking ||
        (upper.imageDataBase64?.isNotEmpty ?? false) ||
        (lower.imageDataBase64?.isNotEmpty ?? false) ||
        upper.gradients.isNotEmpty ||
        lower.gradients.isNotEmpty;

    final mergedShapes = List<VectorShapeObject>.from(lower.shapes)
      ..addAll(upper.shapes);
    final mergedTexts = List<TextObjectData>.from(lower.texts)
      ..addAll(upper.texts);

    if (hasRasterData && state.rasterSurface != null) {
      final scale = state.rasterPreviewScale > 0
          ? state.rasterPreviewScale
          : 1.0;
      final w = state.rasterSurface!.width;
      final h = state.rasterSurface!.height;
      final lowerSurface = LayerCompositorService.renderLayerToSurface(
        lower,
        width: w,
        height: h,
        scale: scale,
        overrideBackingSurface: _layerTiledSurfaces[lower.id]?.flatten(),
      );
      final upperSurface = LayerCompositorService.renderLayerToSurface(
        upper,
        width: w,
        height: h,
        scale: scale,
        overrideBackingSurface: _layerTiledSurfaces[upper.id]?.flatten(),
      );
      LayerCompositorService.compositeSurface(
        source: upperSurface,
        destination: lowerSurface,
        blendMode: upper.blendMode,
        opacity: upper.opacity,
        clipAlphaMask: upper.clipToBelow ? lowerSurface.pixels : null,
      );
      final mergedTiled = TiledRasterSurface.fromRasterSurface(lowerSurface);
      _layerTiledSurfaces[lower.id] = mergedTiled;
      _layerTiledSurfaces.remove(upper.id);
      _layerBackingSignatures.remove(upper.id);
      layers[index + 1] = _bakeLayerTiledBacking(
        lower.copyWith(shapes: mergedShapes, texts: mergedTexts),
        mergedTiled,
        nextRevision: state.payload.rasterRevision + 1,
      );
    } else {
      final mergedStrokes = List<DrawingStroke>.from(lower.strokes)
        ..addAll(upper.strokes);
      layers[index + 1] = lower.copyWith(
        strokes: mergedStrokes,
        shapes: mergedShapes,
        texts: mergedTexts,
      );
    }
    layers.removeAt(index);

    state = state.copyWith(
      payload: state.payload.copyWith(
        layers: layers,
        rasterRevision: state.payload.rasterRevision + 1,
      ),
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
    _undoEntries.add(_UndoHistoryEntry(payload: initialPayload));
    if (_undoEntries.length > 50) {
      _undoEntries.removeAt(0);
    }
    _redoEntries.clear();
    timelapseRecorder.captureStep(action: action, layers: state.payload.layers);
    _itemGestureChanged = true;
    state = state.copyWith(
      undoCount: _undoEntries.length,
      redoCount: _redoEntries.length,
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
    _layerTiledSurfaces.clear();
    _layerBackingSignatures.clear();
    _tiledCache = null;
    final preview = _buildPreviewRaster(nextPayload);
    state = state.copyWith(
      payload: nextPayload,
      rasterSurface: preview.surface,
      rasterPreviewScale: preview.scale,
      selection: null,
    );
  }

  /// Updates the Feather 3D scene metadata or camera (optionally recording undo).
  void updateScene3d(
    Feather3DSceneData Function(Feather3DSceneData current) updater, {
    bool recordHistory = false,
    String historyLabel = 'Edit 3D scene',
  }) {
    if (recordHistory) {
      _recordHistory(historyLabel);
    }
    final nextScene = updater(state.payload.scene3d);
    state = state.copyWith(payload: state.payload.copyWith(scene3d: nextScene));
  }

  /// Appends one or more 3D strokes (for example primary + mirrored) with undo.
  void addFeather3dStrokes(List<Feather3DStroke> newStrokes) {
    if (newStrokes.isEmpty) return;
    _recordHistory('3D Stroke');
    final current = state.payload.scene3d;
    state = state.copyWith(
      payload: state.payload.copyWith(
        scene3d: current.copyWith(strokes: [...current.strokes, ...newStrokes]),
      ),
    );
  }

  /// Replaces the 3D stroke list (for 3D erase, 3D liquify, or 3D transform).
  void replaceFeather3dStrokes(
    List<Feather3DStroke> nextStrokes, {
    bool recordHistory = true,
    String historyLabel = 'Edit 3D strokes',
  }) {
    if (recordHistory) {
      _recordHistory(historyLabel);
    }
    final current = state.payload.scene3d;
    state = state.copyWith(
      payload: state.payload.copyWith(
        scene3d: current.copyWith(strokes: nextStrokes),
      ),
    );
  }

  /// Captures the current 3D camera viewpoint into the Sequence storyboard.
  void captureCameraShot3d() {
    _recordHistory('Capture 3D camera shot');
    final current = state.payload.scene3d;
    final nextIndex = current.sequenceShots.length + 1;
    final shot = Feather3DCameraShot(
      id: 'shot_${DateTime.now().microsecondsSinceEpoch}',
      label: 'Shot $nextIndex',
      camera: current.camera,
    );
    state = state.copyWith(
      payload: state.payload.copyWith(
        scene3d: current.copyWith(
          sequenceShots: [...current.sequenceShots, shot],
        ),
      ),
    );
  }

  /// Appends one or more generated 3D surface meshes (Loft, 3D Fill, Revolve).
  void addFeather3dMeshes(
    List<Feather3DMeshSurface> newMeshes, {
    String historyLabel = 'Add 3D Mesh',
  }) {
    if (newMeshes.isEmpty) return;
    _recordHistory(historyLabel);
    final current = state.payload.scene3d;
    state = state.copyWith(
      payload: state.payload.copyWith(
        scene3d: current.copyWith(meshes: [...current.meshes, ...newMeshes]),
      ),
    );
  }

  /// Replaces the 3D surface mesh list (move, recolor, material, delete).
  void replaceFeather3dMeshes(
    List<Feather3DMeshSurface> nextMeshes, {
    bool recordHistory = true,
    String historyLabel = 'Edit 3D meshes',
  }) {
    if (recordHistory) {
      _recordHistory(historyLabel);
    }
    final current = state.payload.scene3d;
    state = state.copyWith(
      payload: state.payload.copyWith(
        scene3d: current.copyWith(meshes: nextMeshes),
      ),
    );
  }

  /// Adds a 2D image reference plane floating in 3D space.
  void addFeather3dReferencePlane(Feather3DReferencePlane plane) {
    _recordHistory('Add 3D reference image');
    final current = state.payload.scene3d;
    state = state.copyWith(
      payload: state.payload.copyWith(
        scene3d: current.copyWith(
          referencePlanes: [...current.referencePlanes, plane],
        ),
      ),
    );
  }

  /// Removes a 3D reference plane by ID.
  void removeFeather3dReferencePlane(String planeId) {
    _recordHistory('Remove 3D reference image');
    final current = state.payload.scene3d;
    state = state.copyWith(
      payload: state.payload.copyWith(
        scene3d: current.copyWith(
          referencePlanes: current.referencePlanes
              .where((r) => r.id != planeId)
              .toList(growable: false),
        ),
      ),
    );
  }

  /// Reorders saved 3D camera shots in the Sequence timeline.
  void reorderCameraShot3d(int oldIndex, int newIndex) {
    final shots = [...state.payload.scene3d.sequenceShots];
    if (oldIndex < 0 ||
        oldIndex >= shots.length ||
        newIndex < 0 ||
        newIndex >= shots.length ||
        oldIndex == newIndex) {
      return;
    }
    _recordHistory('Reorder 3D sequence');
    final item = shots.removeAt(oldIndex);
    shots.insert(newIndex, item);
    state = state.copyWith(
      payload: state.payload.copyWith(
        scene3d: state.payload.scene3d.copyWith(sequenceShots: shots),
      ),
    );
  }

  /// Removes a saved camera shot from the 3D Sequence list.
  void removeCameraShot3d(String shotId) {
    _recordHistory('Remove 3D camera shot');
    final current = state.payload.scene3d;
    state = state.copyWith(
      payload: state.payload.copyWith(
        scene3d: current.copyWith(
          sequenceShots: current.sequenceShots
              .where((s) => s.id != shotId)
              .toList(growable: false),
        ),
      ),
    );
  }

  /// Toggles 3D Paint Brush mode (mounted in Right Style Panel's Brush tab).
  void setPaint3DActive(bool active) {
    final nextTool = active
        ? StudioTool.brush
        : (state.activeTool == StudioTool.bucketFill ||
                  state.activeTool == StudioTool.gradient ||
                  state.activeTool == StudioTool.smudge
              ? StudioTool.brush
              : state.activeTool);
    state = state.copyWith(paint3DModeActive: active, activeTool: nextTool);
  }

  /// Selects a 3D Paint Brush medium and activates 3D Paint mode.
  void setPaint3DMode(Feather3DPaintMode mode) {
    state = state.copyWith(
      paint3DModeActive: true,
      paint3DMode: mode,
      activeTool: StudioTool.brush,
    );
  }

  /// Updates the Kubelka-Munk / pigment compositing blend mode for 3D Paint.
  void setPaint3DBlendMode(Feather3DPaintBlendMode blendMode) {
    state = state.copyWith(paint3DBlendMode: blendMode);
  }

  /// Selects the active PBR surface channel (`Color`, `Rough`, `Metal`, `Glow`).
  void setPaint3DPbrChannel(Feather3DPbrChannel channel) {
    final defaultTarget = switch (channel) {
      Feather3DPbrChannel.roughness => 0.12,
      Feather3DPbrChannel.metallic => 0.92,
      Feather3DPbrChannel.emissive => 0.95,
      Feather3DPbrChannel.albedo => 0.85,
    };
    state = state.copyWith(
      paint3DModeActive: true,
      paint3DPbrChannel: channel,
      paint3DPbrValue: defaultTarget,
      activeTool: StudioTool.brush,
    );
  }

  /// Updates the physical surface grain texture for 3D Paint Brush strokes.
  void setPaint3DGrain(CapyPaperTexture grain) {
    state = state.copyWith(paint3DGrain: grain);
  }

  /// Subdivides all (or selected) 3D meshes 1-to-4 for higher vertex paint density.
  void subdivideFeather3dMeshes({Set<String> selectedMeshIds = const {}}) {
    final scene = state.payload.scene3d;
    if (scene.meshes.isEmpty) return;
    final scoped = selectedMeshIds.isNotEmpty;
    final nextMeshes = [
      for (final m in scene.meshes)
        if (!scoped || selectedMeshIds.contains(m.id))
          Feather3DPaintEngine.subdivideMeshForPainting(m)
        else
          m,
    ];
    replaceFeather3dMeshes(
      nextMeshes,
      historyLabel: 'Subdivide 3D Mesh for Polypaint',
    );
  }

  /// Replaces the active document with layers imported from a binary `.psd`.
  void applyImportedPsdPayload(DrawingPaperPayload imported) {
    _recordHistory('Import PSD');
    final nextPayload = imported.copyWith(
      rasterRevision: state.payload.rasterRevision + 1,
    );
    _layerTiledSurfaces.clear();
    _layerBackingSignatures.clear();
    _tiledCache = null;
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
