import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Immutable 3D vector for Feather-style spatial drawing, raycasting, and export.
@immutable
class Vec3 {
  final double x;
  final double y;
  final double z;

  const Vec3(this.x, this.y, this.z);

  static const Vec3 zero = Vec3(0, 0, 0);
  static const Vec3 unitX = Vec3(1, 0, 0);
  static const Vec3 unitY = Vec3(0, 1, 0);
  static const Vec3 unitZ = Vec3(0, 0, 1);

  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator -() => Vec3(-x, -y, -z);
  Vec3 operator *(double s) => Vec3(x * s, y * s, z * s);
  Vec3 operator /(double s) => s == 0 ? Vec3.zero : Vec3(x / s, y / s, z / s);

  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;

  Vec3 cross(Vec3 o) =>
      Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);

  double get lengthSquared => x * x + y * y + z * z;
  double get length => math.sqrt(lengthSquared);

  Vec3 normalized() {
    final len = length;
    if (len < 1e-8) return Vec3.zero;
    return this / len;
  }

  double distanceTo(Vec3 other) => (this - other).length;

  static Vec3 lerp(Vec3 a, Vec3 b, double t) =>
      Vec3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t);

  Vec3 rotateY(double radians) {
    final c = math.cos(radians);
    final s = math.sin(radians);
    return Vec3(x * c + z * s, y, -x * s + z * c);
  }

  Vec3 rotateX(double radians) {
    final c = math.cos(radians);
    final s = math.sin(radians);
    return Vec3(x, y * c - z * s, y * s + z * c);
  }

  List<double> toJson() => [x, y, z];

  factory Vec3.fromJson(dynamic raw, {Vec3 fallback = Vec3.zero}) {
    if (raw is List && raw.length >= 3) {
      final rx = (raw[0] as num?)?.toDouble();
      final ry = (raw[1] as num?)?.toDouble();
      final rz = (raw[2] as num?)?.toDouble();
      if (rx != null &&
          ry != null &&
          rz != null &&
          rx.isFinite &&
          ry.isFinite &&
          rz.isFinite) {
        return Vec3(rx, ry, rz);
      }
    }
    return fallback;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Vec3 &&
          (x - other.x).abs() < 1e-6 &&
          (y - other.y).abs() < 1e-6 &&
          (z - other.z).abs() < 1e-6;

  @override
  int get hashCode => Object.hash(
    (x * 10000).round(),
    (y * 10000).round(),
    (z * 10000).round(),
  );
}

/// 3D drawing guide surfaces inspired by Feather 3D (`feather.art`).
enum Feather3DGuideKind {
  cameraPlane('Free Plane', 'Draw facing the current camera view'),
  floorPlane('Floor XZ', 'Horizontal ground plane'),
  frontPlane('Front XY', 'Vertical front plane'),
  sidePlane('Side YZ', 'Vertical side profile plane'),
  sphere('Sphere', 'Wrap strokes around a 3D sphere'),
  cylinder('Cylinder', 'Wrap strokes around a 3D cylinder'),
  box('Box', 'Sketch on all 6 faces of a 3D box'),
  cone('Cone', 'Wrap strokes around a 3D cone');

  final String label;
  final String description;
  const Feather3DGuideKind(this.label, this.description);

  static Feather3DGuideKind fromName(String? name) {
    for (final value in Feather3DGuideKind.values) {
      if (value.name == name) return value;
    }
    return Feather3DGuideKind.cameraPlane;
  }
}

/// 3D brush visual treatments inspired by Feather 3D brushes.
enum Feather3DBrushStyle {
  smoothTube('Tube'),
  flatRibbon('Ribbon'),
  calligraphy('Calligraphy'),
  toonInk('Toon Ink'),
  neonGlow('Glow'),
  dotted('Dotted');

  final String label;
  const Feather3DBrushStyle(this.label);

  static Feather3DBrushStyle fromName(String? name) {
    for (final value in Feather3DBrushStyle.values) {
      if (value.name == name) return value;
    }
    return Feather3DBrushStyle.smoothTube;
  }
}

/// Post-processing look presets for the 3D Drawing Studio canvas.
enum Feather3DPostFx {
  clean('Clean'),
  toonOutline('Toon'),
  glow('Bloom'),
  depthFog('Depth Fog');

  final String label;
  const Feather3DPostFx(this.label);

  static Feather3DPostFx fromName(String? name) {
    for (final value in Feather3DPostFx.values) {
      if (value.name == name) return value;
    }
    return Feather3DPostFx.clean;
  }
}

/// Screen-space projection result with camera-space depth (`depth > 0` is in front).
@immutable
class Projected3DPoint {
  final Offset screen;
  final double depth;
  final double scale;

  const Projected3DPoint({
    required this.screen,
    required this.depth,
    required this.scale,
  });
}

/// 3D ray emitted from the perspective camera through a 2D viewport pixel.
@immutable
class Ray3D {
  final Vec3 origin;
  final Vec3 direction;

  const Ray3D({required this.origin, required this.direction});

  Vec3 at(double t) => origin + direction * t;
}

/// Spherical turntable orbit camera with adjustable focal FOV and pivot target.
@immutable
class Feather3DCameraState {
  final double yaw;
  final double pitch;
  final double distance;
  final double fovDegrees;
  final Vec3 target;

  const Feather3DCameraState({
    this.yaw = 0.62,
    this.pitch = 0.38,
    this.distance = 8.2,
    this.fovDegrees = 45.0,
    this.target = const Vec3(0, 0.5, 0),
  });

  static const Feather3DCameraState iso = Feather3DCameraState(
    yaw: 0.62,
    pitch: 0.38,
    distance: 8.2,
    fovDegrees: 45.0,
    target: Vec3(0, 0.5, 0),
  );

  static const Feather3DCameraState front = Feather3DCameraState(
    yaw: 0.0,
    pitch: 0.0,
    distance: 8.0,
    fovDegrees: 42.0,
    target: Vec3(0, 0.5, 0),
  );

  static const Feather3DCameraState back = Feather3DCameraState(
    yaw: math.pi,
    pitch: 0.0,
    distance: 8.0,
    fovDegrees: 42.0,
    target: Vec3(0, 0.5, 0),
  );

  static const Feather3DCameraState rightView = Feather3DCameraState(
    yaw: math.pi / 2,
    pitch: 0.0,
    distance: 8.0,
    fovDegrees: 42.0,
    target: Vec3(0, 0.5, 0),
  );

  static const Feather3DCameraState leftView = Feather3DCameraState(
    yaw: -math.pi / 2,
    pitch: 0.0,
    distance: 8.0,
    fovDegrees: 42.0,
    target: Vec3(0, 0.5, 0),
  );

  static const Feather3DCameraState top = Feather3DCameraState(
    yaw: 0.0,
    pitch: 1.48,
    distance: 8.6,
    fovDegrees: 40.0,
    target: Vec3(0, 0.0, 0),
  );

  double get clampedPitch => pitch.clamp(-1.52, 1.52);
  double get clampedDistance => distance.clamp(1.6, 42.0);
  double get clampedFov => fovDegrees.clamp(16.0, 95.0);

  Vec3 get eyePosition {
    final cp = math.cos(clampedPitch);
    final sp = math.sin(clampedPitch);
    final cy = math.cos(yaw);
    final sy = math.sin(yaw);
    return target +
        Vec3(
          clampedDistance * cp * sy,
          clampedDistance * sp,
          clampedDistance * cp * cy,
        );
  }

  /// Unit vector pointing from camera eye toward [target].
  Vec3 get forward => (target - eyePosition).normalized();

  /// Unit vector pointing toward screen right.
  Vec3 get right {
    final r = forward.cross(Vec3.unitY);
    if (r.lengthSquared < 1e-6) {
      return Vec3(math.cos(yaw), 0, -math.sin(yaw)).normalized();
    }
    return r.normalized();
  }

  /// Unit vector pointing toward screen up.
  Vec3 get up => right.cross(forward).normalized();

  double focalLengthPx(Size viewportSize) {
    final halfH = math.max(1.0, viewportSize.height * 0.5);
    final rad = clampedFov * math.pi / 180.0;
    return halfH / math.tan(rad * 0.5);
  }

  /// Projects a 3D world point into 2D viewport coordinates.
  Projected3DPoint? project(Vec3 world, Size viewportSize) {
    if (viewportSize.isEmpty) return null;
    final eye = eyePosition;
    final delta = world - eye;
    final fwd = forward;
    final depth = delta.dot(fwd);
    if (depth <= 0.12) return null;

    final r = right;
    final u = up;
    final camX = delta.dot(r);
    final camY = delta.dot(u);
    final focal = focalLengthPx(viewportSize);
    final scale = focal / depth;
    final sx = viewportSize.width * 0.5 + camX * scale;
    final sy = viewportSize.height * 0.5 - camY * scale;
    if (!sx.isFinite || !sy.isFinite) return null;
    return Projected3DPoint(screen: Offset(sx, sy), depth: depth, scale: scale);
  }

  /// Casts a world-space 3D ray through [screenPos].
  Ray3D unprojectRay(Offset screenPos, Size viewportSize) {
    final eye = eyePosition;
    final focal = focalLengthPx(viewportSize);
    final ndcX = (screenPos.dx - viewportSize.width * 0.5) / focal;
    final ndcY = (viewportSize.height * 0.5 - screenPos.dy) / focal;
    final dir = (forward + right * ndcX + up * ndcY).normalized();
    return Ray3D(origin: eye, direction: dir);
  }

  static Feather3DCameraState lerp(
    Feather3DCameraState a,
    Feather3DCameraState b,
    double t,
  ) {
    // Shortest angular interpolation for yaw.
    var dy = (b.yaw - a.yaw) % (math.pi * 2);
    if (dy > math.pi) dy -= math.pi * 2;
    if (dy < -math.pi) dy += math.pi * 2;
    return Feather3DCameraState(
      yaw: a.yaw + dy * t,
      pitch: a.pitch + (b.pitch - a.pitch) * t,
      distance: a.distance + (b.distance - a.distance) * t,
      fovDegrees: a.fovDegrees + (b.fovDegrees - a.fovDegrees) * t,
      target: Vec3.lerp(a.target, b.target, t),
    );
  }

  Feather3DCameraState copyWith({
    double? yaw,
    double? pitch,
    double? distance,
    double? fovDegrees,
    Vec3? target,
  }) => Feather3DCameraState(
    yaw: yaw ?? this.yaw,
    pitch: (pitch ?? this.pitch).clamp(-1.52, 1.52),
    distance: (distance ?? this.distance).clamp(1.6, 42.0),
    fovDegrees: (fovDegrees ?? this.fovDegrees).clamp(16.0, 95.0),
    target: target ?? this.target,
  );

  Map<String, dynamic> toJson() => {
    'yaw': yaw,
    'pitch': pitch,
    'distance': distance,
    'fovDegrees': fovDegrees,
    'target': target.toJson(),
  };

  factory Feather3DCameraState.fromJson(dynamic raw) {
    if (raw is! Map) return Feather3DCameraState.iso;
    return Feather3DCameraState(
      yaw: (raw['yaw'] as num?)?.toDouble() ?? 0.62,
      pitch: ((raw['pitch'] as num?)?.toDouble() ?? 0.38).clamp(-1.52, 1.52),
      distance: ((raw['distance'] as num?)?.toDouble() ?? 8.2).clamp(1.6, 42.0),
      fovDegrees: ((raw['fovDegrees'] as num?)?.toDouble() ?? 45.0).clamp(
        16.0,
        95.0,
      ),
      target: Vec3.fromJson(raw['target'], fallback: const Vec3(0, 0.5, 0)),
    );
  }
}

/// Single sample along a 3D brush stroke.
@immutable
class Feather3DStrokePoint {
  final Vec3 position;
  final Vec3 normal;
  final double pressure;

  const Feather3DStrokePoint({
    required this.position,
    this.normal = Vec3.unitY,
    this.pressure = 1.0,
  });

  Feather3DStrokePoint copyWith({
    Vec3? position,
    Vec3? normal,
    double? pressure,
  }) => Feather3DStrokePoint(
    position: position ?? this.position,
    normal: normal ?? this.normal,
    pressure: pressure ?? this.pressure,
  );

  Map<String, dynamic> toJson() => {
    'p': position.toJson(),
    'n': normal.toJson(),
    'pr': pressure,
  };

  factory Feather3DStrokePoint.fromJson(dynamic raw) {
    if (raw is! Map) return const Feather3DStrokePoint(position: Vec3.zero);
    return Feather3DStrokePoint(
      position: Vec3.fromJson(raw['p']),
      normal: Vec3.fromJson(raw['n'], fallback: Vec3.unitY),
      pressure: ((raw['pr'] as num?)?.toDouble() ?? 1.0).clamp(0.1, 2.0),
    );
  }
}

/// Persistent 3D stroke drawn in Feather-style 3D Drawing Studio.
@immutable
class Feather3DStroke {
  final String id;
  final String layerId;
  final Color color;
  final double baseWidth;
  final double opacity;
  final Feather3DBrushStyle brushStyle;
  final String? studioBrushName;
  final Map<String, dynamic>? engineConfigJson;
  final List<Feather3DStrokePoint> points;

  const Feather3DStroke({
    required this.id,
    required this.layerId,
    required this.color,
    required this.baseWidth,
    this.opacity = 1.0,
    this.brushStyle = Feather3DBrushStyle.smoothTube,
    this.studioBrushName,
    this.engineConfigJson,
    required this.points,
  });

  static const Set<String> _flatBrushNames = {
    'marker',
    'markerDry',
    'highlighter',
    'bristlesFlat',
    'bristlesFlatRough',
    'bristlesGlaze',
    'dryRoller',
    'waxCrayon',
    'oilPastel',
  };

  static const Set<String> _calligraphyBrushNames = {
    'calligraphyNib',
    'quillFeather',
    'wetKnife',
    'blenderKnife',
    'pencilTilted',
  };

  bool get exportsAsFlatRibbon =>
      brushStyle == Feather3DBrushStyle.flatRibbon ||
      (studioBrushName != null && _flatBrushNames.contains(studioBrushName));

  bool get exportsAsCalligraphyRibbon =>
      brushStyle == Feather3DBrushStyle.calligraphy ||
      (studioBrushName != null &&
          _calligraphyBrushNames.contains(studioBrushName));

  Feather3DStroke mirrored({bool mirrorX = false, bool mirrorZ = false}) {
    final sx = mirrorX ? -1.0 : 1.0;
    final sz = mirrorZ ? -1.0 : 1.0;
    return Feather3DStroke(
      id: '${id}_m${mirrorX ? 'x' : ''}${mirrorZ ? 'z' : ''}',
      layerId: layerId,
      color: color,
      baseWidth: baseWidth,
      opacity: opacity,
      brushStyle: brushStyle,
      studioBrushName: studioBrushName,
      engineConfigJson: engineConfigJson,
      points: [
        for (final pt in points)
          Feather3DStrokePoint(
            position: Vec3(
              pt.position.x * sx,
              pt.position.y,
              pt.position.z * sz,
            ),
            normal: Vec3(pt.normal.x * sx, pt.normal.y, pt.normal.z * sz),
            pressure: pt.pressure,
          ),
      ],
    );
  }

  Feather3DStroke copyWith({
    String? id,
    String? layerId,
    Color? color,
    double? baseWidth,
    double? opacity,
    Feather3DBrushStyle? brushStyle,
    String? studioBrushName,
    Map<String, dynamic>? engineConfigJson,
    List<Feather3DStrokePoint>? points,
  }) => Feather3DStroke(
    id: id ?? this.id,
    layerId: layerId ?? this.layerId,
    color: color ?? this.color,
    baseWidth: baseWidth ?? this.baseWidth,
    opacity: opacity ?? this.opacity,
    brushStyle: brushStyle ?? this.brushStyle,
    studioBrushName: studioBrushName ?? this.studioBrushName,
    engineConfigJson: engineConfigJson ?? this.engineConfigJson,
    points: points ?? this.points,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'layerId': layerId,
    'color': color.toARGB32(),
    'baseWidth': baseWidth,
    'opacity': opacity,
    'brushStyle': brushStyle.name,
    if (studioBrushName != null) 'studioBrushName': studioBrushName,
    if (engineConfigJson != null) 'engineConfigJson': engineConfigJson,
    'points': points.map((p) => p.toJson()).toList(growable: false),
  };

  factory Feather3DStroke.fromJson(dynamic raw) {
    if (raw is! Map) {
      return const Feather3DStroke(
        id: 'stroke',
        layerId: 'layer_0',
        color: Color(0xFF1E293B),
        baseWidth: 0.08,
        points: [],
      );
    }
    final rawPoints = raw['points'] as List<dynamic>? ?? const [];
    final rawEngine = raw['engineConfigJson'];
    return Feather3DStroke(
      id: raw['id'] as String? ?? 'stroke',
      layerId: raw['layerId'] as String? ?? 'layer_0',
      color: Color((raw['color'] as num?)?.toInt() ?? 0xFF1E293B),
      baseWidth: ((raw['baseWidth'] as num?)?.toDouble() ?? 0.08).clamp(
        0.008,
        1.5,
      ),
      opacity: ((raw['opacity'] as num?)?.toDouble() ?? 1.0).clamp(0.05, 1.0),
      brushStyle: Feather3DBrushStyle.fromName(raw['brushStyle'] as String?),
      studioBrushName: raw['studioBrushName'] as String?,
      engineConfigJson: rawEngine is Map
          ? Map<String, dynamic>.from(rawEngine)
          : null,
      points: rawPoints
          .map(Feather3DStrokePoint.fromJson)
          .toList(growable: false),
    );
  }
}

/// Captured 3D camera keyframe for Feather-style "Sequence" storytelling.
@immutable
class Feather3DCameraShot {
  final String id;
  final String label;
  final Feather3DCameraState camera;

  const Feather3DCameraShot({
    required this.id,
    required this.label,
    required this.camera,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'camera': camera.toJson(),
  };

  factory Feather3DCameraShot.fromJson(dynamic raw) {
    if (raw is! Map) {
      return const Feather3DCameraShot(
        id: 'shot_1',
        label: 'Shot 1',
        camera: Feather3DCameraState.iso,
      );
    }
    return Feather3DCameraShot(
      id: raw['id'] as String? ?? 'shot_1',
      label: raw['label'] as String? ?? 'Shot',
      camera: Feather3DCameraState.fromJson(raw['camera']),
    );
  }
}

/// Complete serializable 3D Drawing Studio scene persisted inside
/// [DrawingPaperPayload.scene3d].
@immutable
class Feather3DSceneData {
  final bool enabled;
  final Feather3DCameraState camera;
  final Feather3DGuideKind activeGuide;
  final double guideOffset;
  final double guideRadius;
  final bool showFloorGrid;
  final bool showGuideWireframe;
  final bool mirrorX;
  final bool mirrorZ;
  final bool lightingEnabled;
  final bool floorShadowEnabled;
  final Feather3DBrushStyle activeBrushStyle;
  final Feather3DPostFx postFx;
  final List<Feather3DStroke> strokes;
  final List<Feather3DCameraShot> sequenceShots;

  const Feather3DSceneData({
    this.enabled = true,
    this.camera = Feather3DCameraState.iso,
    this.activeGuide = Feather3DGuideKind.cameraPlane,
    this.guideOffset = 0.0,
    this.guideRadius = 1.65,
    this.showFloorGrid = true,
    this.showGuideWireframe = true,
    this.mirrorX = false,
    this.mirrorZ = false,
    this.lightingEnabled = true,
    this.floorShadowEnabled = true,
    this.activeBrushStyle = Feather3DBrushStyle.smoothTube,
    this.postFx = Feather3DPostFx.clean,
    this.strokes = const [],
    this.sequenceShots = const [],
  });

  Feather3DSceneData clone() => Feather3DSceneData(
    enabled: enabled,
    camera: camera,
    activeGuide: activeGuide,
    guideOffset: guideOffset,
    guideRadius: guideRadius,
    showFloorGrid: showFloorGrid,
    showGuideWireframe: showGuideWireframe,
    mirrorX: mirrorX,
    mirrorZ: mirrorZ,
    lightingEnabled: lightingEnabled,
    floorShadowEnabled: floorShadowEnabled,
    activeBrushStyle: activeBrushStyle,
    postFx: postFx,
    strokes: List<Feather3DStroke>.of(strokes),
    sequenceShots: List<Feather3DCameraShot>.of(sequenceShots),
  );

  Feather3DSceneData copyWith({
    bool? enabled,
    Feather3DCameraState? camera,
    Feather3DGuideKind? activeGuide,
    double? guideOffset,
    double? guideRadius,
    bool? showFloorGrid,
    bool? showGuideWireframe,
    bool? mirrorX,
    bool? mirrorZ,
    bool? lightingEnabled,
    bool? floorShadowEnabled,
    Feather3DBrushStyle? activeBrushStyle,
    Feather3DPostFx? postFx,
    List<Feather3DStroke>? strokes,
    List<Feather3DCameraShot>? sequenceShots,
  }) => Feather3DSceneData(
    enabled: enabled ?? this.enabled,
    camera: camera ?? this.camera,
    activeGuide: activeGuide ?? this.activeGuide,
    guideOffset: (guideOffset ?? this.guideOffset).clamp(-6.0, 6.0),
    guideRadius: (guideRadius ?? this.guideRadius).clamp(0.4, 5.0),
    showFloorGrid: showFloorGrid ?? this.showFloorGrid,
    showGuideWireframe: showGuideWireframe ?? this.showGuideWireframe,
    mirrorX: mirrorX ?? this.mirrorX,
    mirrorZ: mirrorZ ?? this.mirrorZ,
    lightingEnabled: lightingEnabled ?? this.lightingEnabled,
    floorShadowEnabled: floorShadowEnabled ?? this.floorShadowEnabled,
    activeBrushStyle: activeBrushStyle ?? this.activeBrushStyle,
    postFx: postFx ?? this.postFx,
    strokes: strokes ?? this.strokes,
    sequenceShots: sequenceShots ?? this.sequenceShots,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'camera': camera.toJson(),
    'activeGuide': activeGuide.name,
    'guideOffset': guideOffset,
    'guideRadius': guideRadius,
    'showFloorGrid': showFloorGrid,
    'showGuideWireframe': showGuideWireframe,
    'mirrorX': mirrorX,
    'mirrorZ': mirrorZ,
    'lightingEnabled': lightingEnabled,
    'floorShadowEnabled': floorShadowEnabled,
    'activeBrushStyle': activeBrushStyle.name,
    'postFx': postFx.name,
    'strokes': strokes.map((s) => s.toJson()).toList(growable: false),
    'sequenceShots': sequenceShots
        .map((s) => s.toJson())
        .toList(growable: false),
  };

  factory Feather3DSceneData.fromJson(dynamic raw) {
    if (raw is! Map) return const Feather3DSceneData();
    final rawStrokes = raw['strokes'] as List<dynamic>? ?? const [];
    final rawShots = raw['sequenceShots'] as List<dynamic>? ?? const [];
    return Feather3DSceneData(
      enabled: raw['enabled'] as bool? ?? true,
      camera: Feather3DCameraState.fromJson(raw['camera']),
      activeGuide: Feather3DGuideKind.fromName(raw['activeGuide'] as String?),
      guideOffset: ((raw['guideOffset'] as num?)?.toDouble() ?? 0.0).clamp(
        -6.0,
        6.0,
      ),
      guideRadius: ((raw['guideRadius'] as num?)?.toDouble() ?? 1.65).clamp(
        0.4,
        5.0,
      ),
      showFloorGrid: raw['showFloorGrid'] as bool? ?? true,
      showGuideWireframe: raw['showGuideWireframe'] as bool? ?? true,
      mirrorX: raw['mirrorX'] as bool? ?? false,
      mirrorZ: raw['mirrorZ'] as bool? ?? false,
      lightingEnabled: raw['lightingEnabled'] as bool? ?? true,
      floorShadowEnabled: raw['floorShadowEnabled'] as bool? ?? true,
      activeBrushStyle: Feather3DBrushStyle.fromName(
        raw['activeBrushStyle'] as String?,
      ),
      postFx: Feather3DPostFx.fromName(raw['postFx'] as String?),
      strokes: rawStrokes.map(Feather3DStroke.fromJson).toList(growable: false),
      sequenceShots: rawShots
          .map(Feather3DCameraShot.fromJson)
          .toList(growable: false),
    );
  }
}

/// Analytic 3D raycaster mapping 2D screen pointer coordinates onto the active
/// Feather 3D drawing guide (planes + sphere, cylinder, box, cone primitives).
abstract final class Feather3DRaycaster {
  /// Returns the closest surface intersection `({Vec3 point, Vec3 normal})`
  /// along [ray] for [scene]'s active guide, falling back to the camera-facing
  /// plane through `scene.camera.target` when a primitive is missed.
  static ({Vec3 point, Vec3 normal})? intersectGuide(
    Ray3D ray,
    Feather3DSceneData scene,
  ) {
    final center = Vec3(0, scene.guideRadius, 0);
    final hit = switch (scene.activeGuide) {
      Feather3DGuideKind.cameraPlane => _intersectPlane(
        ray,
        scene.camera.target + scene.camera.forward * scene.guideOffset,
        -scene.camera.forward,
      ),
      Feather3DGuideKind.floorPlane => _intersectPlane(
        ray,
        Vec3(0, scene.guideOffset, 0),
        Vec3.unitY,
      ),
      Feather3DGuideKind.frontPlane => _intersectPlane(
        ray,
        Vec3(0, 0, scene.guideOffset),
        Vec3.unitZ,
      ),
      Feather3DGuideKind.sidePlane => _intersectPlane(
        ray,
        Vec3(scene.guideOffset, 0, 0),
        Vec3.unitX,
      ),
      Feather3DGuideKind.sphere => _intersectSphere(
        ray,
        center,
        scene.guideRadius,
      ),
      Feather3DGuideKind.cylinder => _intersectCylinder(
        ray,
        radius: scene.guideRadius * 0.72,
        minY: 0.0,
        maxY: scene.guideRadius * 2.1,
      ),
      Feather3DGuideKind.box => _intersectBox(
        ray,
        minPt: Vec3(-scene.guideRadius * 0.8, 0.0, -scene.guideRadius * 0.8),
        maxPt: Vec3(
          scene.guideRadius * 0.8,
          scene.guideRadius * 1.6,
          scene.guideRadius * 0.8,
        ),
      ),
      Feather3DGuideKind.cone => _intersectCone(
        ray,
        radius: scene.guideRadius * 0.85,
        height: scene.guideRadius * 2.0,
      ),
    };
    if (hit != null) return hit;
    // Graceful fallback onto camera-facing plane at target so sketching never stalls.
    return _intersectPlane(ray, scene.camera.target, -scene.camera.forward);
  }

  static ({Vec3 point, Vec3 normal})? _intersectPlane(
    Ray3D ray,
    Vec3 planePoint,
    Vec3 planeNormal,
  ) {
    final n = planeNormal.normalized();
    final denom = ray.direction.dot(n);
    if (denom.abs() < 1e-5) return null;
    final t = (planePoint - ray.origin).dot(n) / denom;
    if (t <= 0.1 || t > 80.0) return null;
    final hitNormal = denom < 0 ? n : -n;
    return (point: ray.at(t), normal: hitNormal);
  }

  static ({Vec3 point, Vec3 normal})? _intersectSphere(
    Ray3D ray,
    Vec3 center,
    double radius,
  ) {
    final oc = ray.origin - center;
    final b = oc.dot(ray.direction);
    final c = oc.dot(oc) - radius * radius;
    final disc = b * b - c;
    if (disc < 0) return null;
    final sqrtD = math.sqrt(disc);
    var t = -b - sqrtD;
    if (t <= 0.1) t = -b + sqrtD;
    if (t <= 0.1) return null;
    final pt = ray.at(t);
    return (point: pt, normal: (pt - center).normalized());
  }

  static ({Vec3 point, Vec3 normal})? _intersectCylinder(
    Ray3D ray, {
    required double radius,
    required double minY,
    required double maxY,
  }) {
    double? bestT;
    Vec3? bestNormal;

    final a =
        ray.direction.x * ray.direction.x + ray.direction.z * ray.direction.z;
    if (a > 1e-7) {
      final b =
          2.0 *
          (ray.origin.x * ray.direction.x + ray.origin.z * ray.direction.z);
      final c =
          ray.origin.x * ray.origin.x +
          ray.origin.z * ray.origin.z -
          radius * radius;
      final disc = b * b - 4 * a * c;
      if (disc >= 0) {
        final sqrtD = math.sqrt(disc);
        for (final cand in [(-b - sqrtD) / (2 * a), (-b + sqrtD) / (2 * a)]) {
          if (cand > 0.1 && (bestT == null || cand < bestT)) {
            final p = ray.at(cand);
            if (p.y >= minY && p.y <= maxY) {
              bestT = cand;
              bestNormal = Vec3(p.x, 0, p.z).normalized();
            }
          }
        }
      }
    }

    // Top and bottom caps
    for (final capY in [maxY, minY]) {
      final capHit = _intersectPlane(
        ray,
        Vec3(0, capY, 0),
        capY == maxY ? Vec3.unitY : -Vec3.unitY,
      );
      if (capHit != null) {
        final r2 =
            capHit.point.x * capHit.point.x + capHit.point.z * capHit.point.z;
        if (r2 <= radius * radius) {
          final t = (capHit.point - ray.origin).length;
          if (bestT == null || t < bestT) {
            bestT = t;
            bestNormal = capHit.normal;
          }
        }
      }
    }

    if (bestT == null || bestNormal == null) return null;
    return (point: ray.at(bestT), normal: bestNormal);
  }

  static ({Vec3 point, Vec3 normal})? _intersectBox(
    Ray3D ray, {
    required Vec3 minPt,
    required Vec3 maxPt,
  }) {
    double tMin = 0.1;
    double tMax = 80.0;
    Vec3 hitNormal = Vec3.unitY;

    bool slab(double o, double d, double lo, double hi, Vec3 negN, Vec3 posN) {
      if (d.abs() < 1e-7) return o >= lo && o <= hi;
      var t1 = (lo - o) / d;
      var t2 = (hi - o) / d;
      var n = negN;
      if (t1 > t2) {
        final tmp = t1;
        t1 = t2;
        t2 = tmp;
        n = posN;
      }
      if (t1 > tMin) {
        tMin = t1;
        hitNormal = n;
      }
      if (t2 < tMax) tMax = t2;
      return tMin <= tMax;
    }

    if (!slab(
      ray.origin.x,
      ray.direction.x,
      minPt.x,
      maxPt.x,
      -Vec3.unitX,
      Vec3.unitX,
    )) {
      return null;
    }
    if (!slab(
      ray.origin.y,
      ray.direction.y,
      minPt.y,
      maxPt.y,
      -Vec3.unitY,
      Vec3.unitY,
    )) {
      return null;
    }
    if (!slab(
      ray.origin.z,
      ray.direction.z,
      minPt.z,
      maxPt.z,
      -Vec3.unitZ,
      Vec3.unitZ,
    )) {
      return null;
    }
    return (point: ray.at(tMin), normal: hitNormal);
  }

  static ({Vec3 point, Vec3 normal})? _intersectCone(
    Ray3D ray, {
    required double radius,
    required double height,
  }) {
    // Apex at (0, height, 0), base at y = 0 with radius `radius`.
    final k = radius / height;
    final k2 = k * k;
    final ox = ray.origin.x;
    final oy = ray.origin.y - height;
    final oz = ray.origin.z;
    final dx = ray.direction.x;
    final dy = ray.direction.y;
    final dz = ray.direction.z;

    final a = dx * dx + dz * dz - k2 * dy * dy;
    final b = 2.0 * (ox * dx + oz * dz - k2 * oy * dy);
    final c = ox * ox + oz * oz - k2 * oy * oy;

    double? bestT;
    Vec3? bestNormal;
    final disc = b * b - 4 * a * c;
    if (a.abs() > 1e-7 && disc >= 0) {
      final sqrtD = math.sqrt(disc);
      for (final cand in [(-b - sqrtD) / (2 * a), (-b + sqrtD) / (2 * a)]) {
        if (cand > 0.1 && (bestT == null || cand < bestT)) {
          final p = ray.at(cand);
          if (p.y >= 0.0 && p.y <= height) {
            bestT = cand;
            final radial = math.sqrt(p.x * p.x + p.z * p.z);
            bestNormal = Vec3(p.x, radial * k, p.z).normalized();
          }
        }
      }
    }
    // Base disk at y = 0
    final baseHit = _intersectPlane(ray, Vec3.zero, -Vec3.unitY);
    if (baseHit != null) {
      final r2 =
          baseHit.point.x * baseHit.point.x + baseHit.point.z * baseHit.point.z;
      if (r2 <= radius * radius) {
        final t = (baseHit.point - ray.origin).length;
        if (bestT == null || t < bestT) {
          bestT = t;
          bestNormal = -Vec3.unitY;
        }
      }
    }
    if (bestT == null || bestNormal == null) return null;
    return (point: ray.at(bestT), normal: bestNormal);
  }
}
