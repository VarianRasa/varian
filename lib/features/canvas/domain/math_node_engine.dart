import 'dart:ui';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';

/// Connected group of Math nodes that share wires and execute together
/// via a shared Play button and dashed bounding box.
class MathWorkflowComponent {
  final String id;
  final List<CanvasNode> nodes;
  final Rect worldBounds;

  const MathWorkflowComponent({
    required this.id,
    required this.nodes,
    required this.worldBounds,
  });
}

/// Pure, deterministic topological evaluator for tldraw-style visual Math
/// workflow graphs.
class MathNodeEngine {
  static String formatNumber(double value) {
    if (!value.isFinite) return 'NaN';
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    final formatted = value.toStringAsFixed(4);
    return formatted.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  /// Computes connected components of [NodeType.mathNode] nodes (using
  /// `wiredInputs` links). Only components with 2+ wired nodes (or any wired
  /// edge) get the dashed workflow group frame, while single nodes can also
  /// be evaluated directly.
  static List<MathWorkflowComponent> connectedComponents(
    List<CanvasNode> allNodes,
  ) {
    final mathById = <String, CanvasNode>{
      for (final node in allNodes)
        if (node.type == NodeType.mathNode &&
            node.payload is MathNodePayload &&
            node.visible)
          node.id: node,
    };
    if (mathById.isEmpty) return const [];

    final adjacency = <String, Set<String>>{
      for (final id in mathById.keys) id: <String>{},
    };
    for (final entry in mathById.entries) {
      final payload = entry.value.payload as MathNodePayload;
      for (final sourceId in payload.wiredInputs.values) {
        if (mathById.containsKey(sourceId) && sourceId != entry.key) {
          adjacency[entry.key]!.add(sourceId);
          adjacency[sourceId]!.add(entry.key);
        }
      }
    }

    final visited = <String>{};
    final components = <MathWorkflowComponent>[];
    for (final id in mathById.keys) {
      if (!visited.add(id)) continue;
      final queue = <String>[id];
      final memberIds = <String>[];
      while (queue.isNotEmpty) {
        final current = queue.removeAt(0);
        memberIds.add(current);
        for (final neighbor in adjacency[current]!) {
          if (visited.add(neighbor)) {
            queue.add(neighbor);
          }
        }
      }
      final members = [for (final mId in memberIds) mathById[mId]!];
      var minX = double.infinity;
      var minY = double.infinity;
      var maxX = double.negativeInfinity;
      var maxY = double.negativeInfinity;
      for (final node in members) {
        if (node.x < minX) minX = node.x;
        if (node.y < minY) minY = node.y;
        if (node.x + node.width > maxX) maxX = node.x + node.width;
        if (node.y + node.height > maxY) maxY = node.y + node.height;
      }
      memberIds.sort();
      components.add(
        MathWorkflowComponent(
          id: memberIds.first,
          nodes: members,
          worldBounds: Rect.fromLTRB(minX, minY, maxX, maxY),
        ),
      );
    }
    return components;
  }

  /// Returns topological execution order for [targetNodes]. Cycles are broken
  /// safely by appending remaining nodes in deterministic order.
  static List<CanvasNode> topologicalOrder(List<CanvasNode> targetNodes) {
    final byId = <String, CanvasNode>{for (final n in targetNodes) n.id: n};
    final inDegree = <String, int>{for (final n in targetNodes) n.id: 0};
    final outgoing = <String, List<String>>{
      for (final n in targetNodes) n.id: <String>[],
    };

    for (final node in targetNodes) {
      final payload = node.payload;
      if (payload is! MathNodePayload) continue;
      final seenSources = <String>{};
      for (final sourceId in payload.wiredInputs.values) {
        if (byId.containsKey(sourceId) &&
            sourceId != node.id &&
            seenSources.add(sourceId)) {
          outgoing[sourceId]!.add(node.id);
          inDegree[node.id] = (inDegree[node.id] ?? 0) + 1;
        }
      }
    }

    final queue = <String>[
      for (final node in targetNodes)
        if ((inDegree[node.id] ?? 0) == 0) node.id,
    ];
    final ordered = <CanvasNode>[];
    final visited = <String>{};

    while (queue.isNotEmpty) {
      final currentId = queue.removeAt(0);
      if (!visited.add(currentId)) continue;
      ordered.add(byId[currentId]!);
      for (final nextId in outgoing[currentId]!) {
        final nextDeg = (inDegree[nextId] ?? 1) - 1;
        inDegree[nextId] = nextDeg;
        if (nextDeg <= 0) {
          queue.add(nextId);
        }
      }
    }

    // Fallback for any cycle members
    for (final node in targetNodes) {
      if (visited.add(node.id)) {
        ordered.add(node);
      }
    }
    return ordered;
  }

  /// Evaluates a single [MathNodePayload] given resolved [inputs].
  static double evaluateSingle(
    MathNodePayload payload,
    List<double> resolvedInputs,
  ) {
    if (resolvedInputs.isEmpty) return 0.0;
    switch (payload.operation) {
      case MathNodeOperation.add:
        var sum = 0.0;
        for (final v in resolvedInputs) {
          sum += v;
        }
        return sum;
      case MathNodeOperation.subtract:
        var acc = resolvedInputs.first;
        for (var i = 1; i < resolvedInputs.length; i++) {
          acc -= resolvedInputs[i];
        }
        return acc;
      case MathNodeOperation.multiply:
        var prod = resolvedInputs.first;
        for (var i = 1; i < resolvedInputs.length; i++) {
          prod *= resolvedInputs[i];
        }
        return prod;
      case MathNodeOperation.divide:
        var acc = resolvedInputs.first;
        for (var i = 1; i < resolvedInputs.length; i++) {
          final divisor = resolvedInputs[i];
          if (divisor == 0) return double.nan;
          acc /= divisor;
        }
        return acc;
      case MathNodeOperation.conditional:
        final a = resolvedInputs.isNotEmpty ? resolvedInputs[0] : 0.0;
        final b = resolvedInputs.length > 1 ? resolvedInputs[1] : 0.0;
        final thenVal = resolvedInputs.length > 2 ? resolvedInputs[2] : 1.0;
        final elseVal = resolvedInputs.length > 3 ? resolvedInputs[3] : 0.0;
        final matches = switch (payload.conditionOperator) {
          '<' => a < b,
          '==' => (a - b).abs() < 1e-9,
          '>=' => a >= b,
          '<=' => a <= b,
          '!=' => (a - b).abs() >= 1e-9,
          _ => a > b,
        };
        return matches ? thenVal : elseVal;
    }
  }

  /// Evaluates all nodes in [targetNodes] in topological order and returns a
  /// map of `nodeId -> updated CanvasNode` with populated `lastOutput` and
  /// `hasRun: true`.
  static Map<String, CanvasNode> evaluateNodes(List<CanvasNode> targetNodes) {
    final ordered = topologicalOrder(targetNodes);
    final outputsById = <String, double>{};
    final updated = <String, CanvasNode>{};

    for (final node in ordered) {
      final payload = node.payload;
      if (payload is! MathNodePayload) continue;
      final resolved = <double>[];
      for (var i = 0; i < payload.inputs.length; i++) {
        final wiredSourceId = payload.wiredInputs[i];
        if (wiredSourceId != null && outputsById.containsKey(wiredSourceId)) {
          resolved.add(outputsById[wiredSourceId]!);
        } else {
          resolved.add(payload.inputs[i]);
        }
      }
      final result = evaluateSingle(payload, resolved);
      outputsById[node.id] = result;
      updated[node.id] = node.copyWith(
        payload: payload.copyWith(lastOutput: result, hasRun: true),
      );
    }
    return updated;
  }

  /// Computes the recommended card height for a Math node based on its input
  /// slot count so all ports and inputs fit cleanly.
  static double recommendedHeightFor(MathNodePayload payload) {
    final rows = payload.inputs.length;
    return (54.0 + rows * 44.0 + 14.0).clamp(146.0, 520.0);
  }
}
