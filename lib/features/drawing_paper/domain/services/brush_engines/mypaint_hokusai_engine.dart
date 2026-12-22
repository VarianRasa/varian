import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

import '../../models/brush_engine_config.dart';

/// Fixed-point 15-bit math parity helper matching `reearth/hokusai` &
/// `libmypaint` (`fix15_one = 1 << 15 = 32768`).
abstract final class Fix15 {
  static const int one = 1 << 15;

  static int fromDouble(double value) =>
      (value.clamp(-32767.0, 32767.0) * one).round();

  static double toDouble(int fixed) => fixed / one;

  static int mul(int a, int b) =>
      ((BigInt.from(a) * BigInt.from(b)) >> 15).toInt();

  static int clamp01(int a) => a.clamp(0, one);

  /// 64×64 tile coordinate matching libmypaint / Hokusai `TiledSurface`.
  static math.Point<int> tileCoord(double x, double y, {int tileSize = 64}) {
    final safeTile = math.max(16, tileSize);
    return math.Point<int>((x / safeTile).floor(), (y / safeTile).floor());
  }

  /// Snaps coordinate to pixel center for crisp Hokusai woodblock lines.
  static Offset snapToPixel(Offset p) =>
      Offset(p.dx.roundToDouble() + 0.5, p.dy.roundToDouble() + 0.5);
}

/// Resolved dab emitted by libmypaint / Hokusai stroke evaluation.
class MyPaintDab {
  final Offset center;
  final double radius;
  final double hardness;
  final double antiAliasing;
  final double opacity;
  final double aspectRatio;
  final double angleRadians;
  final Color color;
  final double smudge;
  final bool lockAlpha;
  final bool colorize;
  final bool isEraser;
  final math.Point<int> tile;

  const MyPaintDab({
    required this.center,
    required this.radius,
    required this.hardness,
    required this.antiAliasing,
    required this.opacity,
    required this.aspectRatio,
    required this.angleRadians,
    required this.color,
    required this.smudge,
    required this.lockAlpha,
    required this.colorize,
    required this.isEraser,
    required this.tile,
  });
}

/// Deterministic seeded PRNG so committed strokes render identically on every
/// repaint, export, and platform without flicker.
class DeterministicRandom {
  int _state;

  DeterministicRandom(int seed) : _state = seed == 0 ? 0x5DEECE66D : seed;

  double nextDouble() {
    _state = ((_state * 1103515245) + 12345) & 0x7fffffff;
    return _state / 0x7fffffff;
  }

  double nextSigned() => nextDouble() * 2.0 - 1.0;

  double nextGaussian() {
    final u1 = math.max(1e-6, nextDouble());
    final u2 = nextDouble();
    return math.sqrt(-2.0 * math.log(u1)) * math.cos(2.0 * math.pi * u2);
  }
}

/// Pure-Dart implementation of the core libmypaint and Hokusai (`fix15`)
/// dynamic brush engines.
abstract final class MyPaintHokusaiEngine {
  static int seedForStroke(String id) {
    var hash = 2166136261;
    for (int i = 0; i < id.length; i++) {
      hash ^= id.codeUnitAt(i);
      hash = (hash * 16777619) & 0x7fffffff;
    }
    return hash == 0 ? 42 : hash;
  }

  /// Evaluates a [MyPaintSetting] using its base value plus all mapped
  /// [MyPaintInput] piecewise-linear curves (exact libmypaint additive sum).
  static double evaluateSetting(
    MyPaintBrushConfig config,
    MyPaintSetting setting,
    Map<MyPaintInput, double> inputs,
  ) {
    var value = config.valueOf(setting);
    final curves = config.curvesFor(setting);
    for (final entry in curves.entries) {
      final signal = inputs[entry.key] ?? 0.0;
      value += entry.value.evaluate(signal);
    }
    return value.clamp(setting.min, setting.max).toDouble();
  }

  /// Generates all resolved [MyPaintDab]s for [stroke] using [config].
  /// Returns both the dabs and the set of touched 64×64 Hokusai tile keys.
  static ({List<MyPaintDab> dabs, Set<math.Point<int>> dirtyTiles})
  generateDabs({
    required DrawingStroke stroke,
    required BrushStudioConfig studioConfig,
    required double baseOpacity,
    double zoom = 1.0,
    double viewRotationDegrees = 0.0,
  }) {
    final points = stroke.points;
    if (points.isEmpty) {
      return (dabs: const [], dirtyTiles: const {});
    }

    final mp = studioConfig.myPaint;
    final rng = DeterministicRandom(seedForStroke(stroke.id));
    final dabs = <MyPaintDab>[];
    final dirtyTiles = <math.Point<int>>{};
    final baseRadius = math.max(0.6, stroke.size * 0.5);
    final useFix15 =
        mp.useFix15Math || studioConfig.engine == BrushEngineKind.hokusai;

    final slowTracking = mp.valueOf(MyPaintSetting.slowTracking);
    final trackingNoise = mp.valueOf(MyPaintSetting.trackingNoise);
    final directionFilter = mp.valueOf(MyPaintSetting.directionFilter);
    final dabsPerActual = math.max(
      0.25,
      mp.valueOf(MyPaintSetting.dabsPerActualRadius),
    );
    final dabsPerBasic = mp.valueOf(MyPaintSetting.dabsPerBasicRadius);
    final dabsPerSec = mp.valueOf(MyPaintSetting.dabsPerSecond);
    final snapPixel = mp.valueOf(MyPaintSetting.snapToPixel) > 0.5;
    final lockAlpha =
        studioConfig.lockAlpha || mp.valueOf(MyPaintSetting.lockAlpha) > 0.5;
    final colorize = mp.valueOf(MyPaintSetting.colorize) > 0.5;
    final gravity = mp.valueOf(MyPaintSetting.gravityForce);

    final baseHsl = HSLColor.fromColor(stroke.color);
    final baseHsv = HSVColor.fromColor(stroke.color);
    var tracked = points.first.offset;
    var lastDir = 0.0;
    var speed1 = 0.0;
    var speed2 = 0.0;
    final startTs = points.first.timestamp;
    final totalPoints = math.max(1, points.length - 1);
    var prevSmudgeColor = stroke.color;

    for (int i = 0; i < points.length; i++) {
      final p0 = points[i];
      final p1 = i + 1 < points.length ? points[i + 1] : p0;
      final segVec = p1.offset - p0.offset;
      final segLen = segVec.distance;
      final dtMs = math.max(1, (p1.timestamp - p0.timestamp).abs()).toDouble();
      final instSpeed = segLen / dtMs;

      final s1Alpha = (1.0 - mp.valueOf(MyPaintSetting.speed1Slowness)).clamp(
        0.05,
        0.95,
      );
      final s2Alpha = (1.0 - mp.valueOf(MyPaintSetting.speed2Slowness)).clamp(
        0.02,
        0.6,
      );
      speed1 += (instSpeed - speed1) * s1Alpha;
      speed2 += (instSpeed - speed2) * s2Alpha;

      if (segLen > 0.4) {
        final targetDir = math.atan2(segVec.dy, segVec.dx);
        final diff = _wrapAngle(targetDir - lastDir);
        final blend = (1.0 / (1.0 + directionFilter * 0.4)).clamp(0.08, 1.0);
        lastDir = _wrapAngle(lastDir + diff * blend);
      }

      // Compute step count along segment from dabs_per_actual_radius / basic / second
      final densityFromActual =
          segLen / math.max(0.8, baseRadius / dabsPerActual);
      final densityFromBasic = dabsPerBasic > 0
          ? segLen / math.max(0.8, baseRadius / dabsPerBasic)
          : 0.0;
      final densityFromTime = dabsPerSec > 0
          ? (dtMs / 1000.0) * dabsPerSec
          : 0.0;
      final spacingFactor = math.max(0.06, studioConfig.spacing);
      final densityFromSpacing =
          segLen / math.max(0.9, baseRadius * spacingFactor);
      final steps = i + 1 >= points.length
          ? (points.length == 1 ? 1 : 0)
          : math
                .max(
                  1,
                  math
                      .max(
                        densityFromActual,
                        math.max(
                          densityFromBasic,
                          math.max(densityFromTime, densityFromSpacing),
                        ),
                      )
                      .ceil(),
                )
                .clamp(1, 160);

      for (int s = 0; s < steps; s++) {
        final t = steps == 1 ? 0.0 : s / steps;
        final rawPos = Offset.lerp(p0.offset, p1.offset, t)!;
        final pressure = (p0.pressure + (p1.pressure - p0.pressure) * t).clamp(
          0.02,
          1.0,
        );
        final tilt = (p0.tilt + (p1.tilt - p0.tilt) * t).clamp(
          0.0,
          math.pi / 2,
        );
        final tiltDeg = tilt * 180.0 / math.pi;
        final azimuth = p0.azimuth + (p1.azimuth - p0.azimuth) * t;
        final elapsedSec =
            ((p0.timestamp - startTs) + (p1.timestamp - p0.timestamp) * t) /
            1000.0;
        final strokeProgress = (i + t) / totalPoints;

        // Slow tracking + tracking noise
        final trackFactor = slowTracking <= 0.01
            ? 1.0
            : (1.0 / (1.0 + slowTracking * 1.4)).clamp(0.08, 1.0);
        var nextPos = Offset.lerp(tracked, rawPos, trackFactor)!;
        if (trackingNoise > 0.01) {
          nextPos += Offset(
            rng.nextGaussian() * trackingNoise * baseRadius * 0.08,
            rng.nextGaussian() * trackingNoise * baseRadius * 0.08,
          );
        }
        if (gravity > 0.01) {
          nextPos += Offset(0.0, gravity * baseRadius * 0.6 * t);
        }
        tracked = nextPos;

        final inputMap = <MyPaintInput, double>{
          MyPaintInput.pressure: pressure,
          MyPaintInput.speed1: speed1 * 1.4,
          MyPaintInput.speed2: speed2 * 1.4,
          MyPaintInput.random: rng.nextDouble(),
          MyPaintInput.stroke: strokeProgress,
          MyPaintInput.direction: lastDir * 180.0 / math.pi,
          MyPaintInput.tiltDeclination: tiltDeg,
          MyPaintInput.tiltAscension: azimuth * 180.0 / math.pi,
          MyPaintInput.attackAngle:
              _wrapAngle(azimuth - lastDir) * 180.0 / math.pi,
          MyPaintInput.barrelRotation: (azimuth * 180.0 / math.pi) % 360.0,
          MyPaintInput.viewZoom: math.log(math.max(0.05, zoom)),
          MyPaintInput.viewRotation: viewRotationDegrees,
          MyPaintInput.custom: math.sin(elapsedSec * 2.0),
        };

        // Radius calculation (supports MyPaint log radius curves + pressure + tilt)
        final hasRadiusCurve = mp
            .curvesFor(MyPaintSetting.radiusLogarithmic)
            .isNotEmpty;
        double dabRadius;
        if (hasRadiusCurve) {
          final logDelta =
              evaluateSetting(mp, MyPaintSetting.radiusLogarithmic, inputMap) -
              mp.valueOf(MyPaintSetting.radiusLogarithmic);
          dabRadius = baseRadius * math.exp(logDelta.clamp(-2.5, 1.8));
        } else {
          final pScale = 1.0 - studioConfig.pressureSize * (1.0 - pressure);
          dabRadius = baseRadius * pScale;
        }
        final randRad = mp.valueOf(MyPaintSetting.radiusByRandom);
        if (randRad > 0.001) {
          dabRadius *= (1.0 + rng.nextSigned() * randRad * 0.65).clamp(
            0.25,
            2.2,
          );
        }
        if (studioConfig.tiltSize > 0.01) {
          dabRadius *=
              1.0 + (tilt / (math.pi / 2)) * studioConfig.tiltSize * 1.25;
        }
        dabRadius = dabRadius.clamp(0.45, baseRadius * 4.0);

        // Opacity & linearize
        final hasOpaqueCurve =
            mp.curvesFor(MyPaintSetting.opaque).isNotEmpty ||
            mp.curvesFor(MyPaintSetting.opaqueMultiply).isNotEmpty;
        var dabOpacity = baseOpacity * studioConfig.flow;
        if (hasOpaqueCurve) {
          final op = evaluateSetting(mp, MyPaintSetting.opaque, inputMap);
          final mult = mp.curvesFor(MyPaintSetting.opaqueMultiply).isNotEmpty
              ? evaluateSetting(mp, MyPaintSetting.opaqueMultiply, inputMap)
              : 1.0;
          dabOpacity *= (op * (mult == 0.0 ? 1.0 : mult)).clamp(0.05, 1.6);
        } else {
          dabOpacity *= 1.0 - studioConfig.pressureOpacity * (1.0 - pressure);
        }
        if (studioConfig.tiltOpacity > 0.01) {
          dabOpacity *=
              1.0 - (tilt / (math.pi / 2)) * studioConfig.tiltOpacity * 0.5;
        }
        final linearize = mp.valueOf(MyPaintSetting.opaqueLinearize);
        if (linearize > 0.01) {
          // Correct multi-dab overlap darkening per libmypaint opaque_linearize
          final perDabFactor = math.pow(
            1.0 / math.max(1.0, dabsPerActual * 1.2),
            0.32 * linearize,
          );
          dabOpacity *= perDabFactor.toDouble();
        }
        dabOpacity = dabOpacity.clamp(0.01, 1.0);

        // Offsets by random and speed
        var dabCenter = tracked;
        final offRand = mp.valueOf(MyPaintSetting.offsetByRandom);
        if (offRand > 0.001) {
          dabCenter += Offset(
            rng.nextGaussian() * offRand * dabRadius * 0.35,
            rng.nextGaussian() * offRand * dabRadius * 0.35,
          );
        }
        final offSpeed = mp.valueOf(MyPaintSetting.offsetBySpeed);
        if (offSpeed.abs() > 0.001) {
          final spd = math.min(
            speed1,
            math.max(0.2, mp.valueOf(MyPaintSetting.offsetBySpeedSlowSpeed)),
          );
          final dirOffset = Offset(math.cos(lastDir), math.sin(lastDir));
          dabCenter += dirOffset * (offSpeed * spd * dabRadius * 0.8);
        }
        if (studioConfig.scatter > 0.001) {
          final spread = studioConfig.scatter * dabRadius * 1.5;
          dabCenter += Offset(
            rng.nextSigned() * spread,
            rng.nextSigned() * spread,
          );
        }

        if (useFix15) {
          final fx = Fix15.fromDouble(dabCenter.dx);
          final fy = Fix15.fromDouble(dabCenter.dy);
          dabCenter = Offset(Fix15.toDouble(fx), Fix15.toDouble(fy));
          dabRadius = Fix15.toDouble(Fix15.fromDouble(dabRadius));
        }
        if (snapPixel) {
          dabCenter = Fix15.snapToPixel(dabCenter);
        }

        // Elliptical dab geometry
        final mpRatio = evaluateSetting(
          mp,
          MyPaintSetting.ellipticalDabRatio,
          inputMap,
        );
        final roundnessRatio = studioConfig.roundness < 0.99
            ? (1.0 / math.max(0.1, studioConfig.roundness))
            : 1.0;
        final aspectRatio = math.max(mpRatio, roundnessRatio).clamp(1.0, 10.0);
        final baseAngleDeg =
            evaluateSetting(mp, MyPaintSetting.ellipticalDabAngle, inputMap) +
            studioConfig.angle;
        final angleRad = studioConfig.azimuthFollow
            ? (azimuth != 0.0 ? azimuth : lastDir) +
                  studioConfig.angle * math.pi / 180.0
            : (baseAngleDeg - 90.0) * math.pi / 180.0;

        // Dynamic color shifts (HSL/HSV + studio jitter + smudge simulation)
        var dabColor = stroke.color;
        final dh =
            evaluateSetting(mp, MyPaintSetting.changeColorH, inputMap) * 0.15 +
            rng.nextSigned() * studioConfig.hueJitter * 0.5;
        final dl =
            evaluateSetting(mp, MyPaintSetting.changeColorL, inputMap) * 0.18 +
            rng.nextSigned() * studioConfig.lightnessJitter * 0.3;
        final ds =
            evaluateSetting(mp, MyPaintSetting.changeColorHslS, inputMap) *
                0.2 +
            rng.nextSigned() * studioConfig.saturationJitter * 0.3;
        final dv =
            evaluateSetting(mp, MyPaintSetting.changeColorV, inputMap) * 0.18;
        if (dh.abs() > 0.002 || dl.abs() > 0.002 || ds.abs() > 0.002) {
          dabColor = HSLColor.fromAHSL(
            1.0,
            (baseHsl.hue + dh * 360.0) % 360.0,
            (baseHsl.saturation + ds).clamp(0.0, 1.0),
            (baseHsl.lightness + dl).clamp(0.0, 1.0),
          ).toColor();
        }
        if (dv.abs() > 0.002) {
          final hsv = HSVColor.fromColor(dabColor);
          dabColor = hsv
              .withValue((baseHsv.value + dv).clamp(0.0, 1.0))
              .toColor();
        }
        final smudgeAmt = evaluateSetting(mp, MyPaintSetting.smudge, inputMap);
        if (smudgeAmt > 0.01) {
          final smudgeLen = mp.valueOf(MyPaintSetting.smudgeLength);
          dabColor = Color.lerp(
            dabColor,
            prevSmudgeColor,
            (smudgeAmt * smudgeLen * 0.65).clamp(0.0, 0.85),
          )!;
          prevSmudgeColor = dabColor;
        }

        final hardness = evaluateSetting(mp, MyPaintSetting.hardness, inputMap);
        final feather = mp.valueOf(MyPaintSetting.antiAliasing);
        final isEraser =
            stroke.isEraser || mp.valueOf(MyPaintSetting.eraser) > 0.5;
        final tile = Fix15.tileCoord(
          dabCenter.dx,
          dabCenter.dy,
          tileSize: mp.tileSize,
        );
        dirtyTiles.add(tile);

        dabs.add(
          MyPaintDab(
            center: dabCenter,
            radius: dabRadius,
            hardness: hardness,
            antiAliasing: feather,
            opacity: dabOpacity,
            aspectRatio: aspectRatio,
            angleRadians: angleRad,
            color: dabColor,
            smudge: smudgeAmt,
            lockAlpha: lockAlpha,
            colorize: colorize,
            isEraser: isEraser,
            tile: tile,
          ),
        );
      }
    }

    return (dabs: dabs, dirtyTiles: dirtyTiles);
  }

  /// Paints resolved dabs onto a Flutter [Canvas].
  static void paintDabs(
    Canvas canvas,
    List<MyPaintDab> dabs, {
    required BlendMode blendMode,
    required Color paperColor,
  }) {
    if (dabs.isEmpty) return;
    final paint = Paint()..isAntiAlias = true;
    for (final dab in dabs) {
      final softBlur = dab.hardness < 0.92
          ? ((1.0 - dab.hardness) * dab.radius * 0.55 + dab.antiAliasing * 0.35)
                .clamp(0.0, 24.0)
          : (dab.antiAliasing > 0.2 ? dab.antiAliasing * 0.35 : 0.0);

      paint
        ..style = PaintingStyle.fill
        ..blendMode = dab.isEraser
            ? BlendMode.clear
            : (dab.lockAlpha
                  ? BlendMode.srcATop
                  : (dab.colorize ? BlendMode.color : blendMode))
        ..color = dab.isEraser
            ? Colors.transparent
            : dab.color.withValues(alpha: dab.opacity)
        ..maskFilter = softBlur > 0.25
            ? MaskFilter.blur(BlurStyle.normal, softBlur)
            : null;

      if (dab.aspectRatio <= 1.04) {
        canvas.drawCircle(dab.center, dab.radius, paint);
      } else {
        canvas.save();
        canvas.translate(dab.center.dx, dab.center.dy);
        canvas.rotate(dab.angleRadians);
        final ry = (dab.radius / dab.aspectRatio).clamp(0.45, dab.radius);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: dab.radius * 2.0,
            height: ry * 2.0,
          ),
          paint,
        );
        canvas.restore();
      }
    }
  }

  static double _wrapAngle(double angle) {
    return angle.isFinite ? math.atan2(math.sin(angle), math.cos(angle)) : 0;
  }
}
