import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/vector_path_payload.dart';
import '../../diagrams/domain/diagram_shape_catalog.dart';
import 'vector_path_editing.dart';

/// Figma-style Shape-to-Vector flattening and multi-shape Boolean Operations
/// (Union, Subtract, Intersect, Exclude) supporting both closed [ShapePayload]
/// nodes (Rectangle, Ellipse, Diamond, Parallelogram, Cylinder, Polygon, Star,
/// Diagram Shapes) and [VectorPathPayload] nodes.
class ShapeBooleanEngine {
  const ShapeBooleanEngine._();

  static const int _maxTotalPoints = 4096;

  /// Returns true when [node] can participate in Boolean operations or
  /// shape-to-vector flattening. Lines and open arrows are excluded.
  static bool supportsBooleanNode(CanvasNode node) {
    if (node.locked) return false;
    if (node.type == NodeType.vectorPath && node.payload is VectorPathPayload) {
      return (node.payload as VectorPathPayload).allSubpaths.any(
        (c) => c.length >= 2,
      );
    }
    if (node.payload is! ShapePayload) return false;
    return switch (node.type) {
      NodeType.rectangle ||
      NodeType.ellipse ||
      NodeType.diamond ||
      NodeType.parallelogram ||
      NodeType.cylinder => true,
      _ => false,
    };
  }

  /// Builds an accurate world-space [ui.Path] for [node], applying node
  /// position, dimensions, shape geometry (corner radius, arc/donut, polygon,
  /// star, skew, diagram catalog), and rotation around the node center.
  static ui.Path buildWorldPath(CanvasNode node) {
    final localPath = _buildLocalPath(node);
    final matrix = Matrix4.identity();
    if (node.rotation.abs() > 1e-6) {
      final cx = node.x + node.width / 2;
      final cy = node.y + node.height / 2;
      matrix
        ..translateByDouble(cx, cy, 0.0, 1.0)
        ..rotateZ(node.rotation)
        ..translateByDouble(-node.width / 2, -node.height / 2, 0.0, 1.0);
    } else {
      matrix.translateByDouble(node.x, node.y, 0.0, 1.0);
    }
    return localPath.transform(Float64List.fromList(matrix.storage));
  }

  static ui.Path _buildLocalPath(CanvasNode node) {
    final w = math.max(1.0, node.width);
    final h = math.max(1.0, node.height);
    final rect = Rect.fromLTWH(0, 0, w, h);

    if (node.type == NodeType.vectorPath && node.payload is VectorPathPayload) {
      return (node.payload as VectorPathPayload).toPath(
        closeOpenSubpaths: true,
      );
    }

    final payload = node.payload is ShapePayload
        ? node.payload as ShapePayload
        : ShapePayload();

    if (node.type == NodeType.rectangle &&
        payload.diagramShapeId != null &&
        payload.diagramShapeId!.isNotEmpty) {
      final id = payload.diagramShapeId!;
      if (id == 'polygon' || id.startsWith('polygon')) {
        return _regularPolygonPath(
          w,
          h,
          sides: payload.polygonSides.clamp(3, 24),
        );
      }
      if (id.startsWith('star')) {
        return _starPath(
          w,
          h,
          points: payload.polygonSides.clamp(3, 24),
          innerRatio: payload.starInnerRadiusRatio.clamp(0.15, 0.9),
        );
      }
      final def = DiagramShapeCatalog.byId(id);
      if (def != null) {
        return def.buildPath(Size(w, h), cornerRadius: payload.cornerRadius);
      }
    }

    switch (node.type) {
      case NodeType.rectangle:
        final maxR = math.min(w, h) / 2;
        if (payload.independentCorners) {
          final rrect = RRect.fromLTRBAndCorners(
            0,
            0,
            w,
            h,
            topLeft: Radius.circular(payload.topLeftRadius.clamp(0.0, maxR)),
            topRight: Radius.circular(payload.topRightRadius.clamp(0.0, maxR)),
            bottomRight: Radius.circular(
              payload.bottomRightRadius.clamp(0.0, maxR),
            ),
            bottomLeft: Radius.circular(
              payload.bottomLeftRadius.clamp(0.0, maxR),
            ),
          );
          return ui.Path()..addRRect(rrect);
        }
        final r = payload.cornerRadius.clamp(0.0, maxR);
        return ui.Path()
          ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));

      case NodeType.ellipse:
        final sweep = payload.sweepAngle.clamp(0.1, 360.0);
        final innerRatio = payload.innerRadiusRatio.clamp(0.0, 0.98);
        if (sweep >= 359.9 && innerRatio <= 0.005) {
          return ui.Path()..addOval(rect);
        }
        final startRad = payload.startAngle * math.pi / 180.0;
        final sweepRad = sweep * math.pi / 180.0;
        final outerPath = ui.Path();
        if (sweep >= 359.9) {
          outerPath.addOval(rect);
        } else {
          outerPath
            ..moveTo(w / 2, h / 2)
            ..arcTo(rect, startRad, sweepRad, false)
            ..close();
        }
        if (innerRatio > 0.005) {
          final innerRect = Rect.fromCenter(
            center: Offset(w / 2, h / 2),
            width: w * innerRatio,
            height: h * innerRatio,
          );
          final innerPath = ui.Path()..addOval(innerRect);
          return ui.Path.combine(
            ui.PathOperation.difference,
            outerPath,
            innerPath,
          );
        }
        return outerPath;

      case NodeType.diamond:
        return ui.Path()
          ..moveTo(w / 2, 0)
          ..lineTo(w, h / 2)
          ..lineTo(w / 2, h)
          ..lineTo(0, h / 2)
          ..close();

      case NodeType.parallelogram:
        final skew = (w * payload.skewRatio.clamp(-0.45, 0.45));
        final topLeft = math.max(0.0, skew);
        final topRight = math.min(w, w + skew);
        final botRight = math.min(w, w - skew);
        final botLeft = math.max(0.0, -skew);
        return ui.Path()
          ..moveTo(topLeft, 0)
          ..lineTo(topRight, 0)
          ..lineTo(botRight, h)
          ..lineTo(botLeft, h)
          ..close();

      case NodeType.cylinder:
        final capH = (h * payload.cylinderCapRatio.clamp(0.1, 0.45));
        final topOval = Rect.fromLTWH(0, 0, w, capH);
        final botOval = Rect.fromLTWH(0, h - capH, w, capH);
        return ui.Path()
          ..arcTo(topOval, math.pi, math.pi, false)
          ..lineTo(w, h - capH / 2)
          ..arcTo(botOval, 0, math.pi, false)
          ..lineTo(0, capH / 2)
          ..close();

      default:
        return ui.Path()..addRect(rect);
    }
  }

  static ui.Path _regularPolygonPath(double w, double h, {required int sides}) {
    final cx = w / 2;
    final cy = h / 2;
    final rx = w / 2;
    final ry = h / 2;
    final path = ui.Path();
    for (var i = 0; i < sides; i++) {
      final angle = -math.pi / 2 + (2 * math.pi * i / sides);
      final x = cx + rx * math.cos(angle);
      final y = cy + ry * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  static ui.Path _starPath(
    double w,
    double h, {
    required int points,
    required double innerRatio,
  }) {
    final cx = w / 2;
    final cy = h / 2;
    final rx = w / 2;
    final ry = h / 2;
    final total = points * 2;
    final path = ui.Path();
    for (var i = 0; i < total; i++) {
      final angle = -math.pi / 2 + (math.pi * i / points);
      final rScale = i.isEven ? 1.0 : innerRatio;
      final x = cx + rx * rScale * math.cos(angle);
      final y = cy + ry * rScale * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  /// Flattens any supported shape (or vector) into an editable
  /// [NodeType.vectorPath] node normalized to its tight world bounding box.
  static CanvasNode? flattenToVectorNode(
    CanvasNode node, {
    String? newId,
    double sampleSpacing = 6.0,
  }) {
    if (!supportsBooleanNode(node)) return null;
    final worldPath = buildWorldPath(node);
    return _pathToVectorNode(
      worldPath,
      styleSource: node,
      newId: newId ?? const Uuid().v4(),
      name: node.name ?? 'Vector',
      sampleSpacing: sampleSpacing,
    );
  }

  /// Combines 2 or more supported shape/vector nodes using Figma Boolean
  /// semantics:
  /// - Nodes are ordered by `zIndex` ascending so the bottom-most node is the
  ///   base operand (matching Figma Subtract where upper shapes cut out of the
  ///   bottom-most base shape).
  /// - Fill/stroke styling is inherited from the top-most node (or the base
  ///   node for `difference`, matching Figma's visual expectation).
  static CanvasNode? booleanCombineNodes(
    List<CanvasNode> nodes,
    VectorBooleanOperation operation, {
    String? newId,
    double sampleSpacing = 6.0,
  }) {
    if (nodes.length < 2) return null;
    if (!nodes.every(supportsBooleanNode)) return null;

    final ordered = List<CanvasNode>.from(nodes)
      ..sort((a, b) {
        final z = a.zIndex.compareTo(b.zIndex);
        return z != 0 ? z : a.id.compareTo(b.id);
      });

    final pathOp = switch (operation) {
      VectorBooleanOperation.union => ui.PathOperation.union,
      VectorBooleanOperation.intersect => ui.PathOperation.intersect,
      VectorBooleanOperation.difference => ui.PathOperation.difference,
      VectorBooleanOperation.xor => ui.PathOperation.xor,
    };

    ui.Path combined = buildWorldPath(ordered.first);
    for (var i = 1; i < ordered.length; i++) {
      final nextPath = buildWorldPath(ordered[i]);
      combined = ui.Path.combine(pathOp, combined, nextPath);
    }

    final styleSource = operation == VectorBooleanOperation.difference
        ? ordered.first
        : ordered.last;
    final opLabel = switch (operation) {
      VectorBooleanOperation.union => 'Union',
      VectorBooleanOperation.intersect => 'Intersect',
      VectorBooleanOperation.difference => 'Subtract',
      VectorBooleanOperation.xor => 'Exclude',
    };

    final sharedParents = ordered.map((n) => n.parentId).toSet();
    final sharedParentId = sharedParents.length == 1
        ? sharedParents.first
        : null;
    final sharedPages = ordered.map((n) => n.pageId).toSet();
    final sharedPageId = sharedPages.length == 1 ? sharedPages.first : null;
    final maxZ = ordered.map((n) => n.zIndex).reduce(math.max);

    return _pathToVectorNode(
      combined,
      styleSource: styleSource,
      newId: newId ?? const Uuid().v4(),
      name: opLabel,
      parentId: sharedParentId,
      pageId: sharedPageId,
      zIndex: maxZ,
      sampleSpacing: sampleSpacing,
    );
  }

  static CanvasNode? _pathToVectorNode(
    ui.Path worldPath, {
    required CanvasNode styleSource,
    required String newId,
    required String name,
    String? parentId,
    String? pageId,
    int? zIndex,
    double sampleSpacing = 6.0,
  }) {
    final bounds = worldPath.getBounds();
    if (!bounds.isFinite || bounds.width < 0.5 || bounds.height < 0.5) {
      return null;
    }

    final localOrigin = bounds.topLeft;
    final contours = _sampleContours(
      worldPath,
      origin: localOrigin,
      sampleSpacing: sampleSpacing,
    );
    if (contours.isEmpty) return null;

    final payload = _vectorPayloadFromSource(styleSource, contours: contours);

    return CanvasNode(
      id: newId,
      type: NodeType.vectorPath,
      name: name,
      x: bounds.left,
      y: bounds.top,
      width: math.max(1.0, bounds.width),
      height: math.max(1.0, bounds.height),
      rotation: 0.0,
      opacity: styleSource.opacity,
      zIndex: zIndex ?? styleSource.zIndex,
      parentId: parentId ?? styleSource.parentId,
      pageId: pageId ?? styleSource.pageId,
      payload: payload,
    );
  }

  static List<List<BezierPoint>> _sampleContours(
    ui.Path path, {
    required Offset origin,
    required double sampleSpacing,
  }) {
    final spacing = sampleSpacing.clamp(2.0, 40.0);
    final contours = <List<BezierPoint>>[];
    var totalPoints = 0;

    for (final metric in path.computeMetrics(forceClosed: true)) {
      if (totalPoints >= _maxTotalPoints) break;
      final length = metric.length;
      if (!length.isFinite || length <= 0.5) continue;

      final remaining = _maxTotalPoints - totalPoints;
      if (remaining < 3) break;

      final rawCount = (length / spacing).ceil().clamp(
        4,
        math.min(256, remaining),
      );
      final sampled = <Offset>[];
      for (var i = 0; i < rawCount; i++) {
        final d = (i / rawCount) * length;
        final tangent = metric.getTangentForOffset(d);
        if (tangent == null) continue;
        final pt = tangent.position - origin;
        if (sampled.isEmpty || (sampled.last - pt).distance > 0.4) {
          sampled.add(pt);
        }
      }
      if (sampled.length < 3) continue;

      // Remove near-collinear intermediate vertices so rectangles/diamonds stay crisp.
      final simplified = _pruneCollinear(sampled);
      if (simplified.length < 3) continue;

      totalPoints += simplified.length;
      contours.add([
        for (final pt in simplified)
          BezierPoint(point: pt, type: PointType.corner),
      ]);
    }

    return contours;
  }

  static List<Offset> _pruneCollinear(List<Offset> points) {
    if (points.length <= 4) return points;
    final out = <Offset>[];
    final n = points.length;
    for (var i = 0; i < n; i++) {
      final prev = points[(i - 1 + n) % n];
      final curr = points[i];
      final next = points[(i + 1) % n];
      final v1 = curr - prev;
      final v2 = next - curr;
      final len1 = v1.distance;
      final len2 = v2.distance;
      if (len1 < 1e-4 || len2 < 1e-4) continue;
      final cross = (v1.dx * v2.dy - v1.dy * v2.dx).abs() / (len1 * len2);
      if (cross > 0.015) {
        out.add(curr);
      }
    }
    return out.length >= 3 ? out : points;
  }

  static VectorPathPayload _vectorPayloadFromSource(
    CanvasNode source, {
    required List<List<BezierPoint>> contours,
  }) {
    final closedFlags = List<bool>.filled(contours.length, true);
    final p = source.payload;
    if (p is VectorPathPayload) {
      return p.copyWith(
        points: contours.first,
        isClosed: true,
        subpaths: contours.length > 1 ? contours : const [],
        subpathClosed: contours.length > 1 ? closedFlags : const [],
        fillRule: contours.length > 1 ? VectorFillRule.evenOdd : p.fillRule,
      );
    }
    if (p is ShapePayload) {
      final isGrad =
          p.fillType == FillType.linearGradient ||
          p.fillType == FillType.radialGradient ||
          p.fillType == FillType.angularGradient;
      return VectorPathPayload(
        points: contours.first,
        isClosed: true,
        subpaths: contours.length > 1 ? contours : const [],
        subpathClosed: contours.length > 1 ? closedFlags : const [],
        fillRule: contours.length > 1
            ? VectorFillRule.evenOdd
            : VectorFillRule.nonZero,
        fill: p.fill.withValues(
          alpha: (p.fill.a * p.fillOpacity).clamp(0.0, 1.0),
        ),
        stroke: p.stroke,
        strokeWidth: p.strokeWidth,
        strokeAlign: p.strokeAlign,
        isGradientFill: isGrad,
        gradientType: p.fillType,
        gradientAngle: p.fillGradientAngle,
        gradientEndColor: p.fillGradientEnd ?? const Color(0xFF1E1B4B),
        fillImageAssetId: p.fillImageAssetId,
        fillImageArtifactReference: p.fillImageArtifactReference,
        fillImageStoragePath: p.fillImageStoragePath,
        fillImageLocalPath: p.fillImageLocalPath,
        fillImageUrl: p.fillImageUrl,
        fillImageFit: p.fillImageFit,
        fillImageOpacity: p.fillImageOpacity,
        stackiStyle: p.stackiStyle,
      );
    }
    return VectorPathPayload(
      points: contours.first,
      isClosed: true,
      subpaths: contours.length > 1 ? contours : const [],
      subpathClosed: contours.length > 1 ? closedFlags : const [],
      fillRule: contours.length > 1
          ? VectorFillRule.evenOdd
          : VectorFillRule.nonZero,
      fill: const Color(0xFF6366F1),
      stroke: const Color(0xFF0F172A),
      strokeWidth: 1.5,
      stackiStyle: p.stackiStyle,
    );
  }
}
