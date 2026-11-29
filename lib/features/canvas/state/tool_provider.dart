import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/domain/models/drawing_payload.dart';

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
  tableGrid,
  todoList,
  annotate,
  drawingPaper,
  document,
  embed,
  mindMap,
}

class BrushConfig {
  final BrushType brushType;
  final EraserMode eraserMode;
  final Color color;
  final double strokeWidth;
  final double opacity;
  final bool smoothCurves;

  const BrushConfig({
    this.brushType = BrushType.ink,
    this.eraserMode = EraserMode.stroke,
    this.color = const Color(0xFFF97316),
    this.strokeWidth = 3.0,
    this.opacity = 1.0,
    this.smoothCurves = true,
  });

  BrushConfig copyWith({
    BrushType? brushType,
    EraserMode? eraserMode,
    Color? color,
    double? strokeWidth,
    double? opacity,
    bool? smoothCurves,
  }) {
    return BrushConfig(
      brushType: brushType ?? this.brushType,
      eraserMode: eraserMode ?? this.eraserMode,
      color: color ?? this.color,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      opacity: opacity ?? this.opacity,
      smoothCurves: smoothCurves ?? this.smoothCurves,
    );
  }
}

final activeBrushConfigProvider =
    StateNotifierProvider<ActiveBrushConfigNotifier, BrushConfig>((ref) {
      return ActiveBrushConfigNotifier();
    });

class ActiveBrushConfigNotifier extends StateNotifier<BrushConfig> {
  ActiveBrushConfigNotifier() : super(const BrushConfig());

  void setBrushType(BrushType type) => state = state.copyWith(brushType: type);
  void setEraserMode(EraserMode mode) =>
      state = state.copyWith(eraserMode: mode);
  void setColor(Color color) => state = state.copyWith(color: color);
  void setStrokeWidth(double width) =>
      state = state.copyWith(strokeWidth: width);
  void setOpacity(double opacity) => state = state.copyWith(opacity: opacity);
  void setSmoothCurves(bool smooth) =>
      state = state.copyWith(smoothCurves: smooth);
}

final activeToolProvider =
    StateNotifierProvider<ActiveToolNotifier, CanvasTool>((ref) {
      return ActiveToolNotifier();
    });

class ActiveToolNotifier extends StateNotifier<CanvasTool> {
  ActiveToolNotifier() : super(CanvasTool.select);

  void setTool(CanvasTool tool) {
    state = tool;
  }
}
