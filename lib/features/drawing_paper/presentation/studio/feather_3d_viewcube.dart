import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/drawing_paper/domain/models/feather_3d_scene.dart';

/// Interactive 3D ViewCube inspired by Feather 3D & Blender.
///
/// Drag anywhere on the cube to orbit the 3D camera smoothly; tap quick face
/// chips or Reset to snap to canonical angles without memorizing shortcuts.
class Feather3DViewCube extends StatefulWidget {
  final Feather3DCameraState camera;
  final ValueChanged<Feather3DCameraState> onCameraChanged;
  final bool orbitModeLocked;
  final VoidCallback onToggleOrbitMode;

  const Feather3DViewCube({
    super.key,
    required this.camera,
    required this.onCameraChanged,
    required this.orbitModeLocked,
    required this.onToggleOrbitMode,
  });

  @override
  State<Feather3DViewCube> createState() => _Feather3DViewCubeState();
}

class _Feather3DViewCubeState extends State<Feather3DViewCube> {
  Offset? _lastDrag;
  bool _dragged = false;

  void _handleTapAt(Offset localPos, Size size) {
    // Hit-test the frontmost projected cube face to snap camera smoothly.
    final hitCamera = _Feather3DViewCubePainter.hitTestFace(
      widget.camera,
      localPos,
      size,
    );
    if (hitCamera != null) {
      widget.onCameraChanged(
        hitCamera.copyWith(
          distance: widget.camera.distance,
          fovDegrees: widget.camera.fovDegrees,
          target: widget.camera.target,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const cubeSize = Size(72, 72);

    return UiSurface(
      key: const ValueKey('feather-3d-viewcube'),
      color: tokens.panelElevated.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(AppRadius.panel),
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Drag to orbit 3D view · Tap face to snap camera',
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: GestureDetector(
                onPanStart: (d) {
                  _lastDrag = d.localPosition;
                  _dragged = false;
                },
                onPanUpdate: (d) {
                  final prev = _lastDrag ?? d.localPosition;
                  final delta = d.localPosition - prev;
                  _lastDrag = d.localPosition;
                  if (delta.distance > 0.5) _dragged = true;
                  widget.onCameraChanged(
                    widget.camera.copyWith(
                      yaw: widget.camera.yaw - delta.dx * 0.015,
                      pitch: widget.camera.pitch + delta.dy * 0.015,
                    ),
                  );
                },
                onPanEnd: (_) => _lastDrag = null,
                onTapUp: (d) {
                  if (!_dragged) _handleTapAt(d.localPosition, cubeSize);
                },
                child: SizedBox(
                  width: cubeSize.width,
                  height: cubeSize.height,
                  child: CustomPaint(
                    painter: _Feather3DViewCubePainter(
                      camera: widget.camera,
                      isDark: isDark,
                      accentColor: tokens.accent,
                      textColor: tokens.text,
                      borderColor: tokens.panelBorder,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              UiIconButton(
                key: const ValueKey('feather-3d-orbit-lock-btn'),
                icon: shadcn.LucideIcons.orbit,
                tooltip: widget.orbitModeLocked
                    ? 'Orbit mode ON (tap to return to Draw)'
                    : 'Toggle left-drag Orbit mode',
                size: UiButtonSize.xs,
                variant: widget.orbitModeLocked
                    ? UiButtonVariant.primary
                    : UiButtonVariant.ghost,
                onPressed: widget.onToggleOrbitMode,
              ),
              const SizedBox(width: 2),
              UiIconButton(
                key: const ValueKey('feather-3d-reset-cam-btn'),
                icon: shadcn.LucideIcons.rotateCcw,
                tooltip: 'Reset camera to Iso',
                size: UiButtonSize.xs,
                variant: UiButtonVariant.ghost,
                onPressed: () =>
                    widget.onCameraChanged(Feather3DCameraState.iso),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CubeFaceSpec {
  final String label;
  final Vec3 normal;
  final List<Vec3> corners;
  final Feather3DCameraState snapCamera;
  final Color tint;

  const _CubeFaceSpec({
    required this.label,
    required this.normal,
    required this.corners,
    required this.snapCamera,
    required this.tint,
  });
}

class _Feather3DViewCubePainter extends CustomPainter {
  final Feather3DCameraState camera;
  final bool isDark;
  final Color accentColor;
  final Color textColor;
  final Color borderColor;

  const _Feather3DViewCubePainter({
    required this.camera,
    required this.isDark,
    required this.accentColor,
    required this.textColor,
    required this.borderColor,
  });

  static const double _h = 0.62;

  static final List<_CubeFaceSpec> _faces = [
    const _CubeFaceSpec(
      label: 'FRONT',
      normal: Vec3(0, 0, 1),
      corners: [
        Vec3(-_h, -_h, _h),
        Vec3(_h, -_h, _h),
        Vec3(_h, _h, _h),
        Vec3(-_h, _h, _h),
      ],
      snapCamera: Feather3DCameraState.front,
      tint: Color(0xFF3B82F6),
    ),
    const _CubeFaceSpec(
      label: 'BACK',
      normal: Vec3(0, 0, -1),
      corners: [
        Vec3(_h, -_h, -_h),
        Vec3(-_h, -_h, -_h),
        Vec3(-_h, _h, -_h),
        Vec3(_h, _h, -_h),
      ],
      snapCamera: Feather3DCameraState.back,
      tint: Color(0xFF6366F1),
    ),
    const _CubeFaceSpec(
      label: 'RIGHT',
      normal: Vec3(1, 0, 0),
      corners: [
        Vec3(_h, -_h, _h),
        Vec3(_h, -_h, -_h),
        Vec3(_h, _h, -_h),
        Vec3(_h, _h, _h),
      ],
      snapCamera: Feather3DCameraState.rightView,
      tint: Color(0xFFEF4444),
    ),
    const _CubeFaceSpec(
      label: 'LEFT',
      normal: Vec3(-1, 0, 0),
      corners: [
        Vec3(-_h, -_h, -_h),
        Vec3(-_h, -_h, _h),
        Vec3(-_h, _h, _h),
        Vec3(-_h, _h, -_h),
      ],
      snapCamera: Feather3DCameraState.leftView,
      tint: Color(0xFFF97316),
    ),
    const _CubeFaceSpec(
      label: 'TOP',
      normal: Vec3(0, 1, 0),
      corners: [
        Vec3(-_h, _h, _h),
        Vec3(_h, _h, _h),
        Vec3(_h, _h, -_h),
        Vec3(-_h, _h, -_h),
      ],
      snapCamera: Feather3DCameraState.top,
      tint: Color(0xFF22C55E),
    ),
    const _CubeFaceSpec(
      label: 'BOT',
      normal: Vec3(0, -1, 0),
      corners: [
        Vec3(-_h, -_h, -_h),
        Vec3(_h, -_h, -_h),
        Vec3(_h, -_h, _h),
        Vec3(-_h, -_h, _h),
      ],
      snapCamera: Feather3DCameraState(yaw: 0.0, pitch: -1.48),
      tint: Color(0xFF14B8A6),
    ),
  ];

  static Feather3DCameraState _cubeCamera(Feather3DCameraState cam) =>
      Feather3DCameraState(
        yaw: cam.yaw,
        pitch: cam.pitch,
        distance: 3.1,
        fovDegrees: 38.0,
        target: Vec3.zero,
      );

  static Feather3DCameraState? hitTestFace(
    Feather3DCameraState cam,
    Offset localPos,
    Size size,
  ) {
    final c = _cubeCamera(cam);
    final viewDir = -c.forward;
    final visible = <({double depth, List<Offset> poly, _CubeFaceSpec spec})>[];
    for (final face in _faces) {
      if (face.normal.dot(viewDir) <= 0.05) continue;
      final poly = <Offset>[];
      var depthSum = 0.0;
      for (final corner in face.corners) {
        final p = c.project(corner, size);
        if (p == null) break;
        poly.add(p.screen);
        depthSum += p.depth;
      }
      if (poly.length == 4) {
        visible.add((depth: depthSum / 4.0, poly: poly, spec: face));
      }
    }
    visible.sort((a, b) => a.depth.compareTo(b.depth));
    for (final entry in visible) {
      final path = Path()..addPolygon(entry.poly, true);
      if (path.contains(localPos)) return entry.spec.snapCamera;
    }
    return null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = _cubeCamera(camera);
    final viewDir = -c.forward;
    final drawList =
        <
          ({double depth, List<Offset> poly, _CubeFaceSpec spec, double shade})
        >[];

    for (final face in _faces) {
      final facing = face.normal.dot(viewDir);
      if (facing <= 0.02) continue;
      final poly = <Offset>[];
      var depthSum = 0.0;
      for (final corner in face.corners) {
        final p = c.project(corner, size);
        if (p == null) break;
        poly.add(p.screen);
        depthSum += p.depth;
      }
      if (poly.length == 4) {
        drawList.add((
          depth: depthSum / 4.0,
          poly: poly,
          spec: face,
          shade: facing.clamp(0.1, 1.0),
        ));
      }
    }

    drawList.sort((a, b) => b.depth.compareTo(a.depth));
    final baseSurface = isDark ? const Color(0xFF1E293B) : Colors.white;
    for (final item in drawList) {
      final path = Path()..addPolygon(item.poly, true);
      final fill = Color.lerp(
        baseSurface,
        item.spec.tint,
        isDark ? 0.16 + item.shade * 0.12 : 0.08 + item.shade * 0.1,
      )!;
      canvas.drawPath(path, Paint()..color = fill);
      canvas.drawPath(
        path,
        Paint()
          ..color = borderColor.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );

      final center =
          (item.poly[0] + item.poly[1] + item.poly[2] + item.poly[3]) / 4.0;
      final tp = TextPainter(
        text: TextSpan(
          text: item.spec.label,
          style: TextStyle(
            color: textColor.withValues(alpha: 0.65 + item.shade * 0.35),
            fontSize: 8.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _Feather3DViewCubePainter oldDelegate) =>
      oldDelegate.camera != camera ||
      oldDelegate.isDark != isDark ||
      oldDelegate.accentColor != accentColor;
}

/// Interactive 3D Key-Light Direction Orb for the 3D Studio right panel.
class Feather3DLightOrb extends StatelessWidget {
  final Vec3 lightDirection;
  final Color lightColor;
  final ValueChanged<Vec3> onChanged;

  const Feather3DLightOrb({
    super.key,
    required this.lightDirection,
    required this.lightColor,
    required this.onChanged,
  });

  void _updateFromLocal(Offset localPos, double diameter) {
    final r = diameter * 0.5;
    var nx = ((localPos.dx - r) / (r * 0.85)).clamp(-1.0, 1.0);
    var ny = -((localPos.dy - r) / (r * 0.85)).clamp(-1.0, 1.0);
    final lenSq = nx * nx + ny * ny;
    if (lenSq > 0.96) {
      final inv = math.sqrt(0.96 / lenSq);
      nx *= inv;
      ny *= inv;
    }
    final nz = math.sqrt(math.max(0.04, 1.0 - nx * nx - ny * ny));
    onChanged(Vec3(nx, ny, nz).normalized());
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    const size = 68.0;
    final dir = lightDirection.normalized();
    final dotOffset = Offset(
      size * 0.5 + dir.x * (size * 0.38),
      size * 0.5 - dir.y * (size * 0.38),
    );

    return GestureDetector(
      key: const ValueKey('feather-3d-light-orb'),
      onPanStart: (d) => _updateFromLocal(d.localPosition, size),
      onPanUpdate: (d) => _updateFromLocal(d.localPosition, size),
      onTapDown: (d) => _updateFromLocal(d.localPosition, size),
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _LightOrbPainter(
            dotOffset: dotOffset,
            lightColor: lightColor,
            accentColor: tokens.accent,
            borderColor: tokens.panelBorder,
            isDark: Theme.of(context).brightness == Brightness.dark,
          ),
        ),
      ),
    );
  }
}

class _LightOrbPainter extends CustomPainter {
  final Offset dotOffset;
  final Color lightColor;
  final Color accentColor;
  final Color borderColor;
  final bool isDark;

  const _LightOrbPainter({
    required this.dotOffset,
    required this.lightColor,
    required this.accentColor,
    required this.borderColor,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final radius = size.width * 0.46;
    final focalAlign = Alignment(
      ((dotOffset.dx - center.dx) / radius).clamp(-0.85, 0.85),
      ((dotOffset.dy - center.dy) / radius).clamp(-0.85, 0.85),
    );
    final spherePaint = Paint()
      ..shader = RadialGradient(
        center: focalAlign,
        radius: 0.95,
        colors: [
          Color.lerp(lightColor, Colors.white, 0.35)!,
          isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
          isDark ? const Color(0xFF0F172A) : const Color(0xFF64748B),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, spherePaint);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
    canvas.drawCircle(dotOffset, 5.2, Paint()..color = accentColor);
    canvas.drawCircle(
      dotOffset,
      5.2,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(covariant _LightOrbPainter oldDelegate) =>
      oldDelegate.dotOffset != dotOffset ||
      oldDelegate.lightColor != lightColor ||
      oldDelegate.isDark != isDark;
}
