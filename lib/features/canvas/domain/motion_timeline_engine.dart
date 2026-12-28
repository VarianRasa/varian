import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/models/drawing_payload.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/vector_path_payload.dart';

/// Custom cubic-bezier timing function defined by control points
/// `(x1, y1)` and `(x2, y2)`, matching CSS `cubic-bezier()` and Lottie curves.
@immutable
class MotionCubicBezier {
  final double x1;
  final double y1;
  final double x2;
  final double y2;

  const MotionCubicBezier(this.x1, this.y1, this.x2, this.y2);

  static const MotionCubicBezier linear = MotionCubicBezier(0.0, 0.0, 1.0, 1.0);
  static const MotionCubicBezier ease = MotionCubicBezier(0.25, 0.1, 0.25, 1.0);
  static const MotionCubicBezier easeIn = MotionCubicBezier(
    0.42,
    0.0,
    1.0,
    1.0,
  );
  static const MotionCubicBezier easeOut = MotionCubicBezier(
    0.0,
    0.0,
    0.58,
    1.0,
  );
  static const MotionCubicBezier easeInOut = MotionCubicBezier(
    0.42,
    0.0,
    0.58,
    1.0,
  );
  static const MotionCubicBezier snappy = MotionCubicBezier(
    0.175,
    0.885,
    0.32,
    1.1,
  );
  static const MotionCubicBezier smooth = MotionCubicBezier(
    0.19,
    1.0,
    0.22,
    1.0,
  );

  /// Evaluates `y(u)` where `x(u) = rawT` using Newton-Raphson with binary-search fallback.
  double evaluate(double rawT) {
    final t = rawT.clamp(0.0, 1.0);
    if (t <= 0.0) return 0.0;
    if (t >= 1.0) return 1.0;

    final cx1 = x1.clamp(0.0, 1.0);
    final cx2 = x2.clamp(0.0, 1.0);
    final ax = 1.0 - 3.0 * cx2 + 3.0 * cx1;
    final bx = 3.0 * cx2 - 6.0 * cx1;
    final cx = 3.0 * cx1;

    final ay = 1.0 - 3.0 * y2 + 3.0 * y1;
    final by = 3.0 * y2 - 6.0 * y1;
    final cy = 3.0 * y1;

    double sampleX(double u) => ((ax * u + bx) * u + cx) * u;
    double sampleDerivX(double u) => (3.0 * ax * u + 2.0 * bx) * u + cx;
    double sampleY(double u) => ((ay * u + by) * u + cy) * u;

    var lo = 0.0;
    var hi = 1.0;
    var u = t;

    // Try fast Newton-Raphson iterations first while keeping the search bracket tight.
    for (var i = 0; i < 8; i++) {
      final err = sampleX(u) - t;
      if (err.abs() <= 1e-6) {
        return sampleY(u);
      }
      if (err < 0.0) {
        lo = u;
      } else {
        hi = u;
      }
      final deriv = sampleDerivX(u);
      if (deriv.abs() < 1e-6) break;
      final next = u - err / deriv;
      if (next <= lo || next >= hi) {
        u = 0.5 * (lo + hi);
      } else {
        u = next;
      }
    }

    // Guaranteed convergence via binary search on [lo, hi].
    for (var i = 0; i < 24; i++) {
      final err = sampleX(u) - t;
      if (err.abs() <= 1e-6 || (hi - lo) <= 1e-7) {
        break;
      }
      if (err < 0.0) {
        lo = u;
      } else {
        hi = u;
      }
      u = 0.5 * (lo + hi);
    }

    return sampleY(u);
  }

  MotionCubicBezier copyWith({double? x1, double? y1, double? x2, double? y2}) {
    return MotionCubicBezier(
      x1 ?? this.x1,
      y1 ?? this.y1,
      x2 ?? this.x2,
      y2 ?? this.y2,
    );
  }

  Map<String, dynamic> toJson() => {
    'x1': double.parse(x1.toStringAsFixed(3)),
    'y1': double.parse(y1.toStringAsFixed(3)),
    'x2': double.parse(x2.toStringAsFixed(3)),
    'y2': double.parse(y2.toStringAsFixed(3)),
  };

  factory MotionCubicBezier.fromJson(Map<String, dynamic> json) {
    double readNum(String key, double fallback, double min, double max) {
      final v = json[key];
      return v is num && v.isFinite
          ? v.toDouble().clamp(min, max).toDouble()
          : fallback;
    }

    return MotionCubicBezier(
      readNum('x1', 0.42, 0.0, 1.0),
      readNum('y1', 0.0, -2.0, 3.0),
      readNum('x2', 0.58, 0.0, 1.0),
      readNum('y2', 1.0, -2.0, 3.0),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MotionCubicBezier &&
      (other.x1 - x1).abs() <= 1e-4 &&
      (other.y1 - y1).abs() <= 1e-4 &&
      (other.x2 - x2).abs() <= 1e-4 &&
      (other.y2 - y2).abs() <= 1e-4;

  @override
  int get hashCode => Object.hash(
    (x1 * 1000).round(),
    (y1 * 1000).round(),
    (x2 * 1000).round(),
    (y2 * 1000).round(),
  );

  @override
  String toString() =>
      'MotionCubicBezier(${x1.toStringAsFixed(2)}, ${y1.toStringAsFixed(2)}, ${x2.toStringAsFixed(2)}, ${y2.toStringAsFixed(2)})';
}

/// Physical damped spring parameters (`m x'' + c x' + k x = 0`).
@immutable
class MotionSpringParams {
  final double mass;
  final double stiffness;
  final double damping;

  const MotionSpringParams({
    this.mass = 1.0,
    this.stiffness = 180.0,
    this.damping = 18.0,
  });

  static const MotionSpringParams standard = MotionSpringParams();

  /// Analytical closed-form damped harmonic oscillator response in `[0, 1]`
  /// (values may overshoot above `1.0` when underdamped).
  double evaluate(double rawT) {
    final t = rawT.clamp(0.0, 1.0);
    if (t <= 0.0) return 0.0;
    if (t >= 1.0) return 1.0;

    final m = math.max(0.05, mass);
    final k = math.max(1.0, stiffness);
    final c = math.max(0.1, damping);
    final w0 = math.sqrt(k / m);
    final zeta = c / (2.0 * math.sqrt(k * m));

    if (zeta < 1.0 - 1e-4) {
      final wd = w0 * math.sqrt(1.0 - zeta * zeta);
      final decay = math.exp(-zeta * w0 * t);
      final displacement =
          decay * (math.cos(wd * t) + (zeta * w0 / wd) * math.sin(wd * t));
      return 1.0 - displacement;
    }
    if ((zeta - 1.0).abs() <= 1e-4) {
      final displacement = math.exp(-w0 * t) * (1.0 + w0 * t);
      return 1.0 - displacement;
    }
    final s = w0 * math.sqrt(zeta * zeta - 1.0);
    final r1 = -zeta * w0 + s;
    final r2 = -zeta * w0 - s;
    final displacement =
        (r2 * math.exp(r1 * t) - r1 * math.exp(r2 * t)) / (r2 - r1);
    return 1.0 - displacement;
  }

  MotionSpringParams copyWith({
    double? mass,
    double? stiffness,
    double? damping,
  }) {
    return MotionSpringParams(
      mass: (mass ?? this.mass).clamp(0.1, 20.0).toDouble(),
      stiffness: (stiffness ?? this.stiffness).clamp(10.0, 2000.0).toDouble(),
      damping: (damping ?? this.damping).clamp(0.5, 200.0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'mass': double.parse(mass.toStringAsFixed(2)),
    'stiffness': double.parse(stiffness.toStringAsFixed(1)),
    'damping': double.parse(damping.toStringAsFixed(2)),
  };

  factory MotionSpringParams.fromJson(Map<String, dynamic> json) {
    double readNum(String key, double fallback, double min, double max) {
      final v = json[key];
      return v is num && v.isFinite
          ? v.toDouble().clamp(min, max).toDouble()
          : fallback;
    }

    return MotionSpringParams(
      mass: readNum('mass', 1.0, 0.1, 20.0),
      stiffness: readNum('stiffness', 180.0, 10.0, 2000.0),
      damping: readNum('damping', 18.0, 0.5, 200.0),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MotionSpringParams &&
      (other.mass - mass).abs() <= 1e-3 &&
      (other.stiffness - stiffness).abs() <= 1e-2 &&
      (other.damping - damping).abs() <= 1e-2;

  @override
  int get hashCode => Object.hash(
    (mass * 100).round(),
    (stiffness * 10).round(),
    (damping * 100).round(),
  );
}

/// Interpolation curve applied between adjacent motion keyframes.
enum MotionEasing {
  linear('Linear'),
  easeIn('Ease In'),
  easeOut('Ease Out'),
  easeInOut('Ease In-Out'),
  spring('Spring'),
  bounce('Bounce'),
  step('Hold'),
  cubicBezier('Cubic Bezier');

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

  double evaluate(
    double rawT, {
    MotionCubicBezier? cubicBezier,
    MotionSpringParams? springParams,
  }) {
    final t = rawT.clamp(0.0, 1.0);
    return switch (this) {
      MotionEasing.linear => t,
      MotionEasing.easeIn => t * t * t,
      MotionEasing.easeOut => 1 - math.pow(1 - t, 3).toDouble(),
      MotionEasing.easeInOut =>
        t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2,
      MotionEasing.spring => () {
        if (springParams != null) {
          return springParams.evaluate(t);
        }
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
      MotionEasing.cubicBezier =>
        (cubicBezier ?? MotionCubicBezier.easeInOut).evaluate(t),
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
  final double? scaleX;
  final double? scaleY;
  final double skewX;
  final double skewY;
  final double pivotX;
  final double pivotY;
  final double rotationDeg;
  final double opacity;
  final int? fillColorArgb;
  final int? strokeColorArgb;
  final double? cornerRadius;
  final double? blurSigma;
  final double trimStart;
  final double trimEnd;
  final MotionEasing easing;
  final MotionCubicBezier? cubicBezier;
  final MotionSpringParams? springParams;

  const MotionKeyframe({
    required this.timeSeconds,
    this.dx = 0.0,
    this.dy = 0.0,
    this.scale = 1.0,
    this.scaleX,
    this.scaleY,
    this.skewX = 0.0,
    this.skewY = 0.0,
    this.pivotX = 0.5,
    this.pivotY = 0.5,
    this.rotationDeg = 0.0,
    this.opacity = 1.0,
    this.fillColorArgb,
    this.strokeColorArgb,
    this.cornerRadius,
    this.blurSigma,
    this.trimStart = 0.0,
    this.trimEnd = 1.0,
    this.easing = MotionEasing.easeInOut,
    this.cubicBezier,
    this.springParams,
  });

  static const MotionKeyframe identity = MotionKeyframe(timeSeconds: 0.0);

  double get effectiveScaleX => scaleX ?? scale;
  double get effectiveScaleY => scaleY ?? scale;

  bool get hasStyleOrTrimOverrides =>
      fillColorArgb != null ||
      strokeColorArgb != null ||
      cornerRadius != null ||
      blurSigma != null ||
      trimStart > 1e-4 ||
      trimEnd < 1.0 - 1e-4 ||
      skewX.abs() > 1e-4 ||
      skewY.abs() > 1e-4;

  MotionKeyframe copyWith({
    double? timeSeconds,
    double? dx,
    double? dy,
    double? scale,
    Object? scaleX = _sentinel,
    Object? scaleY = _sentinel,
    double? skewX,
    double? skewY,
    double? pivotX,
    double? pivotY,
    double? rotationDeg,
    double? opacity,
    Object? fillColorArgb = _sentinel,
    Object? strokeColorArgb = _sentinel,
    Object? cornerRadius = _sentinel,
    Object? blurSigma = _sentinel,
    double? trimStart,
    double? trimEnd,
    MotionEasing? easing,
    Object? cubicBezier = _sentinel,
    Object? springParams = _sentinel,
  }) {
    return MotionKeyframe(
      timeSeconds: timeSeconds ?? this.timeSeconds,
      dx: dx ?? this.dx,
      dy: dy ?? this.dy,
      scale: scale ?? this.scale,
      scaleX: identical(scaleX, _sentinel) ? this.scaleX : scaleX as double?,
      scaleY: identical(scaleY, _sentinel) ? this.scaleY : scaleY as double?,
      skewX: skewX ?? this.skewX,
      skewY: skewY ?? this.skewY,
      pivotX: pivotX ?? this.pivotX,
      pivotY: pivotY ?? this.pivotY,
      rotationDeg: rotationDeg ?? this.rotationDeg,
      opacity: opacity ?? this.opacity,
      fillColorArgb: identical(fillColorArgb, _sentinel)
          ? this.fillColorArgb
          : fillColorArgb as int?,
      strokeColorArgb: identical(strokeColorArgb, _sentinel)
          ? this.strokeColorArgb
          : strokeColorArgb as int?,
      cornerRadius: identical(cornerRadius, _sentinel)
          ? this.cornerRadius
          : cornerRadius as double?,
      blurSigma: identical(blurSigma, _sentinel)
          ? this.blurSigma
          : blurSigma as double?,
      trimStart: trimStart ?? this.trimStart,
      trimEnd: trimEnd ?? this.trimEnd,
      easing: easing ?? this.easing,
      cubicBezier: identical(cubicBezier, _sentinel)
          ? this.cubicBezier
          : cubicBezier as MotionCubicBezier?,
      springParams: identical(springParams, _sentinel)
          ? this.springParams
          : springParams as MotionSpringParams?,
    );
  }

  Map<String, dynamic> toJson() => {
    'timeSeconds': double.parse(timeSeconds.toStringAsFixed(3)),
    'dx': double.parse(dx.toStringAsFixed(2)),
    'dy': double.parse(dy.toStringAsFixed(2)),
    'scale': double.parse(scale.toStringAsFixed(3)),
    if (scaleX != null) 'scaleX': double.parse(scaleX!.toStringAsFixed(3)),
    if (scaleY != null) 'scaleY': double.parse(scaleY!.toStringAsFixed(3)),
    if (skewX.abs() > 1e-4) 'skewX': double.parse(skewX.toStringAsFixed(2)),
    if (skewY.abs() > 1e-4) 'skewY': double.parse(skewY.toStringAsFixed(2)),
    if ((pivotX - 0.5).abs() > 1e-4)
      'pivotX': double.parse(pivotX.toStringAsFixed(3)),
    if ((pivotY - 0.5).abs() > 1e-4)
      'pivotY': double.parse(pivotY.toStringAsFixed(3)),
    'rotationDeg': double.parse(rotationDeg.toStringAsFixed(2)),
    'opacity': double.parse(opacity.toStringAsFixed(3)),
    if (fillColorArgb != null) 'fillColorArgb': fillColorArgb,
    if (strokeColorArgb != null) 'strokeColorArgb': strokeColorArgb,
    if (cornerRadius != null)
      'cornerRadius': double.parse(cornerRadius!.toStringAsFixed(2)),
    if (blurSigma != null)
      'blurSigma': double.parse(blurSigma!.toStringAsFixed(2)),
    if (trimStart.abs() > 1e-4)
      'trimStart': double.parse(trimStart.toStringAsFixed(4)),
    if ((trimEnd - 1.0).abs() > 1e-4)
      'trimEnd': double.parse(trimEnd.toStringAsFixed(4)),
    'easing': easing.name,
    if (cubicBezier != null) 'cubicBezier': cubicBezier!.toJson(),
    if (springParams != null) 'springParams': springParams!.toJson(),
  };

  factory MotionKeyframe.fromJson(Map<String, dynamic> json) {
    double readNum(String key, double fallback) {
      final value = json[key];
      return value is num && value.isFinite ? value.toDouble() : fallback;
    }

    double? readNullableNum(String key, double min, double max) {
      final value = json[key];
      return value is num && value.isFinite
          ? value.toDouble().clamp(min, max).toDouble()
          : null;
    }

    int? readNullableInt(String key) {
      final value = json[key];
      return value is num && value.isFinite ? value.toInt() : null;
    }

    final rawBezier = json['cubicBezier'];
    final rawSpring = json['springParams'];

    return MotionKeyframe(
      timeSeconds: readNum('timeSeconds', 0.0).clamp(0.0, 120.0),
      dx: readNum('dx', 0.0),
      dy: readNum('dy', 0.0),
      scale: readNum('scale', 1.0).clamp(0.05, 6.0),
      scaleX: readNullableNum('scaleX', 0.05, 6.0),
      scaleY: readNullableNum('scaleY', 0.05, 6.0),
      skewX: readNum('skewX', 0.0).clamp(-85.0, 85.0),
      skewY: readNum('skewY', 0.0).clamp(-85.0, 85.0),
      pivotX: readNum('pivotX', 0.5).clamp(-2.0, 3.0),
      pivotY: readNum('pivotY', 0.5).clamp(-2.0, 3.0),
      rotationDeg: readNum('rotationDeg', 0.0),
      opacity: readNum('opacity', 1.0).clamp(0.0, 1.0),
      fillColorArgb: readNullableInt('fillColorArgb'),
      strokeColorArgb: readNullableInt('strokeColorArgb'),
      cornerRadius: readNullableNum('cornerRadius', 0.0, 500.0),
      blurSigma: readNullableNum('blurSigma', 0.0, 120.0),
      trimStart: readNum('trimStart', 0.0).clamp(0.0, 1.0),
      trimEnd: readNum('trimEnd', 1.0).clamp(0.0, 1.0),
      easing: MotionEasing.fromName(json['easing']),
      cubicBezier: rawBezier is Map
          ? MotionCubicBezier.fromJson(Map<String, dynamic>.from(rawBezier))
          : null,
      springParams: rawSpring is Map
          ? MotionSpringParams.fromJson(Map<String, dynamic>.from(rawSpring))
          : null,
    );
  }

  static const Object _sentinel = Object();
}

/// Pinned audio lane metadata, waveform envelope, and beat markers on the Motion timeline.
@immutable
class MotionAudioTrack {
  final String id;
  final String name;
  final String? nodeId;
  final String? artifactRef;
  final double startTime;
  final double durationSeconds;
  final double trimStartSeconds;
  final double volume;
  final bool muted;
  final List<double> waveformSamples;
  final List<double> beatMarkers;

  const MotionAudioTrack({
    required this.id,
    required this.name,
    this.nodeId,
    this.artifactRef,
    this.startTime = 0.0,
    this.durationSeconds = 6.0,
    this.trimStartSeconds = 0.0,
    this.volume = 1.0,
    this.muted = false,
    this.waveformSamples = const [],
    this.beatMarkers = const [],
  });

  MotionAudioTrack copyWith({
    String? id,
    String? name,
    Object? nodeId = _sentinel,
    Object? artifactRef = _sentinel,
    double? startTime,
    double? durationSeconds,
    double? trimStartSeconds,
    double? volume,
    bool? muted,
    List<double>? waveformSamples,
    List<double>? beatMarkers,
  }) {
    return MotionAudioTrack(
      id: id ?? this.id,
      name: name ?? this.name,
      nodeId: identical(nodeId, _sentinel) ? this.nodeId : nodeId as String?,
      artifactRef: identical(artifactRef, _sentinel)
          ? this.artifactRef
          : artifactRef as String?,
      startTime: (startTime ?? this.startTime).clamp(0.0, 120.0).toDouble(),
      durationSeconds: (durationSeconds ?? this.durationSeconds)
          .clamp(0.1, 120.0)
          .toDouble(),
      trimStartSeconds: (trimStartSeconds ?? this.trimStartSeconds)
          .clamp(0.0, 120.0)
          .toDouble(),
      volume: (volume ?? this.volume).clamp(0.0, 1.0).toDouble(),
      muted: muted ?? this.muted,
      waveformSamples: waveformSamples ?? this.waveformSamples,
      beatMarkers: beatMarkers ?? this.beatMarkers,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (nodeId != null) 'nodeId': nodeId,
    if (artifactRef != null) 'artifactRef': artifactRef,
    if (startTime > 1e-4)
      'startTime': double.parse(startTime.toStringAsFixed(3)),
    'durationSeconds': double.parse(durationSeconds.toStringAsFixed(3)),
    if (trimStartSeconds > 1e-4)
      'trimStartSeconds': double.parse(trimStartSeconds.toStringAsFixed(3)),
    if ((volume - 1.0).abs() > 1e-3)
      'volume': double.parse(volume.toStringAsFixed(3)),
    if (muted) 'muted': true,
    if (waveformSamples.isNotEmpty)
      'waveformSamples': [
        for (final s in waveformSamples)
          double.parse(s.clamp(0.0, 1.0).toStringAsFixed(3)),
      ],
    if (beatMarkers.isNotEmpty)
      'beatMarkers': [
        for (final m in beatMarkers) double.parse(m.toStringAsFixed(3)),
      ],
  };

  factory MotionAudioTrack.fromJson(Map<String, dynamic> json) {
    double readNum(String key, double fallback, double min, double max) {
      final v = json[key];
      return v is num && v.isFinite
          ? v.toDouble().clamp(min, max).toDouble()
          : fallback;
    }

    final rawSamples = json['waveformSamples'];
    final samples = <double>[
      if (rawSamples is List)
        for (final item in rawSamples.take(1024))
          if (item is num && item.isFinite)
            item.toDouble().clamp(0.0, 1.0).toDouble(),
    ];
    final rawBeats = json['beatMarkers'];
    final beats = <double>[
      if (rawBeats is List)
        for (final item in rawBeats.take(512))
          if (item is num && item.isFinite)
            item.toDouble().clamp(0.0, 120.0).toDouble(),
    ]..sort();

    return MotionAudioTrack(
      id: (json['id'] as String? ?? '').trim(),
      name: (json['name'] as String? ?? 'Audio').trim(),
      nodeId: json['nodeId'] as String?,
      artifactRef: json['artifactRef'] as String?,
      startTime: readNum('startTime', 0.0, 0.0, 120.0),
      durationSeconds: readNum('durationSeconds', 6.0, 0.1, 120.0),
      trimStartSeconds: readNum('trimStartSeconds', 0.0, 0.0, 120.0),
      volume: readNum('volume', 1.0, 0.0, 1.0),
      muted: json['muted'] == true,
      waveformSamples: List.unmodifiable(samples),
      beatMarkers: List.unmodifiable(beats),
    );
  }

  static const Object _sentinel = Object();
}

/// Named Rive-style playback range on the Motion timeline for interactive state triggers.
@immutable
class MotionStateRange {
  final String id;
  final String name;
  final double startSeconds;
  final double endSeconds;
  final bool loop;
  final String? nextStateId;

  const MotionStateRange({
    required this.id,
    required this.name,
    required this.startSeconds,
    required this.endSeconds,
    this.loop = false,
    this.nextStateId,
  });

  MotionStateRange copyWith({
    String? id,
    String? name,
    double? startSeconds,
    double? endSeconds,
    bool? loop,
    Object? nextStateId = _sentinel,
  }) {
    final nextStart = (startSeconds ?? this.startSeconds)
        .clamp(0.0, 120.0)
        .toDouble();
    final nextEnd = (endSeconds ?? this.endSeconds)
        .clamp(nextStart, 120.0)
        .toDouble();
    return MotionStateRange(
      id: id ?? this.id,
      name: name ?? this.name,
      startSeconds: nextStart,
      endSeconds: nextEnd,
      loop: loop ?? this.loop,
      nextStateId: identical(nextStateId, _sentinel)
          ? this.nextStateId
          : nextStateId as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'startSeconds': double.parse(startSeconds.toStringAsFixed(3)),
    'endSeconds': double.parse(endSeconds.toStringAsFixed(3)),
    if (loop) 'loop': true,
    if (nextStateId != null) 'nextStateId': nextStateId,
  };

  factory MotionStateRange.fromJson(Map<String, dynamic> json) {
    double readNum(String key, double fallback) {
      final v = json[key];
      return v is num && v.isFinite
          ? v.toDouble().clamp(0.0, 120.0).toDouble()
          : fallback;
    }

    final start = readNum('startSeconds', 0.0);
    final rawEnd = readNum('endSeconds', start + 1.0);
    return MotionStateRange(
      id: (json['id'] as String? ?? '').trim(),
      name: (json['name'] as String? ?? 'State').trim(),
      startSeconds: start,
      endSeconds: math.max(start, rawEnd),
      loop: json['loop'] == true,
      nextStateId: json['nextStateId'] as String?,
    );
  }

  static const Object _sentinel = Object();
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

  NodeMotionTrack withUpdatedCurve(
    double timeSeconds, {
    MotionEasing? easing,
    Object? cubicBezier = _sentinel,
    Object? springParams = _sentinel,
    double epsilon = 0.04,
  }) {
    final next = [
      for (final existing in keyframes)
        if ((existing.timeSeconds - timeSeconds).abs() <= epsilon)
          existing.copyWith(
            easing: easing ?? existing.easing,
            cubicBezier: identical(cubicBezier, _sentinel)
                ? existing.cubicBezier
                : cubicBezier as MotionCubicBezier?,
            springParams: identical(springParams, _sentinel)
                ? existing.springParams
                : springParams as MotionSpringParams?,
          )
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

  static int? _lerpArgb(int? a, int? b, double t) {
    if (a == null && b == null) return null;
    if (a != null && b != null) {
      return Color.lerp(Color(a), Color(b), t.clamp(0.0, 1.0))?.toARGB32();
    }
    return t >= 0.5 ? b : a;
  }

  static double? _lerpNullableDouble(
    double? a,
    double? b,
    double t, {
    double? nullFallback,
    double? min,
    double? max,
  }) {
    if (a == null && b == null) return null;
    final start = a ?? nullFallback;
    final end = b ?? nullFallback;
    if (start != null && end != null) {
      var val = start + (end - start) * t;
      if (min != null && max != null) {
        val = val.clamp(min, max).toDouble();
      }
      return val;
    }
    return t >= 0.5 ? b : a;
  }

  /// Evaluates interpolated transform, style, and trim values at [timeSeconds].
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
        final t = b.easing.evaluate(
          rawT,
          cubicBezier: b.cubicBezier,
          springParams: b.springParams,
        );
        final hasScaleX = a.scaleX != null || b.scaleX != null;
        final hasScaleY = a.scaleY != null || b.scaleY != null;
        return MotionKeyframe(
          timeSeconds: timeSeconds,
          dx: a.dx + (b.dx - a.dx) * t,
          dy: a.dy + (b.dy - a.dy) * t,
          scale: (a.scale + (b.scale - a.scale) * t).clamp(0.05, 6.0),
          scaleX: hasScaleX
              ? (a.effectiveScaleX +
                        (b.effectiveScaleX - a.effectiveScaleX) * t)
                    .clamp(0.05, 6.0)
                    .toDouble()
              : null,
          scaleY: hasScaleY
              ? (a.effectiveScaleY +
                        (b.effectiveScaleY - a.effectiveScaleY) * t)
                    .clamp(0.05, 6.0)
                    .toDouble()
              : null,
          skewX: (a.skewX + (b.skewX - a.skewX) * t).clamp(-85.0, 85.0),
          skewY: (a.skewY + (b.skewY - a.skewY) * t).clamp(-85.0, 85.0),
          pivotX: a.pivotX + (b.pivotX - a.pivotX) * t,
          pivotY: a.pivotY + (b.pivotY - a.pivotY) * t,
          rotationDeg: a.rotationDeg + (b.rotationDeg - a.rotationDeg) * t,
          opacity: (a.opacity + (b.opacity - a.opacity) * t).clamp(0.0, 1.0),
          fillColorArgb: _lerpArgb(a.fillColorArgb, b.fillColorArgb, t),
          strokeColorArgb: _lerpArgb(a.strokeColorArgb, b.strokeColorArgb, t),
          cornerRadius: _lerpNullableDouble(
            a.cornerRadius,
            b.cornerRadius,
            t,
            min: 0.0,
            max: 500.0,
          ),
          blurSigma: _lerpNullableDouble(
            a.blurSigma,
            b.blurSigma,
            t,
            nullFallback: 0.0,
            min: 0.0,
            max: 120.0,
          ),
          trimStart: (a.trimStart + (b.trimStart - a.trimStart) * t)
              .clamp(0.0, 1.0)
              .toDouble(),
          trimEnd: (a.trimEnd + (b.trimEnd - a.trimEnd) * t)
              .clamp(0.0, 1.0)
              .toDouble(),
          easing: b.easing,
          cubicBezier: b.cubicBezier,
          springParams: b.springParams,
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

/// Complete playback, recording, onion-skin, cel-mode, audio, state-range, and track state for Motion Studio.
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
  final Set<MotionKeyframeSelection> selectedKeyframes;
  final MotionKeyframe? clipboardKeyframe;
  final Map<String, NodeMotionTrack> tracks;
  final List<MotionAudioTrack> audioTracks;
  final List<MotionStateRange> stateRanges;
  final String? activeStateRangeId;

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
    this.selectedKeyframes = const {},
    this.clipboardKeyframe,
    this.tracks = const {},
    this.audioTracks = const [],
    this.stateRanges = const [],
    this.activeStateRangeId,
  });

  double get frameDurationSeconds => 1.0 / math.max(1, fps);

  int get currentFrameIndex => (playheadSeconds * fps).round();

  int get totalFrames => (durationSeconds * fps).round();

  bool get hasAnySoloTrack => tracks.values.any((t) => t.solo);

  /// All currently selected keyframes, falling back to [selectedKeyframe] if set alone.
  Set<MotionKeyframeSelection> get effectiveSelectedKeyframes =>
      selectedKeyframes.isNotEmpty
      ? selectedKeyframes
      : (selectedKeyframe != null ? {selectedKeyframe!} : const {});

  bool get hasPersistedContent =>
      tracks.isNotEmpty ||
      audioTracks.isNotEmpty ||
      stateRanges.isNotEmpty ||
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
    Set<MotionKeyframeSelection>? selectedKeyframes,
    Object? clipboardKeyframe = _sentinel,
    Map<String, NodeMotionTrack>? tracks,
    List<MotionAudioTrack>? audioTracks,
    List<MotionStateRange>? stateRanges,
    Object? activeStateRangeId = _sentinel,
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
      selectedKeyframes: selectedKeyframes ?? this.selectedKeyframes,
      clipboardKeyframe: clipboardKeyframe == _sentinel
          ? this.clipboardKeyframe
          : clipboardKeyframe as MotionKeyframe?,
      tracks: tracks ?? this.tracks,
      audioTracks: audioTracks ?? this.audioTracks,
      stateRanges: stateRanges ?? this.stateRanges,
      activeStateRangeId: activeStateRangeId == _sentinel
          ? this.activeStateRangeId
          : activeStateRangeId as String?,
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
    if (audioTracks.isNotEmpty)
      'audioTracks': [for (final audio in audioTracks) audio.toJson()],
    if (stateRanges.isNotEmpty)
      'stateRanges': [for (final range in stateRanges) range.toJson()],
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

    final parsedAudio = <MotionAudioTrack>[];
    final rawAudio = json['audioTracks'];
    if (rawAudio is List) {
      for (final item in rawAudio) {
        if (item is Map) {
          final parsed = MotionAudioTrack.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (parsed.id.isNotEmpty) {
            parsedAudio.add(parsed);
          }
        }
      }
    }

    final parsedStates = <MotionStateRange>[];
    final rawStates = json['stateRanges'];
    if (rawStates is List) {
      for (final item in rawStates) {
        if (item is Map) {
          final parsed = MotionStateRange.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (parsed.id.isNotEmpty) {
            parsedStates.add(parsed);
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
      audioTracks: List.unmodifiable(parsedAudio),
      stateRanges: List.unmodifiable(parsedStates),
    );
  }

  static const Object _sentinel = Object();
}

/// Accumulated 2D affine transform `p' = [[a, c], [b, d]] * p + [tx, ty]`
/// plus multiplicative opacity and visibility for hierarchical motion evaluation.
class _MotionTransform2D {
  final double a;
  final double b;
  final double c;
  final double d;
  final double tx;
  final double ty;
  final double opacity;
  final bool visible;

  const _MotionTransform2D({
    this.a = 1.0,
    this.b = 0.0,
    this.c = 0.0,
    this.d = 1.0,
    this.tx = 0.0,
    this.ty = 0.0,
    this.opacity = 1.0,
    this.visible = true,
  });

  static const _MotionTransform2D identity = _MotionTransform2D();

  bool get isIdentity =>
      visible &&
      (a - 1.0).abs() <= 1e-6 &&
      b.abs() <= 1e-6 &&
      c.abs() <= 1e-6 &&
      (d - 1.0).abs() <= 1e-6 &&
      tx.abs() <= 1e-6 &&
      ty.abs() <= 1e-6 &&
      (opacity - 1.0).abs() <= 1e-6;

  double get effectiveScaleX => math.sqrt(a * a + b * b).clamp(0.01, 36.0);

  double get effectiveScaleY => math.sqrt(c * c + d * d).clamp(0.01, 36.0);

  double get effectiveRotationRad => math.atan2(b, a);

  factory _MotionTransform2D.fromSample({
    required Offset pivot,
    required double dx,
    required double dy,
    required double scaleX,
    required double scaleY,
    required double skewXRad,
    required double skewYRad,
    required double angleRad,
    required double opacity,
    required bool visible,
  }) {
    final cosA = math.cos(angleRad);
    final sinA = math.sin(angleRad);
    final tanX = skewXRad.abs() <= 1e-6 ? 0.0 : math.tan(skewXRad);
    final tanY = skewYRad.abs() <= 1e-6 ? 0.0 : math.tan(skewYRad);

    // M = R(angle) * Skew(tanX, tanY) * Scale(scaleX, scaleY)
    final m00 = scaleX;
    final m01 = tanX * scaleY;
    final m10 = tanY * scaleX;
    final m11 = scaleY;

    final a = cosA * m00 - sinA * m10;
    final b = sinA * m00 + cosA * m10;
    final c = cosA * m01 - sinA * m11;
    final d = sinA * m01 + cosA * m11;

    final tx = pivot.dx + dx - (a * pivot.dx + c * pivot.dy);
    final ty = pivot.dy + dy - (b * pivot.dx + d * pivot.dy);
    return _MotionTransform2D(
      a: a,
      b: b,
      c: c,
      d: d,
      tx: tx,
      ty: ty,
      opacity: opacity,
      visible: visible,
    );
  }

  /// Composes `this` (ancestor) after [inner] (descendant): `p -> this(inner(p))`.
  _MotionTransform2D compose(_MotionTransform2D inner) {
    return _MotionTransform2D(
      a: a * inner.a + c * inner.b,
      b: b * inner.a + d * inner.b,
      c: a * inner.c + c * inner.d,
      d: b * inner.c + d * inner.d,
      tx: a * inner.tx + c * inner.ty + tx,
      ty: b * inner.tx + d * inner.ty + ty,
      opacity: (opacity * inner.opacity).clamp(0.0, 1.0),
      visible: visible && inner.visible,
    );
  }

  Offset transformPoint(Offset p) {
    return Offset(a * p.dx + c * p.dy + tx, b * p.dx + d * p.dy + ty);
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

  static Offset _evalCubic(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3,
    double u,
  ) {
    final inv = 1.0 - u;
    final b0 = inv * inv * inv;
    final b1 = 3.0 * inv * inv * u;
    final b2 = 3.0 * inv * u * u;
    final b3 = u * u * u;
    return Offset(
      b0 * p0.dx + b1 * p1.dx + b2 * p2.dx + b3 * p3.dx,
      b0 * p0.dy + b1 * p1.dy + b2 * p2.dy + b3 * p3.dy,
    );
  }

  static (Offset, Offset, Offset, Offset) _splitCubicRight(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3,
    double u,
  ) {
    final q0 = Offset.lerp(p0, p1, u)!;
    final q1 = Offset.lerp(p1, p2, u)!;
    final q2 = Offset.lerp(p2, p3, u)!;
    final r0 = Offset.lerp(q0, q1, u)!;
    final r1 = Offset.lerp(q1, q2, u)!;
    final s0 = Offset.lerp(r0, r1, u)!;
    return (s0, r1, q2, p3);
  }

  static (Offset, Offset, Offset, Offset) _splitCubicLeft(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3,
    double u,
  ) {
    final q0 = Offset.lerp(p0, p1, u)!;
    final q1 = Offset.lerp(p1, p2, u)!;
    final q2 = Offset.lerp(p2, p3, u)!;
    final r0 = Offset.lerp(q0, q1, u)!;
    final r1 = Offset.lerp(q1, q2, u)!;
    final s0 = Offset.lerp(r0, r1, u)!;
    return (p0, q0, r0, s0);
  }

  static (Offset, Offset, Offset, Offset) _subCubic(
    Offset p0,
    Offset p1,
    Offset p2,
    Offset p3,
    double u0,
    double u1,
  ) {
    if (u0 <= 1e-6 && u1 >= 1.0 - 1e-6) return (p0, p1, p2, p3);
    var (a0, a1, a2, a3) = (p0, p1, p2, p3);
    if (u0 > 1e-6) {
      (a0, a1, a2, a3) = _splitCubicRight(a0, a1, a2, a3, u0);
    }
    final remaining = 1.0 - u0;
    final relU1 = remaining <= 1e-6
        ? 1.0
        : ((u1 - u0) / remaining).clamp(0.0, 1.0);
    if (relU1 < 1.0 - 1e-6) {
      (a0, a1, a2, a3) = _splitCubicLeft(a0, a1, a2, a3, relU1);
    }
    return (a0, a1, a2, a3);
  }

  static List<BezierPoint> _trimContour(
    List<BezierPoint> contour,
    bool isClosed,
    double trimStart,
    double trimEnd,
  ) {
    if (contour.length < 2) return contour;
    final startFrac = math.min(trimStart, trimEnd).clamp(0.0, 1.0).toDouble();
    final endFrac = math.max(trimStart, trimEnd).clamp(0.0, 1.0).toDouble();
    if (endFrac - startFrac <= 1e-5) return const [];
    if (startFrac <= 1e-5 && endFrac >= 1.0 - 1e-5) return contour;

    final segCount = isClosed ? contour.length : contour.length - 1;
    const steps = 16;
    final segCubics = <(Offset, Offset, Offset, Offset, bool)>[];
    final segLut = <List<double>>[];
    var totalLen = 0.0;

    for (var i = 0; i < segCount; i++) {
      final from = contour[i];
      final to = contour[(i + 1) % contour.length];
      final isLine =
          from.handleOut == Offset.zero && to.handleIn == Offset.zero;
      final p0 = from.point;
      final p1 = from.point + from.handleOut;
      final p2 = to.point + to.handleIn;
      final p3 = to.point;
      segCubics.add((p0, p1, p2, p3, isLine));

      final lut = List<double>.filled(steps + 1, 0.0);
      if (isLine) {
        final d = (p3 - p0).distance;
        for (var s = 1; s <= steps; s++) {
          lut[s] = d * (s / steps);
        }
        totalLen += d;
      } else {
        var prev = p0;
        var acc = 0.0;
        for (var s = 1; s <= steps; s++) {
          final pt = _evalCubic(p0, p1, p2, p3, s / steps);
          acc += (pt - prev).distance;
          lut[s] = acc;
          prev = pt;
        }
        totalLen += acc;
      }
      segLut.add(lut);
    }

    if (totalLen <= 1e-6) return const [];
    final startDist = startFrac * totalLen;
    final endDist = endFrac * totalLen;

    double distToU(List<double> lut, double localDist) {
      final len = lut.last;
      if (len <= 1e-6) return 0.0;
      if (localDist <= 0.0) return 0.0;
      if (localDist >= len) return 1.0;
      for (var s = 1; s <= steps; s++) {
        if (lut[s] >= localDist) {
          final span = lut[s] - lut[s - 1];
          final frac = span <= 1e-6 ? 0.0 : (localDist - lut[s - 1]) / span;
          return ((s - 1) + frac) / steps;
        }
      }
      return 1.0;
    }

    final trimmedSegments = <(Offset, Offset, Offset, Offset, bool)>[];
    var cursor = 0.0;
    for (var i = 0; i < segCubics.length; i++) {
      final lut = segLut[i];
      final segLen = lut.last;
      final segStart = cursor;
      final segEnd = cursor + segLen;
      cursor = segEnd;
      if (segLen <= 1e-6 || segEnd < startDist || segStart > endDist) {
        continue;
      }
      final u0 = distToU(lut, startDist - segStart);
      final u1 = distToU(lut, endDist - segStart);
      if (u1 - u0 <= 1e-6) continue;
      final (p0, p1, p2, p3, isLine) = segCubics[i];
      if (isLine) {
        final s0 = Offset.lerp(p0, p3, u0)!;
        final s3 = Offset.lerp(p0, p3, u1)!;
        trimmedSegments.add((s0, s0, s3, s3, true));
      } else {
        final (q0, q1, q2, q3) = _subCubic(p0, p1, p2, p3, u0, u1);
        trimmedSegments.add((q0, q1, q2, q3, false));
      }
    }

    if (trimmedSegments.isEmpty) return const [];

    final out = <BezierPoint>[];
    for (var i = 0; i < trimmedSegments.length; i++) {
      final (q0, q1, q2, q3, isLine) = trimmedSegments[i];
      final handleOut = isLine ? Offset.zero : (q1 - q0);
      final handleIn = isLine ? Offset.zero : (q2 - q3);
      if (i == 0) {
        out.add(
          BezierPoint(
            point: q0,
            handleIn: Offset.zero,
            handleOut: handleOut,
            type: isLine ? PointType.corner : PointType.disconnected,
          ),
        );
      } else {
        final prev = out.last;
        out[out.length - 1] = prev.copyWith(handleOut: handleOut);
      }
      out.add(
        BezierPoint(
          point: q3,
          handleIn: handleIn,
          handleOut: Offset.zero,
          type: isLine ? PointType.corner : PointType.disconnected,
        ),
      );
    }
    return List.unmodifiable(out);
  }

  static VectorPathPayload _trimVectorPathPayload(
    VectorPathPayload payload,
    double trimStart,
    double trimEnd,
  ) {
    final contours = payload.allSubpaths;
    final closedFlags = payload.allSubpathClosed;
    if (contours.isEmpty) return payload;
    final nextSubpaths = <List<BezierPoint>>[];
    final nextClosed = <bool>[];
    for (var i = 0; i < contours.length; i++) {
      final trimmed = _trimContour(
        contours[i],
        closedFlags[i],
        trimStart,
        trimEnd,
      );
      if (trimmed.isNotEmpty) {
        nextSubpaths.add(trimmed);
        nextClosed.add(false);
      }
    }
    if (nextSubpaths.isEmpty) {
      return payload.copyWith(
        points: const [],
        subpaths: const [],
        subpathClosed: const [],
        isClosed: false,
      );
    }
    if (nextSubpaths.length == 1 && payload.subpaths.isEmpty) {
      return payload.copyWith(points: nextSubpaths.first, isClosed: false);
    }
    return payload.copyWith(
      subpaths: List.unmodifiable(nextSubpaths),
      subpathClosed: List.unmodifiable(nextClosed),
      isClosed: false,
    );
  }

  static NodePayload _applyMotionToPayload(
    CanvasNode node, {
    required double scaledW,
    required double scaledH,
    required double scaleX,
    required double scaleY,
    required MotionKeyframe? localSample,
  }) {
    final payload = node.payload;
    final effScaleX = node.width > 1e-4 ? scaledW / node.width : scaleX;
    final effScaleY = node.height > 1e-4 ? scaledH / node.height : scaleY;
    final scaleChanged =
        (effScaleX - 1.0).abs() > 1e-4 || (effScaleY - 1.0).abs() > 1e-4;
    final avgScale = ((effScaleX + effScaleY) * 0.5).clamp(0.05, 16.0);
    final skewXDeg = localSample?.skewX ?? 0.0;
    final skewYDeg = localSample?.skewY ?? 0.0;
    final hasSkew = skewXDeg.abs() > 1e-4 || skewYDeg.abs() > 1e-4;
    final tanX = hasSkew ? math.tan(skewXDeg * math.pi / 180.0) : 0.0;
    final tanY = hasSkew ? math.tan(skewYDeg * math.pi / 180.0) : 0.0;
    final centerX = scaledW * 0.5;
    final centerY = scaledH * 0.5;

    Offset transformLocalPoint(Offset p) {
      final sx = p.dx * effScaleX;
      final sy = p.dy * effScaleY;
      if (!hasSkew) return Offset(sx, sy);
      final rx = sx - centerX;
      final ry = sy - centerY;
      return Offset(centerX + rx + tanX * ry, centerY + tanY * rx + ry);
    }

    Offset transformLocalVector(Offset v) {
      final sx = v.dx * effScaleX;
      final sy = v.dy * effScaleY;
      if (!hasSkew) return Offset(sx, sy);
      return Offset(sx + tanX * sy, tanY * sx + sy);
    }

    if (payload is DrawingPayload) {
      if (!scaleChanged && !hasSkew) return payload;
      return payload.copyWith(
        points: payload.points.map(transformLocalPoint).toList(growable: false),
        cutouts: payload.cutouts.isEmpty
            ? payload.cutouts
            : payload.cutouts
                  .map(
                    (c) => EraserCutout(
                      position: transformLocalPoint(c.position),
                      radius: math.max(0.5, c.radius * avgScale),
                    ),
                  )
                  .toList(growable: false),
        strokeWidth: (payload.strokeWidth * avgScale).clamp(0.5, 400.0),
      );
    }

    if (payload is VectorPathPayload) {
      var updated = payload;
      if (scaleChanged || hasSkew) {
        BezierPoint transformBezier(BezierPoint bp) => bp.copyWith(
          point: transformLocalPoint(bp.point),
          handleIn: transformLocalVector(bp.handleIn),
          handleOut: transformLocalVector(bp.handleOut),
          cornerRadius: bp.cornerRadius * avgScale,
        );
        updated = updated.copyWith(
          points: updated.points.map(transformBezier).toList(growable: false),
          subpaths: updated.subpaths.isEmpty
              ? updated.subpaths
              : updated.subpaths
                    .map(
                      (sp) => sp.map(transformBezier).toList(growable: false),
                    )
                    .toList(growable: false),
          strokeWidth: updated.strokeWidth > 0
              ? (updated.strokeWidth * avgScale).clamp(0.25, 400.0)
              : 0.0,
        );
      }
      if (localSample != null) {
        if (localSample.fillColorArgb != null ||
            localSample.strokeColorArgb != null) {
          updated = updated.copyWith(
            fill: localSample.fillColorArgb != null
                ? Color(localSample.fillColorArgb!)
                : null,
            stroke: localSample.strokeColorArgb != null
                ? Color(localSample.strokeColorArgb!)
                : null,
          );
        }
        if (localSample.blurSigma != null) {
          final sigma = localSample.blurSigma!.clamp(0.0, 120.0).toDouble();
          final nextEffects = [
            for (final eff in updated.effects)
              if (eff.type != VectorEffectType.blur) eff,
            if (sigma > 0.01)
              VectorEffect(
                type: VectorEffectType.blur,
                enabled: true,
                blurRadius: sigma,
              ),
          ];
          updated = updated.copyWith(effects: List.unmodifiable(nextEffects));
        }
        if (localSample.trimStart > 1e-4 || localSample.trimEnd < 1.0 - 1e-4) {
          updated = _trimVectorPathPayload(
            updated,
            localSample.trimStart,
            localSample.trimEnd,
          );
        }
      }
      return updated;
    }

    if (payload is ShapePayload && localSample != null) {
      final hasFill = localSample.fillColorArgb != null;
      final hasStroke = localSample.strokeColorArgb != null;
      final hasRadius = localSample.cornerRadius != null;
      final hasBlur = localSample.blurSigma != null;
      final hasSkewX = localSample.skewX.abs() > 1e-4;
      if (hasFill || hasStroke || hasRadius || hasBlur || hasSkewX) {
        return payload.copyWith(
          fill: hasFill ? Color(localSample.fillColorArgb!) : null,
          stroke: hasStroke ? Color(localSample.strokeColorArgb!) : null,
          cornerRadius: hasRadius
              ? localSample.cornerRadius!.clamp(0.0, 500.0).toDouble()
              : null,
          shadowBlur: hasBlur
              ? localSample.blurSigma!.clamp(0.0, 120.0).toDouble()
              : null,
          skewRatio: hasSkewX
              ? (payload.skewRatio + tanX).clamp(-0.85, 0.85).toDouble()
              : null,
        );
      }
    }

    return payload;
  }

  /// Applies keyframe transforms, style/trim interpolation, and clip visibility
  /// at [state.playheadSeconds] to matching nodes and propagates ancestor/group
  /// transforms down the tree.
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
    final localSamples = <String, MotionKeyframe>{};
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
      localSamples[node.id] = sample;
      final pivot = Offset(
        node.x + node.width * sample.pivotX,
        node.y + node.height * sample.pivotY,
      );
      return _MotionTransform2D.fromSample(
        pivot: pivot,
        dx: sample.dx,
        dy: sample.dy,
        scaleX: sample.effectiveScaleX,
        scaleY: sample.effectiveScaleY,
        skewXRad: sample.skewX * math.pi / 180.0,
        skewYRad: sample.skewY * math.pi / 180.0,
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
      final localSample = localSamples[node.id];
      final hasPayloadOverrides =
          localSample != null && localSample.hasStyleOrTrimOverrides;
      if (total.isIdentity && !hasPayloadOverrides) return node;
      mutated = true;
      if (!total.visible) {
        return node.copyWith(visible: false);
      }
      final newCenter = total.transformPoint(node.bounds.center);
      final minDim =
          (node.payload is DrawingPayload || node.payload is VectorPathPayload)
          ? 1.0
          : 4.0;
      final scaleX = total.effectiveScaleX;
      final scaleY = total.effectiveScaleY;
      final scaledW = math.max(minDim, node.width * scaleX);
      final scaledH = math.max(minDim, node.height * scaleY);
      final nextPayload = _applyMotionToPayload(
        node,
        scaledW: scaledW,
        scaledH: scaledH,
        scaleX: scaleX,
        scaleY: scaleY,
        localSample: localSample,
      );
      return node.copyWith(
        x: newCenter.dx - (scaledW / 2),
        y: newCenter.dy - (scaledH / 2),
        width: scaledW,
        height: scaledH,
        rotation: node.rotation + total.effectiveRotationRad,
        opacity: (node.opacity * total.opacity).clamp(0.0, 1.0),
        payload: nextPayload,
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
          final t = b.easing.evaluate(
            rawT,
            cubicBezier: b.cubicBezier,
            springParams: b.springParams,
          );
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
