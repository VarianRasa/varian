import 'dart:math' as math;
import 'dart:ui';

import 'package:varian/domain/models/connector_edge.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart' as canvas_model;
import 'package:varian/features/canvas/domain/canvas_precision.dart';
import 'package:varian/features/canvas/utils/connector_router.dart';

/// Canvas region source selected in Export Center.
enum ExportTarget { currentCanvas, selection, selectedFrame }

/// Ready-to-use export page / frame size templates.
enum ExportSizeTemplate {
  fitContent('Fit content', null),
  currentViewport('Current view', null),
  a4Portrait('A4 Portrait (210 × 297 mm)', Size(794, 1123)),
  a4Landscape('A4 Landscape (297 × 210 mm)', Size(1123, 794)),
  a3Landscape('A3 Landscape (420 × 297 mm)', Size(1587, 1123)),
  letterPortrait('US Letter (8.5 × 11 in)', Size(816, 1056)),
  hd1080p('1080p Slide (16:9)', Size(1920, 1080)),
  uhd4k('4K Presentation (16:9)', Size(3840, 2160)),
  square1080('Square Post (1:1)', Size(1080, 1080)),
  socialPortrait('Social Portrait (4:5)', Size(1080, 1350)),
  story('Vertical Story (9:16)', Size(1080, 1920)),
  custom('Custom size', null);

  final String label;
  final Size? fixedSize;

  const ExportSizeTemplate(this.label, this.fixedSize);
}

/// Anchor presets for positioning the export crop window on the canvas.
enum ExportPositionTemplate {
  centerOnContent('Center on content'),
  currentViewportCenter('Current view center'),
  canvasOrigin('Canvas origin (0, 0)'),
  topLeftContent('Align to content top-left'),
  selectedTarget('Align to target bounds'),
  custom('Custom position');

  final String label;

  const ExportPositionTemplate(this.label);
}

/// Full print-style configuration for canvas exports across all formats.
class CanvasExportOptions {
  final ExportTarget target;
  final ExportSizeTemplate sizeTemplate;
  final ExportPositionTemplate positionTemplate;
  final Rect region;
  final double padding;
  final double scale;
  final bool includeBackground;
  final bool includeGrid;
  final bool includeGuides;
  final bool includeRulers;
  final bool includeDimensions;
  final bool includeFrameGuides;

  const CanvasExportOptions({
    this.target = ExportTarget.currentCanvas,
    this.sizeTemplate = ExportSizeTemplate.fitContent,
    this.positionTemplate = ExportPositionTemplate.centerOnContent,
    this.region = const Rect.fromLTWH(0, 0, 800, 600),
    this.padding = 40.0,
    this.scale = 1.0,
    this.includeBackground = true,
    this.includeGrid = true,
    this.includeGuides = true,
    this.includeRulers = false,
    this.includeDimensions = false,
    this.includeFrameGuides = false,
  });

  Size get outputPixelSize => Size(
    math.max(1.0, (region.width * scale).roundToDouble()),
    math.max(1.0, (region.height * scale).roundToDouble()),
  );

  CanvasExportOptions copyWith({
    ExportTarget? target,
    ExportSizeTemplate? sizeTemplate,
    ExportPositionTemplate? positionTemplate,
    Rect? region,
    double? padding,
    double? scale,
    bool? includeBackground,
    bool? includeGrid,
    bool? includeGuides,
    bool? includeRulers,
    bool? includeDimensions,
    bool? includeFrameGuides,
  }) => CanvasExportOptions(
    target: target ?? this.target,
    sizeTemplate: sizeTemplate ?? this.sizeTemplate,
    positionTemplate: positionTemplate ?? this.positionTemplate,
    region: region ?? this.region,
    padding: padding ?? this.padding,
    scale: scale ?? this.scale,
    includeBackground: includeBackground ?? this.includeBackground,
    includeGrid: includeGrid ?? this.includeGrid,
    includeGuides: includeGuides ?? this.includeGuides,
    includeRulers: includeRulers ?? this.includeRulers,
    includeDimensions: includeDimensions ?? this.includeDimensions,
    includeFrameGuides: includeFrameGuides ?? this.includeFrameGuides,
  );

  Map<String, dynamic> toMetadataJson({CanvasPrecisionState? precision}) => {
    'target': target.name,
    'sizeTemplate': sizeTemplate.name,
    'positionTemplate': positionTemplate.name,
    'region': {
      'x': double.parse(region.left.toStringAsFixed(2)),
      'y': double.parse(region.top.toStringAsFixed(2)),
      'width': double.parse(region.width.toStringAsFixed(2)),
      'height': double.parse(region.height.toStringAsFixed(2)),
    },
    'padding': padding,
    'scale': scale,
    'features': {
      'background': includeBackground,
      'grid': includeGrid,
      if (includeGrid && precision != null)
        'gridPreset': precision.gridPreset.name,
      if (includeGrid && precision != null)
        'gridSpacing': precision.gridSpacing,
      'guides': includeGuides,
      'rulers': includeRulers,
      'dimensions': includeDimensions,
      'frameGuides': includeFrameGuides,
    },
  };
}

/// Geometry and document filtering helpers for custom region exports.
class CanvasExportGeometry {
  CanvasExportGeometry._();

  static const double minRegionDimension = 32.0;
  static const double maxRegionDimension = 16384.0;

  /// Computes bounding rectangle covering all visible [nodes] and [edges].
  static Rect computeContentBounds(
    List<CanvasNode> nodes, [
    List<CanvasEdge> edges = const [],
  ]) {
    final visibleNodes = nodes.where((node) => node.visible).toList();
    final nodeMap = {for (final node in visibleNodes) node.id: node};
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = -double.infinity;
    var maxY = -double.infinity;

    void include(Offset point) {
      if (!point.dx.isFinite || !point.dy.isFinite) return;
      minX = math.min(minX, point.dx);
      minY = math.min(minY, point.dy);
      maxX = math.max(maxX, point.dx);
      maxY = math.max(maxY, point.dy);
    }

    for (final node in visibleNodes) {
      include(Offset(node.x, node.y));
      include(Offset(node.x + node.width, node.y + node.height));
    }
    for (final edge in edges) {
      for (final point in ConnectorRouter.routePointsForEdge(edge, nodeMap)) {
        include(point);
      }
    }

    if (!minX.isFinite || !minY.isFinite || !maxX.isFinite || !maxY.isFinite) {
      return const Rect.fromLTWH(0, 0, 800, 600);
    }
    final width = math.max(minRegionDimension, maxX - minX);
    final height = math.max(minRegionDimension, maxY - minY);
    return Rect.fromLTWH(minX, minY, width, height);
  }

  /// Computes visible canvas world bounds from [viewport] and screen [viewportSize].
  static Rect computeViewportWorldBounds(
    canvas_model.Viewport viewport,
    Size viewportSize,
  ) {
    final zoom = viewport.zoom <= 0 || !viewport.zoom.isFinite
        ? 1.0
        : viewport.zoom;
    final w = (viewportSize.width <= 0 ? 1280.0 : viewportSize.width) / zoom;
    final h = (viewportSize.height <= 0 ? 720.0 : viewportSize.height) / zoom;
    final left = -viewport.x / zoom;
    final top = -viewport.y / zoom;
    return Rect.fromLTWH(
      left,
      top,
      w.clamp(minRegionDimension, maxRegionDimension),
      h.clamp(minRegionDimension, maxRegionDimension),
    );
  }

  /// Resolves region from selected templates, target bounds, and current region.
  static Rect resolveRegion({
    required ExportSizeTemplate sizeTemplate,
    required ExportPositionTemplate positionTemplate,
    required Rect targetBounds,
    required Rect currentRegion,
    Rect? viewportBounds,
    double padding = 40.0,
  }) {
    final safePadding = padding.clamp(0.0, 400.0);
    final paddedTarget = Rect.fromLTWH(
      targetBounds.left - safePadding,
      targetBounds.top - safePadding,
      math.max(minRegionDimension, targetBounds.width + safePadding * 2),
      math.max(minRegionDimension, targetBounds.height + safePadding * 2),
    );
    final vp = viewportBounds ?? paddedTarget;

    if (sizeTemplate == ExportSizeTemplate.fitContent &&
        positionTemplate == ExportPositionTemplate.selectedTarget) {
      return sanitizeRect(paddedTarget);
    }
    if (sizeTemplate == ExportSizeTemplate.currentViewport &&
        positionTemplate == ExportPositionTemplate.currentViewportCenter) {
      return sanitizeRect(vp);
    }

    final size = switch (sizeTemplate) {
      ExportSizeTemplate.fitContent => paddedTarget.size,
      ExportSizeTemplate.currentViewport => vp.size,
      ExportSizeTemplate.custom => currentRegion.size,
      _ => sizeTemplate.fixedSize ?? currentRegion.size,
    };

    final safeSize = Size(
      size.width.clamp(minRegionDimension, maxRegionDimension),
      size.height.clamp(minRegionDimension, maxRegionDimension),
    );

    final topLeft = switch (positionTemplate) {
      ExportPositionTemplate.centerOnContent => Offset(
        targetBounds.center.dx - safeSize.width / 2,
        targetBounds.center.dy - safeSize.height / 2,
      ),
      ExportPositionTemplate.currentViewportCenter => Offset(
        vp.center.dx - safeSize.width / 2,
        vp.center.dy - safeSize.height / 2,
      ),
      ExportPositionTemplate.canvasOrigin => Offset.zero,
      ExportPositionTemplate.topLeftContent => paddedTarget.topLeft,
      ExportPositionTemplate.selectedTarget => Offset(
        targetBounds.center.dx - safeSize.width / 2,
        targetBounds.center.dy - safeSize.height / 2,
      ),
      ExportPositionTemplate.custom => currentRegion.topLeft,
    };

    return sanitizeRect(topLeft & safeSize);
  }

  static Rect sanitizeRect(Rect rect) {
    final left = rect.left.isFinite ? rect.left : 0.0;
    final top = rect.top.isFinite ? rect.top : 0.0;
    final width = (rect.width.isFinite ? rect.width : 800.0).clamp(
      minRegionDimension,
      maxRegionDimension,
    );
    final height = (rect.height.isFinite ? rect.height : 600.0).clamp(
      minRegionDimension,
      maxRegionDimension,
    );
    return Rect.fromLTWH(left, top, width, height);
  }

  /// Filters [document] nodes and edges intersecting [region].
  static CanvasDocument filterDocumentToRegion(
    CanvasDocument document,
    Rect region, {
    bool includeMermaidSources = false,
  }) {
    final nodes = document.nodes.where((node) {
      if (!node.visible) return false;
      return node.bounds.overlaps(region);
    }).toList();

    List<CanvasNode> finalNodes = nodes;
    if (includeMermaidSources) {
      final ids = finalNodes.map((n) => n.id).toSet();
      final extraIds = <String>{};
      for (final node in document.nodes) {
        if (node.type != NodeType.mermaid || node.payload is! MermaidPayload) {
          continue;
        }
        final payload = node.payload as MermaidPayload;
        if (ids.contains(node.id) || payload.nativeNodeIds.any(ids.contains)) {
          extraIds.add(node.id);
        }
      }
      if (extraIds.isNotEmpty) {
        finalNodes = [
          ...finalNodes,
          ...document.nodes.where(
            (n) => extraIds.contains(n.id) && !ids.contains(n.id),
          ),
        ];
      }
    }

    final includedIds = finalNodes.map((n) => n.id).toSet();
    final filteredEdges = document.edges
        .where((edge) {
          final hasSource =
              edge.sourceNodeId != null &&
              includedIds.contains(edge.sourceNodeId);
          final hasTarget =
              edge.targetNodeId != null &&
              includedIds.contains(edge.targetNodeId);
          if (edge.sourceNodeId != null || edge.targetNodeId != null) {
            return hasSource || hasTarget;
          }
          return true;
        })
        .toList(growable: false);

    return document.copyWith(nodes: finalNodes, edges: filteredEdges);
  }
}
