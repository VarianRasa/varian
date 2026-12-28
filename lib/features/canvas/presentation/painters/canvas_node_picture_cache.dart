import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../../domain/models/node.dart';
import '../../domain/canvas_selection.dart';

/// Level-of-detail rendering buckets derived from viewport zoom.
enum CanvasLodLevel {
  /// Full-detail vector/text/card rendering (`zoom >= 0.6`).
  full,

  /// Medium-detail rendering without sub-pixel editor guides (`0.25 <= zoom < 0.6`).
  medium,

  /// Lightweight colored silhouette bounds (`zoom < 0.25`), keeping selection
  /// overlays crisp and avoiding text/shadow/sub-pixel work.
  silhouette,
}

CanvasLodLevel resolveCanvasLodLevel(double zoom) {
  if (!zoom.isFinite || zoom >= 0.6) return CanvasLodLevel.full;
  if (zoom >= 0.25) return CanvasLodLevel.medium;
  return CanvasLodLevel.silhouette;
}

class CanvasPaintOrderSnapshot {
  final List<CanvasNode> paintOrder;
  final Map<String, String> effectiveParentIds;
  final Map<String, CanvasNode> nodeMap;

  const CanvasPaintOrderSnapshot({
    required this.paintOrder,
    required this.effectiveParentIds,
    required this.nodeMap,
  });
}

class _CachedPictureEntry {
  final ui.Picture picture;
  final String? nodeId;

  const _CachedPictureEntry({required this.picture, this.nodeId});
}

/// Bounded LRU cache of recorded [ui.Picture]s for static canvas nodes, plus
/// memoization for `paintOrder` / `effectiveParentIds` across repaints.
class CanvasNodePictureCache {
  final int maxEntries;
  final LinkedHashMap<String, _CachedPictureEntry> _entries =
      LinkedHashMap<String, _CachedPictureEntry>();

  int _hits = 0;
  int _misses = 0;
  int _evictions = 0;
  int _layoutHits = 0;
  int _layoutMisses = 0;
  bool _disposed = false;

  List<CanvasNode>? _lastLayoutSource;
  List<CanvasNode>? _lastLayoutSequence;
  int _lastLayoutSignature = 0;
  CanvasPaintOrderSnapshot? _lastLayoutSnapshot;

  CanvasNodePictureCache({this.maxEntries = 256})
    : assert(maxEntries >= 1, 'maxEntries must be at least 1.');

  int get hits => _hits;
  int get misses => _misses;
  int get evictions => _evictions;
  int get layoutHits => _layoutHits;
  int get layoutMisses => _layoutMisses;
  int get length => _entries.length;
  bool get isDisposed => _disposed;

  void resetMetrics() {
    _hits = 0;
    _misses = 0;
    _evictions = 0;
    _layoutHits = 0;
    _layoutMisses = 0;
  }

  /// Looks up a cached [ui.Picture] and promotes it to most-recently-used.
  ui.Picture? get(String key) {
    if (_disposed) return null;
    final entry = _entries.remove(key);
    if (entry == null) {
      _misses++;
      return null;
    }
    _entries[key] = entry;
    _hits++;
    return entry.picture;
  }

  /// Stores [picture] under [key], evicting and disposing the least-recently
  /// used entry when [maxEntries] is reached.
  void put(String key, ui.Picture picture, {String? nodeId}) {
    if (_disposed) {
      picture.dispose();
      return;
    }
    final existing = _entries.remove(key);
    if (existing != null) {
      if (!identical(existing.picture, picture)) {
        existing.picture.dispose();
      }
    } else {
      while (_entries.length >= maxEntries) {
        final oldestKey = _entries.keys.first;
        final evicted = _entries.remove(oldestKey);
        evicted?.picture.dispose();
        _evictions++;
      }
    }
    _entries[key] = _CachedPictureEntry(picture: picture, nodeId: nodeId);
  }

  /// Returns the cached [ui.Picture] for [key], or records one via [record]
  /// on a cache miss and inserts it into the LRU cache.
  ui.Picture getOrRecord(
    String key,
    void Function(Canvas canvas) record, {
    String? nodeId,
    Rect? cullRect,
  }) {
    final cached = get(key);
    if (cached != null) return cached;

    final recorder = ui.PictureRecorder();
    final canvas = cullRect != null
        ? Canvas(recorder, cullRect)
        : Canvas(recorder);
    record(canvas);
    final picture = recorder.endRecording();
    put(key, picture, nodeId: nodeId);
    return picture;
  }

  /// Memoizes [CanvasSelectionMath.paintOrder] and
  /// [CanvasSelectionMath.effectiveParentIds] across repaints when [nodes]
  /// identity/order has not changed.
  CanvasPaintOrderSnapshot resolvePaintOrder(List<CanvasNode> nodes) {
    final snapshot = _lastLayoutSnapshot;
    if (snapshot != null && _matchesNodeSequence(nodes)) {
      _layoutHits++;
      return snapshot;
    }
    _layoutMisses++;
    final computed = computePaintOrderSnapshot(nodes);
    _lastLayoutSource = nodes;
    _lastLayoutSequence = List<CanvasNode>.of(nodes, growable: false);
    _lastLayoutSignature = _sequenceSignature(nodes);
    _lastLayoutSnapshot = computed;
    return computed;
  }

  bool _matchesNodeSequence(List<CanvasNode> nodes) {
    final sequence = _lastLayoutSequence;
    if (sequence == null || sequence.length != nodes.length) return false;
    if (identical(_lastLayoutSource, nodes)) {
      // Guard against in-place list mutation with an O(N) identity check.
      if (_sequenceSignature(nodes) != _lastLayoutSignature) return false;
      for (var i = 0; i < nodes.length; i++) {
        if (!identical(sequence[i], nodes[i])) return false;
      }
      return true;
    }
    if (_sequenceSignature(nodes) != _lastLayoutSignature) return false;
    for (var i = 0; i < nodes.length; i++) {
      if (!identical(sequence[i], nodes[i])) return false;
    }
    return true;
  }

  static CanvasPaintOrderSnapshot computePaintOrderSnapshot(
    List<CanvasNode> nodes,
  ) {
    final nodeMap = <String, CanvasNode>{
      for (final node in nodes) node.id: node,
    };
    final effectiveParentIds = CanvasSelectionMath.effectiveParentIds(nodes);
    final paintOrder = CanvasSelectionMath.paintOrder(nodes);
    return CanvasPaintOrderSnapshot(
      paintOrder: paintOrder,
      effectiveParentIds: effectiveParentIds,
      nodeMap: nodeMap,
    );
  }

  static int _sequenceSignature(List<CanvasNode> nodes) {
    var hash = nodes.length;
    for (var i = 0; i < nodes.length; i++) {
      hash = 0x1fffffff & (hash * 31 + identityHashCode(nodes[i]));
    }
    return hash;
  }

  /// Removes and disposes all cached pictures associated with [nodeId].
  void invalidateNode(String nodeId) {
    if (_disposed || _entries.isEmpty) return;
    final keysToRemove = <String>[];
    for (final entry in _entries.entries) {
      if (entry.value.nodeId == nodeId || entry.key.startsWith('$nodeId|')) {
        keysToRemove.add(entry.key);
      }
    }
    for (final key in keysToRemove) {
      final removed = _entries.remove(key);
      removed?.picture.dispose();
    }
  }

  /// Disposes every cached [ui.Picture] and clears the cache and layout memo.
  void clear() {
    for (final entry in _entries.values) {
      entry.picture.dispose();
    }
    _entries.clear();
    _lastLayoutSource = null;
    _lastLayoutSequence = null;
    _lastLayoutSignature = 0;
    _lastLayoutSnapshot = null;
  }

  /// Permanently disposes all cached pictures and disables further caching.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    clear();
  }
}
