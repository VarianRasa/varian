import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/models/drawing_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../state/document_nodes_provider.dart';
import '../state/selection_provider.dart';
import '../state/tool_provider.dart';
import '../state/viewport_provider.dart';

enum TldrawFillStyle { none, semi, solid, pattern }

enum TldrawSizePreset { s, m, l, xl }

enum TldrawFontPreset { draw, sans, serif, mono }

extension TldrawSizePresetMeta on TldrawSizePreset {
  String get label => switch (this) {
    TldrawSizePreset.s => 'S',
    TldrawSizePreset.m => 'M',
    TldrawSizePreset.l => 'L',
    TldrawSizePreset.xl => 'XL',
  };

  double get strokeWidth => switch (this) {
    TldrawSizePreset.s => 1.6,
    TldrawSizePreset.m => 2.6,
    TldrawSizePreset.l => 3.8,
    TldrawSizePreset.xl => 5.5,
  };

  double get fontSize => switch (this) {
    TldrawSizePreset.s => 14.0,
    TldrawSizePreset.m => 18.0,
    TldrawSizePreset.l => 24.0,
    TldrawSizePreset.xl => 32.0,
  };
}

extension TldrawFontPresetMeta on TldrawFontPreset {
  String get label => switch (this) {
    TldrawFontPreset.draw => 'Draw',
    TldrawFontPreset.sans => 'Sans',
    TldrawFontPreset.serif => 'Serif',
    TldrawFontPreset.mono => 'Mono',
  };

  String get fontFamily => switch (this) {
    TldrawFontPreset.draw => 'Caveat',
    TldrawFontPreset.sans => 'Inter',
    TldrawFontPreset.serif => 'Playfair Display',
    TldrawFontPreset.mono => 'Fira Code',
  };
}

extension TldrawFillStyleMeta on TldrawFillStyle {
  String get label => switch (this) {
    TldrawFillStyle.none => 'None',
    TldrawFillStyle.semi => 'Semi',
    TldrawFillStyle.solid => 'Solid',
    TldrawFillStyle.pattern => 'Pattern',
  };

  double get fillOpacity => switch (this) {
    TldrawFillStyle.none => 0.0,
    TldrawFillStyle.semi => 0.24,
    TldrawFillStyle.solid => 1.0,
    TldrawFillStyle.pattern => 0.2,
  };

  bool get isPattern => this == TldrawFillStyle.pattern;
}

/// Shared style state mirroring tldraw's `StyleProp` + `setStyleForNextShapes`
/// memory for newly placed and selected shapes.
@immutable
class TldrawStyleState {
  static const List<Color> palette = [
    Color(0xFF1E293B),
    Color(0xFF2563EB),
    Color(0xFF0EA5E9),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFFEF4444),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
  ];

  final Color color;
  final TldrawFillStyle fillStyle;
  final StrokeStyle dashStyle;
  final TldrawSizePreset size;
  final TldrawFontPreset font;
  final TextAlign align;
  final double opacity;

  const TldrawStyleState({
    this.color = const Color(0xFF2563EB),
    this.fillStyle = TldrawFillStyle.semi,
    this.dashStyle = StrokeStyle.draw,
    this.size = TldrawSizePreset.m,
    this.font = TldrawFontPreset.draw,
    this.align = TextAlign.center,
    this.opacity = 1.0,
  });

  TldrawStyleState copyWith({
    Color? color,
    TldrawFillStyle? fillStyle,
    StrokeStyle? dashStyle,
    TldrawSizePreset? size,
    TldrawFontPreset? font,
    TextAlign? align,
    double? opacity,
  }) => TldrawStyleState(
    color: color ?? this.color,
    fillStyle: fillStyle ?? this.fillStyle,
    dashStyle: dashStyle ?? this.dashStyle,
    size: size ?? this.size,
    font: font ?? this.font,
    align: align ?? this.align,
    opacity: opacity != null
        ? opacity.clamp(0.1, 1.0).toDouble()
        : this.opacity,
  );

  Color labelColorForFill({required Color fallbackInk}) {
    if (fillStyle == TldrawFillStyle.solid && color.computeLuminance() < 0.45) {
      return Colors.white;
    }
    return fallbackInk;
  }

  ShapePayload buildShapePayload({
    String? diagramShapeId,
    String label = '',
    double cornerRadius = 4.0,
    double startXRatio = 0.0,
    double startYRatio = 0.0,
    double endXRatio = 1.0,
    double endYRatio = 1.0,
    LineMarker startMarker = LineMarker.none,
    LineMarker endMarker = LineMarker.none,
    Color? labelInk,
  }) => ShapePayload(
    fill: color,
    fillOpacity: fillStyle.fillOpacity,
    patternFill: fillStyle.isPattern,
    stroke: color,
    strokeWidth: size.strokeWidth,
    lastStrokeWidth: size.strokeWidth,
    strokeStyle: dashStyle,
    cornerRadius: cornerRadius,
    label: label,
    labelColor: labelColorForFill(fallbackInk: labelInk ?? color),
    labelFontSize: size.fontSize,
    labelFontFamily: font.fontFamily,
    labelTextAlign: align,
    startXRatio: startXRatio,
    startYRatio: startYRatio,
    endXRatio: endXRatio,
    endYRatio: endYRatio,
    startMarker: startMarker,
    endMarker: endMarker,
    diagramShapeId: diagramShapeId,
  );

  CanvasNode applyToNode(CanvasNode node, {Color? fallbackLabelInk}) {
    final payload = node.payload;
    if (payload is ShapePayload) {
      final updatedPayload = payload.copyWith(
        fill: color,
        fillOpacity: fillStyle.fillOpacity,
        patternFill: fillStyle.isPattern,
        stroke: color,
        strokeWidth: size.strokeWidth,
        lastStrokeWidth: size.strokeWidth,
        strokeStyle: dashStyle,
        labelColor: labelColorForFill(
          fallbackInk: fallbackLabelInk ?? payload.labelColor,
        ),
        labelFontSize: size.fontSize,
        labelFontFamily: font.fontFamily,
        labelTextAlign: align,
      );
      return expandGeoNodeForLabel(
        node.copyWith(opacity: opacity, payload: updatedPayload),
      );
    }
    if (payload is TextPayload) {
      return node.copyWith(
        opacity: opacity,
        payload: payload.copyWith(
          color: color,
          fontSize: size.fontSize,
          fontFamily: font.fontFamily,
          textAlign: align,
        ),
      );
    }
    if (payload is StickyNotePayload) {
      return node.copyWith(
        opacity: opacity,
        payload: payload.copyWith(
          backgroundColor: color.withValues(alpha: 0.22),
          fontSize: size.fontSize,
          fontFamily: font.fontFamily,
          textAlign: align,
        ),
      );
    }
    if (payload is DrawingPayload) {
      return node.copyWith(
        opacity: opacity,
        payload: payload.copyWith(
          strokeColor: color,
          strokeWidth: size.strokeWidth * 1.4,
        ),
      );
    }
    return node.copyWith(opacity: opacity);
  }

  /// Grows Geo [CanvasNode.height] vertically (tldraw `growY` behavior) when
  /// wrapped [ShapePayload.label] overflows the current bounds.
  static CanvasNode expandGeoNodeForLabel(CanvasNode node) {
    if (node.type == NodeType.line ||
        node.type == NodeType.arrow ||
        node.payload is! ShapePayload) {
      return node;
    }
    final payload = node.payload as ShapePayload;
    if (payload.label.isEmpty) return node;
    final maxWidth = math.max(24.0, node.width - 16.0);
    final painter = TextPainter(
      text: TextSpan(
        text: payload.label,
        style: TextStyle(
          fontFamily: payload.labelFontFamily.isEmpty
              ? 'Inter'
              : payload.labelFontFamily,
          fontSize: payload.labelFontSize,
          fontWeight: FontWeight.w500,
        ),
      ),
      textAlign: payload.labelTextAlign,
      textDirection: TextDirection.ltr,
    )..layout(minWidth: maxWidth, maxWidth: maxWidth);
    final requiredHeight = painter.height + 24.0;
    if (requiredHeight > node.height) {
      return node.copyWith(height: requiredHeight.ceilToDouble());
    }
    return node;
  }
}

final tldrawStyleProvider =
    StateNotifierProvider<TldrawStyleNotifier, TldrawStyleState>(
      (ref) => TldrawStyleNotifier(),
    );

class TldrawStyleNotifier extends StateNotifier<TldrawStyleState> {
  TldrawStyleNotifier() : super(const TldrawStyleState());

  void update(TldrawStyleState Function(TldrawStyleState current) updater) {
    state = updater(state);
  }

  void setStateDirect(TldrawStyleState next) {
    state = next;
  }
}

/// Programmatic facade modeled after tldraw's `Editor` API (`tldraw.dev/examples/api`),
/// unifying node mutations, selection, camera, styles, and active tools.
class TldrawEditorApi {
  final Ref _ref;
  final Uuid _uuid = const Uuid();

  TldrawEditorApi(this._ref);

  List<CanvasNode> getCurrentPageShapes() => _ref.read(documentNodesProvider);

  CanvasNode? getShape(String id) =>
      getCurrentPageShapes().where((node) => node.id == id).firstOrNull;

  Set<String> getSelectedShapeIds() => _ref.read(selectionProvider);

  List<CanvasNode> getSelectedShapes() {
    final selected = getSelectedShapeIds();
    return getCurrentPageShapes()
        .where((node) => selected.contains(node.id))
        .toList(growable: false);
  }

  void createShapes(List<CanvasNode> shapes) {
    final notifier = _ref.read(documentNodesProvider.notifier);
    for (final shape in shapes) {
      notifier.addNode(TldrawStyleState.expandGeoNodeForLabel(shape));
    }
  }

  CanvasNode createGeoShape({
    String? id,
    required double x,
    required double y,
    double width = 200.0,
    double height = 200.0,
    String? diagramShapeId,
    String label = '',
    Color? color,
    StrokeStyle? dash,
    TldrawFillStyle? fill,
    TldrawSizePreset? size,
    TldrawFontPreset? font,
  }) {
    final style = _ref
        .read(tldrawStyleProvider)
        .copyWith(
          color: color,
          dashStyle: dash,
          fillStyle: fill,
          size: size,
          font: font,
        );
    final node = TldrawStyleState.expandGeoNodeForLabel(
      CanvasNode(
        id: id ?? _uuid.v4(),
        type: NodeType.rectangle,
        x: x,
        y: y,
        width: width,
        height: height,
        opacity: style.opacity,
        payload: style.buildShapePayload(
          diagramShapeId: diagramShapeId,
          label: label,
        ),
      ),
    );
    _ref.read(documentNodesProvider.notifier).addNode(node);
    return node;
  }

  void updateShape(String id, CanvasNode Function(CanvasNode current) updater) {
    final current = getShape(id);
    if (current == null) return;
    final next = TldrawStyleState.expandGeoNodeForLabel(updater(current));
    _ref.read(documentNodesProvider.notifier).updateNode(next);
  }

  void deleteShapes(List<String> ids) {
    if (ids.isEmpty) return;
    _ref.read(documentNodesProvider.notifier).deleteNodes(ids);
  }

  void rotateShapesBy(List<String> ids, double radians) {
    if (ids.isEmpty) return;
    _ref.read(documentNodesProvider.notifier).rotateNodes(ids, radians);
  }

  void select(String id) => _ref.read(selectionProvider.notifier).select(id);

  void setSelectedShapes(List<String> ids) =>
      _ref.read(selectionProvider.notifier).selectAll(ids);

  void selectAll() {
    final ids = getCurrentPageShapes()
        .where((node) => node.visible && !node.locked)
        .map((node) => node.id)
        .toList(growable: false);
    _ref.read(selectionProvider.notifier).selectAll(ids);
  }

  void selectNone() => _ref.read(selectionProvider.notifier).clear();

  void zoomToFit(Size screenSize) {
    final bounds = [
      for (final node in getCurrentPageShapes())
        if (node.visible) node.bounds,
    ];
    _ref.read(viewportProvider.notifier).zoomToContent(bounds, screenSize);
  }

  void zoomToSelection(Size screenSize) {
    final bounds = [
      for (final node in getSelectedShapes())
        if (node.visible) node.bounds,
    ];
    _ref.read(viewportProvider.notifier).zoomToContent(bounds, screenSize);
  }

  void setStyleForNextShapes(
    TldrawStyleState Function(TldrawStyleState current) updater,
  ) {
    _ref.read(tldrawStyleProvider.notifier).update(updater);
  }

  void setStyleForSelectedShapes(
    TldrawStyleState Function(TldrawStyleState current) updater,
  ) {
    final nextStyle = updater(_ref.read(tldrawStyleProvider));
    final selectedNodes = getSelectedShapes()
        .where((node) => !node.locked)
        .toList(growable: false);
    if (selectedNodes.isEmpty) return;
    final notifier = _ref.read(documentNodesProvider.notifier);
    notifier.updateNodes([
      for (final node in selectedNodes) nextStyle.applyToNode(node),
    ], historyName: 'Update tldraw styles');
  }

  /// Convenience matching tldraw UI StylePanel: updates both currently selected
  /// shapes and next-shape style memory in one step.
  void applyStyle(TldrawStyleState Function(TldrawStyleState current) updater) {
    setStyleForNextShapes(updater);
    setStyleForSelectedShapes(updater);
  }

  void setCurrentTool(CanvasTool tool) =>
      _ref.read(activeToolProvider.notifier).setTool(tool);

  void setToolLocked(bool locked) =>
      _ref.read(isToolLockedProvider.notifier).state = locked;
}

final tldrawEditorApiProvider = Provider<TldrawEditorApi>(
  (ref) => TldrawEditorApi(ref),
);
