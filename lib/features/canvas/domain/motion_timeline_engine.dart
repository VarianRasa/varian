import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/models/drawing_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/vector_path_payload.dart';

/// Interpolation curve applied between adjacent motion keyframes.
enum MotionEasing {
  linear('Linear'),
  easeIn('Ease In'),
  easeOut('Ease Out'),
  easeInOut('Ease In-Out'),
  spring('Spring'),
  bounce('Bounce'),
  step('Hold');

  final String label;

  const MotionEasing(this.label);

  static MotionEasing fromName(
    Object? raw, [
    MotionEasing fallback = MotionEasing.easeInOut,
  ]) {
    if (raw is String) {
      for (final value in MotionEasing.values) {
        if (value.name == raw) return value;
      }
    }
    return fallback;
  }

  double evaluate(double rawT) {
    final t = rawT.clamp(0.0, 1.0);
    return switch (this) {
      MotionEasing.linear => t,
      MotionEasing.easeIn => t * t * t,
      MotionEasing.easeOut => 1 - math.pow(1 - t, 3).toDouble(),
      MotionEasing.easeInOut =>
        t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2,
      MotionEasing.spring => () {
        if (t == 0.0 || t == 1.0) return t;
        const period = 0.42;
        return math.pow(2, -10 * t).toDouble() *
                math.sin((t - period / 4) * (2 * math.pi) / period) +
            1.0;
      }(),
      MotionEasing.bounce => () {
        const n1 = 7.5625;
        const d1 = 2.75;
        if (t < 1 / d1) {
          return n1 * t * t;
        } else if (t < 2 / d1) {
          final x = t - 1.5 / d1;
          return n1 * x * x + 0.75;
        } else if (t < 2.5 / d1) {
          final x = t - 2.25 / d1;
          return n1 * x * x + 0.9375;
        } else {
          final x = t - 2.625 / d1;
          return n1 * x * x + 0.984375;
        }
      }(),
      MotionEasing.step => t >= 1.0 ? 1.0 : 0.0,
    };
  }
}

/// Curated animation presets that populate keyframes for a selected node.
enum MotionPreset {
  fadeSlideUp('Fade Up'),
  bouncePop('Pop In'),
  pulseScale('Pulse'),
  orbitSpin('Spin'),
  driftHorizontal('Drift X'),
  fadeIn('Fade In'),
  slideLeft('Slide Left'),
  floatBob('Float'),
  zoomOut('Zoom Out'),
  shake('Shake');

  final String label;

  const MotionPreset(this.label);
}

/// Reference to a single selected keyframe in the timeline UI.
@immutable
class MotionKeyframeSelection {
  final String nodeId;
  final double timeSeconds;

  const MotionKeyframeSelection({
    required this.nodeId,
    required this.timeSeconds,
  });

  @override
  bool operator ==(Object other) =>
      other is MotionKeyframeSelection &&
      other.nodeId == nodeId &&
      (other.timeSeconds - timeSeconds).abs() <= 0.02;

  @override
  int get hashCode => Object.hash(nodeId, (timeSeconds * 100).round());
}

/// Single property snapshot anchored to a timestamp in seconds.
@immutable
class MotionKeyframe {
  final double timeSeconds;
  final double dx;
  final double dy;
  final double scale;
  final double rotationDeg;
  final double opacity;
  final MotionEasing easing;

  const MotionKeyframe({
    required this.timeSeconds,
    this.dx = 0.0,
    this.dy = 0.0,
    this.scale = 1.0,
    this.rotationDeg = 0.0,
    this.opacity = 1.0,
    this.easing = MotionEasing.easeInOut,
  });

  static const MotionKeyframe identity = MotionKeyframe(timeSeconds: 0.0);

  MotionKeyframe copyWith({
    double? timeSeconds,
    double? dx,
    double? dy,
    double? scale,
    double? rotationDeg,
    double? opacity,
    MotionEasing? easing,
  }) {
    return MotionKeyframe(
      timeSeconds: timeSeconds ?? this.timeSeconds,
      dx: dx ?? this.dx,
      dy: dy ?? this.dy,
      scale: scale ?? this.scale,
      rotationDeg: rotationDeg ?? this.rotationDeg,
      opacity: opacity ?? this.opacity,
      easing: easing ?? this.easing,
    );
  }

  Map<String, dynamic> toJson() => {
    'timeSeconds': double.parse(timeSeconds.toStringAsFixed(3)),
    'dx': double.parse(dx.toStringAsFixed(2)),
    'dy': double.parse(dy.toStringAsFixed(2)),
    'scale': double.parse(scale.toStringAsFixed(3)),
    'rotationDeg': double.parse(rotationDeg.toStringAsFixed(2)),
    'opacity': double.parse(opacity.toStringAsFixed(3)),
    'easing': easing.name,
  };

  factory MotionKeyframe.fromJson(Map<String, dynamic> json) {
    double readNum(String key, double fallback) {
      final value = json[key];
      return value is num && value.isFinite ? value.toDouble() : fallback;
    }

    return MotionKeyframe(
      timeSeconds: readNum('timeSeconds', 0.0).clamp(0.0, 120.0),
      dx: readNum('dx', 0.0),
      dy: readNum('dy', 0.0),
      scale: readNum('scale', 1.0).clamp(0.05, 6.0),
      rotationDeg: readNum('rotationDeg', 0.0),
      opacity: readNum('opacity', 1.0).clamp(0.0, 1.0),
      easing: MotionEasing.fromName(json['easing']),
    );
  }
}

/// Ordered animation keyframes and optional clip visibility range bound to a single [CanvasNode].
@immutable
class NodeMotionTrack {
  final String nodeId;
  final List<MotionKeyframe> keyframes;

  /// Optional clip entrance time in seconds. Null means visible from 0s.
  final double? startTime;

  /// Optional clip exit time in seconds. Null means visible until timeline end.
  final double? endTime;

  /// Muted tracks skip motion transforms and remain at their base pose.
  final bool muted;

  /// Solo tracks isolate playback to soloed tracks only.
  final bool solo;

  const NodeMotionTrack({
    required this.nodeId,
    required this.keyframes,
    this.startTime,
    this.endTime,
    this.muted = false,
    this.solo = false,
  });

  bool get hasClipBounds => startTime != null || endTime != null;

  bool get isEmpty => keyframes.isEmpty && !hasClipBounds && !muted && !solo;

  /// Returns true when the node should be visible at [timeSeconds].
  bool isVisibleAt(double timeSeconds, {double epsilon = 1e-4}) {
    if (startTime != null && timeSeconds < startTime! - epsilon) return false;
    if (endTime != null && timeSeconds > endTime! + epsilon) return false;
    return true;
  }

  NodeMotionTrack copyWith({
    List<MotionKeyframe>? keyframes,
    Object? startTime = _sentinel,
    Object? endTime = _sentinel,
    bool? muted,
    bool? solo,
  }) {
    final nextStart = startTime == _sentinel
        ? this.startTime
        : startTime as double?;
    final nextEnd = endTime == _sentinel ? this.endTime : endTime as double?;
    return NodeMotionTrack(
      nodeId: nodeId,
      keyframes: keyframes ?? this.keyframes,
      startTime: nextStart,
      endTime: nextEnd,
      muted: muted ?? this.muted,
      solo: solo ?? this.solo,
    );
  }

  NodeMotionTrack withUpsertedKeyframe(
    MotionKeyframe keyframe, {
    double epsilon = 0.04,
  }) {
    final next = <MotionKeyframe>[];
    var replaced = false;
    for (final existing in keyframes) {
      if ((existing.timeSeconds - keyframe.timeSeconds).abs() <= epsilon) {
        if (!replaced) {
          next.add(keyframe);
          replaced = true;
        }
      } else {
        next.add(existing);
      }
    }
    if (!replaced) {
      next.add(keyframe);
    }
    next.sort((a, b) => a.timeSeconds.compareTo(b.timeSeconds));
    return copyWith(keyframes: List.unmodifiable(next));
  }

  NodeMotionTrack withMovedKeyframe(
    double fromTime,
    double toTime, {
    double epsilon = 0.04,
  }) {
    MotionKeyframe? target;
    final remaining = <MotionKeyframe>[];
    for (final existing in keyframes) {
      if (target == null &&
          (existing.timeSeconds - fromTime).abs() <= epsilon) {
        target = existing;
      } else {
        remaining.add(existing);
      }
    }
    if (target == null) return this;
    final moved = target.copyWith(timeSeconds: toTime);
    final updated = copyWith(keyframes: List.unmodifiable(remaining));
    return updated.withUpsertedKeyframe(moved, epsilon: epsilon);
  }

  NodeMotionTrack withUpdatedEasing(
    double timeSeconds,
    MotionEasing easing, {
    double epsilon = 0.04,
  }) {
    final next = [
      for (final existing in keyframes)
        if ((existing.timeSeconds - timeSeconds).abs() <= epsilon)
          existing.copyWith(easing: easing)
        else
          existing,
    ];
    return copyWith(keyframes: List.unmodifiable(next));
  }

  NodeMotionTrack withoutKeyframeAt(
    double timeSeconds, {
    double epsilon = 0.04,
  }) {
    final next = keyframes
        .where((k) => (k.timeSeconds - timeSeconds).abs() > epsilon)
        .toList(growable: false);
    return copyWith(keyframes: List.unmodifiable(next));
  }

  MotionKeyframe? keyframeNear(double timeSeconds, {double epsilon = 0.04}) {
    for (final k in keyframes) {
      if ((k.timeSeconds - timeSeconds).abs() <= epsilon) return k;
    }
    return null;
  }

  /// Evaluates interpolated transform values at [timeSeconds].
  MotionKeyframe sampleAt(double timeSeconds) {
    if (keyframes.isEmpty) {
      return MotionKeyframe(timeSeconds: timeSeconds);
    }
    if (keyframes.length == 1 || timeSeconds <= keyframes.first.timeSeconds) {
      return keyframes.first.copyWith(timeSeconds: timeSeconds);
    }
    if (timeSeconds >= keyframes.last.timeSeconds) {
      return keyframes.last.copyWith(timeSeconds: timeSeconds);
    }

    for (var i = 0; i < keyframes.length - 1; i++) {
      final a = keyframes[i];
      final b = keyframes[i + 1];
      if (timeSeconds >= a.timeSeconds && timeSeconds <= b.timeSeconds) {
        final span = b.timeSeconds - a.timeSeconds;
        if (span <= 1e-6) return b.copyWith(timeSeconds: timeSeconds);
        final rawT = (timeSeconds - a.timeSeconds) / span;
        final t = b.easing.evaluate(rawT);
        return MotionKeyframe(
          timeSeconds: timeSeconds,
          dx: a.dx + (b.dx - a.dx) * t,
          dy: a.dy + (b.dy - a.dy) * t,
          scale: (a.scale + (b.scale - a.scale) * t).clamp(0.05, 6.0),
          rotationDeg: a.rotationDeg + (b.rotationDeg - a.rotationDeg) * t,
          opacity: (a.opacity + (b.opacity - a.opacity) * t).clamp(0.0, 1.0),
          easing: b.easing,
        );
      }
    }
    return keyframes.last.copyWith(timeSeconds: timeSeconds);
  }

  Map<String, dynamic> toJson() => {
    'nodeId': nodeId,
    if (startTime != null)
      'startTime': double.parse(startTime!.toStringAsFixed(3)),
    if (endTime != null) 'endTime': double.parse(endTime!.toStringAsFixed(3)),
    if (muted) 'muted': true,
    if (solo) 'solo': true,
    'keyframes': [for (final k in keyframes) k.toJson()],
  };

  factory NodeMotionTrack.fromJson(Map<String, dynamic> json) {
    final nodeId = (json['nodeId'] as String? ?? '').trim();
    final rawStart = json['startTime'];
    final rawEnd = json['endTime'];
    final startTime = rawStart is num && rawStart.isFinite
        ? rawStart.toDouble().clamp(0.0, 120.0)
        : null;
    final endTime = rawEnd is num && rawEnd.isFinite
        ? rawEnd.toDouble().clamp(0.0, 120.0)
        : null;
    final rawKeyframes = json['keyframes'];
    final parsed = <MotionKeyframe>[
      if (rawKeyframes is List)
        for (final item in rawKeyframes)
          if (item is Map)
            MotionKeyframe.fromJson(Map<String, dynamic>.from(item)),
    ]..sort((a, b) => a.timeSeconds.compareTo(b.timeSeconds));
    return NodeMotionTrack(
      nodeId: nodeId,
      keyframes: List.unmodifiable(parsed),
      startTime: startTime,
      endTime: endTime != null && startTime != null && endTime < startTime
          ? startTime
          : endTime,
      muted: json['muted'] == true,
      solo: json['solo'] == true,
    );
  }

  static const Object _sentinel = Object();
}

/// Sampled world-space trajectory for rendering motion paths on the canvas.
@immutable
class MotionPathPreview {
  final String nodeId;
  final List<Offset> samples;
  final List<Offset> keyframePoints;
  final bool selected;

  const MotionPathPreview({
    required this.nodeId,
    required this.samples,
    required this.keyframePoints,
    this.selected = false,
  });
}

/// Complete playback, recording, onion-skin, cel-mode, and track state for Motion Studio.
@immutable
class MotionTimelineState {
  final double durationSeconds;
  final int fps;
  final double playbackSpeed;
  final double playheadSeconds;
  final bool isPlaying;
  final bool isLooping;
  final bool isRecording;
  final bool onionSkinEnabled;
  final int onionSkinFrames;
  final bool showMotionPaths;
  final bool celModeEnabled;
  final double timelineZoom;
  final MotionKeyframeSelection? selectedKeyframe;
  final MotionKeyframe? clipboardKeyframe;
  final Map<String, NodeMotionTrack> tracks;

  const MotionTimelineState({
    this.durationSeconds = 6.0,
    this.fps = 30,
    this.playbackSpeed = 1.0,
    this.playheadSeconds = 0.0,
    this.isPlaying = false,
    this.isLooping = true,
    this.isRecording = false,
    this.onionSkinEnabled = false,
    this.onionSkinFrames = 2,
    this.showMotionPaths = true,
    this.celModeEnabled = false,
    this.timelineZoom = 1.0,
    this.selectedKeyframe,
    this.clipboardKeyframe,
    this.tracks = const {},
  });

  double get frameDurationSeconds => 1.0 / math.max(1, fps);

  int get currentFrameIndex => (playheadSeconds * fps).round();

  int get totalFrames => (durationSeconds * fps).round();

  bool get hasAnySoloTrack => tracks.values.any((t) => t.solo);

  bool get hasPersistedContent =>
      tracks.isNotEmpty ||
      (durationSeconds - 6.0).abs() > 0.01 ||
      fps != 30 ||
      !isLooping ||
      (playbackSpeed - 1.0).abs() > 0.01 ||
      onionSkinEnabled ||
      !showMotionPaths ||
      celModeEnabled;

  MotionTimelineState copyWith({
    double? durationSeconds,
    int? fps,
    double? playbackSpeed,
    double? playheadSeconds,
    bool? isPlaying,
    bool? isLooping,
    bool? isRecording,
    bool? onionSkinEnabled,
    int? onionSkinFrames,
    bool? showMotionPaths,
    bool? celModeEnabled,
    double? timelineZoom,
    Object? selectedKeyframe = _sentinel,
    Object? clipboardKeyframe = _sentinel,
    Map<String, NodeMotionTrack>? tracks,
  }) {
    final nextDuration = durationSeconds ?? this.durationSeconds;
    return MotionTimelineState(
      durationSeconds: nextDuration,
      fps: fps ?? this.fps,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      playheadSeconds: (playheadSeconds ?? this.playheadSeconds).clamp(
        0.0,
        nextDuration,
      ),
      isPlaying: isPlaying ?? this.isPlaying,
      isLooping: isLooping ?? this.isLooping,
      isRecording: isRecording ?? this.isRecording,
      onionSkinEnabled: onionSkinEnabled ?? this.onionSkinEnabled,
      onionSkinFrames: onionSkinFrames ?? this.onionSkinFrames,
      showMotionPaths: showMotionPaths ?? this.showMotionPaths,
      celModeEnabled: celModeEnabled ?? this.celModeEnabled,
      timelineZoom: (timelineZoom ?? this.timelineZoom).clamp(1.0, 4.0),
      selectedKeyframe: selectedKeyframe == _sentinel
          ? this.selectedKeyframe
          : selectedKeyframe as MotionKeyframeSelection?,
      clipboardKeyframe: clipboardKeyframe == _sentinel
          ? this.clipboardKeyframe
          : clipboardKeyframe as MotionKeyframe?,
      tracks: tracks ?? this.tracks,
    );
  }

  Map<String, dynamic> toJson() => {
    'durationSeconds': double.parse(durationSeconds.toStringAsFixed(3)),
    'fps': fps,
    'loop': isLooping,
    'playbackSpeed': double.parse(playbackSpeed.toStringAsFixed(2)),
    if (onionSkinEnabled) 'onionSkin': true,
    if (onionSkinFrames != 2) 'onionSkinFrames': onionSkinFrames,
    if (!showMotionPaths) 'showMotionPaths': false,
    if (celModeEnabled) 'celMode': true,
    'tracks': [for (final track in tracks.values) track.toJson()],
  };

  /// Deterministic serialization string for detecting durable timeline edits
  /// without firing autosaves on ephemeral playhead ticks.
  String persistenceSignature() => jsonEncode(toJson());

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());

  factory MotionTimelineState.fromJson(Map<String, dynamic> json) {
    final rawDuration = json['durationSeconds'];
    final duration = rawDuration is num && rawDuration.isFinite
        ? rawDuration.toDouble().clamp(1.0, 120.0)
        : 6.0;
    final rawFps = json['fps'];
    final fps = rawFps is num && rawFps.isFinite
        ? rawFps.round().clamp(12, 60)
        : 30;
    final rawSpeed = json['playbackSpeed'];
    final speed = rawSpeed is num && rawSpeed.isFinite
        ? rawSpeed.toDouble().clamp(0.25, 4.0)
        : 1.0;
    final rawOnionFrames = json['onionSkinFrames'];
    final onionFrames = rawOnionFrames is num && rawOnionFrames.isFinite
        ? rawOnionFrames.round().clamp(1, 5)
        : 2;

    final tracksMap = <String, NodeMotionTrack>{};
    final rawTracks = json['tracks'];
    if (rawTracks is List) {
      for (final item in rawTracks) {
        if (item is Map) {
          final parsed = NodeMotionTrack.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (parsed.nodeId.isNotEmpty && !parsed.isEmpty) {
            tracksMap[parsed.nodeId] = parsed;
          }
        }
      }
    }

    return MotionTimelineState(
      durationSeconds: duration,
      fps: fps,
      playbackSpeed: speed,
      isLooping: json['loop'] is bool ? json['loop'] as bool : true,
      onionSkinEnabled: json['onionSkin'] == true,
      onionSkinFrames: onionFrames,
      showMotionPaths: json['showMotionPaths'] is bool
          ? json['showMotionPaths'] as bool
          : true,
      celModeEnabled: json['celMode'] == true,
      tracks: Map.unmodifiable(tracksMap),
    );
  }

  static const Object _sentinel = Object();
}

/// Accumulated 2D similarity transform (`p -> t + scale * R(angle) * p`)
/// plus multiplicative opacity and visibility for hierarchical motion evaluation.
class _MotionTransform2D {
  final double tx;
  final double ty;
  final double scale;
  final double angleRad;
  final double opacity;
  final bool visible;

  const _MotionTransform2D({
    this.tx = 0.0,
    this.ty = 0.0,
    this.scale = 1.0,
    this.angleRad = 0.0,
    this.opacity = 1.0,
    this.visible = true,
  });

  static const _MotionTransform2D identity = _MotionTransform2D();

  bool get isIdentity =>
      visible &&
      tx.abs() <= 1e-6 &&
      ty.abs() <= 1e-6 &&
      (scale - 1.0).abs() <= 1e-6 &&
      angleRad.abs() <= 1e-6 &&
      (opacity - 1.0).abs() <= 1e-6;

  factory _MotionTransform2D.fromSample({
    required Offset pivot,
    required double dx,
    required double dy,
    required double scale,
    required double angleRad,
    required double opacity,
    required bool visible,
  }) {
    final cosA = math.cos(angleRad);
    final sinA = math.sin(angleRad);
    final rotPivotX = pivot.dx * cosA - pivot.dy * sinA;
    final rotPivotY = pivot.dx * sinA + pivot.dy * cosA;
    return _MotionTransform2D(
      tx: pivot.dx + dx - scale * rotPivotX,
      ty: pivot.dy + dy - scale * rotPivotY,
      scale: scale,
      angleRad: angleRad,
      opacity: opacity,
      visible: visible,
    );
  }

  /// Composes `this` (ancestor) after [inner] (descendant): `p -> this(inner(p))`.
  _MotionTransform2D compose(_MotionTransform2D inner) {
    final cosA = math.cos(angleRad);
    final sinA = math.sin(angleRad);
    final rotTx = inner.tx * cosA - inner.ty * sinA;
    final rotTy = inner.tx * sinA + inner.ty * cosA;
    return _MotionTransform2D(
      tx: tx + scale * rotTx,
      ty: ty + scale * rotTy,
      scale: (scale * inner.scale).clamp(0.01, 36.0),
      angleRad: angleRad + inner.angleRad,
      opacity: (opacity * inner.opacity).clamp(0.0, 1.0),
      visible: visible && inner.visible,
    );
  }

  Offset transformPoint(Offset p) {
    final cosA = math.cos(angleRad);
    final sinA = math.sin(angleRad);
    return Offset(
      tx + scale * (p.dx * cosA - p.dy * sinA),
      ty + scale * (p.dx * sinA + p.dy * cosA),
    );
  }
}

/// Pure evaluation, motion-path sampling, and preset composition helpers for canvas Motion tracks.
class MotionTimelineEngine {
  const MotionTimelineEngine._();

  /// Resolves explicit `parentId` links and `GroupPayload.childNodeIds` fallback
  /// links into a single child -> parent lookup map.
  static Map<String, String> resolveParentMap(List<CanvasNode> nodes) {
    final byId = {for (final node in nodes) node.id: node};
    final parentById = <String, String>{};
    for (final node in nodes) {
      final parentId = node.parentId;
      if (parentId != null &&
          parentId != node.id &&
          byId.containsKey(parentId)) {
        parentById[node.id] = parentId;
      }
    }
    for (final node in nodes) {
      if (node.type == NodeType.group && node.payload is GroupPayload) {
        final group = node.payload as GroupPayload;
        for (final childId in group.childNodeIds) {
          if (childId != node.id &&
              byId.containsKey(childId) &&
              !parentById.containsKey(childId)) {
            parentById[childId] = node.id;
          }
        }
      }
    }
    return parentById;
  }

  /// Returns all descendant node IDs under [rootIds] (excluding [rootIds] themselves).
  static Set<String> collectDescendantIds(
    List<CanvasNode> nodes,
    Iterable<String> rootIds,
  ) {
    final parentById = resolveParentMap(nodes);
    final childrenByParent = <String, List<String>>{};
    for (final entry in parentById.entries) {
      childrenByParent.putIfAbsent(entry.value, () => []).add(entry.key);
    }
    final roots = rootIds.toSet();
    final descendants = <String>{};
    final queue = <String>[...roots];
    var cursor = 0;
    while (cursor < queue.length) {
      final current = queue[cursor++];
      for (final childId in childrenByParent[current] ?? const <String>[]) {
        if (!roots.contains(childId) && descendants.add(childId)) {
          queue.add(childId);
        }
      }
    }
    return descendants;
  }

  static NodePayload _scalePayloadForMotion(
    CanvasNode node, {
    required double scaledW,
    required double scaledH,
    required double scale,
  }) {
    if ((scale - 1.0).abs() <= 1e-4) return node.payload;
    final scaleX = node.width > 1e-4 ? scaledW / node.width : scale;
    final scaleY = node.height > 1e-4 ? scaledH / node.height : scale;
    final avgScale = ((scaleX + scaleY) * 0.5).clamp(0.05, 16.0);
    final payload = node.payload;
    if (payload is DrawingPayload) {
      return payload.copyWith(
        points: payload.points
            .map((p) => Offset(p.dx * scaleX, p.dy * scaleY))
            .toList(growable: false),
        cutouts: payload.cutouts.isEmpty
            ? payload.cutouts
            : payload.cutouts
                  .map(
                    (c) => EraserCutout(
                      position: Offset(
                        c.position.dx * scaleX,
                        c.position.dy * scaleY,
                      ),
                      radius: math.max(0.5, c.radius * avgScale),
                    ),
                  )
                  .toList(growable: false),
        strokeWidth: (payload.strokeWidth * avgScale).clamp(0.5, 400.0),
      );
    }
    if (payload is VectorPathPayload) {
      BezierPoint scaleBezier(BezierPoint bp) => bp.copyWith(
        point: Offset(bp.point.dx * scaleX, bp.point.dy * scaleY),
        handleIn: Offset(bp.handleIn.dx * scaleX, bp.handleIn.dy * scaleY),
        handleOut: Offset(bp.handleOut.dx * scaleX, bp.handleOut.dy * scaleY),
        cornerRadius: bp.cornerRadius * avgScale,
      );
      return payload.copyWith(
        points: payload.points.map(scaleBezier).toList(growable: false),
        subpaths: payload.subpaths.isEmpty
            ? payload.subpaths
            : payload.subpaths
                  .map((sp) => sp.map(scaleBezier).toList(growable: false))
                  .toList(growable: false),
        strokeWidth: payload.strokeWidth > 0
            ? (payload.strokeWidth * avgScale).clamp(0.25, 400.0)
            : 0.0,
      );
    }
    return payload;
  }

  /// Applies keyframe transforms and clip visibility at [state.playheadSeconds]
  /// to matching nodes and propagates ancestor/group transforms down the tree.
  static List<CanvasNode> evaluateNodes(
    List<CanvasNode> baseNodes,
    MotionTimelineState state, {
    double? overrideTimeSeconds,
  }) {
    if (state.tracks.isEmpty || baseNodes.isEmpty) return baseNodes;
    final t = (overrideTimeSeconds ?? state.playheadSeconds).clamp(
      0.0,
      state.durationSeconds,
    );
    final anySolo = state.hasAnySoloTrack;
    final byId = {for (final node in baseNodes) node.id: node};
    final parentById = resolveParentMap(baseNodes);
    final resolvedTransforms = <String, _MotionTransform2D>{};
    final visiting = <String>{};

    _MotionTransform2D localTransformFor(CanvasNode node) {
      final track = state.tracks[node.id];
      if (track == null || track.isEmpty) return _MotionTransform2D.identity;
      if (track.muted || (anySolo && !track.solo)) {
        return _MotionTransform2D.identity;
      }
      if (!track.isVisibleAt(t)) {
        return const _MotionTransform2D(visible: false);
      }
      if (track.keyframes.isEmpty) return _MotionTransform2D.identity;
      final sample = track.sampleAt(t);
      return _MotionTransform2D.fromSample(
        pivot: node.bounds.center,
        dx: sample.dx,
        dy: sample.dy,
        scale: sample.scale,
        angleRad: sample.rotationDeg * math.pi / 180.0,
        opacity: sample.opacity,
        visible: true,
      );
    }

    _MotionTransform2D resolveTotalTransform(String nodeId) {
      final cached = resolvedTransforms[nodeId];
      if (cached != null) return cached;
      final node = byId[nodeId];
      if (node == null || !visiting.add(nodeId)) {
        return _MotionTransform2D.identity;
      }
      final parentId = parentById[nodeId];
      final parentTransform = parentId != null
          ? resolveTotalTransform(parentId)
          : _MotionTransform2D.identity;
      final localTransform = localTransformFor(node);
      final total = parentTransform.compose(localTransform);
      visiting.remove(nodeId);
      resolvedTransforms[nodeId] = total;
      return total;
    }

    var mutated = false;
    final evaluated = List<CanvasNode>.generate(baseNodes.length, (index) {
      final node = baseNodes[index];
      final total = resolveTotalTransform(node.id);
      if (total.isIdentity) return node;
      mutated = true;
      if (!total.visible) {
        return node.copyWith(visible: false);
      }
      final newCenter = total.transformPoint(node.bounds.center);
      final minDim =
          (node.payload is DrawingPayload || node.payload is VectorPathPayload)
          ? 1.0
          : 4.0;
      final scaledW = math.max(minDim, node.width * total.scale);
      final scaledH = math.max(minDim, node.height * total.scale);
      final scaledPayload = _scalePayloadForMotion(
        node,
        scaledW: scaledW,
        scaledH: scaledH,
        scale: total.scale,
      );
      return node.copyWith(
        x: newCenter.dx - (scaledW / 2),
        y: newCenter.dy - (scaledH / 2),
        width: scaledW,
        height: scaledH,
        rotation: node.rotation + total.angleRad,
        opacity: (node.opacity * total.opacity).clamp(0.0, 1.0),
        payload: scaledPayload,
      );
    }, growable: false);
    return mutated ? evaluated : baseNodes;
  }

  /// Evaluates a single [baseNode] at [timeSeconds].
  static CanvasNode evaluateSingleNode(
    CanvasNode baseNode,
    MotionTimelineState state, {
    double? overrideTimeSeconds,
  }) {
    final list = evaluateNodes(
      [baseNode],
      state,
      overrideTimeSeconds: overrideTimeSeconds,
    );
    return list.first;
  }

  /// Computes world-space trajectory curves for animated nodes so [CanvasPainter]
  /// can render visual motion paths with easing-spaced velocity dots.
  static List<MotionPathPreview> computeMotionPaths(
    List<CanvasNode> baseNodes,
    MotionTimelineState state, {
    Set<String> selectedNodeIds = const {},
    int samplesPerSegment = 14,
  }) {
    if (!state.showMotionPaths || state.tracks.isEmpty) return const [];
    final anySolo = state.hasAnySoloTrack;
    final paths = <MotionPathPreview>[];
    for (final node in baseNodes) {
      if (!node.visible) continue;
      final track = state.tracks[node.id];
      if (track == null ||
          track.muted ||
          (anySolo && !track.solo) ||
          track.keyframes.length < 2) {
        continue;
      }
      final baseCenter = node.bounds.center;
      final keyPoints = <Offset>[
        for (final k in track.keyframes)
          Offset(baseCenter.dx + k.dx, baseCenter.dy + k.dy),
      ];
      final hasMovement = keyPoints.any(
        (p) => (p - keyPoints.first).distance > 1.5,
      );
      if (!hasMovement) continue;

      final samples = <Offset>[];
      for (var i = 0; i < track.keyframes.length - 1; i++) {
        final a = track.keyframes[i];
        final b = track.keyframes[i + 1];
        for (var s = 0; s <= samplesPerSegment; s++) {
          if (i > 0 && s == 0) continue;
          final rawT = s / samplesPerSegment;
          final t = b.easing.evaluate(rawT);
          samples.add(
            Offset(
              baseCenter.dx + a.dx + (b.dx - a.dx) * t,
              baseCenter.dy + a.dy + (b.dy - a.dy) * t,
            ),
          );
        }
      }
      paths.add(
        MotionPathPreview(
          nodeId: node.id,
          samples: List.unmodifiable(samples),
          keyframePoints: List.unmodifiable(keyPoints),
          selected: selectedNodeIds.contains(node.id),
        ),
      );
    }
    return List.unmodifiable(paths);
  }

  /// Generates curated keyframes for a [MotionPreset] anchored inside [durationSeconds].
  static NodeMotionTrack buildPresetTrack(
    String nodeId,
    MotionPreset preset, {
    double durationSeconds = 6.0,
    double startOffsetSeconds = 0.0,
  }) {
    final start = startOffsetSeconds
        .clamp(0.0, math.max(0.0, durationSeconds - 0.2))
        .toDouble();
    final available = math.max(0.2, durationSeconds - start);
    final end = start + math.min(available, 1.8);
    final mid = start + (end - start) * 0.5;
    final keyframes = switch (preset) {
      MotionPreset.fadeSlideUp => [
        MotionKeyframe(
          timeSeconds: start,
          dy: 36.0,
          opacity: 0.0,
          easing: MotionEasing.linear,
        ),
        MotionKeyframe(
          timeSeconds: end,
          dy: 0.0,
          opacity: 1.0,
          easing: MotionEasing.easeOut,
        ),
      ],
      MotionPreset.fadeIn => [
        MotionKeyframe(
          timeSeconds: start,
          opacity: 0.0,
          easing: MotionEasing.linear,
        ),
        MotionKeyframe(
          timeSeconds: start + math.min(available, 1.2),
          opacity: 1.0,
          easing: MotionEasing.easeOut,
        ),
      ],
      MotionPreset.bouncePop => [
        MotionKeyframe(
          timeSeconds: start,
          scale: 0.6,
          opacity: 0.15,
          easing: MotionEasing.linear,
        ),
        MotionKeyframe(
          timeSeconds: end,
          scale: 1.0,
          opacity: 1.0,
          easing: MotionEasing.spring,
        ),
      ],
      MotionPreset.pulseScale => [
        MotionKeyframe(timeSeconds: start, scale: 1.0),
        MotionKeyframe(
          timeSeconds: mid,
          scale: 1.16,
          easing: MotionEasing.easeInOut,
        ),
        MotionKeyframe(
          timeSeconds: end,
          scale: 1.0,
          easing: MotionEasing.easeInOut,
        ),
      ],
      MotionPreset.orbitSpin => [
        MotionKeyframe(timeSeconds: start, rotationDeg: 0.0),
        MotionKeyframe(
          timeSeconds: start + math.min(available, 2.4),
          rotationDeg: 360.0,
          easing: MotionEasing.easeInOut,
        ),
      ],
      MotionPreset.driftHorizontal => [
        MotionKeyframe(timeSeconds: start, dx: -48.0),
        MotionKeyframe(
          timeSeconds: mid,
          dx: 48.0,
          easing: MotionEasing.easeInOut,
        ),
        MotionKeyframe(
          timeSeconds: end,
          dx: 0.0,
          easing: MotionEasing.easeInOut,
        ),
      ],
      MotionPreset.slideLeft => [
        MotionKeyframe(
          timeSeconds: start,
          dx: 84.0,
          opacity: 0.0,
          easing: MotionEasing.linear,
        ),
        MotionKeyframe(
          timeSeconds: end,
          dx: 0.0,
          opacity: 1.0,
          easing: MotionEasing.easeOut,
        ),
      ],
      MotionPreset.floatBob => [
        MotionKeyframe(timeSeconds: start, dy: 0.0),
        MotionKeyframe(
          timeSeconds: mid,
          dy: -24.0,
          easing: MotionEasing.easeInOut,
        ),
        MotionKeyframe(
          timeSeconds: end,
          dy: 0.0,
          easing: MotionEasing.easeInOut,
        ),
      ],
      MotionPreset.zoomOut => [
        MotionKeyframe(
          timeSeconds: start,
          scale: 1.35,
          opacity: 0.0,
          easing: MotionEasing.linear,
        ),
        MotionKeyframe(
          timeSeconds: end,
          scale: 1.0,
          opacity: 1.0,
          easing: MotionEasing.easeOut,
        ),
      ],
      MotionPreset.shake => () {
        final span = math.min(available, 0.8);
        return [
          MotionKeyframe(timeSeconds: start, dx: 0.0),
          MotionKeyframe(
            timeSeconds: start + span * 0.2,
            dx: -14.0,
            easing: MotionEasing.easeInOut,
          ),
          MotionKeyframe(
            timeSeconds: start + span * 0.4,
            dx: 14.0,
            easing: MotionEasing.easeInOut,
          ),
          MotionKeyframe(
            timeSeconds: start + span * 0.6,
            dx: -9.0,
            easing: MotionEasing.easeInOut,
          ),
          MotionKeyframe(
            timeSeconds: start + span * 0.8,
            dx: 6.0,
            easing: MotionEasing.easeInOut,
          ),
          MotionKeyframe(
            timeSeconds: start + span,
            dx: 0.0,
            easing: MotionEasing.easeOut,
          ),
        ];
      }(),
    };
    return NodeMotionTrack(
      nodeId: nodeId,
      keyframes: List.unmodifiable(keyframes),
    );
  }
}
