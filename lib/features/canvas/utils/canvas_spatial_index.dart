import 'dart:ui';

import '../../../domain/models/node.dart';
import '../domain/canvas_node_hit_geometry.dart';

class CanvasSpatialIndex {
  final double cellSize;
  final Map<_CellKey, List<CanvasNode>> _cells;
  final List<CanvasNode> _largeNodes;
  final List<CanvasNode> _allNodes;
  final Map<String, Rect> _worldBoundsById;

  CanvasSpatialIndex._({
    required this.cellSize,
    required this._cells,
    required this._largeNodes,
    required this._allNodes,
    required this._worldBoundsById,
  });

  factory CanvasSpatialIndex.build(
    Iterable<CanvasNode> nodes, {
    double cellSize = 512,
  }) {
    if (!cellSize.isFinite || cellSize <= 0) {
      throw ArgumentError.value(cellSize, 'cellSize');
    }
    final cells = <_CellKey, List<CanvasNode>>{};
    final largeNodes = <CanvasNode>[];
    final allNodes = List<CanvasNode>.unmodifiable(nodes);
    final worldBoundsById = <String, Rect>{};
    for (final node in allNodes) {
      final bounds = CanvasNodeHitGeometry.visualWorldBounds(node);
      worldBoundsById[node.id] = bounds;
      final minColumn = _cellCoordinate(bounds.left, cellSize);
      final maxColumn = _cellCoordinate(bounds.right, cellSize);
      final minRow = _cellCoordinate(bounds.top, cellSize);
      final maxRow = _cellCoordinate(bounds.bottom, cellSize);
      final cellCount = (maxColumn - minColumn + 1) * (maxRow - minRow + 1);
      if (cellCount > 64) {
        largeNodes.add(node);
        continue;
      }
      for (var column = minColumn; column <= maxColumn; column++) {
        for (var row = minRow; row <= maxRow; row++) {
          cells.putIfAbsent(_CellKey(column, row), () => []).add(node);
        }
      }
    }
    return CanvasSpatialIndex._(
      cellSize: cellSize,
      cells: cells,
      largeNodes: List<CanvasNode>.unmodifiable(largeNodes),
      allNodes: allNodes,
      worldBoundsById: worldBoundsById,
    );
  }

  Rect _boundsFor(CanvasNode node) =>
      _worldBoundsById[node.id] ??
      CanvasNodeHitGeometry.visualWorldBounds(node);

  bool _intersectsNode(CanvasNode node, Rect queryBounds) {
    final nodeBounds = _boundsFor(node);
    return nodeBounds.overlaps(queryBounds) ||
        nodeBounds.contains(queryBounds.center);
  }

  List<CanvasNode> query(Rect bounds) {
    if (bounds.isEmpty) return const [];
    final minColumn = _cellCoordinate(bounds.left, cellSize);
    final maxColumn = _cellCoordinate(bounds.right, cellSize);
    final minRow = _cellCoordinate(bounds.top, cellSize);
    final maxRow = _cellCoordinate(bounds.bottom, cellSize);
    final queryCells = (maxColumn - minColumn + 1) * (maxRow - minRow + 1);
    if (queryCells > 2048) {
      return _allNodes
          .where((node) => _intersectsNode(node, bounds))
          .toList(growable: false);
    }
    final result = <String, CanvasNode>{};
    for (var column = minColumn; column <= maxColumn; column++) {
      for (var row = minRow; row <= maxRow; row++) {
        for (final node
            in _cells[_CellKey(column, row)] ?? const <CanvasNode>[]) {
          if (_intersectsNode(node, bounds)) {
            result[node.id] = node;
          }
        }
      }
    }
    for (final node in _largeNodes) {
      if (_intersectsNode(node, bounds)) {
        result[node.id] = node;
      }
    }
    return result.values.toList(growable: false);
  }

  static int _cellCoordinate(double value, double cellSize) {
    return (value / cellSize).floor();
  }
}

class _CellKey {
  final int column;
  final int row;

  const _CellKey(this.column, this.row);

  @override
  bool operator ==(Object other) =>
      other is _CellKey && other.column == column && other.row == row;

  @override
  int get hashCode => Object.hash(column, row);
}
