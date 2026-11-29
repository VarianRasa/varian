import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui';

import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/node.dart';

enum SemanticDirection { above, below, left, right }

class SemanticPositioningEngine {
  const SemanticPositioningEngine._();

  static Offset positionRelativeTo({
    required CanvasNode moving,
    required CanvasNode anchor,
    required SemanticDirection direction,
    double gap = 32.0,
  }) {
    return switch (direction) {
      SemanticDirection.above => Offset(
        anchor.x + (anchor.width - moving.width) / 2.0,
        anchor.y - gap - moving.height,
      ),
      SemanticDirection.below => Offset(
        anchor.x + (anchor.width - moving.width) / 2.0,
        anchor.y + anchor.height + gap,
      ),
      SemanticDirection.left => Offset(
        anchor.x - gap - moving.width,
        anchor.y + (anchor.height - moving.height) / 2.0,
      ),
      SemanticDirection.right => Offset(
        anchor.x + anchor.width + gap,
        anchor.y + (anchor.height - moving.height) / 2.0,
      ),
    };
  }

  /// Swaps the centers of [a] and [b] while preserving their node IDs so all
  /// attached [CanvasEdge]s remain connected to their semantic nodes.
  static ({CanvasNode updatedA, CanvasNode updatedB})
  swapNodesPreservingConnectors(CanvasNode a, CanvasNode b) {
    final centerA = a.bounds.center;
    final centerB = b.bounds.center;

    final updatedA = a.copyWith(
      x: centerB.dx - a.width / 2.0,
      y: centerB.dy - a.height / 2.0,
    );
    final updatedB = b.copyWith(
      x: centerA.dx - b.width / 2.0,
      y: centerA.dy - b.height / 2.0,
    );
    return (updatedA: updatedA, updatedB: updatedB);
  }

  /// Computes a deterministic left-to-right topological BFS layered layout for
  /// [nodes] connected by [edges]. Cycles are broken safely without infinite
  /// loops.
  static Map<String, Offset> computeLayeredDiagramLayout({
    required List<CanvasNode> nodes,
    required List<CanvasEdge> edges,
    double layerGap = 120.0,
    double siblingGap = 40.0,
  }) {
    if (nodes.isEmpty) return const {};

    final nodeById = <String, CanvasNode>{for (final n in nodes) n.id: n};
    final outgoing = <String, List<String>>{for (final n in nodes) n.id: []};
    final incoming = <String, List<String>>{for (final n in nodes) n.id: []};
    final inDegree = <String, int>{for (final n in nodes) n.id: 0};

    for (final edge in edges) {
      final src = edge.sourceNodeId;
      final dst = edge.targetNodeId;
      if (src == null || dst == null || src == dst) continue;
      if (!nodeById.containsKey(src) || !nodeById.containsKey(dst)) continue;
      if (!outgoing[src]!.contains(dst)) {
        outgoing[src]!.add(dst);
        incoming[dst]!.add(src);
        inDegree[dst] = (inDegree[dst] ?? 0) + 1;
      }
    }

    int compareNodeOrder(String aId, String bId) {
      final a = nodeById[aId]!;
      final b = nodeById[bId]!;
      final byY = a.y.compareTo(b.y);
      if (byY != 0) return byY;
      final byX = a.x.compareTo(b.x);
      if (byX != 0) return byX;
      return a.id.compareTo(b.id);
    }

    final assignedLayer = <String, int>{};
    final candidateLayer = <String, int>{};
    final remainingInDegree = Map<String, int>.from(inDegree);
    final queued = <String>{};
    final queue = Queue<String>();

    void enqueueNode(String id, int layer) {
      if (assignedLayer.containsKey(id) || queued.contains(id)) return;
      candidateLayer[id] = math.max(candidateLayer[id] ?? 0, layer);
      queued.add(id);
      queue.add(id);
    }

    final initialRoots =
        nodes
            .where((n) => (remainingInDegree[n.id] ?? 0) == 0)
            .map((n) => n.id)
            .toList()
          ..sort(compareNodeOrder);
    for (final root in initialRoots) {
      enqueueNode(root, 0);
    }

    while (assignedLayer.length < nodes.length) {
      if (queue.isEmpty) {
        // Break cycles deterministically: pick an unvisited node with minimum
        // remaining in-degree, breaking ties by spatial order.
        final remaining =
            nodes
                .map((n) => n.id)
                .where((id) => !assignedLayer.containsKey(id))
                .toList()
              ..sort((a, b) {
                final byDeg = (remainingInDegree[a] ?? 0).compareTo(
                  remainingInDegree[b] ?? 0,
                );
                if (byDeg != 0) return byDeg;
                return compareNodeOrder(a, b);
              });
        final seed = remaining.first;
        enqueueNode(seed, candidateLayer[seed] ?? 0);
      }

      while (queue.isNotEmpty) {
        final current = queue.removeFirst();
        if (assignedLayer.containsKey(current)) continue;
        final currentLayer = candidateLayer[current] ?? 0;
        assignedLayer[current] = currentLayer;

        final neighbors = List<String>.from(outgoing[current]!)
          ..sort(compareNodeOrder);
        for (final next in neighbors) {
          if (assignedLayer.containsKey(next)) {
            // Back-edge or cross-edge to an already placed node: ignore to prevent cycles.
            continue;
          }
          candidateLayer[next] = math.max(
            candidateLayer[next] ?? 0,
            currentLayer + 1,
          );
          remainingInDegree[next] = math.max(
            0,
            (remainingInDegree[next] ?? 1) - 1,
          );
          if (remainingInDegree[next] == 0) {
            enqueueNode(next, candidateLayer[next]!);
          }
        }
      }
    }

    final layers = <int, List<CanvasNode>>{};
    for (final node in nodes) {
      final layer = assignedLayer[node.id] ?? 0;
      layers.putIfAbsent(layer, () => <CanvasNode>[]).add(node);
    }

    final sortedLayerKeys = layers.keys.toList()..sort();

    double originX = double.infinity;
    double originY = double.infinity;
    for (final node in nodes) {
      if (node.x < originX) originX = node.x;
      if (node.y < originY) originY = node.y;
    }
    if (!originX.isFinite) originX = 0.0;
    if (!originY.isFinite) originY = 0.0;

    // Order nodes within each layer using predecessor average Y when available.
    final placedY = <String, double>{};
    final layerHeights = <int, double>{};
    final layerWidths = <int, double>{};

    for (final layerIndex in sortedLayerKeys) {
      final layerNodes = layers[layerIndex]!;
      layerNodes.sort((a, b) {
        double scoreFor(CanvasNode n) {
          final preds = incoming[n.id]!
              .where((p) => placedY.containsKey(p))
              .toList(growable: false);
          if (preds.isEmpty) return n.y;
          final sum = preds.fold<double>(0.0, (acc, p) => acc + placedY[p]!);
          return sum / preds.length;
        }

        final byScore = scoreFor(a).compareTo(scoreFor(b));
        if (byScore != 0) return byScore;
        final byY = a.y.compareTo(b.y);
        if (byY != 0) return byY;
        return a.id.compareTo(b.id);
      });

      double totalHeight = 0.0;
      double maxWidth = 0.0;
      for (var i = 0; i < layerNodes.length; i++) {
        final node = layerNodes[i];
        placedY[node.id] = totalHeight + node.height / 2.0;
        totalHeight += node.height;
        if (i < layerNodes.length - 1) totalHeight += siblingGap;
        if (node.width > maxWidth) maxWidth = node.width;
      }
      layerHeights[layerIndex] = totalHeight;
      layerWidths[layerIndex] = maxWidth;
    }

    final maxTotalHeight = layerHeights.values.fold<double>(
      0.0,
      (prev, h) => math.max(prev, h),
    );

    final result = <String, Offset>{};
    double currentX = originX;
    for (final layerIndex in sortedLayerKeys) {
      final layerNodes = layers[layerIndex]!;
      final totalHeight = layerHeights[layerIndex] ?? 0.0;
      final maxWidth = layerWidths[layerIndex] ?? 0.0;
      double currentY = originY + (maxTotalHeight - totalHeight) / 2.0;

      for (final node in layerNodes) {
        result[node.id] = Offset(currentX, currentY);
        currentY += node.height + siblingGap;
      }
      currentX += maxWidth + layerGap;
    }

    return result;
  }
}
