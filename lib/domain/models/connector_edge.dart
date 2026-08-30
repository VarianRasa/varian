import 'package:flutter/material.dart';
import 'node_payload.dart';

enum AnchorPosition { top, right, bottom, left }

enum ConnectorRouting { straight, orthogonal, curved }

class CanvasEdge {
  final String id;
  final String sourceNodeId;
  final AnchorPosition sourceAnchor;
  final String targetNodeId;
  final AnchorPosition targetAnchor;
  final ConnectorRouting routing;
  final Color strokeColor;
  final double strokeWidth;
  final StrokeStyle strokeStyle;
  final LineMarker startMarker;
  final LineMarker endMarker;
  final bool isAnimated;
  final String? label;

  const CanvasEdge({
    required this.id,
    required this.sourceNodeId,
    this.sourceAnchor = AnchorPosition.right,
    required this.targetNodeId,
    this.targetAnchor = AnchorPosition.left,
    this.routing = ConnectorRouting.orthogonal,
    this.strokeColor = const Color(0xFF94A3B8),
    this.strokeWidth = 2.0,
    this.strokeStyle = StrokeStyle.solid,
    this.startMarker = LineMarker.none,
    this.endMarker = LineMarker.arrow,
    this.isAnimated = false,
    this.label,
  });

  CanvasEdge copyWith({
    String? id,
    String? sourceNodeId,
    AnchorPosition? sourceAnchor,
    String? targetNodeId,
    AnchorPosition? targetAnchor,
    ConnectorRouting? routing,
    Color? strokeColor,
    double? strokeWidth,
    StrokeStyle? strokeStyle,
    LineMarker? startMarker,
    LineMarker? endMarker,
    bool? isAnimated,
    String? label,
  }) {
    return CanvasEdge(
      id: id ?? this.id,
      sourceNodeId: sourceNodeId ?? this.sourceNodeId,
      sourceAnchor: sourceAnchor ?? this.sourceAnchor,
      targetNodeId: targetNodeId ?? this.targetNodeId,
      targetAnchor: targetAnchor ?? this.targetAnchor,
      routing: routing ?? this.routing,
      strokeColor: strokeColor ?? this.strokeColor,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      strokeStyle: strokeStyle ?? this.strokeStyle,
      startMarker: startMarker ?? this.startMarker,
      endMarker: endMarker ?? this.endMarker,
      isAnimated: isAnimated ?? this.isAnimated,
      label: label ?? this.label,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'sourceNodeId': sourceNodeId,
    'sourceAnchor': sourceAnchor.name,
    'targetNodeId': targetNodeId,
    'targetAnchor': targetAnchor.name,
    'routing': routing.name,
    'strokeColor': strokeColor.toARGB32(),
    'strokeWidth': strokeWidth,
    'strokeStyle': strokeStyle.name,
    'startMarker': startMarker.name,
    'endMarker': endMarker.name,
    'isAnimated': isAnimated,
    'label': label,
  };

  factory CanvasEdge.fromJson(Map<String, dynamic> json) {
    return CanvasEdge(
      id: json['id'] as String,
      sourceNodeId: json['sourceNodeId'] as String,
      sourceAnchor: AnchorPosition.values.firstWhere(
        (e) => e.name == json['sourceAnchor'],
        orElse: () => AnchorPosition.right,
      ),
      targetNodeId: json['targetNodeId'] as String,
      targetAnchor: AnchorPosition.values.firstWhere(
        (e) => e.name == json['targetAnchor'],
        orElse: () => AnchorPosition.left,
      ),
      routing: ConnectorRouting.values.firstWhere(
        (e) => e.name == json['routing'],
        orElse: () => ConnectorRouting.orthogonal,
      ),
      strokeColor: Color((json['strokeColor'] as num?)?.toInt() ?? 0xFF94A3B8),
      strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 2.0,
      strokeStyle: StrokeStyle.values.firstWhere(
        (e) => e.name == json['strokeStyle'],
        orElse: () => StrokeStyle.solid,
      ),
      startMarker: LineMarker.values.firstWhere(
        (e) => e.name == json['startMarker'],
        orElse: () => LineMarker.none,
      ),
      endMarker: LineMarker.values.firstWhere(
        (e) => e.name == json['endMarker'],
        orElse: () => LineMarker.arrow,
      ),
      isAnimated: json['isAnimated'] as bool? ?? false,
      label: json['label'] as String?,
    );
  }
}
