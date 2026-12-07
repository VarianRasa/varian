import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/models/node.dart';

/// Interpolation curve applied between adjacent motion keyframes.
enum MotionEasing {
  linear('Linear'),
  easeInOut('Ease In-Out'),
  easeOut('Ease Out'),
  spring('Spring');

  final String label;

  const MotionEasing(this.label);

  double evaluate(double rawT) {
    final t = rawT.clamp(0.0, 1.0);
    return switch (this) {
      MotionEasing.linear => t,
      MotionEasing.easeInOut =>
        t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2,
      MotionEasing.easeOut => 1 - math.pow(1 - t, 3).toDouble(),
      MotionEasing.spring => () {
        if (t == 0.0 || t == 1.0) return t;
        const period = 0.42;
        return math.pow(2, -10 * t).toDouble() *
                math.sin((t - period / 4) * (2 * math.pi) / period) +
            1.0;
      }(),
    };
  }
}

/// One-click animation presets that populate keyframes for a selected node.
enum MotionPreset {
  fadeSlideUp('Fade Up'),
  bouncePop('Pop In'),
  pulseScale('Pulse'),
  orbitSpin('Spin'),
  driftHorizontal('Drift X');

  final String label;

  const MotionPreset(this.label);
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
}

/// Ordered animation keyframes bound to a single [CanvasNode].
@immutable
class NodeMotionTrack {
  final String nodeId;
  final List<MotionKeyframe> keyframes;

  const NodeMotionTrack({required this.nodeId, required this.keyframes});

  NodeMotionTrack withUpsertedKeyframe(
    MotionKeyframe keyframe, {
    double epsilon = 0.05,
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
    return NodeMotionTrack(nodeId: nodeId, keyframes: List.unmodifiable(next));
  }

  NodeMotionTrack withoutKeyframeAt(
    double timeSeconds, {
    double epsilon = 0.05,
  }) {
    final next = keyframes
        .where((k) => (k.timeSeconds - timeSeconds).abs() > epsilon)
        .toList(growable: false);
    return NodeMotionTrack(nodeId: nodeId, keyframes: List.unmodifiable(next));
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
    'keyframes': [for (final k in keyframes) k.toJson()],
  };
}

/// Complete playback, recording, and track state for Motion Studio.
@immutable
class MotionTimelineState {
  final double durationSeconds;
  final int fps;
  final double playheadSeconds;
  final bool isPlaying;
  final bool isLooping;
  final bool isRecording;
  final Map<String, NodeMotionTrack> tracks;

  const MotionTimelineState({
    this.durationSeconds = 6.0,
    this.fps = 30,
    this.playheadSeconds = 0.0,
    this.isPlaying = false,
    this.isLooping = true,
    this.isRecording = false,
    this.tracks = const {},
  });

  MotionTimelineState copyWith({
    double? durationSeconds,
    int? fps,
    double? playheadSeconds,
    bool? isPlaying,
    bool? isLooping,
    bool? isRecording,
    Map<String, NodeMotionTrack>? tracks,
  }) {
    return MotionTimelineState(
      durationSeconds: durationSeconds ?? this.durationSeconds,
      fps: fps ?? this.fps,
      playheadSeconds: (playheadSeconds ?? this.playheadSeconds).clamp(
        0.0,
        durationSeconds ?? this.durationSeconds,
      ),
      isPlaying: isPlaying ?? this.isPlaying,
      isLooping: isLooping ?? this.isLooping,
      isRecording: isRecording ?? this.isRecording,
      tracks: tracks ?? this.tracks,
    );
  }

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert({
    'durationSeconds': durationSeconds,
    'fps': fps,
    'loop': isLooping,
    'tracks': [for (final track in tracks.values) track.toJson()],
  });
}

/// Pure evaluation and preset composition helpers for canvas Motion tracks.
class MotionTimelineEngine {
  const MotionTimelineEngine._();

  /// Applies keyframe transforms at [state.playheadSeconds] to matching nodes.
  static List<CanvasNode> evaluateNodes(
    List<CanvasNode> baseNodes,
    MotionTimelineState state, {
    double? overrideTimeSeconds,
  }) {
    if (state.tracks.isEmpty) return baseNodes;
    final t = (overrideTimeSeconds ?? state.playheadSeconds).clamp(
      0.0,
      state.durationSeconds,
    );
    var mutated = false;
    final evaluated = List<CanvasNode>.generate(baseNodes.length, (index) {
      final node = baseNodes[index];
      final track = state.tracks[node.id];
      if (track == null || track.keyframes.isEmpty) return node;
      mutated = true;
      final sample = track.sampleAt(t);
      final center = node.bounds.center;
      final scaledW = math.max(4.0, node.width * sample.scale);
      final scaledH = math.max(4.0, node.height * sample.scale);
      return node.copyWith(
        x: center.dx - (scaledW / 2) + sample.dx,
        y: center.dy - (scaledH / 2) + sample.dy,
        width: scaledW,
        height: scaledH,
        rotation: node.rotation + (sample.rotationDeg * math.pi / 180.0),
        opacity: (node.opacity * sample.opacity).clamp(0.0, 1.0),
      );
    }, growable: false);
    return mutated ? evaluated : baseNodes;
  }

  /// Generates curated keyframes for a [MotionPreset] anchored inside [durationSeconds].
  static NodeMotionTrack buildPresetTrack(
    String nodeId,
    MotionPreset preset, {
    double durationSeconds = 6.0,
  }) {
    final end = math.min(durationSeconds, 1.8);
    final mid = end * 0.5;
    final keyframes = switch (preset) {
      MotionPreset.fadeSlideUp => [
        const MotionKeyframe(
          timeSeconds: 0.0,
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
      MotionPreset.bouncePop => [
        const MotionKeyframe(
          timeSeconds: 0.0,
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
        const MotionKeyframe(timeSeconds: 0.0, scale: 1.0),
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
        const MotionKeyframe(timeSeconds: 0.0, rotationDeg: 0.0),
        MotionKeyframe(
          timeSeconds: math.min(durationSeconds, 2.4),
          rotationDeg: 360.0,
          easing: MotionEasing.easeInOut,
        ),
      ],
      MotionPreset.driftHorizontal => [
        const MotionKeyframe(timeSeconds: 0.0, dx: -48.0),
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
    };
    return NodeMotionTrack(
      nodeId: nodeId,
      keyframes: List.unmodifiable(keyframes),
    );
  }
}
