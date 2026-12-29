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

  Vec3 rotateZ(double radians) {
    final c = math.cos(radians);
    final s = math.sin(radians);
    return Vec3(x * c - y * s, x * s + y * c, z);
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
  cone('Cone', 'Wrap strokes around a 3D cone'),
  curvedSurface('Bend Guide', 'Draw on a custom bent 3D curved surface'),
  surfaceSnap(
    'On Surface',
    'Snap and draw strokes directly onto existing 3D meshes',
  );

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

/// 3D repeating motif stamps applied along a 3D stroke path.
enum Feather3DPatternStamp {
  none('Plain'),
  leaf('Leaves'),
  chain('Chain'),
  stitch('Stitch'),
  sparkle('Sparkle'),
  grass('Grass');

  final String label;
  const Feather3DPatternStamp(this.label);

  static Feather3DPatternStamp fromName(String? name) {
    for (final value in Feather3DPatternStamp.values) {
      if (value.name == name) return value;
    }
    return Feather3DPatternStamp.none;
  }
}

/// Material shading presets for 3D strokes and Loft/Fill/Revolve meshes.
enum Feather3DMaterialKind {
  matteClay('Clay'),
  smoothPlastic('Glossy'),
  metallic('Metallic'),
  toonCel('Toon Cel'),
  emissiveGlow('Emissive'),
  watercolorPaper('Soft Wash');

  final String label;
  const Feather3DMaterialKind(this.label);

  static Feather3DMaterialKind fromName(String? name) {
    for (final value in Feather3DMaterialKind.values) {
      if (value.name == name) return value;
    }
    return Feather3DMaterialKind.matteClay;
  }
}

/// Studio backdrop presets for the 3D Drawing Studio canvas & PNG renders.
enum Feather3DBackdropPreset {
  studioBright('Bright'),
  warmPaper('Warm'),
  darkSlate('Dark'),
  blueprint('Blueprint'),
  transparent('Alpha');

  final String label;
  const Feather3DBackdropPreset(this.label);

  static Feather3DBackdropPreset fromName(String? name) {
    for (final value in Feather3DBackdropPreset.values) {
      if (value.name == name) return value;
    }
    return Feather3DBackdropPreset.studioBright;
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
  final Color? color;

  const Feather3DStrokePoint({
    required this.position,
    this.normal = Vec3.unitY,
    this.pressure = 1.0,
    this.color,
  });

  Feather3DStrokePoint copyWith({
    Vec3? position,
    Vec3? normal,
    double? pressure,
    Color? color,
    bool clearColor = false,
  }) => Feather3DStrokePoint(
    position: position ?? this.position,
    normal: normal ?? this.normal,
    pressure: pressure ?? this.pressure,
    color: clearColor ? null : (color ?? this.color),
  );

  Map<String, dynamic> toJson() => {
    'p': position.toJson(),
    'n': normal.toJson(),
    'pr': pressure,
    if (color != null) 'c': color!.toARGB32(),
  };

  factory Feather3DStrokePoint.fromJson(dynamic raw) {
    if (raw is! Map) return const Feather3DStrokePoint(position: Vec3.zero);
    final rawColor = raw['c'];
    return Feather3DStrokePoint(
      position: Vec3.fromJson(raw['p']),
      normal: Vec3.fromJson(raw['n'], fallback: Vec3.unitY),
      pressure: ((raw['pr'] as num?)?.toDouble() ?? 1.0).clamp(0.1, 2.0),
      color: rawColor is num ? Color(rawColor.toInt()) : null,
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
  final Feather3DMaterialKind material;
  final Feather3DPatternStamp patternStamp;
  final bool isFlat;
  final String? paintModeName;
  final String? paintBlendModeName;
  final String? paintGrainName;
  final String? studioBrushName;
  final Map<String, dynamic>? engineConfigJson;
  final List<Feather3DStrokePoint> points;

  const Feather3DStroke({
    required this.id,
    required this.layerId,
    required this.color,
    required this.baseWidth,
    this.opacity = 1.0,
    this.brushStyle = Feather3DBrushStyle.flatRibbon,
    this.material = Feather3DMaterialKind.matteClay,
    this.patternStamp = Feather3DPatternStamp.none,
    this.isFlat = true,
    this.paintModeName,
    this.paintBlendModeName,
    this.paintGrainName,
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
      isFlat ||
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
      material: material,
      patternStamp: patternStamp,
      isFlat: isFlat,
      paintModeName: paintModeName,
      paintBlendModeName: paintBlendModeName,
      paintGrainName: paintGrainName,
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
            color: pt.color,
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
    Feather3DMaterialKind? material,
    Feather3DPatternStamp? patternStamp,
    bool? isFlat,
    String? paintModeName,
    String? paintBlendModeName,
    String? paintGrainName,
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
    material: material ?? this.material,
    patternStamp: patternStamp ?? this.patternStamp,
    isFlat: isFlat ?? this.isFlat,
    paintModeName: paintModeName ?? this.paintModeName,
    paintBlendModeName: paintBlendModeName ?? this.paintBlendModeName,
    paintGrainName: paintGrainName ?? this.paintGrainName,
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
    'flat': isFlat,
    if (material != Feather3DMaterialKind.matteClay) 'material': material.name,
    if (patternStamp != Feather3DPatternStamp.none)
      'patternStamp': patternStamp.name,
    if (paintModeName != null) 'paintModeName': paintModeName,
    if (paintBlendModeName != null) 'paintBlendModeName': paintBlendModeName,
    if (paintGrainName != null) 'paintGrainName': paintGrainName,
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
    final brushStyle = Feather3DBrushStyle.fromName(
      raw['brushStyle'] as String?,
    );
    final paintModeName = raw['paintModeName'] as String?;
    return Feather3DStroke(
      id: raw['id'] as String? ?? 'stroke',
      layerId: raw['layerId'] as String? ?? 'layer_0',
      color: Color((raw['color'] as num?)?.toInt() ?? 0xFF1E293B),
      baseWidth: ((raw['baseWidth'] as num?)?.toDouble() ?? 0.08).clamp(
        0.008,
        2.5,
      ),
      opacity: ((raw['opacity'] as num?)?.toDouble() ?? 1.0).clamp(0.05, 1.0),
      brushStyle: brushStyle,
      material: Feather3DMaterialKind.fromName(raw['material'] as String?),
      patternStamp: Feather3DPatternStamp.fromName(
        raw['patternStamp'] as String?,
      ),
      isFlat:
          raw['flat'] as bool? ??
          (brushStyle == Feather3DBrushStyle.flatRibbon ||
              paintModeName != null),
      paintModeName: paintModeName,
      paintBlendModeName: raw['paintBlendModeName'] as String?,
      paintGrainName: raw['paintGrainName'] as String?,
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

/// Generated 3D polygonal surface created by Loft, 3D Fill, Revolve, Primitives,
/// Lasso Fill, Extrude Shell, Imported GLB/OBJ, or Poseable Mannequin.
enum Feather3DMeshKind {
  loft('Loft'),
  fill('3D Fill'),
  revolve('Revolve'),
  primitive('Primitive'),
  lassoFill('Lasso Fill'),
  extruded('Extruded'),
  imported('Imported'),
  mannequin('Mannequin');

  final String label;
  const Feather3DMeshKind(this.label);

  static Feather3DMeshKind fromName(String? name) {
    for (final value in Feather3DMeshKind.values) {
      if (value.name == name) return value;
    }
    return Feather3DMeshKind.loft;
  }
}

@immutable
class Feather3DMeshSurface {
  final String id;
  final String layerId;
  final Feather3DMeshKind kind;
  final Color color;
  final double opacity;
  final Feather3DMaterialKind material;
  final List<Vec3> vertices;
  final List<Vec3> normals;
  final List<int> indices;
  final List<Color>? vertexColors;
  final List<double>? vertexRoughness;
  final List<double>? vertexMetallic;
  final List<double>? vertexEmissive;

  const Feather3DMeshSurface({
    required this.id,
    required this.layerId,
    required this.kind,
    required this.color,
    this.opacity = 0.96,
    this.material = Feather3DMaterialKind.matteClay,
    required this.vertices,
    required this.normals,
    required this.indices,
    this.vertexColors,
    this.vertexRoughness,
    this.vertexMetallic,
    this.vertexEmissive,
  });

  Color colorAtVertex(int index) {
    final vc = vertexColors;
    if (vc != null && index >= 0 && index < vc.length) {
      return vc[index];
    }
    return color;
  }

  double defaultRoughness() => switch (material) {
    Feather3DMaterialKind.matteClay => 0.82,
    Feather3DMaterialKind.smoothPlastic => 0.24,
    Feather3DMaterialKind.metallic => 0.28,
    Feather3DMaterialKind.toonCel => 0.9,
    Feather3DMaterialKind.emissiveGlow => 0.35,
    Feather3DMaterialKind.watercolorPaper => 0.95,
  };

  double defaultMetallic() => switch (material) {
    Feather3DMaterialKind.metallic => 0.88,
    _ => 0.04,
  };

  double defaultEmissive() => switch (material) {
    Feather3DMaterialKind.emissiveGlow => 0.85,
    _ => 0.0,
  };

  double roughnessAtVertex(int index) {
    final vr = vertexRoughness;
    if (vr != null && index >= 0 && index < vr.length) return vr[index];
    return defaultRoughness();
  }

  double metallicAtVertex(int index) {
    final vm = vertexMetallic;
    if (vm != null && index >= 0 && index < vm.length) return vm[index];
    return defaultMetallic();
  }

  double emissiveAtVertex(int index) {
    final ve = vertexEmissive;
    if (ve != null && index >= 0 && index < ve.length) return ve[index];
    return defaultEmissive();
  }

  Feather3DMeshSurface copyWith({
    String? id,
    String? layerId,
    Feather3DMeshKind? kind,
    Color? color,
    double? opacity,
    Feather3DMaterialKind? material,
    List<Vec3>? vertices,
    List<Vec3>? normals,
    List<int>? indices,
    List<Color>? vertexColors,
    List<double>? vertexRoughness,
    List<double>? vertexMetallic,
    List<double>? vertexEmissive,
    bool clearVertexColors = false,
  }) => Feather3DMeshSurface(
    id: id ?? this.id,
    layerId: layerId ?? this.layerId,
    kind: kind ?? this.kind,
    color: color ?? this.color,
    opacity: opacity ?? this.opacity,
    material: material ?? this.material,
    vertices: vertices ?? this.vertices,
    normals: normals ?? this.normals,
    indices: indices ?? this.indices,
    vertexColors: clearVertexColors
        ? null
        : (vertexColors ?? this.vertexColors),
    vertexRoughness: vertexRoughness ?? this.vertexRoughness,
    vertexMetallic: vertexMetallic ?? this.vertexMetallic,
    vertexEmissive: vertexEmissive ?? this.vertexEmissive,
  );

  Feather3DMeshSurface translated(Vec3 delta) =>
      copyWith(vertices: [for (final v in vertices) v + delta]);

  Map<String, dynamic> toJson() => {
    'id': id,
    'layerId': layerId,
    'kind': kind.name,
    'color': color.toARGB32(),
    'opacity': opacity,
    'material': material.name,
    'vertices': vertices.map((v) => v.toJson()).toList(growable: false),
    'normals': normals.map((n) => n.toJson()).toList(growable: false),
    'indices': indices,
    if (vertexColors != null && vertexColors!.length == vertices.length)
      'vertexColors': [for (final c in vertexColors!) c.toARGB32()],
    if (vertexRoughness != null && vertexRoughness!.length == vertices.length)
      'vertexRoughness': vertexRoughness,
    if (vertexMetallic != null && vertexMetallic!.length == vertices.length)
      'vertexMetallic': vertexMetallic,
    if (vertexEmissive != null && vertexEmissive!.length == vertices.length)
      'vertexEmissive': vertexEmissive,
  };

  factory Feather3DMeshSurface.fromJson(dynamic raw) {
    if (raw is! Map) {
      return const Feather3DMeshSurface(
        id: 'mesh',
        layerId: 'layer_1',
        kind: Feather3DMeshKind.loft,
        color: Color(0xFF4F6EF7),
        vertices: [],
        normals: [],
        indices: [],
      );
    }
    final rawVerts = raw['vertices'] as List<dynamic>? ?? const [];
    final rawNorms = raw['normals'] as List<dynamic>? ?? const [];
    final rawIdx = raw['indices'] as List<dynamic>? ?? const [];
    final rawVc = raw['vertexColors'] as List<dynamic>?;
    final rawVr = raw['vertexRoughness'] as List<dynamic>?;
    final rawVm = raw['vertexMetallic'] as List<dynamic>?;
    final rawVe = raw['vertexEmissive'] as List<dynamic>?;
    final verts = rawVerts.map(Vec3.fromJson).toList(growable: false);
    final vc = rawVc != null && rawVc.length == verts.length
        ? [for (final c in rawVc) Color((c as num).toInt())]
        : null;
    final vr = rawVr != null && rawVr.length == verts.length
        ? [for (final v in rawVr) (v as num).toDouble().clamp(0.0, 1.0)]
        : null;
    final vm = rawVm != null && rawVm.length == verts.length
        ? [for (final v in rawVm) (v as num).toDouble().clamp(0.0, 1.0)]
        : null;
    final ve = rawVe != null && rawVe.length == verts.length
        ? [for (final v in rawVe) (v as num).toDouble().clamp(0.0, 1.0)]
        : null;
    return Feather3DMeshSurface(
      id: raw['id'] as String? ?? 'mesh',
      layerId: raw['layerId'] as String? ?? 'layer_1',
      kind: Feather3DMeshKind.fromName(raw['kind'] as String?),
      color: Color((raw['color'] as num?)?.toInt() ?? 0xFF4F6EF7),
      opacity: ((raw['opacity'] as num?)?.toDouble() ?? 0.96).clamp(0.05, 1.0),
      material: Feather3DMaterialKind.fromName(raw['material'] as String?),
      vertices: verts,
      normals: rawNorms
          .map((n) => Vec3.fromJson(n, fallback: Vec3.unitY))
          .toList(growable: false),
      indices: [for (final i in rawIdx) (i as num).toInt()],
      vertexColors: vc,
      vertexRoughness: vr,
      vertexMetallic: vm,
      vertexEmissive: ve,
    );
  }
}

/// 3D Text label or comic Speech Balloon floating in 3D space.
@immutable
class Feather3DTextAnnotation {
  final String id;
  final String layerId;
  final String text;
  final Vec3 position;
  final Color color;
  final Color backgroundColor;
  final double fontSize;
  final bool isSpeechBalloon;
  final Offset tailOffset;

  const Feather3DTextAnnotation({
    required this.id,
    required this.layerId,
    required this.text,
    required this.position,
    this.color = const Color(0xFF0F172A),
    this.backgroundColor = const Color(0xFFFFFFFF),
    this.fontSize = 18.0,
    this.isSpeechBalloon = false,
    this.tailOffset = const Offset(0, 22),
  });

  Feather3DTextAnnotation copyWith({
    String? id,
    String? layerId,
    String? text,
    Vec3? position,
    Color? color,
    Color? backgroundColor,
    double? fontSize,
    bool? isSpeechBalloon,
    Offset? tailOffset,
  }) => Feather3DTextAnnotation(
    id: id ?? this.id,
    layerId: layerId ?? this.layerId,
    text: text ?? this.text,
    position: position ?? this.position,
    color: color ?? this.color,
    backgroundColor: backgroundColor ?? this.backgroundColor,
    fontSize: (fontSize ?? this.fontSize).clamp(10.0, 64.0),
    isSpeechBalloon: isSpeechBalloon ?? this.isSpeechBalloon,
    tailOffset: tailOffset ?? this.tailOffset,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'layerId': layerId,
    'text': text,
    'position': position.toJson(),
    'color': color.toARGB32(),
    'backgroundColor': backgroundColor.toARGB32(),
    'fontSize': fontSize,
    'isSpeechBalloon': isSpeechBalloon,
    'tailOffset': [tailOffset.dx, tailOffset.dy],
  };

  factory Feather3DTextAnnotation.fromJson(dynamic raw) {
    if (raw is! Map) {
      return const Feather3DTextAnnotation(
        id: 'txt',
        layerId: 'layer_1',
        text: 'Note',
        position: Vec3(0, 1.2, 0),
      );
    }
    final rawTail = raw['tailOffset'] as List<dynamic>?;
    return Feather3DTextAnnotation(
      id: raw['id'] as String? ?? 'txt',
      layerId: raw['layerId'] as String? ?? 'layer_1',
      text: raw['text'] as String? ?? '',
      position: Vec3.fromJson(raw['position'], fallback: const Vec3(0, 1.2, 0)),
      color: Color((raw['color'] as num?)?.toInt() ?? 0xFF0F172A),
      backgroundColor: Color(
        (raw['backgroundColor'] as num?)?.toInt() ?? 0xFFFFFFFF,
      ),
      fontSize: ((raw['fontSize'] as num?)?.toDouble() ?? 18.0).clamp(
        10.0,
        64.0,
      ),
      isSpeechBalloon: raw['isSpeechBalloon'] as bool? ?? false,
      tailOffset: rawTail != null && rawTail.length >= 2
          ? Offset(
              (rawTail[0] as num).toDouble(),
              (rawTail[1] as num).toDouble(),
            )
          : const Offset(0, 22),
    );
  }
}

/// 3D Image Decal / Sticker projected onto a 3D surface point & normal.
@immutable
class Feather3DDecalStamp {
  final String id;
  final String layerId;
  final String label;
  final String imageBase64;
  final Vec3 position;
  final Vec3 normal;
  final double size;
  final double rotation;
  final double opacity;

  const Feather3DDecalStamp({
    required this.id,
    required this.layerId,
    required this.label,
    required this.imageBase64,
    required this.position,
    this.normal = Vec3.unitZ,
    this.size = 0.8,
    this.rotation = 0.0,
    this.opacity = 0.95,
  });

  Feather3DDecalStamp copyWith({
    String? id,
    String? layerId,
    String? label,
    String? imageBase64,
    Vec3? position,
    Vec3? normal,
    double? size,
    double? rotation,
    double? opacity,
  }) => Feather3DDecalStamp(
    id: id ?? this.id,
    layerId: layerId ?? this.layerId,
    label: label ?? this.label,
    imageBase64: imageBase64 ?? this.imageBase64,
    position: position ?? this.position,
    normal: normal ?? this.normal,
    size: (size ?? this.size).clamp(0.15, 6.0),
    rotation: rotation ?? this.rotation,
    opacity: (opacity ?? this.opacity).clamp(0.05, 1.0),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'layerId': layerId,
    'label': label,
    'imageBase64': imageBase64,
    'position': position.toJson(),
    'normal': normal.toJson(),
    'size': size,
    'rotation': rotation,
    'opacity': opacity,
  };

  factory Feather3DDecalStamp.fromJson(dynamic raw) {
    if (raw is! Map) {
      return const Feather3DDecalStamp(
        id: 'decal',
        layerId: 'layer_1',
        label: 'Decal',
        imageBase64: '',
        position: Vec3(0, 1.0, 0),
      );
    }
    return Feather3DDecalStamp(
      id: raw['id'] as String? ?? 'decal',
      layerId: raw['layerId'] as String? ?? 'layer_1',
      label: raw['label'] as String? ?? 'Decal',
      imageBase64: raw['imageBase64'] as String? ?? '',
      position: Vec3.fromJson(raw['position'], fallback: const Vec3(0, 1.0, 0)),
      normal: Vec3.fromJson(raw['normal'], fallback: Vec3.unitZ),
      size: ((raw['size'] as num?)?.toDouble() ?? 0.8).clamp(0.15, 6.0),
      rotation: (raw['rotation'] as num?)?.toDouble() ?? 0.0,
      opacity: ((raw['opacity'] as num?)?.toDouble() ?? 0.95).clamp(0.05, 1.0),
    );
  }
}

/// 3D Keyframe Transform for animating an entire layer over time.
@immutable
class Feather3DLayerKeyframe {
  final String id;
  final String layerId;
  final double timeSeconds;
  final Vec3 translation;
  final Vec3 rotationEuler;
  final double scale;

  const Feather3DLayerKeyframe({
    required this.id,
    required this.layerId,
    required this.timeSeconds,
    this.translation = Vec3.zero,
    this.rotationEuler = Vec3.zero,
    this.scale = 1.0,
  });

  Feather3DLayerKeyframe copyWith({
    String? id,
    String? layerId,
    double? timeSeconds,
    Vec3? translation,
    Vec3? rotationEuler,
    double? scale,
  }) => Feather3DLayerKeyframe(
    id: id ?? this.id,
    layerId: layerId ?? this.layerId,
    timeSeconds: (timeSeconds ?? this.timeSeconds).clamp(0.0, 60.0),
    translation: translation ?? this.translation,
    rotationEuler: rotationEuler ?? this.rotationEuler,
    scale: (scale ?? this.scale).clamp(0.1, 10.0),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'layerId': layerId,
    'timeSeconds': timeSeconds,
    'translation': translation.toJson(),
    'rotationEuler': rotationEuler.toJson(),
    'scale': scale,
  };

  factory Feather3DLayerKeyframe.fromJson(dynamic raw) {
    if (raw is! Map) {
      return const Feather3DLayerKeyframe(
        id: 'kf',
        layerId: 'layer_1',
        timeSeconds: 0.0,
      );
    }
    return Feather3DLayerKeyframe(
      id: raw['id'] as String? ?? 'kf',
      layerId: raw['layerId'] as String? ?? 'layer_1',
      timeSeconds: ((raw['timeSeconds'] as num?)?.toDouble() ?? 0.0).clamp(
        0.0,
        60.0,
      ),
      translation: Vec3.fromJson(raw['translation']),
      rotationEuler: Vec3.fromJson(raw['rotationEuler']),
      scale: ((raw['scale'] as num?)?.toDouble() ?? 1.0).clamp(0.1, 10.0),
    );
  }
}

/// 2D reference image plane floating in 3D space for proportion tracing.
@immutable
class Feather3DReferencePlane {
  final String id;
  final String label;
  final String imageBase64;
  final Vec3 center;
  final double width;
  final double height;
  final double yaw;
  final double opacity;
  final bool visible;

  const Feather3DReferencePlane({
    required this.id,
    required this.label,
    required this.imageBase64,
    this.center = const Vec3(0, 1.4, -1.2),
    this.width = 2.6,
    this.height = 2.0,
    this.yaw = 0.0,
    this.opacity = 0.65,
    this.visible = true,
  });

  Feather3DReferencePlane copyWith({
    String? id,
    String? label,
    String? imageBase64,
    Vec3? center,
    double? width,
    double? height,
    double? yaw,
    double? opacity,
    bool? visible,
  }) => Feather3DReferencePlane(
    id: id ?? this.id,
    label: label ?? this.label,
    imageBase64: imageBase64 ?? this.imageBase64,
    center: center ?? this.center,
    width: (width ?? this.width).clamp(0.4, 12.0),
    height: (height ?? this.height).clamp(0.4, 12.0),
    yaw: yaw ?? this.yaw,
    opacity: (opacity ?? this.opacity).clamp(0.08, 1.0),
    visible: visible ?? this.visible,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'imageBase64': imageBase64,
    'center': center.toJson(),
    'width': width,
    'height': height,
    'yaw': yaw,
    'opacity': opacity,
    'visible': visible,
  };

  factory Feather3DReferencePlane.fromJson(dynamic raw) {
    if (raw is! Map) {
      return const Feather3DReferencePlane(
        id: 'ref',
        label: 'Reference',
        imageBase64: '',
      );
    }
    return Feather3DReferencePlane(
      id: raw['id'] as String? ?? 'ref',
      label: raw['label'] as String? ?? 'Reference',
      imageBase64: raw['imageBase64'] as String? ?? '',
      center: Vec3.fromJson(raw['center'], fallback: const Vec3(0, 1.4, -1.2)),
      width: ((raw['width'] as num?)?.toDouble() ?? 2.6).clamp(0.4, 12.0),
      height: ((raw['height'] as num?)?.toDouble() ?? 2.0).clamp(0.4, 12.0),
      yaw: (raw['yaw'] as num?)?.toDouble() ?? 0.0,
      opacity: ((raw['opacity'] as num?)?.toDouble() ?? 0.65).clamp(0.08, 1.0),
      visible: raw['visible'] as bool? ?? true,
    );
  }
}

/// Captured 3D camera keyframe for Feather-style "Sequence" storytelling.
@immutable
class Feather3DCameraShot {
  final String id;
  final String label;
  final Feather3DCameraState camera;
  final double durationSeconds;

  const Feather3DCameraShot({
    required this.id,
    required this.label,
    required this.camera,
    this.durationSeconds = 1.6,
  });

  Feather3DCameraShot copyWith({
    String? id,
    String? label,
    Feather3DCameraState? camera,
    double? durationSeconds,
  }) => Feather3DCameraShot(
    id: id ?? this.id,
    label: label ?? this.label,
    camera: camera ?? this.camera,
    durationSeconds: (durationSeconds ?? this.durationSeconds).clamp(0.3, 12.0),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'camera': camera.toJson(),
    'durationSeconds': durationSeconds,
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
      durationSeconds: ((raw['durationSeconds'] as num?)?.toDouble() ?? 1.6)
          .clamp(0.3, 12.0),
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
  final double guideYaw;
  final List<Vec3> curvedGuideSpine;
  final double curvedGuideHeight;
  final bool showFloorGrid;
  final bool showGuideWireframe;
  final bool mirrorX;
  final bool mirrorZ;
  final int radialSymmetryCount;
  final bool quickShapeEnabled;
  final bool flatStrokeMode;
  final bool surfaceSnapEnabled;
  final bool alphaLockPaint;
  final bool rulerSnapEnabled;
  final double rulerAngleSnapDeg;
  final Feather3DPatternStamp activePatternStamp;
  final bool lightingEnabled;
  final bool floorShadowEnabled;
  final Vec3 lightDirection;
  final Color lightColor;
  final double shadowStrength;
  final Feather3DBackdropPreset backdrop;
  final Feather3DBrushStyle activeBrushStyle;
  final Feather3DMaterialKind activeMaterial;
  final Feather3DPostFx postFx;
  final List<Feather3DStroke> strokes;
  final List<Feather3DMeshSurface> meshes;
  final List<Feather3DReferencePlane> referencePlanes;
  final List<Feather3DCameraShot> sequenceShots;
  final List<Feather3DTextAnnotation> textAnnotations;
  final List<Feather3DDecalStamp> decals;
  final List<Feather3DLayerKeyframe> keyframes;

  const Feather3DSceneData({
    this.enabled = true,
    this.camera = Feather3DCameraState.iso,
    this.activeGuide = Feather3DGuideKind.cameraPlane,
    this.guideOffset = 0.0,
    this.guideRadius = 1.65,
    this.guideYaw = 0.0,
    this.curvedGuideSpine = const [],
    this.curvedGuideHeight = 2.4,
    this.showFloorGrid = true,
    this.showGuideWireframe = true,
    this.mirrorX = false,
    this.mirrorZ = false,
    this.radialSymmetryCount = 1,
    this.quickShapeEnabled = false,
    this.flatStrokeMode = true,
    this.surfaceSnapEnabled = false,
    this.alphaLockPaint = false,
    this.rulerSnapEnabled = false,
    this.rulerAngleSnapDeg = 15.0,
    this.activePatternStamp = Feather3DPatternStamp.none,
    this.lightingEnabled = true,
    this.floorShadowEnabled = true,
    this.lightDirection = const Vec3(0.45, 0.78, 0.42),
    this.lightColor = Colors.white,
    this.shadowStrength = 0.35,
    this.backdrop = Feather3DBackdropPreset.studioBright,
    this.activeBrushStyle = Feather3DBrushStyle.smoothTube,
    this.activeMaterial = Feather3DMaterialKind.matteClay,
    this.postFx = Feather3DPostFx.clean,
    this.strokes = const [],
    this.meshes = const [],
    this.referencePlanes = const [],
    this.sequenceShots = const [],
    this.textAnnotations = const [],
    this.decals = const [],
    this.keyframes = const [],
  });

  Feather3DSceneData clone() => Feather3DSceneData(
    enabled: enabled,
    camera: camera,
    activeGuide: activeGuide,
    guideOffset: guideOffset,
    guideRadius: guideRadius,
    guideYaw: guideYaw,
    curvedGuideSpine: List<Vec3>.of(curvedGuideSpine),
    curvedGuideHeight: curvedGuideHeight,
    showFloorGrid: showFloorGrid,
    showGuideWireframe: showGuideWireframe,
    mirrorX: mirrorX,
    mirrorZ: mirrorZ,
    radialSymmetryCount: radialSymmetryCount,
    quickShapeEnabled: quickShapeEnabled,
    flatStrokeMode: flatStrokeMode,
    surfaceSnapEnabled: surfaceSnapEnabled,
    alphaLockPaint: alphaLockPaint,
    rulerSnapEnabled: rulerSnapEnabled,
    rulerAngleSnapDeg: rulerAngleSnapDeg,
    activePatternStamp: activePatternStamp,
    lightingEnabled: lightingEnabled,
    floorShadowEnabled: floorShadowEnabled,
    lightDirection: lightDirection,
    lightColor: lightColor,
    shadowStrength: shadowStrength,
    backdrop: backdrop,
    activeBrushStyle: activeBrushStyle,
    activeMaterial: activeMaterial,
    postFx: postFx,
    strokes: List<Feather3DStroke>.of(strokes),
    meshes: List<Feather3DMeshSurface>.of(meshes),
    referencePlanes: List<Feather3DReferencePlane>.of(referencePlanes),
    sequenceShots: List<Feather3DCameraShot>.of(sequenceShots),
    textAnnotations: List<Feather3DTextAnnotation>.of(textAnnotations),
    decals: List<Feather3DDecalStamp>.of(decals),
    keyframes: List<Feather3DLayerKeyframe>.of(keyframes),
  );

  Feather3DSceneData copyWith({
    bool? enabled,
    Feather3DCameraState? camera,
    Feather3DGuideKind? activeGuide,
    double? guideOffset,
    double? guideRadius,
    double? guideYaw,
    List<Vec3>? curvedGuideSpine,
    double? curvedGuideHeight,
    bool? showFloorGrid,
    bool? showGuideWireframe,
    bool? mirrorX,
    bool? mirrorZ,
    int? radialSymmetryCount,
    bool? quickShapeEnabled,
    bool? flatStrokeMode,
    bool? surfaceSnapEnabled,
    bool? alphaLockPaint,
    bool? rulerSnapEnabled,
    double? rulerAngleSnapDeg,
    Feather3DPatternStamp? activePatternStamp,
    bool? lightingEnabled,
    bool? floorShadowEnabled,
    Vec3? lightDirection,
    Color? lightColor,
    double? shadowStrength,
    Feather3DBackdropPreset? backdrop,
    Feather3DBrushStyle? activeBrushStyle,
    Feather3DMaterialKind? activeMaterial,
    Feather3DPostFx? postFx,
    List<Feather3DStroke>? strokes,
    List<Feather3DMeshSurface>? meshes,
    List<Feather3DReferencePlane>? referencePlanes,
    List<Feather3DCameraShot>? sequenceShots,
    List<Feather3DTextAnnotation>? textAnnotations,
    List<Feather3DDecalStamp>? decals,
    List<Feather3DLayerKeyframe>? keyframes,
  }) => Feather3DSceneData(
    enabled: enabled ?? this.enabled,
    camera: camera ?? this.camera,
    activeGuide: activeGuide ?? this.activeGuide,
    guideOffset: (guideOffset ?? this.guideOffset).clamp(-6.0, 6.0),
    guideRadius: (guideRadius ?? this.guideRadius).clamp(0.4, 5.0),
    guideYaw: guideYaw ?? this.guideYaw,
    curvedGuideSpine: curvedGuideSpine ?? this.curvedGuideSpine,
    curvedGuideHeight: (curvedGuideHeight ?? this.curvedGuideHeight).clamp(
      0.6,
      6.0,
    ),
    showFloorGrid: showFloorGrid ?? this.showFloorGrid,
    showGuideWireframe: showGuideWireframe ?? this.showGuideWireframe,
    mirrorX: mirrorX ?? this.mirrorX,
    mirrorZ: mirrorZ ?? this.mirrorZ,
    radialSymmetryCount: (radialSymmetryCount ?? this.radialSymmetryCount)
        .clamp(1, 12),
    quickShapeEnabled: quickShapeEnabled ?? this.quickShapeEnabled,
    flatStrokeMode: flatStrokeMode ?? this.flatStrokeMode,
    surfaceSnapEnabled: surfaceSnapEnabled ?? this.surfaceSnapEnabled,
    alphaLockPaint: alphaLockPaint ?? this.alphaLockPaint,
    rulerSnapEnabled: rulerSnapEnabled ?? this.rulerSnapEnabled,
    rulerAngleSnapDeg: (rulerAngleSnapDeg ?? this.rulerAngleSnapDeg).clamp(
      5.0,
      90.0,
    ),
    activePatternStamp: activePatternStamp ?? this.activePatternStamp,
    lightingEnabled: lightingEnabled ?? this.lightingEnabled,
    floorShadowEnabled: floorShadowEnabled ?? this.floorShadowEnabled,
    lightDirection: lightDirection ?? this.lightDirection,
    lightColor: lightColor ?? this.lightColor,
    shadowStrength: (shadowStrength ?? this.shadowStrength).clamp(0.0, 1.0),
    backdrop: backdrop ?? this.backdrop,
    activeBrushStyle: activeBrushStyle ?? this.activeBrushStyle,
    activeMaterial: activeMaterial ?? this.activeMaterial,
    postFx: postFx ?? this.postFx,
    strokes: strokes ?? this.strokes,
    meshes: meshes ?? this.meshes,
    referencePlanes: referencePlanes ?? this.referencePlanes,
    sequenceShots: sequenceShots ?? this.sequenceShots,
    textAnnotations: textAnnotations ?? this.textAnnotations,
    decals: decals ?? this.decals,
    keyframes: keyframes ?? this.keyframes,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'camera': camera.toJson(),
    'activeGuide': activeGuide.name,
    'guideOffset': guideOffset,
    'guideRadius': guideRadius,
    if (guideYaw != 0.0) 'guideYaw': guideYaw,
    if (curvedGuideSpine.isNotEmpty)
      'curvedGuideSpine': curvedGuideSpine
          .map((v) => v.toJson())
          .toList(growable: false),
    if (curvedGuideHeight != 2.4) 'curvedGuideHeight': curvedGuideHeight,
    'showFloorGrid': showFloorGrid,
    'showGuideWireframe': showGuideWireframe,
    'mirrorX': mirrorX,
    'mirrorZ': mirrorZ,
    if (radialSymmetryCount > 1) 'radialSymmetryCount': radialSymmetryCount,
    if (quickShapeEnabled) 'quickShapeEnabled': true,
    if (!flatStrokeMode) 'flatStrokeMode': false,
    if (surfaceSnapEnabled) 'surfaceSnapEnabled': true,
    if (alphaLockPaint) 'alphaLockPaint': true,
    if (rulerSnapEnabled) 'rulerSnapEnabled': true,
    if (rulerAngleSnapDeg != 15.0) 'rulerAngleSnapDeg': rulerAngleSnapDeg,
    if (activePatternStamp != Feather3DPatternStamp.none)
      'activePatternStamp': activePatternStamp.name,
    'lightingEnabled': lightingEnabled,
    'floorShadowEnabled': floorShadowEnabled,
    'lightDirection': lightDirection.toJson(),
    'lightColor': lightColor.toARGB32(),
    'shadowStrength': shadowStrength,
    'backdrop': backdrop.name,
    'activeBrushStyle': activeBrushStyle.name,
    'activeMaterial': activeMaterial.name,
    'postFx': postFx.name,
    'strokes': strokes.map((s) => s.toJson()).toList(growable: false),
    if (meshes.isNotEmpty)
      'meshes': meshes.map((m) => m.toJson()).toList(growable: false),
    if (referencePlanes.isNotEmpty)
      'referencePlanes': referencePlanes
          .map((r) => r.toJson())
          .toList(growable: false),
    'sequenceShots': sequenceShots
        .map((s) => s.toJson())
        .toList(growable: false),
    if (textAnnotations.isNotEmpty)
      'textAnnotations': textAnnotations
          .map((t) => t.toJson())
          .toList(growable: false),
    if (decals.isNotEmpty)
      'decals': decals.map((d) => d.toJson()).toList(growable: false),
    if (keyframes.isNotEmpty)
      'keyframes': keyframes.map((k) => k.toJson()).toList(growable: false),
  };

  factory Feather3DSceneData.fromJson(dynamic raw) {
    if (raw is! Map) return const Feather3DSceneData();
    final rawStrokes = raw['strokes'] as List<dynamic>? ?? const [];
    final rawMeshes = raw['meshes'] as List<dynamic>? ?? const [];
    final rawRefs = raw['referencePlanes'] as List<dynamic>? ?? const [];
    final rawShots = raw['sequenceShots'] as List<dynamic>? ?? const [];
    final rawSpine = raw['curvedGuideSpine'] as List<dynamic>? ?? const [];
    final rawTexts = raw['textAnnotations'] as List<dynamic>? ?? const [];
    final rawDecals = raw['decals'] as List<dynamic>? ?? const [];
    final rawKeyframes = raw['keyframes'] as List<dynamic>? ?? const [];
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
      guideYaw: (raw['guideYaw'] as num?)?.toDouble() ?? 0.0,
      curvedGuideSpine: rawSpine.map(Vec3.fromJson).toList(growable: false),
      curvedGuideHeight: ((raw['curvedGuideHeight'] as num?)?.toDouble() ?? 2.4)
          .clamp(0.6, 6.0),
      showFloorGrid: raw['showFloorGrid'] as bool? ?? true,
      showGuideWireframe: raw['showGuideWireframe'] as bool? ?? true,
      mirrorX: raw['mirrorX'] as bool? ?? false,
      mirrorZ: raw['mirrorZ'] as bool? ?? false,
      radialSymmetryCount: ((raw['radialSymmetryCount'] as num?)?.toInt() ?? 1)
          .clamp(1, 12),
      quickShapeEnabled: raw['quickShapeEnabled'] as bool? ?? false,
      flatStrokeMode: raw['flatStrokeMode'] as bool? ?? true,
      surfaceSnapEnabled: raw['surfaceSnapEnabled'] as bool? ?? false,
      alphaLockPaint: raw['alphaLockPaint'] as bool? ?? false,
      rulerSnapEnabled: raw['rulerSnapEnabled'] as bool? ?? false,
      rulerAngleSnapDeg:
          ((raw['rulerAngleSnapDeg'] as num?)?.toDouble() ?? 15.0).clamp(
            5.0,
            90.0,
          ),
      activePatternStamp: Feather3DPatternStamp.fromName(
        raw['activePatternStamp'] as String?,
      ),
      lightingEnabled: raw['lightingEnabled'] as bool? ?? true,
      floorShadowEnabled: raw['floorShadowEnabled'] as bool? ?? true,
      lightDirection: Vec3.fromJson(
        raw['lightDirection'],
        fallback: const Vec3(0.45, 0.78, 0.42),
      ),
      lightColor: Color((raw['lightColor'] as num?)?.toInt() ?? 0xFFFFFFFF),
      shadowStrength: ((raw['shadowStrength'] as num?)?.toDouble() ?? 0.35)
          .clamp(0.0, 1.0),
      backdrop: Feather3DBackdropPreset.fromName(raw['backdrop'] as String?),
      activeBrushStyle: Feather3DBrushStyle.fromName(
        raw['activeBrushStyle'] as String?,
      ),
      activeMaterial: Feather3DMaterialKind.fromName(
        raw['activeMaterial'] as String?,
      ),
      postFx: Feather3DPostFx.fromName(raw['postFx'] as String?),
      strokes: rawStrokes.map(Feather3DStroke.fromJson).toList(growable: false),
      meshes: rawMeshes
          .map(Feather3DMeshSurface.fromJson)
          .toList(growable: false),
      referencePlanes: rawRefs
          .map(Feather3DReferencePlane.fromJson)
          .toList(growable: false),
      sequenceShots: rawShots
          .map(Feather3DCameraShot.fromJson)
          .toList(growable: false),
      textAnnotations: rawTexts
          .map(Feather3DTextAnnotation.fromJson)
          .toList(growable: false),
      decals: rawDecals
          .map(Feather3DDecalStamp.fromJson)
          .toList(growable: false),
      keyframes: rawKeyframes
          .map(Feather3DLayerKeyframe.fromJson)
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
    Feather3DSceneData scene, {
    Set<String>? visibleLayerIds,
  }) {
    if (scene.surfaceSnapEnabled ||
        scene.activeGuide == Feather3DGuideKind.surfaceSnap) {
      final meshHit = intersectMeshes(
        ray,
        scene.meshes,
        visibleLayerIds: visibleLayerIds,
      );
      if (meshHit != null) {
        return (
          point: meshHit.point + meshHit.normal * 0.015,
          normal: meshHit.normal,
        );
      }
    }
    final center = Vec3(0, scene.guideRadius, 0);
    final hit = switch (scene.activeGuide) {
      Feather3DGuideKind.cameraPlane ||
      Feather3DGuideKind.surfaceSnap => _intersectPlane(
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
        Vec3(0, 0, scene.guideOffset).rotateY(scene.guideYaw),
        Vec3.unitZ.rotateY(scene.guideYaw),
      ),
      Feather3DGuideKind.sidePlane => _intersectPlane(
        ray,
        Vec3(scene.guideOffset, 0, 0).rotateY(scene.guideYaw),
        Vec3.unitX.rotateY(scene.guideYaw),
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
      Feather3DGuideKind.curvedSurface => _intersectCurvedGuide(
        ray,
        spine: scene.curvedGuideSpine.length >= 2
            ? scene.curvedGuideSpine
            : defaultCurvedSpine(scene.guideRadius),
        height: scene.curvedGuideHeight,
        yaw: scene.guideYaw,
      ),
    };
    if (hit != null) return hit;
    // Graceful fallback onto camera-facing plane at target so sketching never stalls.
    return _intersectPlane(ray, scene.camera.target, -scene.camera.forward);
  }

  /// Exact Möller-Trumbore ray-triangle hit test across visible 3D meshes.
  /// Powers Draw-on-Surface (Surface Snap), Per-Vertex Eyedropper, and 3D Decal Stamp.
  static ({
    Vec3 point,
    Vec3 normal,
    String meshId,
    int triangleIndex,
    Color color,
  })?
  intersectMeshes(
    Ray3D ray,
    List<Feather3DMeshSurface> meshes, {
    Set<String>? visibleLayerIds,
  }) {
    double? bestT;
    Vec3? bestPoint;
    Vec3? bestNormal;
    String? bestMeshId;
    int bestTri = -1;
    Color bestColor = const Color(0xFF4F6EF7);

    for (final mesh in meshes) {
      if (visibleLayerIds != null && !visibleLayerIds.contains(mesh.layerId)) {
        continue;
      }
      final verts = mesh.vertices;
      final idx = mesh.indices;
      for (var i = 0; i + 2 < idx.length; i += 3) {
        final i0 = idx[i];
        final i1 = idx[i + 1];
        final i2 = idx[i + 2];
        if (i0 < 0 ||
            i1 < 0 ||
            i2 < 0 ||
            i0 >= verts.length ||
            i1 >= verts.length ||
            i2 >= verts.length) {
          continue;
        }
        final v0 = verts[i0];
        final v1 = verts[i1];
        final v2 = verts[i2];
        const eps = 1e-6;
        final e1 = v1 - v0;
        final e2 = v2 - v0;
        final h = ray.direction.cross(e2);
        final a = e1.dot(h);
        if (a.abs() < eps) continue;
        final f = 1.0 / a;
        final s = ray.origin - v0;
        final u = f * s.dot(h);
        if (u < -0.001 || u > 1.001) continue;
        final q = s.cross(e1);
        final v = f * ray.direction.dot(q);
        if (v < -0.001 || u + v > 1.001) continue;
        final t = f * e2.dot(q);
        if (t <= 0.1 || t > 80.0) continue;
        if (bestT == null || t < bestT) {
          bestT = t;
          bestPoint = ray.at(t);
          var n = e1.cross(e2).normalized();
          if (ray.direction.dot(n) > 0) n = -n;
          bestNormal = n;
          bestMeshId = mesh.id;
          bestTri = i ~/ 3;
          final w = (1.0 - u - v).clamp(0.0, 1.0);
          final cu = u.clamp(0.0, 1.0);
          final cv = v.clamp(0.0, 1.0);
          final c0 = mesh.colorAtVertex(i0);
          final c1 = mesh.colorAtVertex(i1);
          final c2 = mesh.colorAtVertex(i2);
          bestColor = Color.from(
            alpha: (c0.a * w + c1.a * cu + c2.a * cv).clamp(0.0, 1.0),
            red: (c0.r * w + c1.r * cu + c2.r * cv).clamp(0.0, 1.0),
            green: (c0.g * w + c1.g * cu + c2.g * cv).clamp(0.0, 1.0),
            blue: (c0.b * w + c1.b * cu + c2.b * cv).clamp(0.0, 1.0),
          );
        }
      }
    }

    if (bestPoint == null || bestNormal == null || bestMeshId == null) {
      return null;
    }
    return (
      point: bestPoint,
      normal: bestNormal,
      meshId: bestMeshId,
      triangleIndex: bestTri,
      color: bestColor,
    );
  }

  /// Default graceful S-curve spine when Bend Guide is selected before custom bending.
  static List<Vec3> defaultCurvedSpine(double radius) {
    final pts = <Vec3>[];
    const steps = 16;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final x = (t - 0.5) * radius * 2.6;
      final z = math.sin(t * math.pi * 1.4 - 0.3) * radius * 0.65;
      pts.add(Vec3(x, 0.0, z));
    }
    return pts;
  }

  static ({Vec3 point, Vec3 normal})? _intersectCurvedGuide(
    Ray3D ray, {
    required List<Vec3> spine,
    required double height,
    required double yaw,
  }) {
    double? bestT;
    Vec3? bestPoint;
    Vec3? bestNormal;

    for (var i = 0; i < spine.length - 1; i++) {
      final a0 = spine[i].rotateY(yaw);
      final b0 = spine[i + 1].rotateY(yaw);
      final a1 = a0 + Vec3(0, height, 0);
      final b1 = b0 + Vec3(0, height, 0);
      for (final tri in [(a0, b0, b1), (a0, b1, a1)]) {
        final hit = _intersectTriangle(ray, tri.$1, tri.$2, tri.$3);
        if (hit != null && (bestT == null || hit.t < bestT)) {
          bestT = hit.t;
          bestPoint = hit.point;
          bestNormal = hit.normal;
        }
      }
    }
    if (bestPoint == null || bestNormal == null) return null;
    return (point: bestPoint, normal: bestNormal);
  }

  static ({double t, Vec3 point, Vec3 normal})? _intersectTriangle(
    Ray3D ray,
    Vec3 v0,
    Vec3 v1,
    Vec3 v2,
  ) {
    const eps = 1e-6;
    final e1 = v1 - v0;
    final e2 = v2 - v0;
    final h = ray.direction.cross(e2);
    final a = e1.dot(h);
    if (a.abs() < eps) return null;
    final f = 1.0 / a;
    final s = ray.origin - v0;
    final u = f * s.dot(h);
    if (u < -0.001 || u > 1.001) return null;
    final q = s.cross(e1);
    final v = f * ray.direction.dot(q);
    if (v < -0.001 || u + v > 1.001) return null;
    final t = f * e2.dot(q);
    if (t <= 0.1 || t > 80.0) return null;
    var n = e1.cross(e2).normalized();
    if (ray.direction.dot(n) > 0) n = -n;
    return (t: t, point: ray.at(t), normal: n);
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
