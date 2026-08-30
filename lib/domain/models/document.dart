import 'connector_edge.dart';
import 'node.dart';
import 'viewport.dart';

class CanvasDocument {
  final int schemaVersion;
  final String projectId;
  final String canvasId;
  final List<CanvasNode> nodes;
  final List<CanvasEdge> edges;
  final Viewport viewport;
  final Map<String, dynamic> metadata;
  final DateTime updatedAt;

  const CanvasDocument({
    this.schemaVersion = 1,
    required this.projectId,
    this.canvasId = 'canvas_main',
    this.nodes = const [],
    this.edges = const [],
    this.viewport = const Viewport(),
    this.metadata = const {},
    required this.updatedAt,
  });

  CanvasDocument copyWith({
    int? schemaVersion,
    String? projectId,
    String? canvasId,
    List<CanvasNode>? nodes,
    List<CanvasEdge>? edges,
    Viewport? viewport,
    Map<String, dynamic>? metadata,
    DateTime? updatedAt,
  }) {
    return CanvasDocument(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      projectId: projectId ?? this.projectId,
      canvasId: canvasId ?? this.canvasId,
      nodes: nodes ?? this.nodes,
      edges: edges ?? this.edges,
      viewport: viewport ?? this.viewport,
      metadata: metadata ?? this.metadata,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'projectId': projectId,
    'canvasId': canvasId,
    'nodes': nodes.map((e) => e.toJson()).toList(),
    'edges': edges.map((e) => e.toJson()).toList(),
    'viewport': viewport.toJson(),
    'metadata': metadata,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory CanvasDocument.fromJson(Map<String, dynamic> json) {
    return CanvasDocument(
      schemaVersion: json['schemaVersion'] as int? ?? 1,
      projectId: json['projectId'] as String? ?? 'default_proj',
      canvasId: json['canvasId'] as String? ?? 'canvas_main',
      nodes:
          (json['nodes'] as List<dynamic>?)
              ?.map((e) => CanvasNode.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      edges:
          (json['edges'] as List<dynamic>?)
              ?.map((e) => CanvasEdge.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      viewport: json['viewport'] != null
          ? Viewport.fromJson(json['viewport'] as Map<String, dynamic>)
          : const Viewport(),
      metadata: json['metadata'] as Map<String, dynamic>? ?? {},
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
