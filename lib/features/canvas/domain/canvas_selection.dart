import 'dart:ui';
import 'dart:math' as math;

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import 'canvas_node_hit_geometry.dart';
import 'frame_projection.dart';

enum CanvasSelectionMode { direct, deep, selectThrough }

class CanvasSelectionPreferences {
  final CanvasSelectionMode mode;
  final String? isolateNodeId;
  final bool showLocked;
  final bool showHidden;

  const CanvasSelectionPreferences({
    this.mode = CanvasSelectionMode.deep,
    this.isolateNodeId,
    this.showLocked = false,
    this.showHidden = false,
  });

  CanvasSelectionPreferences copyWith({
    CanvasSelectionMode? mode,
    Object? isolateNodeId = _sentinel,
    bool? showLocked,
    bool? showHidden,
  }) => CanvasSelectionPreferences(
    mode: mode ?? this.mode,
    isolateNodeId: isolateNodeId == _sentinel
        ? this.isolateNodeId
        : isolateNodeId as String?,
    showLocked: showLocked ?? this.showLocked,
    showHidden: showHidden ?? this.showHidden,
  );

  Map<String, dynamic> toJson() => {
    'mode': mode.name,
    'isolateNodeId': isolateNodeId,
    'showLocked': showLocked,
    'showHidden': showHidden,
  };

  factory CanvasSelectionPreferences.fromJson(Object? raw) {
    if (raw is! Map) return const CanvasSelectionPreferences();
    final modeName = raw['mode']?.toString();
    return CanvasSelectionPreferences(
      mode: CanvasSelectionMode.values.firstWhere(
        (value) => value.name == modeName,
        orElse: () => CanvasSelectionMode.deep,
      ),
      isolateNodeId: raw['isolateNodeId']?.toString(),
      showLocked: raw['showLocked'] as bool? ?? false,
      showHidden: raw['showHidden'] as bool? ?? false,
    );
  }

  static const Object _sentinel = Object();
}

class CanvasSelectionMath {
  const CanvasSelectionMath._();

  /// Resolves persisted parents and implicit frame containment into one tree.
  /// Nodes without a parent become children of the smallest frame containing
  /// their center, matching the canvas drop behavior.
  static Map<String, String> effectiveParentIds(Iterable<CanvasNode> nodes) {
    final all = nodes.toList(growable: false);
    final byId = {for (final node in all) node.id: node};
    final frames =
        all
            .where(
              (node) =>
                  node.type == NodeType.frame && node.payload is FramePayload,
            )
            .toList(growable: false)
          ..sort((a, b) {
            final areaOrder = (a.width * a.height).compareTo(
              b.width * b.height,
            );
            return areaOrder != 0 ? areaOrder : b.zIndex.compareTo(a.zIndex);
          });
    final parentById = <String, String>{};

    for (final node in all) {
      var parentId = node.parentId;
      if (parentId == node.id || !byId.containsKey(parentId)) {
        parentId = null;
        for (final frame in frames) {
          if (frame.id == node.id ||
              (node.pageId != null &&
                  frame.pageId != null &&
                  node.pageId != frame.pageId) ||
              (node.type == NodeType.frame &&
                  frame.width * frame.height <= node.width * node.height) ||
              !frameContainsPoint(frame, node.bounds.center)) {
            continue;
          }
          parentId = frame.id;
          break;
        }
      }
      if (parentId != null) parentById[node.id] = parentId;
    }
    return parentById;
  }

  /// Returns clipping frames from outermost to innermost.
  static List<CanvasNode> clippingFrameAncestors(
    CanvasNode node,
    Map<String, CanvasNode> nodesById, {
    Map<String, String>? parentIds,
  }) {
    final resolvedParents = parentIds ?? effectiveParentIds(nodesById.values);
    final ancestors = <CanvasNode>[];
    final visited = <String>{node.id};
    var parentId = resolvedParents[node.id];
    while (parentId != null && visited.add(parentId)) {
      final parent = nodesById[parentId];
      if (parent == null) break;
      final payload = parent.payload;
      if (parent.type == NodeType.frame &&
          payload is FramePayload &&
          payload.clipContent) {
        ancestors.add(parent);
      }
      parentId = resolvedParents[parent.id];
    }
    return ancestors.reversed.toList(growable: false);
  }

  /// Whether a point lies within every clipping frame that contains [node].
  static bool isVisibleThroughClippingFrames(
    CanvasNode node,
    Map<String, CanvasNode> nodesById,
    Offset worldPoint, {
    Map<String, String>? parentIds,
  }) {
    final ancestors = clippingFrameAncestors(
      node,
      nodesById,
      parentIds: parentIds,
    );
    for (var index = 0; index < ancestors.length; index++) {
      final frame = ancestors[index];
      final payload = frame.payload as FramePayload;
      final transform = payload.transform3d ?? const Frame3DTransform();
      if (transform.rotationX == 0 &&
          transform.rotationY == 0 &&
          transform.perspective == 0 &&
          !FrameProjection.hasSpatialAncestors(
            ancestors.take(index).toList(),
          )) {
        if (!frameContainsPoint(frame, worldPoint)) return false;
        continue;
      }
      final outerAncestors = ancestors.take(index).toList(growable: false);
      final polygon = FrameProjection.projectNodePolygon(frame, outerAncestors);
      final localPoint = FrameProjection.unprojectThroughAncestors(
        worldPoint,
        outerAncestors,
      );
      if (localPoint == null) return false;
      final frameLocal = localPoint - Offset(frame.x, frame.y);
      if (frameLocal.dx < 0 ||
          frameLocal.dy < 0 ||
          frameLocal.dx > frame.width ||
          frameLocal.dy > frame.height ||
          !FrameProjection.bounds(polygon).contains(worldPoint) ||
          !FrameProjection.containsPoint(polygon, worldPoint)) {
        return false;
      }
    }
    return true;
  }

  static bool isVisibleInTree(
    CanvasNode node,
    Map<String, CanvasNode> nodesById, {
    Map<String, String>? parentIds,
  }) {
    if (!node.visible) return false;
    final resolvedParents = parentIds ?? effectiveParentIds(nodesById.values);
    final visited = <String>{node.id};
    var parentId = resolvedParents[node.id];
    while (parentId != null && visited.add(parentId)) {
      final parent = nodesById[parentId];
      if (parent == null) break;
      if (!parent.visible) return false;
      parentId = resolvedParents[parent.id];
    }
    return true;
  }

  static bool frameContainsPoint(CanvasNode frame, Offset worldPoint) {
    if (frame.type == NodeType.frame && frame.payload is FramePayload) {
      final payload = frame.payload as FramePayload;
      final transform = payload.transform3d ?? const Frame3DTransform();
      if (transform.rotationX != 0 ||
          transform.rotationY != 0 ||
          transform.perspective != 0) {
        final polygon = FrameProjection.projectNodePolygon(frame, const []);
        final localPoint = FrameProjection.unprojectPoint(
          worldPoint,
          frame,
          const [],
          transform,
        );
        return localPoint != null &&
            localPoint.dx >= 0 &&
            localPoint.dy >= 0 &&
            localPoint.dx <= frame.width &&
            localPoint.dy <= frame.height &&
            FrameProjection.bounds(polygon).contains(worldPoint) &&
            FrameProjection.containsPoint(polygon, worldPoint);
      }
    }
    final center = frame.bounds.center;
    final rotation = frame.rotation.isFinite ? frame.rotation : 0.0;
    final dx = worldPoint.dx - center.dx;
    final dy = worldPoint.dy - center.dy;
    final cosine = math.cos(rotation);
    final sine = math.sin(rotation);
    final localPoint = Offset(
      center.dx + dx * cosine + dy * sine,
      center.dy - dx * sine + dy * cosine,
    );
    final rect = frame.bounds;
    final payload = frame.payload;
    if (payload is FramePayload && payload.cornerRadius > 0) {
      return RRect.fromRectAndRadius(
        rect,
        Radius.circular(payload.cornerRadius),
      ).contains(localPoint);
    }
    return rect.contains(localPoint);
  }

  /// Orders parent containers before their children while keeping each level
  /// in z-index order. This gives frame backgrounds a real stacking context.
  static List<CanvasNode> paintOrder(Iterable<CanvasNode> nodes) {
    final all = nodes.toList(growable: false);
    final byId = {for (final node in all) node.id: node};
    final inputOrder = {for (var i = 0; i < all.length; i++) all[i].id: i};
    final childrenByParent = <String, List<CanvasNode>>{};
    final roots = <CanvasNode>[];
    final parentById = effectiveParentIds(all);

    for (final node in all) {
      final parentId = parentById[node.id];
      if (parentId == null || !byId.containsKey(parentId)) {
        roots.add(node);
      } else {
        childrenByParent.putIfAbsent(parentId, () => []).add(node);
      }
    }

    void sortSiblings(List<CanvasNode> siblings) {
      siblings.sort((a, b) {
        final zOrder = a.zIndex.compareTo(b.zIndex);
        if (zOrder != 0) return zOrder;
        return inputOrder[a.id]!.compareTo(inputOrder[b.id]!);
      });
    }

    sortSiblings(roots);
    for (final siblings in childrenByParent.values) {
      sortSiblings(siblings);
    }

    final ordered = <CanvasNode>[];
    final visited = <String>{};

    void appendSubtree(CanvasNode node) {
      if (!visited.add(node.id)) return;
      ordered.add(node);
      for (final child in childrenByParent[node.id] ?? const <CanvasNode>[]) {
        appendSubtree(child);
      }
    }

    for (final root in roots) {
      appendSubtree(root);
    }
    for (final node in all) {
      appendSubtree(node);
    }
    return ordered;
  }

  static List<CanvasNode> hitCandidates(
    Iterable<CanvasNode> nodes,
    Offset worldPoint, {
    bool includeLocked = false,
    bool includeHidden = false,
    String? isolateNodeId,
    double zoom = 1.0,
    bool Function(
      CanvasNode node,
      Offset worldPoint,
      Map<String, CanvasNode> nodesById,
    )?
    additionalHitTest,
  }) {
    final all = nodes.toList(growable: false);
    final byId = {for (final node in all) node.id: node};
    final parentById = effectiveParentIds(all);
    final result = all.where((node) {
      if (!includeHidden &&
          !isVisibleInTree(node, byId, parentIds: parentById)) {
        return false;
      }
      if (!includeLocked && node.locked) return false;
      if (!isVisibleThroughClippingFrames(
        node,
        byId,
        worldPoint,
        parentIds: parentById,
      )) {
        return false;
      }
      final ancestors = FrameProjection.ancestorsFor(
        node,
        byId,
        parentIds: parentById,
      );
      if (!CanvasNodeHitGeometry.contains(
            node,
            worldPoint,
            zoom: zoom,
            ancestors: ancestors,
          ) &&
          !(additionalHitTest?.call(node, worldPoint, byId) ?? false)) {
        return false;
      }
      if (isolateNodeId != null && !isInIsolate(node.id, isolateNodeId, byId)) {
        return false;
      }
      return true;
    }).toList();

    final paintIndex = {
      for (final (index, node) in paintOrder(all).indexed) node.id: index,
    };
    result.sort((a, b) => paintIndex[b.id]!.compareTo(paintIndex[a.id]!));
    return result;
  }

  static CanvasNode? pickAt(
    Iterable<CanvasNode> nodes,
    Offset worldPoint, {
    CanvasSelectionMode mode = CanvasSelectionMode.deep,
    int cycleIndex = 0,
    bool includeLocked = false,
    bool includeHidden = false,
    String? isolateNodeId,
    double zoom = 1.0,
    bool Function(
      CanvasNode node,
      Offset worldPoint,
      Map<String, CanvasNode> nodesById,
    )?
    additionalHitTest,
  }) {
    final candidates = hitCandidates(
      nodes,
      worldPoint,
      includeLocked: includeLocked,
      includeHidden: includeHidden,
      isolateNodeId: isolateNodeId,
      zoom: zoom,
      additionalHitTest: additionalHitTest,
    );
    if (candidates.isEmpty) return null;

    switch (mode) {
      case CanvasSelectionMode.deep:
        return candidates.first;
      case CanvasSelectionMode.selectThrough:
        final index = cycleIndex < 0 ? 0 : cycleIndex % candidates.length;
        return candidates[index];
      case CanvasSelectionMode.direct:
        final byId = {for (final node in candidates) node.id: node};
        return candidates.firstWhere(
          (node) => node.parentId == null || !byId.containsKey(node.parentId),
          orElse: () => candidates.first,
        );
    }
  }

  static List<String> ancestorPath(
    String nodeId,
    Map<String, CanvasNode> nodesById,
  ) {
    final result = <String>[];
    final seen = <String>{};
    String? current = nodeId;
    while (current != null && seen.add(current)) {
      result.add(current);
      current = nodesById[current]?.parentId;
    }
    return result.reversed.toList(growable: false);
  }

  static int depthOf(String nodeId, Map<String, CanvasNode> nodesById) =>
      ancestorPath(nodeId, nodesById).length - 1;

  static bool isInIsolate(
    String nodeId,
    String isolateNodeId,
    Map<String, CanvasNode> nodesById,
  ) {
    if (nodeId == isolateNodeId) return true;
    return ancestorPath(nodeId, nodesById).contains(isolateNodeId);
  }

  static Set<String> safeDeleteIds(
    Iterable<String> selectedIds,
    Iterable<CanvasNode> nodes,
  ) {
    final all = nodes.toList(growable: false);
    final byParent = <String, List<CanvasNode>>{};
    for (final node in all) {
      final parentId = node.parentId;
      if (parentId != null) {
        byParent.putIfAbsent(parentId, () => []).add(node);
      }
    }

    final result = <String>{};
    final queue = selectedIds.toList(growable: true);
    for (final id in queue) {
      final node = all.where((candidate) => candidate.id == id).firstOrNull;
      if (node != null && !node.locked) result.add(id);
    }
    var index = 0;
    while (index < queue.length) {
      final parentId = queue[index++];
      for (final child in byParent[parentId] ?? const <CanvasNode>[]) {
        if (child.locked) continue;
        if (result.add(child.id)) queue.add(child.id);
      }
    }
    return result;
  }

  static Map<String, String> batchRename(
    Iterable<CanvasNode> nodes,
    String pattern, {
    int startIndex = 1,
  }) {
    final normalized = pattern.trim();
    if (normalized.isEmpty) return const {};
    final result = <String, String>{};
    var index = startIndex;
    for (final node in nodes) {
      var name = normalized
          .replaceAll('{index}', index.toString())
          .replaceAll(
            '{name}',
            node.name?.trim().isNotEmpty == true
                ? node.name!.trim()
                : node.type.name,
          );
      name = name.replaceAllMapped(RegExp(r'\{index:(\d+)\}'), (match) {
        final width = int.tryParse(match.group(1) ?? '') ?? 1;
        return index.toString().padLeft(width, '0');
      });
      name = name.replaceAll('#', index.toString());
      result[node.id] = name.trim();
      index++;
    }
    return result;
  }

  static const List<int> layerColorPalette = [
    0xFFF87171,
    0xFFFB923C,
    0xFFFACC15,
    0xFF4ADE80,
    0xFF2DD4BF,
    0xFF60A5FA,
    0xFFA78BFA,
    0xFFF472B6,
  ];
}
