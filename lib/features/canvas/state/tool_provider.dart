import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/diagrams/domain/diagram_shape_catalog.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/services/feather_3d_paint_engine.dart';
import '../domain/command_palette.dart';
import 'selection_provider.dart';

enum CanvasTool {
  select,
  hand,
  text,
  stickyNote,
  stickyStack,
  rectangle,
  ellipse,
  line,
  arrow,
  image,
  frame,
  diamond,
  cylinder,
  parallelogram,
  connector,
  brush,
  eraser,
  highlight,
  laser,
  zoom,
  pen,
  component,
  comment,
  fileCard,
  model3d,
  linkCard,
  videoCard,
  audioCard,
  mapCard,
  colorSwatch,
  sketchCard,
  columnContainer,
  nestedBoard,
  moodboard,
  tableGrid,
  todoList,
  annotate,
  drawingPaper,
  document,
  embed,
  mermaid,
  mindMap,
  chart,
  diagramShape,
  codeBlock,
  flipCard,
  actionButton,
  matrix2x2,
  timeline,
  poll,
  alignmentScale,
  spinnerWheel,
  aiFlowNode,
  mathNode,
  calendar,
  kanban,
  agenda,
  checklist,
  focusTimer,
  binder,
  sticker,
}

extension PlannerTool on CanvasTool {
  PlannerView? get plannerView => switch (this) {
    CanvasTool.calendar => PlannerView.calendar,
    CanvasTool.kanban => PlannerView.kanban,
    CanvasTool.agenda => PlannerView.agenda,
    CanvasTool.checklist => PlannerView.checklist,
    CanvasTool.focusTimer => PlannerView.focus,
    _ => null,
  };
}

const double minBrushWidth = 1.0;
const double maxBrushWidth = 100.0;

class BrushConfig {
  final BrushType brushType;
  final BrushStudioConfig? engineConfig;
  final bool paintModeActive;
  final Feather3DPaintMode paintMode;
  final Feather3DPaintBlendMode paintBlendMode;
  final CapyPaperTexture paintGrain;
  final EraserMode eraserMode;
  final Color color;
  final double strokeWidth;
  final double opacity;
  final bool smoothCurves;

  const BrushConfig({
    this.brushType = BrushType.ink,
    this.engineConfig,
    this.paintModeActive = false,
    this.paintMode = Feather3DPaintMode.pigment,
    this.paintBlendMode = Feather3DPaintBlendMode.spectral,
    this.paintGrain = CapyPaperTexture.none,
    this.eraserMode = EraserMode.stroke,
    this.color = CanvasBlueprintDefaults.ink,
    this.strokeWidth = 3.0,
    this.opacity = 1.0,
    this.smoothCurves = true,
  });

  BrushConfig copyWith({
    BrushType? brushType,
    BrushStudioConfig? engineConfig,
    bool clearEngineConfig = false,
    bool? paintModeActive,
    Feather3DPaintMode? paintMode,
    Feather3DPaintBlendMode? paintBlendMode,
    CapyPaperTexture? paintGrain,
    EraserMode? eraserMode,
    Color? color,
    double? strokeWidth,
    double? opacity,
    bool? smoothCurves,
  }) {
    return BrushConfig(
      brushType: brushType ?? this.brushType,
      engineConfig: clearEngineConfig
          ? null
          : engineConfig ?? this.engineConfig,
      paintModeActive: paintModeActive ?? this.paintModeActive,
      paintMode: paintMode ?? this.paintMode,
      paintBlendMode: paintBlendMode ?? this.paintBlendMode,
      paintGrain: paintGrain ?? this.paintGrain,
      eraserMode: eraserMode ?? this.eraserMode,
      color: color ?? this.color,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      opacity: opacity ?? this.opacity,
      smoothCurves: smoothCurves ?? this.smoothCurves,
    );
  }
}

const _brushColorKey = 'canvas_brush_color';

final activeBrushConfigProvider =
    StateNotifierProvider<ActiveBrushConfigNotifier, BrushConfig>((ref) {
      return ActiveBrushConfigNotifier();
    });

class ActiveBrushConfigNotifier extends StateNotifier<BrushConfig> {
  late final Future<void> ready;
  Future<void> _colorWriteQueue = Future<void>.value();
  bool _colorWasSet = false;
  bool _hasStoredColor = false;

  ActiveBrushConfigNotifier() : super(const BrushConfig()) {
    ready = _loadColor();
  }

  void setBrushType(BrushType type) => state = state.copyWith(
    brushType: type,
    clearEngineConfig: true,
    paintModeActive: false,
  );

  void setBrushEngine(BrushEngineKind engine) {
    if (engine == BrushEngineKind.krita) {
      state = state.copyWith(clearEngineConfig: true, paintModeActive: false);
      return;
    }

    final preset = BrushStudioConfig.presetsForEngine(engine).firstOrNull;
    if (preset != null) {
      state = state.copyWith(engineConfig: preset, paintModeActive: false);
    }
  }

  void setBrushEngineConfig(BrushStudioConfig config) {
    state = state.copyWith(engineConfig: config, paintModeActive: false);
  }

  void setPaintModeActive(bool active) {
    state = state.copyWith(paintModeActive: active);
  }

  void setPaintMode(Feather3DPaintMode mode) {
    state = state.copyWith(paintModeActive: true, paintMode: mode);
  }

  void setPaintBlendMode(Feather3DPaintBlendMode blendMode) {
    state = state.copyWith(paintBlendMode: blendMode);
  }

  void setPaintGrain(CapyPaperTexture grain) {
    state = state.copyWith(paintGrain: grain);
  }

  void setEraserMode(EraserMode mode) =>
      state = state.copyWith(eraserMode: mode);
  Future<void> setColor(Color color) {
    _colorWasSet = true;
    state = state.copyWith(color: color);
    final nextWrite = _colorWriteQueue.then((_) => _persistColor(color));
    _colorWriteQueue = nextWrite.catchError((_) {});
    return nextWrite;
  }

  void setStrokeWidth(double width) {
    final nextWidth = width.isFinite
        ? width.clamp(minBrushWidth, maxBrushWidth).toDouble()
        : state.strokeWidth;
    state = state.copyWith(strokeWidth: nextWidth);
  }

  void setOpacity(double opacity) => state = state.copyWith(opacity: opacity);
  void setSmoothCurves(bool smooth) =>
      state = state.copyWith(smoothCurves: smooth);

  void setThemeDefaultColor(Color color) {
    if (_colorWasSet || _hasStoredColor || state.color == color) return;
    state = state.copyWith(color: color);
  }

  Future<void> _loadColor() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_colorWasSet) return;
      final storedColor = prefs.getInt(_brushColorKey);
      if (storedColor != null) {
        _hasStoredColor = true;
        state = state.copyWith(color: Color(storedColor));
      }
    } catch (error) {
      debugPrint('[BrushConfig] Could not load brush color: $error');
    }
  }

  Future<void> _persistColor(Color color) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_brushColorKey, color.toARGB32());
    } catch (error) {
      debugPrint('[BrushConfig] Could not save brush color: $error');
    }
  }
}

final activeToolProvider =
    StateNotifierProvider<ActiveToolNotifier, CanvasTool>((ref) {
      return ActiveToolNotifier(ref);
    });

class ActiveToolNotifier extends StateNotifier<CanvasTool> {
  final Ref? _ref;

  ActiveToolNotifier([this._ref]) : super(CanvasTool.select);

  void setTool(CanvasTool tool) {
    state = tool;
    _ref?.read(canvasToolHistoryProvider.notifier).record(tool.name);
    if (tool != CanvasTool.select) {
      _ref?.read(selectionProvider.notifier).clear();
    }
  }
}

const _canvasToolHistoryKey = 'canvas_tool_history_v1';

final canvasToolHistoryProvider =
    StateNotifierProvider<
      CanvasToolHistoryNotifier,
      List<CanvasToolHistoryEntry>
    >((ref) => CanvasToolHistoryNotifier());

class CanvasToolHistoryNotifier
    extends StateNotifier<List<CanvasToolHistoryEntry>> {
  late final Future<void> ready;
  bool _hasLocalChange = false;

  CanvasToolHistoryNotifier() : super(const []) {
    ready = _load();
  }

  void record(String toolId) {
    _hasLocalChange = true;
    final history = CanvasToolHistory(entries: state).record(toolId);
    state = history.entries;
    unawaited(_persist(history));
  }

  void clear() {
    _hasLocalChange = true;
    state = const [];
    unawaited(_persist(const CanvasToolHistory()));
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_hasLocalChange) return;
      final raw = prefs.getString(_canvasToolHistoryKey);
      if (raw == null) return;
      state = CanvasToolHistory.fromJson(raw).entries;
    } catch (_) {
      state = const [];
    }
  }

  Future<void> _persist(CanvasToolHistory history) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_canvasToolHistoryKey, history.encode());
    } catch (_) {
      return;
    }
  }
}

final isToolLockedProvider = StateProvider<bool>((ref) => false);

final activeDiagramShapeProvider = StateProvider<DiagramShapeDefinition>(
  (ref) => DiagramShapeCatalog.resolve('rectangle'),
);

final activeChartTypeProvider = StateProvider<ChartType>(
  (ref) => ChartType.line,
);

/// Active Drawing Paper preset selected from the right-side tool panel
/// and used when placing a new paper or opening Paper Studio.
final activeDrawingPaperPresetProvider = StateProvider<PaperPresetSpec>(
  (ref) => PaperPresetSpec.presets.first,
);

/// When enabled, finishing a freehand brush stroke automatically snaps
/// recognizable straight lines, ovals/circles, and boxes into editable shapes.
final drawAutoSnapShapeProvider = StateProvider<bool>((ref) => false);

/// Active default style values configured from the right-side Tool & Style
/// panel when no object is selected, applied to newly created shapes, arrows,
/// text blocks, and sticky notes.
@immutable
class CanvasToolDefaults {
  final Color? fillColor;
  final Color? strokeColor;
  final double strokeWidth;
  final StrokeStyle strokeStyle;
  final bool patternFill;
  final double cornerRadius;
  final bool hasShadow;
  final double opacity;
  final ConnectorRouting? edgeRouting;
  final LineMarker startMarker;
  final LineMarker endMarker;
  final String fontFamily;
  final double fontSize;
  final TextAlign textAlign;
  final Color? stickyBackground;

  const CanvasToolDefaults({
    this.fillColor,
    this.strokeColor,
    this.strokeWidth = 2.0,
    this.strokeStyle = StrokeStyle.solid,
    this.patternFill = false,
    this.cornerRadius = 8.0,
    this.hasShadow = false,
    this.opacity = 1.0,
    this.edgeRouting,
    this.startMarker = LineMarker.none,
    this.endMarker = LineMarker.arrow,
    this.fontFamily = 'Inter',
    this.fontSize = 16.0,
    this.textAlign = TextAlign.left,
    this.stickyBackground,
  });

  static const Object _unset = Object();

  CanvasToolDefaults copyWith({
    Object? fillColor = _unset,
    Object? strokeColor = _unset,
    double? strokeWidth,
    StrokeStyle? strokeStyle,
    bool? patternFill,
    double? cornerRadius,
    bool? hasShadow,
    double? opacity,
    Object? edgeRouting = _unset,
    LineMarker? startMarker,
    LineMarker? endMarker,
    String? fontFamily,
    double? fontSize,
    TextAlign? textAlign,
    Object? stickyBackground = _unset,
  }) {
    return CanvasToolDefaults(
      fillColor: identical(fillColor, _unset)
          ? this.fillColor
          : fillColor as Color?,
      strokeColor: identical(strokeColor, _unset)
          ? this.strokeColor
          : strokeColor as Color?,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      strokeStyle: strokeStyle ?? this.strokeStyle,
      patternFill: patternFill ?? this.patternFill,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      hasShadow: hasShadow ?? this.hasShadow,
      opacity: opacity ?? this.opacity,
      edgeRouting: identical(edgeRouting, _unset)
          ? this.edgeRouting
          : edgeRouting as ConnectorRouting?,
      startMarker: startMarker ?? this.startMarker,
      endMarker: endMarker ?? this.endMarker,
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
      textAlign: textAlign ?? this.textAlign,
      stickyBackground: identical(stickyBackground, _unset)
          ? this.stickyBackground
          : stickyBackground as Color?,
    );
  }
}

final canvasToolDefaultsProvider = StateProvider<CanvasToolDefaults>(
  (ref) => const CanvasToolDefaults(),
);
