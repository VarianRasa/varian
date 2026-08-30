import 'package:flutter/material.dart';
import 'node_payload.dart';

enum PointType {
  corner, // sharp corner without handles (or independent sharp)
  mirrored, // symmetric / mirrored handles
  disconnected, // broken / asymmetrical angle handles
}

enum VectorStrokeCap { round, butt, square }

enum VectorStrokeJoin { round, miter, bevel }

class BezierPoint {
  final Offset point;
  final Offset handleIn;
  final Offset handleOut;
  final PointType type;
  final double cornerRadius;

  const BezierPoint({
    required this.point,
    this.handleIn = Offset.zero,
    this.handleOut = Offset.zero,
    this.type = PointType.mirrored,
    this.cornerRadius = 0.0,
  });

  Map<String, dynamic> toJson() => {
    'px': point.dx,
    'py': point.dy,
    'hix': handleIn.dx,
    'hiy': handleIn.dy,
    'hox': handleOut.dx,
    'hoy': handleOut.dy,
    'type': type.name,
    'cornerRadius': cornerRadius,
  };

  factory BezierPoint.fromJson(Map<String, dynamic> json) => BezierPoint(
    point: Offset(
      (json['px'] as num).toDouble(),
      (json['py'] as num).toDouble(),
    ),
    handleIn: Offset(
      (json['hix'] as num?)?.toDouble() ?? 0.0,
      (json['hiy'] as num?)?.toDouble() ?? 0.0,
    ),
    handleOut: Offset(
      (json['hox'] as num?)?.toDouble() ?? 0.0,
      (json['hoy'] as num?)?.toDouble() ?? 0.0,
    ),
    type: PointType.values.firstWhere(
      (e) => e.name == json['type'],
      orElse: () => PointType.mirrored,
    ),
    cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 0.0,
  );

  BezierPoint copyWith({
    Offset? point,
    Offset? handleIn,
    Offset? handleOut,
    PointType? type,
    double? cornerRadius,
  }) {
    return BezierPoint(
      point: point ?? this.point,
      handleIn: handleIn ?? this.handleIn,
      handleOut: handleOut ?? this.handleOut,
      type: type ?? this.type,
      cornerRadius: cornerRadius ?? this.cornerRadius,
    );
  }
}

class VectorPathPayload extends NodePayload {
  final List<BezierPoint> points;
  final bool isClosed;
  final Color fill;
  final Color stroke;
  final double strokeWidth;
  final VectorStrokeCap strokeCap;
  final VectorStrokeJoin strokeJoin;
  final List<double> dashPattern;
  final bool isGradientFill;
  final Color gradientEndColor;

  VectorPathPayload({
    this.points = const [],
    this.isClosed = true,
    this.fill = const Color(0xFFF97316), // Signal Orange
    this.stroke = const Color(0xFFFDBA74),
    this.strokeWidth = 2.0,
    this.strokeCap = VectorStrokeCap.round,
    this.strokeJoin = VectorStrokeJoin.round,
    this.dashPattern = const [],
    this.isGradientFill = false,
    this.gradientEndColor = const Color(0xFFEA580C),
  });

  factory VectorPathPayload.fromJson(Map<String, dynamic> json) {
    final rawPoints = json['points'] as List<dynamic>? ?? [];
    final rawDashes = json['dashPattern'] as List<dynamic>? ?? [];
    return VectorPathPayload(
      points: rawPoints
          .map((p) => BezierPoint.fromJson(p as Map<String, dynamic>))
          .toList(),
      isClosed: json['isClosed'] as bool? ?? true,
      fill: Color((json['fill'] as num?)?.toInt() ?? 0xFF6366F1),
      stroke: Color((json['stroke'] as num?)?.toInt() ?? 0xFF818CF8),
      strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 2.0,
      strokeCap: VectorStrokeCap.values.firstWhere(
        (e) => e.name == json['strokeCap'],
        orElse: () => VectorStrokeCap.round,
      ),
      strokeJoin: VectorStrokeJoin.values.firstWhere(
        (e) => e.name == json['strokeJoin'],
        orElse: () => VectorStrokeJoin.round,
      ),
      dashPattern: rawDashes.map((d) => (d as num).toDouble()).toList(),
      isGradientFill: json['isGradientFill'] as bool? ?? false,
      gradientEndColor: Color(
        (json['gradientEndColor'] as num?)?.toInt() ?? 0xFFEA580C,
      ),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'points': points.map((p) => p.toJson()).toList(),
    'isClosed': isClosed,
    'fill': fill.toARGB32(),
    'stroke': stroke.toARGB32(),
    'strokeWidth': strokeWidth,
    'strokeCap': strokeCap.name,
    'strokeJoin': strokeJoin.name,
    'dashPattern': dashPattern,
    'isGradientFill': isGradientFill,
    'gradientEndColor': gradientEndColor.toARGB32(),
  };

  @override
  VectorPathPayload clone() => VectorPathPayload(
    points: List.of(points),
    isClosed: isClosed,
    fill: fill,
    stroke: stroke,
    strokeWidth: strokeWidth,
    strokeCap: strokeCap,
    strokeJoin: strokeJoin,
    dashPattern: List.of(dashPattern),
    isGradientFill: isGradientFill,
    gradientEndColor: gradientEndColor,
  );

  VectorPathPayload copyWith({
    List<BezierPoint>? points,
    bool? isClosed,
    Color? fill,
    Color? stroke,
    double? strokeWidth,
    VectorStrokeCap? strokeCap,
    VectorStrokeJoin? strokeJoin,
    List<double>? dashPattern,
    bool? isGradientFill,
    Color? gradientEndColor,
  }) {
    return VectorPathPayload(
      points: points ?? this.points,
      isClosed: isClosed ?? this.isClosed,
      fill: fill ?? this.fill,
      stroke: stroke ?? this.stroke,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      strokeCap: strokeCap ?? this.strokeCap,
      strokeJoin: strokeJoin ?? this.strokeJoin,
      dashPattern: dashPattern ?? this.dashPattern,
      isGradientFill: isGradientFill ?? this.isGradientFill,
      gradientEndColor: gradientEndColor ?? this.gradientEndColor,
    );
  }
}
