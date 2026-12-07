import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';

/// Projective mapping shared by Frame paint, clips, selection and hit testing.
///
/// Node x/y values are already expressed in canvas coordinates. Ancestor
/// transforms therefore alter a point around each ancestor's world-space
/// center without adding the ancestor translation a second time.
class FrameProjection {
  const FrameProjection._();

  static const double _nearPlane = 0.0001;
  static const double _maximumCoordinate = 10000000;

  /// Maps a point in [node]'s local coordinates to canvas/world coordinates.
  static Offset? projectPoint(
    Offset localPoint,
    CanvasNode node,
    List<CanvasNode> ancestors,
    Frame3DTransform transform,
  ) => _projectPoint(localPoint, _nodeMatrix(node, ancestors, transform));

  static bool hasSpatialTransform(
    CanvasNode frame, {
    bool includeRotation = true,
  }) {
    if (frame.type != NodeType.frame || frame.payload is! FramePayload) {
      return false;
    }
    final transform = (frame.payload as FramePayload).transform3d;
    return (includeRotation && frame.rotation != 0) ||
        (transform != null &&
            (transform.rotationX != 0 ||
                transform.rotationY != 0 ||
                transform.perspective != 0));
  }

  static bool hasSpatialAncestors(List<CanvasNode> ancestors) =>
      ancestors.any((ancestor) => hasSpatialTransform(ancestor));

  /// Projects the four corners of a rectangular canvas node through ancestor
  /// transforms without applying the node's own 2D transform twice.
  static List<Offset> projectNodeLocalPolygon(
    CanvasNode node,
    List<CanvasNode> ancestors,
  ) {
    final matrix = hasSpatialAncestors(ancestors)
        ? _multiply(_ancestorMatrix(ancestors), _translation(node.x, node.y))
        : _translation(node.x, node.y);
    return _projectQuad(matrix, node.width, node.height);
  }

  static List<Offset> projectNodePolygon(
    CanvasNode node,
    List<CanvasNode> ancestors,
  ) {
    final transform = node.payload is FramePayload
        ? (node.payload as FramePayload).transform3d ?? const Frame3DTransform()
        : const Frame3DTransform();
    return _projectQuad(
      _nodeMatrix(node, ancestors, transform),
      node.width,
      node.height,
    );
  }

  static List<Offset> _projectQuad(
    _Matrix3 matrix,
    double width,
    double height,
  ) {
    final corners = <Offset>[
      Offset.zero,
      Offset(width, 0),
      Offset(width, height),
      Offset(0, height),
    ];
    final homogeneous = corners
        .map((point) => _transform(matrix, point))
        .toList();
    final clipped = <_HomogeneousPoint>[];
    for (var index = 0; index < homogeneous.length; index++) {
      final current = homogeneous[index];
      final next = homogeneous[(index + 1) % homogeneous.length];
      final currentInside = current.w >= _nearPlane;
      final nextInside = next.w >= _nearPlane;
      if (currentInside) clipped.add(current);
      if (currentInside != nextInside) {
        final amount = (_nearPlane - current.w) / (next.w - current.w);
        clipped.add(
          _HomogeneousPoint(
            current.x + (next.x - current.x) * amount,
            current.y + (next.y - current.y) * amount,
            _nearPlane,
          ),
        );
      }
    }
    if (clipped.length < 3) return const [];
    final projected = <Offset>[];
    for (final point in clipped) {
      final x = point.x / point.w;
      final y = point.y / point.w;
      if (!x.isFinite ||
          !y.isFinite ||
          x.abs() > _maximumCoordinate ||
          y.abs() > _maximumCoordinate) {
        return const [];
      }
      projected.add(Offset(x, y));
    }
    return List<Offset>.unmodifiable(projected);
  }

  static Offset? unprojectThroughAncestors(
    Offset canvasPoint,
    List<CanvasNode> ancestors,
  ) {
    if (ancestors.isEmpty) return canvasPoint;
    final inverse = _inverse(_ancestorMatrix(ancestors));
    if (inverse == null) return null;
    final point = _transform(inverse, canvasPoint);
    if (!point.w.isFinite || point.w < _nearPlane) return null;
    final local = Offset(point.x / point.w, point.y / point.w);
    if (!local.dx.isFinite || !local.dy.isFinite) return null;
    if (local.dx.abs() > _maximumCoordinate ||
        local.dy.abs() > _maximumCoordinate) {
      return null;
    }
    return local;
  }

  /// Projects the Frame boundary, clipping it to a safe positive-W near plane.
  static List<Offset> projectPolygon(
    CanvasNode node,
    List<CanvasNode> ancestors,
    Frame3DTransform transform,
  ) {
    final matrix = _nodeMatrix(node, ancestors, transform);
    final homogeneous = <_HomogeneousPoint>[
      _transform(matrix, Offset.zero),
      _transform(matrix, Offset(node.width, 0)),
      _transform(matrix, Offset(node.width, node.height)),
      _transform(matrix, Offset(0, node.height)),
    ];
    final clipped = <_HomogeneousPoint>[];
    for (var index = 0; index < homogeneous.length; index++) {
      final current = homogeneous[index];
      final next = homogeneous[(index + 1) % homogeneous.length];
      final currentInside = current.w >= _nearPlane;
      final nextInside = next.w >= _nearPlane;
      if (currentInside) clipped.add(current);
      if (currentInside != nextInside) {
        final amount = (_nearPlane - current.w) / (next.w - current.w);
        clipped.add(
          _HomogeneousPoint(
            current.x + (next.x - current.x) * amount,
            current.y + (next.y - current.y) * amount,
            _nearPlane,
          ),
        );
      }
    }
    if (clipped.length < 3) return const [];
    final points = <Offset>[];
    for (final point in clipped) {
      final x = point.x / point.w;
      final y = point.y / point.w;
      if (!x.isFinite || !y.isFinite) return const [];
      if (x.abs() > _maximumCoordinate || y.abs() > _maximumCoordinate) {
        return const [];
      }
      points.add(Offset(x, y));
    }
    return List<Offset>.unmodifiable(points);
  }

  /// Unprojects a canvas/world point into [node]'s local coordinates.
  /// Invalid or near-singular inverse mappings return null.
  static Offset? unprojectPoint(
    Offset canvasPoint,
    CanvasNode node,
    List<CanvasNode> ancestors,
    Frame3DTransform transform,
  ) {
    if (!canvasPoint.dx.isFinite || !canvasPoint.dy.isFinite) return null;
    final inverse = _inverse(_nodeMatrix(node, ancestors, transform));
    if (inverse == null) return null;
    final point = _transform(inverse, canvasPoint);
    if (!point.w.isFinite || point.w < _nearPlane) return null;
    final local = Offset(point.x / point.w, point.y / point.w);
    if (!local.dx.isFinite || !local.dy.isFinite) return null;
    if (local.dx.abs() > _maximumCoordinate ||
        local.dy.abs() > _maximumCoordinate) {
      return null;
    }
    return local;
  }

  /// Returns a conservative rectangle for culling and export extents only.
  static Rect bounds(List<Offset> polygon) {
    if (polygon.isEmpty ||
        polygon.any((point) => !point.dx.isFinite || !point.dy.isFinite)) {
      return Rect.zero;
    }
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    for (final point in polygon) {
      left = math.min(left, point.dx);
      top = math.min(top, point.dy);
      right = math.max(right, point.dx);
      bottom = math.max(bottom, point.dy);
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }

  /// Convex polygon hit-test, independent of the polygon's winding direction.
  static bool containsPoint(List<Offset> polygon, Offset point) {
    if (polygon.length < 3 || !point.dx.isFinite || !point.dy.isFinite) {
      return false;
    }
    var positive = false;
    var negative = false;
    for (var index = 0; index < polygon.length; index++) {
      final a = polygon[index];
      final b = polygon[(index + 1) % polygon.length];
      final cross =
          (b.dx - a.dx) * (point.dy - a.dy) - (b.dy - a.dy) * (point.dx - a.dx);
      if (cross > 1e-7) positive = true;
      if (cross < -1e-7) negative = true;
      if (positive && negative) return false;
    }
    return true;
  }

  /// Canvas-compatible world-space transform for any canvas node.
  static Float64List canvasMatrixForNode(
    CanvasNode node,
    List<CanvasNode> ancestors,
  ) {
    final transform = node.payload is FramePayload
        ? (node.payload as FramePayload).transform3d ?? const Frame3DTransform()
        : const Frame3DTransform();
    return _toCanvasMatrix4(_nodeMatrix(node, ancestors, transform));
  }

  /// Canvas-compatible world-space transform for a Frame and its ancestors.
  static Float64List canvasMatrixForFrame(
    CanvasNode frame,
    List<CanvasNode> ancestors,
    Frame3DTransform transform,
  ) => _toCanvasMatrix4(_nodeMatrix(frame, ancestors, transform));

  /// Canvas-compatible world-space transform for a descendant node.
  static Float64List canvasMatrixForAncestors(List<CanvasNode> ancestors) =>
      _toCanvasMatrix4(_ancestorMatrix(ancestors));

  /// Projects a world-space point through the given ancestor frames.
  static Offset? projectThroughAncestors(
    Offset canvasPoint,
    List<CanvasNode> ancestors,
  ) => _projectPoint(canvasPoint, _ancestorMatrix(ancestors));

  /// Projects an axis-aligned rectangle to a conservative world-space AABB.
  static Rect? projectRectThroughAncestors(
    Rect rect,
    List<CanvasNode> ancestors,
  ) {
    if (!hasSpatialAncestors(ancestors)) return rect;
    final corners = <Offset>[
      rect.topLeft,
      rect.topRight,
      rect.bottomRight,
      rect.bottomLeft,
    ];
    final projected = <Offset>[];
    for (final corner in corners) {
      final point = projectThroughAncestors(corner, ancestors);
      if (point == null) return null;
      projected.add(point);
    }
    return bounds(projected);
  }

  /// Applies the matrix ordering used by `Canvas.transform` to [canvas].
  static void applyMatrix(Canvas canvas, Float64List matrix) =>
      canvas.transform(matrix);

  /// Projected polygon path used by Frame boundary clipping.
  static Path projectedPath(
    CanvasNode node,
    List<CanvasNode> ancestors,
    Frame3DTransform transform,
  ) {
    final polygon = projectPolygon(node, ancestors, transform);
    if (polygon.length < 3) return Path();
    final path = Path()..moveTo(polygon.first.dx, polygon.first.dy);
    for (final point in polygon.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    return path..close();
  }

  /// Parent map helper shared by all geometry consumers.
  static List<CanvasNode> ancestorsFor(
    CanvasNode node,
    Map<String, CanvasNode> nodesById, {
    Map<String, String>? parentIds,
  }) {
    final parents =
        parentIds ??
        {
          for (final entry in nodesById.entries)
            if (entry.value.parentId != null) entry.key: entry.value.parentId!,
        };
    final ancestors = <CanvasNode>[];
    final visited = <String>{node.id};
    var parentId = parents[node.id];
    while (parentId != null && visited.add(parentId)) {
      final parent = nodesById[parentId];
      if (parent == null) break;
      if (parent.type == NodeType.frame) ancestors.add(parent);
      parentId = parents[parent.id];
    }
    return ancestors.reversed.toList(growable: false);
  }

  static Offset? _projectPoint(Offset localPoint, _Matrix3 matrix) {
    if (!localPoint.dx.isFinite || !localPoint.dy.isFinite) return null;
    final point = _transform(matrix, localPoint);
    if (!point.w.isFinite || point.w < _nearPlane) return null;
    final projected = Offset(point.x / point.w, point.y / point.w);
    if (!projected.dx.isFinite || !projected.dy.isFinite) return null;
    if (projected.dx.abs() > _maximumCoordinate ||
        projected.dy.abs() > _maximumCoordinate) {
      return null;
    }
    return projected;
  }

  static _Matrix3 _nodeMatrix(
    CanvasNode node,
    List<CanvasNode> ancestors,
    Frame3DTransform transform,
  ) {
    final center = Offset(node.width / 2, node.height / 2);
    final localNodeTransform = _multiply(
      _translation(node.x, node.y),
      _rotation(center, _safeRotation(node.rotation)),
    );
    final frameTransform = node.type == NodeType.frame
        ? _multiply(
            _translation(node.x, node.y),
            _multiply(
              _framePerspective(center, transform),
              _rotation(center, _safeRotation(node.rotation)),
            ),
          )
        : localNodeTransform;
    final ancestorTransform = _ancestorMatrix(ancestors);
    if (ancestors.isNotEmpty &&
        !hasSpatialAncestors(ancestors) &&
        ancestors.every((ancestor) => _safeRotation(ancestor.rotation) == 0)) {
      return frameTransform;
    }
    return _multiply(ancestorTransform, frameTransform);
  }

  static _Matrix3 _ancestorMatrix(List<CanvasNode> ancestors) {
    var matrix = _identity;
    for (final ancestor in ancestors) {
      if (ancestor.type != NodeType.frame) continue;
      final payload = ancestor.payload;
      final transform = payload is FramePayload
          ? payload.transform3d ?? const Frame3DTransform()
          : const Frame3DTransform();
      final center = ancestor.bounds.center;
      final hasSpatialTransform =
          transform.rotationX != 0 ||
          transform.rotationY != 0 ||
          transform.perspective != 0;
      final parentTransform = _multiply(
        _framePerspective(center, transform),
        _rotation(center, _safeRotation(ancestor.rotation)),
      );
      if (!hasSpatialTransform && _safeRotation(ancestor.rotation) == 0) {
        continue;
      }
      matrix = _multiply(parentTransform, matrix);
    }
    return matrix;
  }

  static double _safeRotation(double rotation) =>
      rotation.isFinite ? rotation : 0;

  static _Matrix3 _framePerspective(Offset center, Frame3DTransform transform) {
    final rotationX = transform.rotationX.isFinite ? transform.rotationX : 0;
    final rotationY = transform.rotationY.isFinite ? transform.rotationY : 0;
    final perspective = transform.perspective.isFinite
        ? transform.perspective.clamp(0.0, 0.01).toDouble()
        : 0.0;
    final sinX = math.sin(rotationX);
    final cosX = math.cos(rotationX);
    final sinY = math.sin(rotationY);
    final cosY = math.cos(rotationY);
    final localPerspective = _Matrix3([
      cosY,
      sinX * sinY,
      0,
      0,
      cosX,
      0,
      perspective * sinY,
      -perspective * sinX * cosY,
      1,
    ]);
    return _multiply(
      _translation(center.dx, center.dy),
      _multiply(localPerspective, _translation(-center.dx, -center.dy)),
    );
  }

  static _Matrix3 _rotation(Offset center, double angle) {
    if (angle == 0) return _identity;
    final cosine = math.cos(angle);
    final sine = math.sin(angle);
    return _multiply(
      _translation(center.dx, center.dy),
      _multiply(
        _Matrix3([cosine, -sine, 0, sine, cosine, 0, 0, 0, 1]),
        _translation(-center.dx, -center.dy),
      ),
    );
  }

  static _Matrix3 _translation(double x, double y) =>
      _Matrix3([1, 0, x, 0, 1, y, 0, 0, 1]);

  static _Matrix3 _multiply(_Matrix3 a, _Matrix3 b) {
    final result = List<double>.filled(9, 0);
    for (var row = 0; row < 3; row++) {
      for (var column = 0; column < 3; column++) {
        for (var inner = 0; inner < 3; inner++) {
          result[row * 3 + column] +=
              a.values[row * 3 + inner] * b.values[inner * 3 + column];
        }
      }
    }
    return _Matrix3(result);
  }

  static _HomogeneousPoint _transform(_Matrix3 matrix, Offset point) {
    final m = matrix.values;
    return _HomogeneousPoint(
      m[0] * point.dx + m[1] * point.dy + m[2],
      m[3] * point.dx + m[4] * point.dy + m[5],
      m[6] * point.dx + m[7] * point.dy + m[8],
    );
  }

  static _Matrix3? _inverse(_Matrix3 matrix) {
    final m = matrix.values;
    final a = m[0], b = m[1], c = m[2];
    final d = m[3], e = m[4], f = m[5];
    final g = m[6], h = m[7], i = m[8];
    final determinant =
        a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g);
    if (!determinant.isFinite || determinant.abs() < 1e-12) return null;
    final factor = 1 / determinant;
    return _Matrix3([
      (e * i - f * h) * factor,
      (c * h - b * i) * factor,
      (b * f - c * e) * factor,
      (f * g - d * i) * factor,
      (a * i - c * g) * factor,
      (c * d - a * f) * factor,
      (d * h - e * g) * factor,
      (b * g - a * h) * factor,
      (a * e - b * d) * factor,
    ]);
  }

  static Float64List _toCanvasMatrix4(_Matrix3 matrix) {
    final m = matrix.values;
    return Float64List.fromList([
      m[0],
      m[3],
      0,
      m[6],
      m[1],
      m[4],
      0,
      m[7],
      0,
      0,
      1,
      0,
      m[2],
      m[5],
      0,
      m[8],
    ]);
  }

  static const _Matrix3 _identity = _Matrix3([1, 0, 0, 0, 1, 0, 0, 0, 1]);
}

class _Matrix3 {
  const _Matrix3(this.values);
  final List<double> values;
}

class _HomogeneousPoint {
  const _HomogeneousPoint(this.x, this.y, this.w);
  final double x;
  final double y;
  final double w;
}
