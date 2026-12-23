import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

import '../models/brush_engine_config.dart';

/// A pointer sample normalized from the input data supplied by Flutter.
class StylusSample {
  final Offset position;
  final double rawPressure;
  final double normalizedPressure;
  final double calibratedPressure;
  final double tiltMagnitude; // radians (0 = upright, pi/2 = flat)
  final double tiltXDegrees;
  final double tiltYDegrees;
  final double azimuth; // radians
  final double speed1; // fine smoothed velocity (px/ms)
  final double speed2; // gross smoothed velocity (px/ms)
  final double direction; // smoothed travel direction (radians)
  final double contactSize;
  final PointerDeviceKind deviceKind;
  final bool isInvertedStylus;
  final bool isEraserButtonHeld;
  final bool isStylus;
  final bool hasRealPressure;
  final int timestampMs;

  const StylusSample({
    required this.position,
    required this.rawPressure,
    required this.normalizedPressure,
    required this.calibratedPressure,
    this.tiltMagnitude = 0.0,
    this.tiltXDegrees = 0.0,
    this.tiltYDegrees = 0.0,
    this.azimuth = 0.0,
    this.speed1 = 0.0,
    this.speed2 = 0.0,
    this.direction = 0.0,
    this.contactSize = 0.0,
    this.deviceKind = PointerDeviceKind.touch,
    this.isInvertedStylus = false,
    this.isEraserButtonHeld = false,
    this.isStylus = false,
    this.hasRealPressure = false,
    this.timestampMs = 0,
  });

  bool get shouldAutoErase => isInvertedStylus || isEraserButtonHeld;
  double get tiltDegrees => (tiltMagnitude * 180.0 / math.pi).clamp(0.0, 90.0);

  DrawingStrokePoint toStrokePoint(
    Offset point, {
    double viewRotation = 0,
    double zoom = 1,
  }) {
    final angle = tiltMagnitude == 0 ? 0.0 : azimuth - viewRotation;
    final rise = math.cos(tiltMagnitude);
    final run = math.sin(tiltMagnitude);
    return DrawingStrokePoint(
      x: point.dx,
      y: point.dy,
      pressure: calibratedPressure,
      tilt: tiltMagnitude,
      azimuth: math.atan2(math.sin(angle), math.cos(angle)),
      speed: speed1 / zoom,
      tiltX: math.atan2(run * math.cos(angle), rise) * 180 / math.pi,
      tiltY: math.atan2(run * math.sin(angle), rise) * 180 / math.pi,
      timestamp: timestampMs,
    );
  }
}

/// Stateful normalizer for pointer pressure, tilt, azimuth, velocity,
/// palm rejection, and inverted-stylus detection across all platforms.
class StylusInputEngine {
  Offset? _lastPosition;
  int _lastTimestampMs = 0;
  double _speed1 = 0.0;
  double _speed2 = 0.0;
  double _direction = 0.0;
  bool _hasDirection = false;
  bool _touchHasVariablePressure = false;
  double? _firstTouchPressure;
  double? _firstTouchSize;
  bool _touchHasVariableSize = false;

  void resetStroke() {
    _lastPosition = null;
    _lastTimestampMs = 0;
    _speed1 = 0.0;
    _speed2 = 0.0;
    _direction = 0.0;
    _hasDirection = false;
    _touchHasVariablePressure = false;
    _firstTouchPressure = null;
    _firstTouchSize = null;
    _touchHasVariableSize = false;
  }

  /// Normalizes raw platform pressure using `pressureMin`..`pressureMax`.
  /// Falls back cleanly for mouse/trackpad/non-pressure touch devices.
  static double normalizePressure({
    required double pressure,
    required double pressureMin,
    required double pressureMax,
    required PointerDeviceKind kind,
  }) {
    if (!pressure.isFinite) return 1.0;
    final minP = pressureMin.isFinite ? pressureMin : 0.0;
    final maxP = pressureMax.isFinite ? pressureMax : 1.0;
    final span = maxP - minP;
    final isStylus =
        kind == PointerDeviceKind.stylus ||
        kind == PointerDeviceKind.invertedStylus;

    if (span > 1e-4) {
      final norm = ((pressure - minP) / span).clamp(0.0, 1.0).toDouble();
      // Mouse/trackpad on desktop/web typically emits constant 0.5 or 0.0.
      if (!isStylus && kind != PointerDeviceKind.touch && norm <= 0.01) {
        return 1.0;
      }
      if (isStylus) return norm;
      return norm > 0.0 ? norm : 1.0;
    }

    if (pressure > 0.0) return pressure.clamp(0.0, 1.0).toDouble();
    return 1.0;
  }

  /// Returns whether a pointer event should be allowed to draw under
  /// current touch/palm-rejection settings.
  static bool canDrawWithDevice(
    PointerDeviceKind kind,
    StudioStylusSettings settings,
  ) {
    if (kind == PointerDeviceKind.stylus ||
        kind == PointerDeviceKind.invertedStylus) {
      return true;
    }
    if (kind == PointerDeviceKind.touch) {
      return settings.touchToDraw && !settings.palmRejection;
    }
    return true;
  }

  /// Processes a live [PointerEvent] into a calibrated [StylusSample].
  StylusSample capture(
    PointerEvent event, {
    required StudioStylusSettings settings,
    double fineSlowness = 0.04,
    double grossSlowness = 0.8,
    double directionFilter = 2.0,
    bool updateKinematics = true,
  }) {
    final kind = event.kind;
    final isStylus =
        kind == PointerDeviceKind.stylus ||
        kind == PointerDeviceKind.invertedStylus;
    final isInverted =
        kind == PointerDeviceKind.invertedStylus && settings.invertedEraserAuto;
    // Wacom / Surface / S Pen barrel eraser button typically reports 0x20 or secondary button.
    final isEraserBtn =
        isStylus &&
        settings.invertedEraserAuto &&
        (event.buttons & kSecondaryButton != 0 || (event.buttons & 0x20) != 0);

    final normalized = normalizePressure(
      pressure: event.pressure,
      pressureMin: event.pressureMin,
      pressureMax: event.pressureMax,
      kind: kind,
    );
    final isPointerDown = event is PointerDownEvent;
    final hasPressureRange = event.pressureMax - event.pressureMin > 1e-4;
    bool hasRealPressure = isStylus;
    double effectiveNorm = normalized;

    if (isStylus) {
      // Many active/passive/USI/MPP styluses report 0.0 on the initial
      // PointerDown frame before ramping up on PointerMove. Keep single taps
      // immediately visible while still preserving light-vs-heavy contrast.
      if (isPointerDown && effectiveNorm <= 0.02) {
        effectiveNorm = 0.38;
      } else {
        effectiveNorm = effectiveNorm.clamp(0.04, 1.0);
      }
    } else if (kind == PointerDeviceKind.touch && hasPressureRange) {
      final rawP = event.pressure;
      if (_firstTouchPressure == null) {
        _firstTouchPressure = rawP;
        if ((rawP - 0.5).abs() > 0.02 && rawP > 0.02 && rawP < 0.99) {
          _touchHasVariablePressure = true;
        }
      } else if ((rawP - _firstTouchPressure!).abs() > 0.015) {
        _touchHasVariablePressure = true;
      }
      if (_touchHasVariablePressure && rawP > 0.0) {
        hasRealPressure = true;
        effectiveNorm = normalized.clamp(0.06, 1.0);
      }
    }

    // Track contact area (finger / passive capacitive stylus pad size) when
    // hardware pressure is unavailable or flat.
    final contactSize = event.size.isFinite ? event.size : 0.0;
    if (!hasRealPressure &&
        kind == PointerDeviceKind.touch &&
        contactSize > 0.0) {
      if (_firstTouchSize == null) {
        _firstTouchSize = contactSize;
      } else if ((contactSize - _firstTouchSize!).abs() > 0.01) {
        _touchHasVariableSize = true;
      }
      if (_touchHasVariableSize) {
        final sizeRatio = (contactSize / math.max(0.05, _firstTouchSize!))
            .clamp(0.35, 1.65);
        effectiveNorm = ((sizeRatio - 0.35) / 1.3).clamp(0.12, 1.0);
        hasRealPressure = true;
      }
    }

    final tilt = isStylus && event.tilt.isFinite
        ? event.tilt.clamp(0.0, math.pi / 2).toDouble()
        : 0.0;
    // Flutter measures clockwise from screen-up. Canvas angles start at right.
    final azimuth = isStylus && event.orientation.isFinite
        ? _wrapAngle(event.orientation - math.pi / 2)
        : 0.0;
    final rise = math.cos(tilt);
    final run = math.sin(tilt);
    final tiltXDeg = math.atan2(run * math.cos(azimuth), rise) * 180 / math.pi;
    final tiltYDeg = math.atan2(run * math.sin(azimuth), rise) * 180 / math.pi;

    final tsMs = event.timeStamp.inMilliseconds;

    if (updateKinematics) {
      if (_lastPosition != null) {
        final delta = event.localPosition - _lastPosition!;
        final dist = delta.distance;
        final dtMs = math.max(1, tsMs - _lastTimestampMs).toDouble();
        final instSpeed = (dist / dtMs).clamp(0.0, 20.0);
        final alpha1 = (1.0 - fineSlowness.clamp(0.0, 0.99)).clamp(0.05, 0.95);
        final alpha2 = (1.0 - grossSlowness.clamp(0.0, 0.99)).clamp(0.02, 0.6);
        _speed1 = _speed1 + (instSpeed - _speed1) * alpha1;
        _speed2 = _speed2 + (instSpeed - _speed2) * alpha2;

        if (dist > 0.5) {
          final targetAngle = math.atan2(delta.dy, delta.dx);
          if (!_hasDirection) {
            _direction = targetAngle;
            _hasDirection = true;
          } else {
            final diff = _wrapAngle(targetAngle - _direction);
            final blend = (1.0 / (1.0 + directionFilter * 0.5)).clamp(
              0.08,
              1.0,
            );
            _direction = _wrapAngle(_direction + diff * blend);
          }
        }
      }
      _lastPosition = event.localPosition;
      _lastTimestampMs = tsMs;
    }

    // For passive touch screens / non-pressure styluses during motion, derive
    // gentle velocity-based pressure (slower = heavier/darker, fast flick =
    // thinner/lighter) while keeping single taps crisp at full opacity.
    double calibrated;
    if (hasRealPressure) {
      calibrated = settings.calibratePressure(effectiveNorm);
    } else if (kind == PointerDeviceKind.touch &&
        !isPointerDown &&
        _speed1 > 0.05) {
      final velFactor = (1.0 - (_speed1 * 0.22)).clamp(0.28, 1.0);
      calibrated = settings.calibratePressure(velFactor);
    } else {
      calibrated = 1.0;
    }

    return StylusSample(
      position: event.localPosition,
      rawPressure: event.pressure.isFinite ? event.pressure : 1.0,
      normalizedPressure: effectiveNorm,
      calibratedPressure: calibrated,
      tiltMagnitude: tilt,
      tiltXDegrees: tiltXDeg,
      tiltYDegrees: tiltYDeg,
      azimuth: azimuth,
      speed1: _speed1,
      speed2: _speed2,
      direction: _direction,
      contactSize: contactSize,
      deviceKind: kind,
      isInvertedStylus: isInverted,
      isEraserButtonHeld: isEraserBtn,
      isStylus: isStylus,
      hasRealPressure: hasRealPressure,
      timestampMs: tsMs,
    );
  }

  static double _wrapAngle(double angle) {
    return math.atan2(math.sin(angle), math.cos(angle));
  }
}
