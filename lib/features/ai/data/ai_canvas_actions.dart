import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/models/ai_job.dart';
import '../../../domain/models/ai_artifact.dart';
import '../../../domain/models/durable_asset_reference.dart';
import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/model3d_payload.dart';
import '../../canvas/commands/editor_commands.dart';
import '../../canvas/state/document_edges_provider.dart';
import '../../canvas/state/document_nodes_provider.dart';
import '../../canvas/state/stacki_preview_provider.dart'
    show stackiInteractModeProvider;
import '../../canvas/state/workspace_studio_provider.dart';
import '../../canvas/utils/align_engine.dart';
import '../../canvas/domain/canvas_selection.dart';
import '../data/ai_service.dart';
import '../domain/ai_governance.dart';

/// The only canvas operations an assistant may request through this API.
///
/// The enum is deliberately smaller than [AICapability]. AI capabilities can
/// produce text or media, while these operations are the bounded local canvas
/// surface that is safe to expose to an assistant.
enum AICanvasActionType {
  summarizeNotes,
  generateDiagram,
  connectCanvasNodes,
  createCanvasObjects,
  moveCanvasObjects,
  updateCanvasText,
  groupNodes,
  deleteNodes,
  duplicateNodes,
  ungroupNodes,
  transformCanvasObjects,
  updateCanvasObjects,
  reorderCanvasLayers,
  updateCanvasConnectors,
  deleteCanvasConnectors,
  tidyNodes,
  suggestTitle,
  placeGeneratedOutput,
}

extension AICanvasActionTypeWireName on AICanvasActionType {
  String get wireName {
    switch (this) {
      case AICanvasActionType.summarizeNotes:
        return 'summarizeNotes';
      case AICanvasActionType.generateDiagram:
        return 'generateDiagram';
      case AICanvasActionType.connectCanvasNodes:
        return 'connectCanvasNodes';
      case AICanvasActionType.createCanvasObjects:
        return 'createCanvasObjects';
      case AICanvasActionType.moveCanvasObjects:
        return 'moveCanvasObjects';
      case AICanvasActionType.updateCanvasText:
        return 'updateCanvasText';
      case AICanvasActionType.groupNodes:
        return 'groupNodes';
      case AICanvasActionType.deleteNodes:
        return 'deleteNodes';
      case AICanvasActionType.duplicateNodes:
        return 'duplicateNodes';
      case AICanvasActionType.ungroupNodes:
        return 'ungroupNodes';
      case AICanvasActionType.transformCanvasObjects:
        return 'transformCanvasObjects';
      case AICanvasActionType.updateCanvasObjects:
        return 'updateCanvasObjects';
      case AICanvasActionType.reorderCanvasLayers:
        return 'reorderCanvasLayers';
      case AICanvasActionType.updateCanvasConnectors:
        return 'updateCanvasConnectors';
      case AICanvasActionType.deleteCanvasConnectors:
        return 'deleteCanvasConnectors';
      case AICanvasActionType.tidyNodes:
        return 'tidyNodes';
      case AICanvasActionType.suggestTitle:
        return 'suggestTitle';
      case AICanvasActionType.placeGeneratedOutput:
        return 'placeGeneratedOutput';
    }
  }

  bool get isMutation {
    switch (this) {
      case AICanvasActionType.summarizeNotes:
      case AICanvasActionType.suggestTitle:
        return false;
      case AICanvasActionType.generateDiagram:
      case AICanvasActionType.connectCanvasNodes:
      case AICanvasActionType.createCanvasObjects:
      case AICanvasActionType.moveCanvasObjects:
      case AICanvasActionType.updateCanvasText:
      case AICanvasActionType.groupNodes:
      case AICanvasActionType.deleteNodes:
      case AICanvasActionType.duplicateNodes:
      case AICanvasActionType.ungroupNodes:
      case AICanvasActionType.transformCanvasObjects:
      case AICanvasActionType.updateCanvasObjects:
      case AICanvasActionType.reorderCanvasLayers:
      case AICanvasActionType.updateCanvasConnectors:
      case AICanvasActionType.deleteCanvasConnectors:
      case AICanvasActionType.tidyNodes:
        return true;
      case AICanvasActionType.placeGeneratedOutput:
        return true;
    }
  }
}

/// A small, typed diagram request accepted by [AICanvasAction].
class AICanvasDiagramSpec {
  final String title;
  final Offset origin;

  AICanvasDiagramSpec({this.title = 'Flow', this.origin = Offset.zero}) {
    _validateTitle(title);
    _validateOffset(origin, field: 'origin');
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'origin': {'x': origin.dx, 'y': origin.dy},
  };
}

/// One safe canvas object the agent may propose for the canvas.
class AICanvasObjectSpec {
  static const supportedTypes = <String>{
    'text',
    'sticky_note',
    'rectangle',
    'ellipse',
    'diamond',
    'frame',
    'flip_card',
    'code_block',
    'action_button',
    'matrix_2x2',
    'timeline',
    'poll',
    'alignment_scale',
    'spinner_wheel',
    'sticky_stack',
    'mind_map',
    'mermaid',
    'ai_flow_node',
    'chart',
    'table',
    'todo_list',
  };

  static Size defaultSizeForType(String type) => switch (type) {
    'frame' => const Size(640, 440),
    'matrix_2x2' => const Size(520, 420),
    'timeline' => const Size(640, 320),
    'poll' => const Size(320, 280),
    'alignment_scale' => const Size(420, 210),
    'spinner_wheel' => const Size(320, 360),
    'code_block' => const Size(380, 240),
    'flip_card' => const Size(260, 170),
    'action_button' => const Size(180, 52),
    'sticky_stack' => const Size(220, 220),
    'mind_map' => const Size(220, 72),
    'mermaid' => const Size(480, 320),
    'ai_flow_node' => const Size(320, 220),
    'chart' => const Size(420, 300),
    'table' => const Size(460, 260),
    'todo_list' => const Size(300, 260),
    _ => const Size(240, 160),
  };

  final String id;
  final String type;
  final String text;
  final Offset position;
  final double width;
  final double height;
  final String? backText;
  final String? language;
  final List<String>? options;
  final List<String>? segments;
  final String? prompt;
  final String? source;
  final List<String>? items;

  AICanvasObjectSpec({
    String? id,
    required this.type,
    required this.text,
    required this.position,
    double? width,
    double? height,
    this.backText,
    this.language,
    this.options,
    this.segments,
    this.prompt,
    this.source,
    this.items,
  }) : id = id?.trim().isNotEmpty == true ? id!.trim() : const Uuid().v4(),
       width = width ?? defaultSizeForType(type).width,
       height = height ?? defaultSizeForType(type).height {
    if (!supportedTypes.contains(type)) {
      throw AICanvasActionValidationException(
        'Unsupported canvas object type: $type.',
      );
    }
    if (text.trim().isEmpty || text.length > 2000) {
      throw const AICanvasActionValidationException(
        'Canvas object text must contain 1 to 2000 characters.',
      );
    }
    _validateOffset(position, field: 'position');
    if (!this.width.isFinite || this.width < 40 || this.width > 2000) {
      throw const AICanvasActionValidationException(
        'Canvas object width must be between 40 and 2000.',
      );
    }
    if (!this.height.isFinite || this.height < 40 || this.height > 2000) {
      throw const AICanvasActionValidationException(
        'Canvas object height must be between 40 and 2000.',
      );
    }
  }

  static List<String>? _optionalStringList(Object? raw) {
    if (raw == null) return null;
    if (raw is! List) {
      throw const AICanvasActionValidationException(
        'Expected a list of strings.',
      );
    }
    return raw
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .take(30)
        .toList(growable: false);
  }

  factory AICanvasObjectSpec.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final type = json['type'];
    final text = json['text'];
    final x = json['x'];
    final y = json['y'];
    final width = json['width'];
    final height = json['height'];
    if ((id != null && id is! String) ||
        type is! String ||
        text is! String ||
        x is! num ||
        y is! num ||
        (width != null && width is! num) ||
        (height != null && height is! num)) {
      throw const AICanvasActionValidationException(
        'Canvas object fields have invalid types.',
      );
    }
    return AICanvasObjectSpec(
      id: id as String?,
      type: type,
      text: text,
      position: Offset(x.toDouble(), y.toDouble()),
      width: (width as num?)?.toDouble(),
      height: (height as num?)?.toDouble(),
      backText: json['backText'] is String ? json['backText'] as String : null,
      language: json['language'] is String ? json['language'] as String : null,
      options: _optionalStringList(json['options']),
      segments: _optionalStringList(json['segments']),
      prompt: json['prompt'] is String ? json['prompt'] as String : null,
      source: json['source'] is String ? json['source'] as String : null,
      items: _optionalStringList(json['items']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'text': text,
    'x': position.dx,
    'y': position.dy,
    'width': width,
    'height': height,
    if (backText != null) 'backText': backText,
    if (language != null) 'language': language,
    if (options != null) 'options': options,
    if (segments != null) 'segments': segments,
    if (prompt != null) 'prompt': prompt,
    if (source != null) 'source': source,
    if (items != null) 'items': items,
  };

  CanvasNode toNode() {
    final nodeType = switch (type) {
      'text' => NodeType.text,
      'sticky_note' => NodeType.stickyNote,
      'rectangle' => NodeType.rectangle,
      'ellipse' => NodeType.ellipse,
      'diamond' => NodeType.diamond,
      'frame' => NodeType.frame,
      'flip_card' => NodeType.flipCard,
      'code_block' => NodeType.codeBlock,
      'action_button' => NodeType.actionButton,
      'matrix_2x2' => NodeType.matrix2x2,
      'timeline' => NodeType.timeline,
      'poll' => NodeType.poll,
      'alignment_scale' => NodeType.alignmentScale,
      'spinner_wheel' => NodeType.spinnerWheel,
      'sticky_stack' => NodeType.stickyStack,
      'mind_map' => NodeType.mindMapNode,
      'mermaid' => NodeType.mermaid,
      'ai_flow_node' => NodeType.aiFlowNode,
      'chart' => NodeType.chart,
      'table' => NodeType.tableGrid,
      'todo_list' => NodeType.todoList,
      _ => throw AICanvasActionValidationException(
        'Unsupported canvas object type: $type.',
      ),
    };
    final titleLine = text.split('\n').first.trim();
    final payload = switch (nodeType) {
      NodeType.text => TextPayload(text: text),
      NodeType.stickyNote => StickyNotePayload(text: text),
      NodeType.frame => FramePayload(
        name: titleLine.isEmpty ? 'Frame' : titleLine,
      ),
      NodeType.flipCard => FlipCardPayload(
        frontText: text,
        backText: backText?.trim().isNotEmpty == true
            ? backText!.trim()
            : 'Back',
      ),
      NodeType.codeBlock => CodeBlockPayload(
        title: language?.trim().isNotEmpty == true
            ? '${language!.trim()} snippet'
            : 'Code Block',
        language: language?.trim().isNotEmpty == true
            ? language!.trim()
            : 'dart',
        code: text,
      ),
      NodeType.actionButton => ActionButtonPayload(label: titleLine),
      NodeType.matrix2x2 => Matrix2x2Payload(
        title: titleLine.isEmpty ? 'Prioritization Matrix' : titleLine,
        quadrantLabels: options != null && options!.length >= 4
            ? options!.take(4).toList(growable: false)
            : null,
      ),
      NodeType.timeline => TimelinePayload(
        title: titleLine.isEmpty ? 'Timeline' : titleLine,
      ),
      NodeType.poll => PollPayload(
        question: text,
        options: options != null && options!.isNotEmpty
            ? [
                for (var i = 0; i < options!.length; i++)
                  PollOption(id: 'opt-${i + 1}', label: options![i]),
              ]
            : null,
      ),
      NodeType.alignmentScale => AlignmentScalePayload(prompt: text),
      NodeType.spinnerWheel => SpinnerWheelPayload(
        title: titleLine.isEmpty ? 'Spinner Wheel' : titleLine,
        segments: segments != null && segments!.length >= 2
            ? segments
            : options != null && options!.length >= 2
            ? options
            : null,
      ),
      NodeType.stickyStack => StickyStackPayload(
        label: titleLine.isEmpty ? 'Sticky Stack' : titleLine,
        items: items != null && items!.isNotEmpty
            ? [
                for (var i = 0; i < items!.length; i++)
                  StickyStackItem(id: 'stack-${i + 1}', text: items![i]),
              ]
            : [StickyStackItem(id: 'stack-1', text: text)],
      ),
      NodeType.mindMapNode => MindMapNodePayload(text: text),
      NodeType.mermaid => MermaidPayload(
        source: source?.trim().isNotEmpty == true ? source!.trim() : text,
      ),
      NodeType.aiFlowNode => AiFlowNodePayload(
        title: titleLine.isEmpty ? 'AI Flow' : titleLine,
        prompt: prompt?.trim().isNotEmpty == true ? prompt!.trim() : text,
      ),
      NodeType.chart => ChartPayload(
        title: titleLine.isEmpty ? 'Chart' : titleLine,
      ),
      NodeType.tableGrid => TablePayload(),
      NodeType.todoList => TodoListPayload(
        title: titleLine.isEmpty ? 'Tasks & Actions' : titleLine,
        items: items != null && items!.isNotEmpty
            ? [
                for (var i = 0; i < items!.length; i++)
                  TodoItem(id: 'todo-${i + 1}', text: items![i]),
              ]
            : const [],
      ),
      _ => ShapePayload(label: text),
    };
    return CanvasNode(
      id: id,
      type: nodeType,
      x: position.dx,
      y: position.dy,
      width: width,
      height: height,
      name: titleLine.isEmpty ? type : titleLine,
      payload: payload,
    );
  }
}

/// One connector between existing, in-context canvas nodes.
class AICanvasConnectionSpec {
  final String id;
  final String sourceNodeId;
  final String targetNodeId;
  final String? label;

  AICanvasConnectionSpec({
    String? id,
    required this.sourceNodeId,
    required this.targetNodeId,
    this.label,
  }) : id = id?.trim().isNotEmpty == true ? id!.trim() : const Uuid().v4() {
    if (sourceNodeId.trim().isEmpty ||
        targetNodeId.trim().isEmpty ||
        sourceNodeId.length > 128 ||
        targetNodeId.length > 128) {
      throw const AICanvasActionValidationException(
        'A canvas connection requires valid source and target node IDs.',
      );
    }
    if (sourceNodeId == targetNodeId) {
      throw const AICanvasActionValidationException(
        'A canvas node cannot connect to itself.',
      );
    }
    if (label != null && label!.length > 120) {
      throw const AICanvasActionValidationException(
        'Canvas connection labels must be at most 120 characters.',
      );
    }
  }

  factory AICanvasConnectionSpec.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final sourceNodeId = json['sourceNodeId'];
    final targetNodeId = json['targetNodeId'];
    final label = json['label'];
    if ((id != null && id is! String) ||
        sourceNodeId is! String ||
        targetNodeId is! String ||
        (label != null && label is! String)) {
      throw const AICanvasActionValidationException(
        'Canvas connection fields have invalid types.',
      );
    }
    return AICanvasConnectionSpec(
      id: id as String?,
      sourceNodeId: sourceNodeId,
      targetNodeId: targetNodeId,
      label: label as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'sourceNodeId': sourceNodeId,
    'targetNodeId': targetNodeId,
    if (label != null) 'label': label,
  };

  CanvasEdge toEdge() => CanvasEdge(
    id: id,
    sourceNodeId: sourceNodeId,
    targetNodeId: targetNodeId,
    label: label?.trim().isEmpty == true ? null : label?.trim(),
  );
}

/// A destination for a node move proposed by the agent.
class AICanvasNodeMove {
  final String nodeId;
  final Offset position;

  AICanvasNodeMove({required this.nodeId, required this.position}) {
    if (nodeId.trim().isEmpty || nodeId.length > 200) {
      throw const AICanvasActionValidationException(
        'Canvas move requires a valid node ID.',
      );
    }
    _validateOffset(position, field: 'position');
  }

  factory AICanvasNodeMove.fromJson(Map<String, dynamic> json) {
    final id = json['nodeId'];
    final x = json['x'];
    final y = json['y'];
    if (id is! String || x is! num || y is! num) {
      throw const AICanvasActionValidationException(
        'Canvas move fields have invalid types.',
      );
    }
    return AICanvasNodeMove(
      nodeId: id,
      position: Offset(x.toDouble(), y.toDouble()),
    );
  }

  Map<String, dynamic> toJson() => {
    'nodeId': nodeId,
    'x': position.dx,
    'y': position.dy,
  };
}

/// A bounded text change for an existing text, note, or basic shape node.
class AICanvasTextEdit {
  final String nodeId;
  final String text;

  AICanvasTextEdit({required this.nodeId, required this.text}) {
    if (nodeId.trim().isEmpty || nodeId.length > 200) {
      throw const AICanvasActionValidationException(
        'Canvas text edit requires a valid node ID.',
      );
    }
    if (text.trim().isEmpty || text.length > 2000) {
      throw const AICanvasActionValidationException(
        'Canvas object text must contain 1 to 2000 characters.',
      );
    }
  }

  factory AICanvasTextEdit.fromJson(Map<String, dynamic> json) {
    final id = json['nodeId'];
    final text = json['text'];
    if (id is! String || text is! String) {
      throw const AICanvasActionValidationException(
        'Canvas text edit fields have invalid types.',
      );
    }
    return AICanvasTextEdit(nodeId: id, text: text);
  }

  Map<String, dynamic> toJson() => {'nodeId': nodeId, 'text': text};
}

/// A bounded geometry change for a live canvas object.
class AICanvasNodeTransform {
  final String nodeId;
  final double? width;
  final double? height;
  final double? rotation;

  AICanvasNodeTransform({
    required this.nodeId,
    this.width,
    this.height,
    this.rotation,
  }) {
    if (nodeId.trim().isEmpty || nodeId.length > 128) {
      throw const AICanvasActionValidationException(
        'Canvas transform requires a valid node ID.',
      );
    }
    if (width == null && height == null && rotation == null) {
      throw const AICanvasActionValidationException(
        'Canvas transform must change size or rotation.',
      );
    }
    if (width != null && (!width!.isFinite || width! < 40 || width! > 5000) ||
        height != null &&
            (!height!.isFinite || height! < 40 || height! > 5000) ||
        rotation != null &&
            (!rotation!.isFinite || rotation!.abs() > 62.83185307179586)) {
      throw const AICanvasActionValidationException(
        'Canvas transform is outside the allowed range.',
      );
    }
  }

  factory AICanvasNodeTransform.fromJson(Map<String, dynamic> json) {
    final id = json['nodeId'];
    final width = json['width'];
    final height = json['height'];
    final rotation = json['rotation'];
    if (id is! String ||
        width != null && width is! num ||
        height != null && height is! num ||
        rotation != null && rotation is! num) {
      throw const AICanvasActionValidationException(
        'Canvas transform fields have invalid types.',
      );
    }
    return AICanvasNodeTransform(
      nodeId: id,
      width: (width as num?)?.toDouble(),
      height: (height as num?)?.toDouble(),
      rotation: (rotation as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'nodeId': nodeId,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (rotation != null) 'rotation': rotation,
  };
}

/// Safe, explicit property changes. Payload data is never accepted from the model.
class AICanvasNodePropertiesEdit {
  final String nodeId;
  final String? name;
  final bool? visible;
  final double? opacity;
  final int? layerColor;
  final int? fillColor;
  final int? strokeColor;
  final int? textColor;
  final double? strokeWidth;

  AICanvasNodePropertiesEdit({
    required this.nodeId,
    this.name,
    this.visible,
    this.opacity,
    this.layerColor,
    this.fillColor,
    this.strokeColor,
    this.textColor,
    this.strokeWidth,
  }) {
    if (nodeId.trim().isEmpty || nodeId.length > 128) {
      throw const AICanvasActionValidationException(
        'Canvas property edit requires a valid node ID.',
      );
    }
    if (name != null && (name!.trim().isEmpty || name!.length > 160)) {
      throw const AICanvasActionValidationException(
        'Canvas object names must contain 1 to 160 characters.',
      );
    }
    if (opacity != null &&
        (!opacity!.isFinite || opacity! < 0 || opacity! > 1)) {
      throw const AICanvasActionValidationException(
        'Canvas opacity must be between 0 and 1.',
      );
    }
    if (strokeWidth != null &&
        (!strokeWidth!.isFinite || strokeWidth! < 0 || strokeWidth! > 64)) {
      throw const AICanvasActionValidationException(
        'Canvas stroke width must be between 0 and 64.',
      );
    }
    if (name == null &&
        visible == null &&
        opacity == null &&
        layerColor == null &&
        fillColor == null &&
        strokeColor == null &&
        textColor == null &&
        strokeWidth == null) {
      throw const AICanvasActionValidationException(
        'Canvas property edit does not contain any changes.',
      );
    }
  }

  factory AICanvasNodePropertiesEdit.fromJson(Map<String, dynamic> json) {
    final id = json['nodeId'];
    final name = json['name'];
    final visible = json['visible'];
    final opacity = json['opacity'];
    final layerColor = json['layerColor'];
    final fillColor = json['fillColor'];
    final strokeColor = json['strokeColor'];
    final textColor = json['textColor'];
    final strokeWidth = json['strokeWidth'];
    if (id is! String ||
        name != null && name is! String ||
        visible != null && visible is! bool ||
        opacity != null && opacity is! num ||
        layerColor != null && layerColor is! num ||
        fillColor != null && fillColor is! num ||
        strokeColor != null && strokeColor is! num ||
        textColor != null && textColor is! num ||
        strokeWidth != null && strokeWidth is! num) {
      throw const AICanvasActionValidationException(
        'Canvas property edit fields have invalid types.',
      );
    }
    return AICanvasNodePropertiesEdit(
      nodeId: id,
      name: name as String?,
      visible: visible as bool?,
      opacity: (opacity as num?)?.toDouble(),
      layerColor: (layerColor as num?)?.toInt(),
      fillColor: (fillColor as num?)?.toInt(),
      strokeColor: (strokeColor as num?)?.toInt(),
      textColor: (textColor as num?)?.toInt(),
      strokeWidth: (strokeWidth as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'nodeId': nodeId,
    if (name != null) 'name': name,
    if (visible != null) 'visible': visible,
    if (opacity != null) 'opacity': opacity,
    if (layerColor != null) 'layerColor': layerColor,
    if (fillColor != null) 'fillColor': fillColor,
    if (strokeColor != null) 'strokeColor': strokeColor,
    if (textColor != null) 'textColor': textColor,
    if (strokeWidth != null) 'strokeWidth': strokeWidth,
  };
}

/// Bounded connector changes accepted by the agent.
class AICanvasConnectorEdit {
  final String edgeId;
  final String? sourceNodeId;
  final String? targetNodeId;
  final String? label;
  final int? strokeColor;
  final double? strokeWidth;
  final String? routing;
  final String? strokeStyle;
  final String? startMarker;
  final String? endMarker;
  final bool? isAnimated;

  AICanvasConnectorEdit({
    required this.edgeId,
    this.sourceNodeId,
    this.targetNodeId,
    this.label,
    this.strokeColor,
    this.strokeWidth,
    this.routing,
    this.strokeStyle,
    this.startMarker,
    this.endMarker,
    this.isAnimated,
  }) {
    if (edgeId.trim().isEmpty || edgeId.length > 128) {
      throw const AICanvasActionValidationException(
        'Connector edit requires a valid connector ID.',
      );
    }
    if (sourceNodeId == null &&
        targetNodeId == null &&
        label == null &&
        strokeColor == null &&
        strokeWidth == null &&
        routing == null &&
        strokeStyle == null &&
        startMarker == null &&
        endMarker == null &&
        isAnimated == null) {
      throw const AICanvasActionValidationException(
        'Connector edit does not contain any changes.',
      );
    }
    if (sourceNodeId != null &&
            (sourceNodeId!.trim().isEmpty || sourceNodeId!.length > 128) ||
        targetNodeId != null &&
            (targetNodeId!.trim().isEmpty || targetNodeId!.length > 128)) {
      throw const AICanvasActionValidationException(
        'Connector endpoint IDs are invalid.',
      );
    }
    if (label != null && label!.length > 120) {
      throw const AICanvasActionValidationException(
        'Connector labels must be at most 120 characters.',
      );
    }
    if (strokeWidth != null &&
        (!strokeWidth!.isFinite || strokeWidth! < 0.5 || strokeWidth! > 24)) {
      throw const AICanvasActionValidationException(
        'Connector stroke width must be between 0.5 and 24.',
      );
    }
    if (routing != null &&
            !{'straight', 'orthogonal', 'curved'}.contains(routing) ||
        strokeStyle != null &&
            !{'solid', 'dashed', 'dotted'}.contains(strokeStyle) ||
        startMarker != null &&
            !{'none', 'arrow', 'circle', 'diamond'}.contains(startMarker) ||
        endMarker != null &&
            !{'none', 'arrow', 'circle', 'diamond'}.contains(endMarker)) {
      throw const AICanvasActionValidationException(
        'Connector style contains an unsupported value.',
      );
    }
  }

  factory AICanvasConnectorEdit.fromJson(Map<String, dynamic> json) {
    final id = json['edgeId'];
    final source = json['sourceNodeId'];
    final target = json['targetNodeId'];
    final label = json['label'];
    final color = json['strokeColor'];
    final width = json['strokeWidth'];
    final routing = json['routing'];
    final style = json['strokeStyle'];
    final start = json['startMarker'];
    final end = json['endMarker'];
    final animated = json['isAnimated'];
    if (id is! String ||
        source != null && source is! String ||
        target != null && target is! String ||
        label != null && label is! String ||
        color != null && color is! num ||
        width != null && width is! num ||
        routing != null && routing is! String ||
        style != null && style is! String ||
        start != null && start is! String ||
        end != null && end is! String ||
        animated != null && animated is! bool) {
      throw const AICanvasActionValidationException(
        'Connector edit fields have invalid types.',
      );
    }
    return AICanvasConnectorEdit(
      edgeId: id,
      sourceNodeId: source as String?,
      targetNodeId: target as String?,
      label: label as String?,
      strokeColor: (color as num?)?.toInt(),
      strokeWidth: (width as num?)?.toDouble(),
      routing: routing as String?,
      strokeStyle: style as String?,
      startMarker: start as String?,
      endMarker: end as String?,
      isAnimated: animated as bool?,
    );
  }

  Map<String, dynamic> toJson() => {
    'edgeId': edgeId,
    if (sourceNodeId != null) 'sourceNodeId': sourceNodeId,
    if (targetNodeId != null) 'targetNodeId': targetNodeId,
    if (label != null) 'label': label,
    if (strokeColor != null) 'strokeColor': strokeColor,
    if (strokeWidth != null) 'strokeWidth': strokeWidth,
    if (routing != null) 'routing': routing,
    if (strokeStyle != null) 'strokeStyle': strokeStyle,
    if (startMarker != null) 'startMarker': startMarker,
    if (endMarker != null) 'endMarker': endMarker,
    if (isAnimated != null) 'isAnimated': isAnimated,
  };
}

/// Bounded layout options accepted by the tidy action.
class AICanvasLayoutSpec {
  static const allowedStrategies = <String>{
    'smart_grid',
    'grid',
    'horizontal',
    'vertical',
    'align_left',
    'align_top',
  };

  final String strategy;
  final double gap;

  AICanvasLayoutSpec({this.strategy = 'smart_grid', this.gap = 40}) {
    if (!allowedStrategies.contains(strategy)) {
      throw AICanvasActionValidationException(
        'Unsupported canvas layout strategy: $strategy.',
      );
    }
    if (!gap.isFinite || gap < 0 || gap > 500) {
      throw const AICanvasActionValidationException(
        'Layout gap must be between 0 and 500.',
      );
    }
  }

  Map<String, dynamic> toJson() => {'strategy': strategy, 'gap': gap};
}

/// Typed representation of an allow-listed assistant action.
class AICanvasAction {
  final AICanvasActionType type;
  final List<String> selectionIds;
  final AICanvasDiagramSpec? diagram;
  final AICanvasLayoutSpec? layout;
  final AIJob? generatedJob;
  final Offset? outputPosition;
  final List<AICanvasObjectSpec> objectSpecs;
  final List<AICanvasConnectionSpec> connectionSpecs;
  final List<AICanvasNodeMove> nodeMoves;
  final List<AICanvasTextEdit> textEdits;
  final List<AICanvasNodeTransform> nodeTransforms;
  final List<AICanvasNodePropertiesEdit> nodePropertiesEdits;
  final List<AICanvasConnectorEdit> connectorEdits;
  final List<String> connectorIds;
  final String? layerOperation;
  final String? description;

  const AICanvasAction._({
    required this.type,
    this.selectionIds = const [],
    this.diagram,
    this.layout,
    this.generatedJob,
    this.outputPosition,
    this.objectSpecs = const [],
    this.connectionSpecs = const [],
    this.nodeMoves = const [],
    this.textEdits = const [],
    this.nodeTransforms = const [],
    this.nodePropertiesEdits = const [],
    this.connectorEdits = const [],
    this.connectorIds = const [],
    this.layerOperation,
    this.description,
  });

  factory AICanvasAction.summarizeNotes({
    Iterable<String> selectionIds = const [],
    String? description,
  }) {
    return AICanvasAction._(
      type: AICanvasActionType.summarizeNotes,
      selectionIds: _normalizeIds(selectionIds),
      description: description,
    );
  }

  factory AICanvasAction.generateDiagram({
    String title = 'Flow',
    Offset origin = Offset.zero,
    String? description,
  }) {
    return AICanvasAction._(
      type: AICanvasActionType.generateDiagram,
      diagram: AICanvasDiagramSpec(title: title, origin: origin),
      description: description,
    );
  }

  factory AICanvasAction.groupNodes({
    required Iterable<String> selectionIds,
    String? description,
  }) {
    return AICanvasAction._(
      type: AICanvasActionType.groupNodes,
      selectionIds: _normalizeIds(selectionIds),
      description: description,
    );
  }

  factory AICanvasAction.deleteNodes({
    required Iterable<String> nodeIds,
    String? description,
  }) => AICanvasAction._(
    type: AICanvasActionType.deleteNodes,
    selectionIds: _normalizeIds(nodeIds),
    description: description,
  );

  factory AICanvasAction.duplicateNodes({
    required Iterable<String> nodeIds,
    String? description,
  }) => AICanvasAction._(
    type: AICanvasActionType.duplicateNodes,
    selectionIds: _normalizeIds(nodeIds),
    description: description,
  );

  factory AICanvasAction.ungroupNodes({
    required Iterable<String> nodeIds,
    String? description,
  }) => AICanvasAction._(
    type: AICanvasActionType.ungroupNodes,
    selectionIds: _normalizeIds(nodeIds),
    description: description,
  );

  factory AICanvasAction.transformCanvasObjects({
    required Iterable<AICanvasNodeTransform> transforms,
    String? description,
  }) {
    final normalized = List<AICanvasNodeTransform>.unmodifiable(transforms);
    if (normalized.isEmpty ||
        normalized.length > 100 ||
        normalized.map((item) => item.nodeId).toSet().length !=
            normalized.length) {
      throw const AICanvasActionValidationException(
        'Transform between 1 and 100 unique canvas objects per action.',
      );
    }
    return AICanvasAction._(
      type: AICanvasActionType.transformCanvasObjects,
      nodeTransforms: normalized,
      description: description,
    );
  }

  factory AICanvasAction.updateCanvasObjects({
    required Iterable<AICanvasNodePropertiesEdit> edits,
    String? description,
  }) {
    final normalized = List<AICanvasNodePropertiesEdit>.unmodifiable(edits);
    if (normalized.isEmpty ||
        normalized.length > 100 ||
        normalized.map((item) => item.nodeId).toSet().length !=
            normalized.length) {
      throw const AICanvasActionValidationException(
        'Update between 1 and 100 unique canvas objects per action.',
      );
    }
    return AICanvasAction._(
      type: AICanvasActionType.updateCanvasObjects,
      nodePropertiesEdits: normalized,
      description: description,
    );
  }

  factory AICanvasAction.reorderCanvasLayers({
    required Iterable<String> nodeIds,
    required String operation,
    String? description,
  }) {
    if (!{'front', 'back', 'forward', 'backward'}.contains(operation)) {
      throw const AICanvasActionValidationException(
        'Layer operation must be front, back, forward, or backward.',
      );
    }
    return AICanvasAction._(
      type: AICanvasActionType.reorderCanvasLayers,
      selectionIds: _normalizeIds(nodeIds),
      layerOperation: operation,
      description: description,
    );
  }

  factory AICanvasAction.updateCanvasConnectors({
    required Iterable<AICanvasConnectorEdit> edits,
    String? description,
  }) {
    final normalized = List<AICanvasConnectorEdit>.unmodifiable(edits);
    if (normalized.isEmpty ||
        normalized.length > 100 ||
        normalized.map((item) => item.edgeId).toSet().length !=
            normalized.length) {
      throw const AICanvasActionValidationException(
        'Update between 1 and 100 unique canvas connectors per action.',
      );
    }
    return AICanvasAction._(
      type: AICanvasActionType.updateCanvasConnectors,
      connectorEdits: normalized,
      description: description,
    );
  }

  factory AICanvasAction.deleteCanvasConnectors({
    required Iterable<String> edgeIds,
    String? description,
  }) => AICanvasAction._(
    type: AICanvasActionType.deleteCanvasConnectors,
    connectorIds: _normalizeIds(edgeIds),
    description: description,
  );

  factory AICanvasAction.createCanvasObjects({
    required Iterable<AICanvasObjectSpec> objects,
    String? description,
  }) {
    final specs = List<AICanvasObjectSpec>.unmodifiable(objects);
    if (specs.isEmpty || specs.length > 20) {
      throw const AICanvasActionValidationException(
        'Create between 1 and 20 canvas objects per action.',
      );
    }
    if (specs.map((spec) => spec.id).toSet().length != specs.length) {
      throw const AICanvasActionValidationException(
        'Canvas object IDs must be unique.',
      );
    }
    return AICanvasAction._(
      type: AICanvasActionType.createCanvasObjects,
      objectSpecs: specs,
      description: description,
    );
  }

  factory AICanvasAction.connectCanvasNodes({
    required Iterable<AICanvasConnectionSpec> connections,
    String? description,
  }) {
    final specs = List<AICanvasConnectionSpec>.unmodifiable(connections);
    if (specs.isEmpty || specs.length > 40) {
      throw const AICanvasActionValidationException(
        'Create between 1 and 40 canvas connections per action.',
      );
    }
    final endpointPairs = specs
        .map((spec) => (spec.sourceNodeId, spec.targetNodeId))
        .toSet();
    if (endpointPairs.length != specs.length) {
      throw const AICanvasActionValidationException(
        'Canvas connection pairs must not contain duplicates.',
      );
    }
    if (specs.map((spec) => spec.id).toSet().length != specs.length) {
      throw const AICanvasActionValidationException(
        'Canvas connection IDs must be unique.',
      );
    }
    return AICanvasAction._(
      type: AICanvasActionType.connectCanvasNodes,
      connectionSpecs: specs,
      description: description,
    );
  }

  factory AICanvasAction.moveCanvasObjects({
    required Iterable<AICanvasNodeMove> moves,
    String? description,
  }) {
    final normalized = List<AICanvasNodeMove>.unmodifiable(moves);
    if (normalized.isEmpty || normalized.length > 100) {
      throw const AICanvasActionValidationException(
        'Move between 1 and 100 canvas objects per action.',
      );
    }
    if (normalized.map((move) => move.nodeId).toSet().length !=
        normalized.length) {
      throw const AICanvasActionValidationException(
        'Canvas move IDs must be unique.',
      );
    }
    return AICanvasAction._(
      type: AICanvasActionType.moveCanvasObjects,
      nodeMoves: normalized,
      description: description,
    );
  }

  factory AICanvasAction.updateCanvasText({
    required Iterable<AICanvasTextEdit> edits,
    String? description,
  }) {
    final normalized = List<AICanvasTextEdit>.unmodifiable(edits);
    if (normalized.isEmpty || normalized.length > 100) {
      throw const AICanvasActionValidationException(
        'Update between 1 and 100 canvas objects per action.',
      );
    }
    if (normalized.map((edit) => edit.nodeId).toSet().length !=
        normalized.length) {
      throw const AICanvasActionValidationException(
        'Canvas text edit IDs must be unique.',
      );
    }
    return AICanvasAction._(
      type: AICanvasActionType.updateCanvasText,
      textEdits: normalized,
      description: description,
    );
  }

  /// Alias that mirrors the product language used by the canvas toolbar.
  factory AICanvasAction.groupSelectedNodes({
    required Iterable<String> selectionIds,
    String? description,
  }) => AICanvasAction.groupNodes(
    selectionIds: selectionIds,
    description: description,
  );

  factory AICanvasAction.tidyNodes({
    required Iterable<String> selectionIds,
    String strategy = 'smart_grid',
    double gap = 40,
    String? description,
  }) {
    return AICanvasAction._(
      type: AICanvasActionType.tidyNodes,
      selectionIds: _normalizeIds(selectionIds),
      layout: AICanvasLayoutSpec(strategy: strategy, gap: gap),
      description: description,
    );
  }

  /// Alias that mirrors the product language used by the canvas toolbar.
  factory AICanvasAction.tidySelectedNodes({
    required Iterable<String> selectionIds,
    String strategy = 'smart_grid',
    double gap = 40,
    String? description,
  }) => AICanvasAction.tidyNodes(
    selectionIds: selectionIds,
    strategy: strategy,
    gap: gap,
    description: description,
  );

  factory AICanvasAction.suggestTitle({
    Iterable<String> selectionIds = const [],
    String? description,
  }) {
    return AICanvasAction._(
      type: AICanvasActionType.suggestTitle,
      selectionIds: _normalizeIds(selectionIds),
      description: description,
    );
  }

  factory AICanvasAction.placeGeneratedOutput({
    required AIJob job,
    Offset position = const Offset(200, 200),
    String? description,
  }) {
    _validateOffset(position, field: 'position');
    return AICanvasAction._(
      type: AICanvasActionType.placeGeneratedOutput,
      selectionIds: _normalizeIds(job.sourceNodeIds),
      generatedJob: job,
      outputPosition: position,
      description: description,
    );
  }

  bool get isMutation => type.isMutation;

  /// Every operation that changes the document, plus title suggestions that
  /// may be applied by a caller, must cross a caller-owned confirmation
  /// boundary. The executor never treats an assistant proposal as implicit
  /// approval.
  bool get requiresConfirmation =>
      isMutation || type == AICanvasActionType.suggestTitle;

  /// Canonical action names plus the names emitted by existing AI jobs.
  static const allowedActionTypes = <String>{
    'summarizeNotes',
    'summarize_notes',
    'generateDiagram',
    'generate_diagram',
    'connectCanvasNodes',
    'connect_canvas_nodes',
    'createCanvasObjects',
    'create_canvas_objects',
    'moveCanvasObjects',
    'move_canvas_objects',
    'updateCanvasText',
    'update_canvas_text',
    'promptToDiagram',
    'prompt_to_diagram',
    'groupNodes',
    'groupSelection',
    'group_selected_nodes',
    'deleteNodes',
    'delete_nodes',
    'duplicateNodes',
    'duplicate_nodes',
    'ungroupNodes',
    'ungroup_nodes',
    'transformCanvasObjects',
    'transform_canvas_objects',
    'updateCanvasObjects',
    'update_canvas_objects',
    'reorderCanvasLayers',
    'reorder_canvas_layers',
    'updateCanvasConnectors',
    'update_canvas_connectors',
    'deleteCanvasConnectors',
    'delete_canvas_connectors',
    'tidyNodes',
    'tidySelection',
    'tidy_selected_nodes',
    'suggestTitle',
    'suggest_title',
    'placeGeneratedOutput',
    'place_generated_output',
    'generatedOutput',
    'generated_output',
  };

  static bool isAllowedActionType(String raw) =>
      allowedActionTypes.contains(raw.trim());

  /// Parses an existing, untrusted assistant proposal into a typed action.
  factory AICanvasAction.fromAssistant(AIAssistantAction proposal) {
    final type = _typeFromWire(proposal.actionType);
    final payload = Map<String, dynamic>.from(proposal.payload);
    return _fromPayload(type, payload, description: proposal.description);
  }

  /// Parses a persisted/remote action object and rejects unknown shape data.
  factory AICanvasAction.fromJson(Map<String, dynamic> json) {
    final rawType = json['actionType'];
    if (rawType is! String || rawType.trim().isEmpty) {
      throw const AICanvasActionValidationException(
        'Canvas actionType must be a non-empty string.',
      );
    }
    final rawPayload = json['payload'];
    if (rawPayload != null && rawPayload is! Map) {
      throw const AICanvasActionValidationException(
        'Canvas action payload must be an object.',
      );
    }

    final payload = rawPayload == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(rawPayload as Map);
    final description = json['description'];
    if (description != null && description is! String) {
      throw const AICanvasActionValidationException(
        'Canvas action description must be text.',
      );
    }
    return _fromPayload(
      _typeFromWire(rawType),
      payload,
      description: description as String?,
    );
  }

  static AICanvasAction? tryParse(Map<String, dynamic> json) {
    try {
      return AICanvasAction.fromJson(json);
    } on AICanvasActionValidationException {
      return null;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Map<String, dynamic> toJson() {
    final payload = <String, dynamic>{};
    if (selectionIds.isNotEmpty) payload['selectionIds'] = selectionIds;
    if (diagram != null) {
      payload.addAll(diagram!.toJson());
    }
    if (layout != null) payload.addAll(layout!.toJson());
    if (objectSpecs.isNotEmpty) {
      payload['objects'] = objectSpecs.map((spec) => spec.toJson()).toList();
    }
    if (connectionSpecs.isNotEmpty) {
      payload['connections'] = connectionSpecs
          .map((spec) => spec.toJson())
          .toList();
    }
    if (nodeMoves.isNotEmpty) {
      payload['moves'] = nodeMoves.map((move) => move.toJson()).toList();
    }
    if (textEdits.isNotEmpty) {
      payload['edits'] = textEdits.map((edit) => edit.toJson()).toList();
    }
    if (nodeTransforms.isNotEmpty) {
      payload['transforms'] = nodeTransforms
          .map((transform) => transform.toJson())
          .toList();
    }
    if (nodePropertiesEdits.isNotEmpty) {
      payload['edits'] = nodePropertiesEdits
          .map((edit) => edit.toJson())
          .toList();
    }
    if (connectorEdits.isNotEmpty) {
      payload['edits'] = connectorEdits.map((edit) => edit.toJson()).toList();
    }
    if (connectorIds.isNotEmpty) payload['edgeIds'] = connectorIds;
    if (layerOperation != null) payload['operation'] = layerOperation;
    if (generatedJob != null) {
      payload['job'] = redactAIJobJson(generatedJob!);
      final position = outputPosition ?? const Offset(200, 200);
      payload['position'] = {'x': position.dx, 'y': position.dy};
    }
    return {
      'actionType': type.wireName,
      'payload': payload,
      if (description != null && description!.trim().isNotEmpty)
        'description': description,
    };
  }

  /// Validates references against the current local document before mutation.
  String? validateAgainstNodes(List<CanvasNode> nodes) {
    final byId = {for (final node in nodes) node.id: node};
    final unknown = selectionIds.where((id) => !byId.containsKey(id)).toList();
    if (unknown.isNotEmpty) {
      return 'Selection contains unknown node IDs.';
    }

    switch (type) {
      case AICanvasActionType.summarizeNotes:
        final targets = selectionIds.isEmpty
            ? nodes.where((node) => node.type == NodeType.stickyNote)
            : selectionIds.map((id) => byId[id]!);
        if (targets.any((node) => node.type != NodeType.stickyNote)) {
          return 'Summarize notes requires sticky-note selection.';
        }
        return null;
      case AICanvasActionType.generateDiagram:
        return diagram == null ? 'Diagram details are missing.' : null;
      case AICanvasActionType.createCanvasObjects:
        if (objectSpecs.isEmpty || objectSpecs.length > 20) {
          return 'Create between 1 and 20 canvas objects per action.';
        }
        if (objectSpecs.any((spec) => byId.containsKey(spec.id))) {
          return 'A canvas object ID already exists.';
        }
        return null;
      case AICanvasActionType.connectCanvasNodes:
        if (connectionSpecs.isEmpty || connectionSpecs.length > 40) {
          return 'Create between 1 and 40 canvas connections per action.';
        }
        for (final connection in connectionSpecs) {
          final source = byId[connection.sourceNodeId];
          final target = byId[connection.targetNodeId];
          if (source == null || target == null) {
            return 'Canvas connection contains a node outside the current context.';
          }
          if (source.locked || target.locked) {
            return 'Locked canvas objects cannot be connected by the agent.';
          }
        }
        return null;
      case AICanvasActionType.moveCanvasObjects:
        if (nodeMoves.isEmpty || nodeMoves.length > 100) {
          return 'Move between 1 and 100 canvas objects per action.';
        }
        if (nodeMoves.any((move) => !byId.containsKey(move.nodeId))) {
          return 'Move contains an unknown canvas object ID.';
        }
        if (nodeMoves.any((move) => byId[move.nodeId]!.locked)) {
          return 'Locked canvas objects cannot be moved by the agent.';
        }
        return null;
      case AICanvasActionType.updateCanvasText:
        if (textEdits.isEmpty || textEdits.length > 100) {
          return 'Update between 1 and 100 canvas objects per action.';
        }
        for (final edit in textEdits) {
          final node = byId[edit.nodeId];
          if (node == null) return 'Text edit contains an unknown node ID.';
          if (node.locked) {
            return 'Locked canvas objects cannot be edited by the agent.';
          }
          if (node.payload is! TextPayload &&
              node.payload is! StickyNotePayload &&
              !(node.payload is ShapePayload &&
                  const {
                    NodeType.rectangle,
                    NodeType.ellipse,
                    NodeType.diamond,
                  }.contains(node.type))) {
            return 'Only text, sticky notes, and shape labels can be edited.';
          }
        }
        return null;
      case AICanvasActionType.groupNodes:
        if (selectionIds.length < 2) {
          return 'Select at least two nodes to group.';
        }
        if (selectionIds.any((id) => byId[id]!.locked)) {
          return 'Locked canvas objects cannot be grouped by the agent.';
        }
        return null;
      case AICanvasActionType.deleteNodes:
      case AICanvasActionType.duplicateNodes:
      case AICanvasActionType.ungroupNodes:
        if (selectionIds.isEmpty || selectionIds.length > 100) {
          return 'Select between 1 and 100 canvas objects.';
        }
        if (selectionIds.any((id) => byId[id]!.locked)) {
          return 'Locked canvas objects cannot be changed by the agent.';
        }
        if (type == AICanvasActionType.ungroupNodes &&
            selectionIds.any((id) => byId[id]!.type != NodeType.group)) {
          return 'Ungroup requires group objects.';
        }
        if (type == AICanvasActionType.ungroupNodes &&
            nodes.any(
              (node) => selectionIds.contains(node.parentId) && node.locked,
            )) {
          return 'Groups with locked children cannot be ungrouped by the agent.';
        }
        return null;
      case AICanvasActionType.transformCanvasObjects:
        if (nodeTransforms.isEmpty ||
            nodeTransforms.length > 100 ||
            nodeTransforms.any((item) => !byId.containsKey(item.nodeId))) {
          return 'Canvas transform contains an unknown object.';
        }
        if (nodeTransforms.any((item) => byId[item.nodeId]!.locked)) {
          return 'Locked canvas objects cannot be transformed by the agent.';
        }
        return null;
      case AICanvasActionType.updateCanvasObjects:
        if (nodePropertiesEdits.isEmpty ||
            nodePropertiesEdits.length > 100 ||
            nodePropertiesEdits.any((item) => !byId.containsKey(item.nodeId))) {
          return 'Canvas property edit contains an unknown object.';
        }
        for (final edit in nodePropertiesEdits) {
          final node = byId[edit.nodeId]!;
          if (node.locked) {
            return 'Locked canvas objects cannot be edited by the agent.';
          }
          if (edit.fillColor != null &&
              node.payload is! ShapePayload &&
              node.payload is! TextPayload &&
              node.payload is! StickyNotePayload &&
              node.payload is! FramePayload) {
            return 'Fill color can only be changed on text, note, shape, and frame objects.';
          }
          if ((edit.strokeColor != null || edit.strokeWidth != null) &&
              node.payload is! ShapePayload &&
              node.payload is! TextPayload) {
            return 'Stroke style can only be changed on text and shape objects.';
          }
          if (edit.textColor != null &&
              node.payload is! TextPayload &&
              node.payload is! ShapePayload &&
              node.payload is! StickyNotePayload) {
            return 'Text color can only be changed on text, note, and shape objects.';
          }
        }
        return null;
      case AICanvasActionType.reorderCanvasLayers:
        if (selectionIds.isEmpty ||
            selectionIds.length > 100 ||
            layerOperation == null) {
          return 'Layer reorder needs between 1 and 100 canvas objects.';
        }
        if (selectionIds.any((id) => byId[id]!.locked)) {
          return 'Locked canvas objects cannot be reordered by the agent.';
        }
        return null;
      case AICanvasActionType.updateCanvasConnectors:
      case AICanvasActionType.deleteCanvasConnectors:
        return null;
      case AICanvasActionType.tidyNodes:
        if (selectionIds.length < 2) {
          return 'Select at least two nodes to tidy.';
        }
        if (selectionIds.any((id) => byId[id]!.locked)) {
          return 'Locked canvas objects cannot be rearranged by the agent.';
        }
        return layout == null ? 'Layout details are missing.' : null;
      case AICanvasActionType.suggestTitle:
        return null;
      case AICanvasActionType.placeGeneratedOutput:
        final job = generatedJob;
        if (job == null) return 'Generated output details are missing.';
        if (job.status != AIJobStatus.completed) {
          return 'Generated output is not complete.';
        }
        if (!_hasGeneratedOutput(job)) {
          return 'Generated output does not contain a usable artifact.';
        }
        if (job.outputMode == AIOutputMode.replace && selectionIds.isEmpty) {
          return 'Replace output requires a source node.';
        }
        if (job.outputMode == AIOutputMode.replace &&
            !_canReplaceGeneratedOutput(byId[selectionIds.first]!, job)) {
          return 'This output cannot replace the selected node type.';
        }
        return null;
    }
  }

  static AICanvasAction _fromPayload(
    AICanvasActionType type,
    Map<String, dynamic> payload, {
    String? description,
  }) {
    switch (type) {
      case AICanvasActionType.summarizeNotes:
        _ensureKeys(payload, const {'selectionIds', 'nodeIds'});
        return AICanvasAction.summarizeNotes(
          selectionIds: _selectionIds(payload),
          description: description,
        );
      case AICanvasActionType.generateDiagram:
        _ensureKeys(payload, const {'title', 'prompt', 'origin', 'x', 'y'});
        final rawTitle = payload['title'] ?? payload['prompt'] ?? 'Flow';
        if (rawTitle is! String) {
          throw const AICanvasActionValidationException(
            'Diagram title must be text.',
          );
        }
        final origin = _offset(payload);
        return AICanvasAction.generateDiagram(
          title: rawTitle,
          origin: origin,
          description: description,
        );
      case AICanvasActionType.createCanvasObjects:
        _ensureKeys(payload, const {'objects'});
        final rawObjects = payload['objects'];
        if (rawObjects is! List || rawObjects.length > 20) {
          throw const AICanvasActionValidationException(
            'Canvas objects must be an array with at most 20 items.',
          );
        }
        return AICanvasAction.createCanvasObjects(
          objects: rawObjects.map((value) {
            if (value is! Map) {
              throw const AICanvasActionValidationException(
                'Canvas object entries must be objects.',
              );
            }
            final json = Map<String, dynamic>.from(value);
            _ensureKeys(json, const {
              'id',
              'type',
              'text',
              'x',
              'y',
              'width',
              'height',
            });
            return AICanvasObjectSpec.fromJson(json);
          }),
          description: description,
        );
      case AICanvasActionType.connectCanvasNodes:
        _ensureKeys(payload, const {'connections'});
        final rawConnections = payload['connections'];
        if (rawConnections is! List || rawConnections.length > 40) {
          throw const AICanvasActionValidationException(
            'Canvas connections must be an array with at most 40 items.',
          );
        }
        return AICanvasAction.connectCanvasNodes(
          connections: rawConnections.map((value) {
            if (value is! Map) {
              throw const AICanvasActionValidationException(
                'Canvas connection entries must be objects.',
              );
            }
            final json = Map<String, dynamic>.from(value);
            _ensureKeys(json, const {
              'id',
              'sourceNodeId',
              'targetNodeId',
              'label',
            });
            return AICanvasConnectionSpec.fromJson(json);
          }),
          description: description,
        );
      case AICanvasActionType.moveCanvasObjects:
        _ensureKeys(payload, const {'moves'});
        final rawMoves = payload['moves'];
        if (rawMoves is! List || rawMoves.length > 100) {
          throw const AICanvasActionValidationException(
            'Canvas moves must be an array with at most 100 items.',
          );
        }
        return AICanvasAction.moveCanvasObjects(
          moves: rawMoves.map((value) {
            if (value is! Map) {
              throw const AICanvasActionValidationException(
                'Canvas move entries must be objects.',
              );
            }
            final json = Map<String, dynamic>.from(value);
            _ensureKeys(json, const {'nodeId', 'x', 'y'});
            return AICanvasNodeMove.fromJson(json);
          }),
          description: description,
        );
      case AICanvasActionType.updateCanvasText:
        _ensureKeys(payload, const {'edits'});
        final rawEdits = payload['edits'];
        if (rawEdits is! List || rawEdits.length > 100) {
          throw const AICanvasActionValidationException(
            'Canvas edits must be an array with at most 100 items.',
          );
        }
        return AICanvasAction.updateCanvasText(
          edits: rawEdits.map((value) {
            if (value is! Map) {
              throw const AICanvasActionValidationException(
                'Canvas text edit entries must be objects.',
              );
            }
            final json = Map<String, dynamic>.from(value);
            _ensureKeys(json, const {'nodeId', 'text'});
            return AICanvasTextEdit.fromJson(json);
          }),
          description: description,
        );
      case AICanvasActionType.groupNodes:
        _ensureKeys(payload, const {'selectionIds', 'nodeIds'});
        return AICanvasAction.groupNodes(
          selectionIds: _selectionIds(payload),
          description: description,
        );
      case AICanvasActionType.deleteNodes:
      case AICanvasActionType.duplicateNodes:
      case AICanvasActionType.ungroupNodes:
        _ensureKeys(payload, const {'selectionIds', 'nodeIds'});
        final ids = _selectionIds(payload);
        return switch (type) {
          AICanvasActionType.deleteNodes => AICanvasAction.deleteNodes(
            nodeIds: ids,
            description: description,
          ),
          AICanvasActionType.duplicateNodes => AICanvasAction.duplicateNodes(
            nodeIds: ids,
            description: description,
          ),
          _ => AICanvasAction.ungroupNodes(
            nodeIds: ids,
            description: description,
          ),
        };
      case AICanvasActionType.transformCanvasObjects:
        _ensureKeys(payload, const {'transforms'});
        final rawTransforms = payload['transforms'];
        if (rawTransforms is! List || rawTransforms.length > 100) {
          throw const AICanvasActionValidationException(
            'Canvas transforms must be an array with at most 100 items.',
          );
        }
        return AICanvasAction.transformCanvasObjects(
          transforms: rawTransforms.map((value) {
            if (value is! Map) {
              throw const AICanvasActionValidationException(
                'Canvas transform entries must be objects.',
              );
            }
            final json = Map<String, dynamic>.from(value);
            _ensureKeys(json, const {'nodeId', 'width', 'height', 'rotation'});
            return AICanvasNodeTransform.fromJson(json);
          }),
          description: description,
        );
      case AICanvasActionType.updateCanvasObjects:
        _ensureKeys(payload, const {'edits'});
        final rawEdits = payload['edits'];
        if (rawEdits is! List || rawEdits.length > 100) {
          throw const AICanvasActionValidationException(
            'Canvas property edits must be an array with at most 100 items.',
          );
        }
        return AICanvasAction.updateCanvasObjects(
          edits: rawEdits.map((value) {
            if (value is! Map) {
              throw const AICanvasActionValidationException(
                'Canvas property edit entries must be objects.',
              );
            }
            final json = Map<String, dynamic>.from(value);
            _ensureKeys(json, const {
              'nodeId',
              'name',
              'visible',
              'opacity',
              'layerColor',
              'fillColor',
              'strokeColor',
              'textColor',
              'strokeWidth',
            });
            return AICanvasNodePropertiesEdit.fromJson(json);
          }),
          description: description,
        );
      case AICanvasActionType.reorderCanvasLayers:
        _ensureKeys(payload, const {'selectionIds', 'nodeIds', 'operation'});
        final operation = payload['operation'];
        if (operation is! String) {
          throw const AICanvasActionValidationException(
            'Layer operation must be text.',
          );
        }
        return AICanvasAction.reorderCanvasLayers(
          nodeIds: _selectionIds(payload),
          operation: operation,
          description: description,
        );
      case AICanvasActionType.updateCanvasConnectors:
        _ensureKeys(payload, const {'edits'});
        final rawEdits = payload['edits'];
        if (rawEdits is! List || rawEdits.length > 100) {
          throw const AICanvasActionValidationException(
            'Connector edits must be an array with at most 100 items.',
          );
        }
        return AICanvasAction.updateCanvasConnectors(
          edits: rawEdits.map((value) {
            if (value is! Map) {
              throw const AICanvasActionValidationException(
                'Connector edit entries must be objects.',
              );
            }
            final json = Map<String, dynamic>.from(value);
            _ensureKeys(json, const {
              'edgeId',
              'sourceNodeId',
              'targetNodeId',
              'label',
              'strokeColor',
              'strokeWidth',
              'routing',
              'strokeStyle',
              'startMarker',
              'endMarker',
              'isAnimated',
            });
            return AICanvasConnectorEdit.fromJson(json);
          }),
          description: description,
        );
      case AICanvasActionType.deleteCanvasConnectors:
        _ensureKeys(payload, const {'edgeIds'});
        return AICanvasAction.deleteCanvasConnectors(
          edgeIds: _stringList(payload['edgeIds'], 'edgeIds'),
          description: description,
        );
      case AICanvasActionType.tidyNodes:
        _ensureKeys(payload, const {
          'selectionIds',
          'nodeIds',
          'strategy',
          'layout',
          'align',
          'gap',
        });
        final rawStrategy =
            payload['strategy'] ?? payload['layout'] ?? payload['align'];
        if (rawStrategy != null && rawStrategy is! String) {
          throw const AICanvasActionValidationException(
            'Layout strategy must be text.',
          );
        }
        final strategy = _canonicalStrategy(rawStrategy as String?);
        final rawGap = payload['gap'];
        if (rawGap != null && rawGap is! num) {
          throw const AICanvasActionValidationException(
            'Layout gap must be numeric.',
          );
        }
        return AICanvasAction.tidyNodes(
          selectionIds: _selectionIds(payload),
          strategy: strategy,
          gap: (rawGap as num?)?.toDouble() ?? 40,
          description: description,
        );
      case AICanvasActionType.suggestTitle:
        _ensureKeys(payload, const {'selectionIds', 'nodeIds'});
        return AICanvasAction.suggestTitle(
          selectionIds: _selectionIds(payload),
          description: description,
        );
      case AICanvasActionType.placeGeneratedOutput:
        _ensureKeys(payload, const {'job', 'position', 'x', 'y'});
        final rawJob = payload['job'];
        if (rawJob is! Map) {
          throw const AICanvasActionValidationException(
            'Generated output job must be an object.',
          );
        }
        return AICanvasAction.placeGeneratedOutput(
          job: AIJob.fromJson(Map<String, dynamic>.from(rawJob)),
          position: _outputPosition(payload),
          description: description,
        );
    }
  }

  static AICanvasActionType _typeFromWire(String raw) {
    switch (raw.trim()) {
      case 'summarizeNotes':
      case 'summarize_notes':
        return AICanvasActionType.summarizeNotes;
      case 'generateDiagram':
      case 'generate_diagram':
      case 'promptToDiagram':
      case 'prompt_to_diagram':
        return AICanvasActionType.generateDiagram;
      case 'connectCanvasNodes':
      case 'connect_canvas_nodes':
        return AICanvasActionType.connectCanvasNodes;
      case 'createCanvasObjects':
      case 'create_canvas_objects':
        return AICanvasActionType.createCanvasObjects;
      case 'moveCanvasObjects':
      case 'move_canvas_objects':
        return AICanvasActionType.moveCanvasObjects;
      case 'updateCanvasText':
      case 'update_canvas_text':
        return AICanvasActionType.updateCanvasText;
      case 'groupNodes':
      case 'groupSelection':
      case 'group_selected_nodes':
        return AICanvasActionType.groupNodes;
      case 'deleteNodes':
      case 'delete_nodes':
        return AICanvasActionType.deleteNodes;
      case 'duplicateNodes':
      case 'duplicate_nodes':
        return AICanvasActionType.duplicateNodes;
      case 'ungroupNodes':
      case 'ungroup_nodes':
        return AICanvasActionType.ungroupNodes;
      case 'transformCanvasObjects':
      case 'transform_canvas_objects':
        return AICanvasActionType.transformCanvasObjects;
      case 'updateCanvasObjects':
      case 'update_canvas_objects':
        return AICanvasActionType.updateCanvasObjects;
      case 'reorderCanvasLayers':
      case 'reorder_canvas_layers':
        return AICanvasActionType.reorderCanvasLayers;
      case 'updateCanvasConnectors':
      case 'update_canvas_connectors':
        return AICanvasActionType.updateCanvasConnectors;
      case 'deleteCanvasConnectors':
      case 'delete_canvas_connectors':
        return AICanvasActionType.deleteCanvasConnectors;
      case 'tidyNodes':
      case 'tidySelection':
      case 'tidy_selected_nodes':
        return AICanvasActionType.tidyNodes;
      case 'suggestTitle':
      case 'suggest_title':
        return AICanvasActionType.suggestTitle;
      case 'placeGeneratedOutput':
      case 'place_generated_output':
      case 'generatedOutput':
      case 'generated_output':
        return AICanvasActionType.placeGeneratedOutput;
      default:
        throw AICanvasActionValidationException(
          'Canvas action is not allow-listed: ${raw.trim()}.',
        );
    }
  }
}

class AICanvasActionValidationException implements Exception {
  final String message;

  const AICanvasActionValidationException(this.message);

  @override
  String toString() => message;
}

/// Result of an action request. A rejected result never changes document state.
class AICanvasActionResult {
  final String id;
  final AICanvasAction action;
  final AICanvasActionStatus status;
  final String? message;
  final String? text;
  final String? suggestedTitle;
  final AIJob? job;
  final List<CanvasNode> createdNodes;
  final List<CanvasEdge> createdEdges;
  final List<String> affectedNodeIds;

  AICanvasActionResult({
    required this.id,
    required this.action,
    required this.status,
    this.message,
    this.text,
    this.suggestedTitle,
    this.job,
    List<CanvasNode> createdNodes = const [],
    List<CanvasEdge> createdEdges = const [],
    List<String> affectedNodeIds = const [],
  }) : createdNodes = List.unmodifiable(createdNodes),
       createdEdges = List.unmodifiable(createdEdges),
       affectedNodeIds = List.unmodifiable(affectedNodeIds);

  bool get isSuccess => status == AICanvasActionStatus.completed;
  bool get didMutate =>
      createdNodes.isNotEmpty ||
      createdEdges.isNotEmpty ||
      affectedNodeIds.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'id': id,
    'action': action.toJson(),
    'status': status.name,
    'message': message,
    'text': text,
    'suggestedTitle': suggestedTitle,
    'job': job?.toPersistenceJson(),
    'createdNodeIds': createdNodes.map((node) => node.id).toList(),
    'createdEdgeIds': createdEdges.map((edge) => edge.id).toList(),
    'affectedNodeIds': affectedNodeIds,
  };
}

class AICanvasActionPreview {
  final AICanvasAction action;
  final AICanvasActionStatus status;
  final String? message;
  final String? text;
  final String? suggestedTitle;
  final List<CanvasNode> plannedNodes;
  final List<CanvasEdge> plannedEdges;
  final List<String> affectedNodeIds;
  final String documentFingerprint;

  AICanvasActionPreview({
    required this.action,
    required this.status,
    this.message,
    this.text,
    this.suggestedTitle,
    List<CanvasNode> plannedNodes = const [],
    List<CanvasEdge> plannedEdges = const [],
    List<String> affectedNodeIds = const [],
    required this.documentFingerprint,
  }) : plannedNodes = List.unmodifiable(plannedNodes),
       plannedEdges = List.unmodifiable(plannedEdges),
       affectedNodeIds = List.unmodifiable(affectedNodeIds);

  bool get isValid => status != AICanvasActionStatus.rejected;
  bool get requiresConfirmation =>
      status == AICanvasActionStatus.confirmationRequired;
}

enum AICanvasActionStatus { completed, rejected, confirmationRequired, failed }

/// Executes typed actions against the existing document notifiers.
///
/// The executor is intentionally UI-independent. Callers decide when an
/// assistant proposal has been approved and pass [confirmed] only after that
/// explicit user boundary.
/// Legacy process-global Stacki inspect hook (security review,
/// batch 9 round 7): superseded by the per-executor
/// `stackiInspectBlocksMutation` constructor parameter. Retained
/// only so older hosts keep compiling; the app transaction
/// provider no longer sets it, and `_isReadOnly` consults the
/// per-instance gate FIRST. When both are present the stricter
/// (either blocks) wins.
bool Function()? aiStackiInspectBlocksMutation;

class AICanvasActionExecutor {
  final DocumentNodesNotifier nodesNotifier;
  final DocumentEdgesNotifier edgesNotifier;
  final AIService? aiService;
  final Future<CanvasNode> Function(CanvasNode node)? prepareGeneratedNode;
  final Future<void> Function({
    CanvasNode? originalNode,
    required CanvasNode preparedNode,
  })?
  publishPreparedGeneratedNode;
  final String projectId;
  final bool readOnly;
  final bool Function()? canEditCanvas;

  /// Per-executor Stacki inspect gate (security review, batch 9
  /// round 7): when supplied, true = Stacki mode with interact off
  /// = mutations rejected, mirroring the canvas-surface vetoes.
  /// Fail-closed: a throwing gate blocks. Null = no inspect gate
  /// from this host (headless executors rely on readOnly/canEdit
  /// exactly as before).
  final bool Function()? stackiInspectBlocksMutation;

  bool get _isReadOnly {
    // Security review (batch 9, rounds 5+7): the AI path must honor
    // the Stacki inspect gate exactly like the canvas surface does.
    // Per-instance gate wins; the legacy global is consulted only
    // when no per-instance gate was supplied. Both fail closed.
    final inspectGate =
        stackiInspectBlocksMutation ?? aiStackiInspectBlocksMutation;
    if (inspectGate != null) {
      try {
        if (inspectGate()) return true;
      } catch (_) {
        return true; // fail-closed on a broken gate
      }
    }
    if (readOnly) return true;
    final canEdit = canEditCanvas;
    if (canEdit == null) return false;
    try {
      return !canEdit();
    } catch (_) {
      return true;
    }
  }

  AICanvasActionExecutor({
    required this.nodesNotifier,
    required this.edgesNotifier,
    this.aiService,
    this.prepareGeneratedNode,
    this.publishPreparedGeneratedNode,
    this.projectId = 'local-canvas',
    this.readOnly = false,
    this.canEditCanvas,
    this.stackiInspectBlocksMutation,
  });

  Future<AICanvasActionResult> execute(
    AICanvasAction action, {
    bool confirmed = false,
    String? generatedOutputMode,
  }) async {
    final validation = action.validateAgainstNodes(nodesNotifier.nodes);
    final edgeValidation = _validateAgainstCurrentEdges(action);
    if (validation != null || edgeValidation != null) {
      return _result(
        action,
        AICanvasActionStatus.rejected,
        message: validation ?? edgeValidation,
      );
    }
    if (_isReadOnly && action.isMutation) {
      return _result(
        action,
        AICanvasActionStatus.rejected,
        message: 'Canvas mutations are disabled in read-only mode.',
      );
    }
    if (action.requiresConfirmation && !confirmed) {
      return _result(
        action,
        AICanvasActionStatus.confirmationRequired,
        message:
            'Explicit confirmation is required before changing the canvas.',
      );
    }

    try {
      switch (action.type) {
        case AICanvasActionType.summarizeNotes:
          return await _summarizeNotes(action);
        case AICanvasActionType.generateDiagram:
          return _generateDiagram(action);
        case AICanvasActionType.connectCanvasNodes:
          return _connectCanvasNodes(action);
        case AICanvasActionType.createCanvasObjects:
          return _createCanvasObjects(action);
        case AICanvasActionType.moveCanvasObjects:
          return _moveCanvasObjects(action);
        case AICanvasActionType.updateCanvasText:
          return _updateCanvasText(action);
        case AICanvasActionType.groupNodes:
          return _groupNodes(action);
        case AICanvasActionType.deleteNodes:
          return _deleteNodes(action);
        case AICanvasActionType.duplicateNodes:
          return _duplicateNodes(action);
        case AICanvasActionType.ungroupNodes:
          return _ungroupNodes(action);
        case AICanvasActionType.transformCanvasObjects:
          return _transformCanvasObjects(action);
        case AICanvasActionType.updateCanvasObjects:
          return _updateCanvasObjects(action);
        case AICanvasActionType.reorderCanvasLayers:
          return _reorderCanvasLayers(action);
        case AICanvasActionType.updateCanvasConnectors:
          return _updateCanvasConnectors(action);
        case AICanvasActionType.deleteCanvasConnectors:
          return _deleteCanvasConnectors(action);
        case AICanvasActionType.tidyNodes:
          return _tidyNodes(action);
        case AICanvasActionType.suggestTitle:
          return _suggestTitle(action);
        case AICanvasActionType.placeGeneratedOutput:
          return await _placeGeneratedOutput(
            action,
            generatedOutputMode: generatedOutputMode,
          );
      }
    } on AICanvasActionValidationException catch (error) {
      return _result(
        action,
        AICanvasActionStatus.rejected,
        message: error.message,
      );
    } catch (error) {
      return _result(
        action,
        AICanvasActionStatus.failed,
        message: 'Canvas action failed: $error',
      );
    }
  }

  String get documentFingerprint =>
      _fingerprint(nodesNotifier.nodes, edgesNotifier.edges);

  String? _validateAgainstCurrentEdges(AICanvasAction action) {
    final existingEdgeIds = edgesNotifier.edges.map((edge) => edge.id).toSet();
    switch (action.type) {
      case AICanvasActionType.connectCanvasNodes:
        if (action.connectionSpecs.any(
          (connection) => existingEdgeIds.contains(connection.id),
        )) {
          return 'A canvas connection ID already exists.';
        }
        return null;
      case AICanvasActionType.updateCanvasConnectors:
        final byId = {for (final edge in edgesNotifier.edges) edge.id: edge};
        final nodesById = {
          for (final node in nodesNotifier.nodes) node.id: node,
        };
        for (final edit in action.connectorEdits) {
          final edge = byId[edit.edgeId];
          if (edge == null) return 'Connector edit contains an unknown ID.';
          final sourceId = edit.sourceNodeId ?? edge.sourceNodeId;
          final targetId = edit.targetNodeId ?? edge.targetNodeId;
          if (sourceId != null && !nodesById.containsKey(sourceId) ||
              targetId != null && !nodesById.containsKey(targetId)) {
            return 'Connector endpoints must reference current canvas objects.';
          }
          if (sourceId != null && targetId != null && sourceId == targetId) {
            return 'A connector cannot connect an object to itself.';
          }
          if (sourceId != null && nodesById[sourceId]!.locked ||
              targetId != null && nodesById[targetId]!.locked) {
            return 'Locked canvas objects cannot be connected by the agent.';
          }
        }
        return null;
      case AICanvasActionType.deleteCanvasConnectors:
        if (action.connectorIds.isEmpty || action.connectorIds.length > 100) {
          return 'Delete between 1 and 100 canvas connectors per action.';
        }
        return action.connectorIds.any((id) => !existingEdgeIds.contains(id))
            ? 'Connector deletion contains an unknown ID.'
            : null;
      default:
        return null;
    }
  }

  Future<AICanvasActionPreview> preview(AICanvasAction action) async {
    final fingerprint = documentFingerprint;
    final validation = action.validateAgainstNodes(nodesNotifier.nodes);
    final edgeValidation = _validateAgainstCurrentEdges(action);
    if (validation != null || edgeValidation != null) {
      return AICanvasActionPreview(
        action: action,
        status: AICanvasActionStatus.rejected,
        message: validation ?? edgeValidation,
        documentFingerprint: fingerprint,
      );
    }
    if (_isReadOnly && action.isMutation) {
      return AICanvasActionPreview(
        action: action,
        status: AICanvasActionStatus.rejected,
        message: 'Canvas mutations are disabled in read-only mode.',
        documentFingerprint: fingerprint,
      );
    }

    try {
      switch (action.type) {
        case AICanvasActionType.summarizeNotes:
          return _previewSummarizeNotes(action, fingerprint);
        case AICanvasActionType.generateDiagram:
          return _previewGenerateDiagram(action, fingerprint);
        case AICanvasActionType.connectCanvasNodes:
          return _previewConnectCanvasNodes(action, fingerprint);
        case AICanvasActionType.createCanvasObjects:
          return _previewCreateCanvasObjects(action, fingerprint);
        case AICanvasActionType.moveCanvasObjects:
          return _previewMoveCanvasObjects(action, fingerprint);
        case AICanvasActionType.updateCanvasText:
          return _previewUpdateCanvasText(action, fingerprint);
        case AICanvasActionType.groupNodes:
          return _previewGroupNodes(action, fingerprint);
        case AICanvasActionType.deleteNodes:
        case AICanvasActionType.duplicateNodes:
        case AICanvasActionType.ungroupNodes:
        case AICanvasActionType.transformCanvasObjects:
        case AICanvasActionType.updateCanvasObjects:
        case AICanvasActionType.reorderCanvasLayers:
        case AICanvasActionType.updateCanvasConnectors:
        case AICanvasActionType.deleteCanvasConnectors:
          return _previewExtendedCanvasAction(action, fingerprint);
        case AICanvasActionType.tidyNodes:
          return _previewTidyNodes(action, fingerprint);
        case AICanvasActionType.suggestTitle:
          return _previewSuggestTitle(action, fingerprint);
        case AICanvasActionType.placeGeneratedOutput:
          return _previewGeneratedOutput(action, fingerprint);
      }
    } on AICanvasActionValidationException catch (error) {
      return AICanvasActionPreview(
        action: action,
        status: AICanvasActionStatus.rejected,
        message: error.message,
        documentFingerprint: fingerprint,
      );
    } catch (error) {
      return AICanvasActionPreview(
        action: action,
        status: AICanvasActionStatus.failed,
        message: 'Canvas action preview failed: $error',
        documentFingerprint: fingerprint,
      );
    }
  }

  Future<AICanvasActionResult> executePreview(
    AICanvasActionPreview preview, {
    bool confirmed = false,
    String? generatedOutputMode,
  }) async {
    if (!preview.isValid) {
      return _result(
        preview.action,
        AICanvasActionStatus.rejected,
        message: preview.message ?? 'Canvas action preview is invalid.',
      );
    }
    if (_isReadOnly && preview.action.isMutation) {
      return _result(
        preview.action,
        AICanvasActionStatus.rejected,
        message: 'Canvas mutations are disabled in read-only mode.',
      );
    }
    if (preview.requiresConfirmation && !confirmed) {
      return _result(
        preview.action,
        AICanvasActionStatus.confirmationRequired,
        message:
            'Explicit confirmation is required before changing the canvas.',
      );
    }
    if (preview.documentFingerprint != documentFingerprint) {
      return _result(
        preview.action,
        AICanvasActionStatus.rejected,
        message: 'Canvas changed since this preview. Retry the action.',
      );
    }
    return execute(
      preview.action,
      confirmed: confirmed,
      generatedOutputMode: generatedOutputMode,
    );
  }

  Future<AICanvasActionResult> _placeGeneratedOutput(
    AICanvasAction action, {
    String? generatedOutputMode,
  }) async {
    final job = action.generatedJob!;
    final mode = switch (generatedOutputMode) {
      'insert' => AIOutputMode.insert,
      'replace' => AIOutputMode.replace,
      _ => job.outputMode,
    };
    final sourceId = action.selectionIds.firstOrNull;

    if (mode == AIOutputMode.replace) {
      final source = sourceId == null
          ? null
          : nodesNotifier.nodes
                .where((node) => node.id == sourceId)
                .firstOrNull;
      if (source == null) {
        return _result(
          action,
          AICanvasActionStatus.rejected,
          message: 'Replace output requires an existing source node.',
        );
      }
      if (!_canReplaceGeneratedOutput(source, job)) {
        return _result(
          action,
          AICanvasActionStatus.rejected,
          message: 'This output cannot replace the selected node type.',
        );
      }
      final generated = await _generatedNode(
        job,
        position: Offset(source.x, source.y),
        variantOfNodeId: source.variantOfNodeId,
      );
      if (generated == null) {
        return _result(
          action,
          AICanvasActionStatus.rejected,
          message: 'This output cannot replace the selected node type.',
        );
      }
      final replacementPayload = switch ((source.payload, generated.payload)) {
        (ImagePayload sourcePayload, ImagePayload generatedPayload) =>
          generatedPayload.copyWith(assetId: sourcePayload.assetId),
        (VideoPayload sourcePayload, VideoPayload generatedPayload) =>
          generatedPayload.copyWith(assetId: sourcePayload.assetId),
        (Model3DPayload sourcePayload, Model3DPayload generatedPayload) =>
          generatedPayload.copyWith(assetId: sourcePayload.assetId),
        _ => generated.payload,
      };
      final replacement = source.copyWith(
        name: generated.name,
        payload: replacementPayload,
      );
      final prepared = await _prepareGeneratedNode(replacement);
      if (_isReadOnly) {
        return _result(
          action,
          AICanvasActionStatus.rejected,
          message: 'Canvas mutations are disabled in read-only mode.',
        );
      }
      await _publishPreparedGeneratedNode(
        originalNode: source,
        preparedNode: prepared,
      );
      return _result(
        action,
        AICanvasActionStatus.completed,
        text: 'Replaced the selected node with generated output.',
        createdNodes: [prepared],
        affectedNodeIds: [source.id],
      );
    }

    final node = await _generatedNode(
      job,
      position: action.outputPosition ?? const Offset(200, 200),
      variantOfNodeId: sourceId,
    );
    if (node == null) {
      return _result(
        action,
        AICanvasActionStatus.rejected,
        message: 'Generated output does not contain a usable artifact.',
      );
    }
    final prepared = await _prepareGeneratedNode(node);
    if (_isReadOnly) {
      return _result(
        action,
        AICanvasActionStatus.rejected,
        message: 'Canvas mutations are disabled in read-only mode.',
      );
    }
    await _publishPreparedGeneratedNode(
      originalNode: null,
      preparedNode: prepared,
    );
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Inserted generated output into the canvas.',
      createdNodes: [prepared],
      affectedNodeIds: [prepared.id],
    );
  }

  Future<CanvasNode?> _generatedNode(
    AIJob job, {
    required Offset position,
    String? variantOfNodeId,
  }) async {
    final service = aiService;
    if (service == null) return null;
    if (job.resultArtifact?.kind == AIArtifactKind.model3d) {
      return service.spawnModel3DNodeFromJob(
        job,
        projectId: projectId,
        position: position,
        variantOfNodeId: variantOfNodeId,
      );
    }
    if (job.category == AICreativeCategory.videoAI) {
      return service.spawnVideoNodeFromJob(
        job,
        position: position,
        variantOfNodeId: variantOfNodeId,
      );
    }
    if (job.resultArtifact?.kind == AIArtifactKind.image &&
        validImageArtifactReference(job.resultArtifact?.reference) != null) {
      return service.spawnImageNodeFromJob(
        job,
        position: position,
        variantOfNodeId: variantOfNodeId,
      );
    }
    return null;
  }

  Future<CanvasNode> _prepareGeneratedNode(CanvasNode node) =>
      prepareGeneratedNode?.call(node) ?? Future<CanvasNode>.value(node);

  Future<void> _publishPreparedGeneratedNode({
    CanvasNode? originalNode,
    required CanvasNode preparedNode,
  }) async {
    final publisher = publishPreparedGeneratedNode;
    if (publisher != null) {
      await publisher(originalNode: originalNode, preparedNode: preparedNode);
      return;
    }
    if (originalNode == null) {
      nodesNotifier.executeCommand(CreateNodesCommand(nodes: [preparedNode]));
    } else {
      nodesNotifier.updateNode(preparedNode);
    }
  }

  Future<AICanvasActionResult> _summarizeNotes(AICanvasAction action) async {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final notes = action.selectionIds.isEmpty
        ? nodesNotifier.nodes.where((node) => node.type == NodeType.stickyNote)
        : action.selectionIds.map((id) => byId[id]!);
    final noteTexts = notes
        .where((node) => node.payload is StickyNotePayload)
        .map((node) => (node.payload as StickyNotePayload).text.trim())
        .where((text) => text.isNotEmpty)
        .toList();
    final localSummary = noteTexts.isEmpty
        ? 'No sticky notes found on the selected nodes.'
        : noteTexts.join('\n');

    final processingJob = AIJob(
      id: const Uuid().v4(),
      projectId: projectId,
      capability: AICapability.summarizeNotes,
      prompt: _boundedPrompt(noteTexts),
      status: AIJobStatus.processing,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    final service = aiService;
    if (service == null || noteTexts.isEmpty) {
      final completedJob = processingJob.copyWith(
        status: AIJobStatus.completed,
        isSimulated: true,
        resultText: localSummary,
        updatedAt: DateTime.now(),
      );
      return _result(
        action,
        AICanvasActionStatus.completed,
        text: localSummary,
        job: completedJob,
      );
    }

    final completedJob = await service.executeJob(
      processingJob,
      notes.toList(growable: false),
    );
    if (completedJob.status == AIJobStatus.failed) {
      return _result(
        action,
        AICanvasActionStatus.failed,
        message: completedJob.errorMessage ?? 'Could not summarize the notes.',
        job: completedJob,
      );
    }

    // Simulation mode intentionally returns the useful local summary instead
    // of the generic simulation string; configured providers may return prose.
    final resultText = completedJob.isSimulated
        ? localSummary
        : (completedJob.resultText?.trim().isNotEmpty == true
              ? completedJob.resultText!.trim()
              : localSummary);
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: resultText,
      job: completedJob,
    );
  }

  AICanvasActionResult _generateDiagram(AICanvasAction action) {
    final diagram = action.diagram!;
    final (diagramNodes, diagramEdges) = AIService.buildGeneratedDiagram(
      diagram.title,
      diagram.origin,
    );
    final ids = diagramNodes.map((node) => node.id).toSet();
    if (diagramNodes.length != 3 ||
        diagramEdges.length != 2 ||
        diagramEdges.any(
          (edge) =>
              !ids.contains(edge.sourceNodeId) ||
              !ids.contains(edge.targetNodeId),
        )) {
      throw const AICanvasActionValidationException(
        'Generated diagram failed local edge validation.',
      );
    }

    nodesNotifier.executeCommand(
      CreateNodesCommand(nodes: diagramNodes, edges: diagramEdges),
    );
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Generated a connected three-node diagram.',
      createdNodes: diagramNodes,
      createdEdges: diagramEdges,
      affectedNodeIds: diagramNodes.map((node) => node.id).toList(),
    );
  }

  AICanvasActionResult _connectCanvasNodes(AICanvasAction action) {
    final edges = action.connectionSpecs
        .map((connection) => connection.toEdge())
        .toList(growable: false);
    nodesNotifier.executeCommand(CreateNodesCommand(edges: edges));
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Created ${edges.length} canvas connection(s).',
      createdEdges: edges,
      affectedNodeIds: action.connectionSpecs
          .expand(
            (connection) => [connection.sourceNodeId, connection.targetNodeId],
          )
          .toSet()
          .toList(growable: false),
    );
  }

  AICanvasActionResult _createCanvasObjects(AICanvasAction action) {
    final nodes = action.objectSpecs.map((spec) => spec.toNode()).toList();
    nodesNotifier.executeCommand(CreateNodesCommand(nodes: nodes));
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Created ${nodes.length} canvas object(s).',
      createdNodes: nodes,
      affectedNodeIds: nodes.map((node) => node.id).toList(),
    );
  }

  AICanvasActionResult _moveCanvasObjects(AICanvasAction action) {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final commands = <EditorCommand>[];
    for (final move in action.nodeMoves) {
      final node = byId[move.nodeId]!;
      final dx = move.position.dx - node.x;
      final dy = move.position.dy - node.y;
      if (dx == 0 && dy == 0) continue;
      commands.add(MoveNodeCommand(nodeIds: [node.id], dx: dx, dy: dy));
    }
    if (commands.length == 1) {
      nodesNotifier.executeCommand(commands.single);
    } else if (commands.length > 1) {
      nodesNotifier.executeCommand(
        CompositeEditorCommand(
          label: 'AI move canvas objects',
          commands: commands,
        ),
      );
    }
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Moved ${action.nodeMoves.length} canvas object(s).',
      affectedNodeIds: action.nodeMoves.map((move) => move.nodeId).toList(),
    );
  }

  AICanvasActionResult _updateCanvasText(AICanvasAction action) {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final beforeNodes = action.textEdits
        .map((edit) => byId[edit.nodeId]!)
        .toList(growable: false);
    final afterNodes = action.textEdits
        .map((edit) => _withCanvasObjectText(byId[edit.nodeId]!, edit.text))
        .toList(growable: false);
    nodesNotifier.executeCommand(
      ReplaceNodesCommand(
        label: 'AI edit canvas text',
        beforeNodes: beforeNodes,
        afterNodes: afterNodes,
      ),
    );
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Updated ${afterNodes.length} canvas object(s).',
      affectedNodeIds: afterNodes.map((node) => node.id).toList(),
    );
  }

  CanvasNode _withCanvasObjectText(CanvasNode node, String text) {
    final payload = switch (node.payload) {
      TextPayload payload => payload.copyWith(text: text),
      StickyNotePayload payload => payload.copyWith(text: text),
      ShapePayload payload => payload.copyWith(label: text),
      _ => node.payload,
    };
    return node.copyWith(name: text.split('\n').first, payload: payload);
  }

  AICanvasActionResult _groupNodes(AICanvasAction action) {
    final groupId = nodesNotifier.groupNodes(action.selectionIds);
    if (groupId == null) {
      return _result(
        action,
        AICanvasActionStatus.rejected,
        message: 'Select at least two nodes to group.',
      );
    }
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Grouped ${action.selectionIds.length} nodes.',
      affectedNodeIds: [...action.selectionIds, groupId],
    );
  }

  AICanvasActionResult _deleteNodes(AICanvasAction action) {
    final deleted = CanvasSelectionMath.safeDeleteIds(
      action.selectionIds,
      nodesNotifier.nodes,
    );
    if (deleted.isEmpty) {
      return _result(
        action,
        AICanvasActionStatus.rejected,
        message: 'No deletable canvas objects were found.',
      );
    }
    // Keep comments intact so undo restores the same canvas discussion too.
    nodesNotifier.deleteNodes(
      deleted.toList(growable: false),
      deleteComments: false,
    );
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Deleted ${deleted.length} canvas object(s).',
      affectedNodeIds: deleted.toList(growable: false),
    );
  }

  AICanvasActionResult _duplicateNodes(AICanvasAction action) {
    final nodes = nodesNotifier.nodes;
    final expandedIds = action.selectionIds.toSet();
    var changed = true;
    while (changed) {
      changed = false;
      for (final node in nodes) {
        if (node.parentId != null &&
            expandedIds.contains(node.parentId) &&
            expandedIds.add(node.id)) {
          changed = true;
        }
      }
    }
    final edgesBefore = edgesNotifier.edges.map((edge) => edge.id).toSet();
    final idMap = nodesNotifier.duplicateNodesWithMap(
      expandedIds.toList(growable: false),
    );
    final createdNodes = nodesNotifier.nodes
        .where((node) => idMap.containsValue(node.id))
        .toList(growable: false);
    final createdEdges = edgesNotifier.edges
        .where((edge) => !edgesBefore.contains(edge.id))
        .toList(growable: false);
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Duplicated ${createdNodes.length} canvas object(s).',
      createdNodes: createdNodes,
      createdEdges: createdEdges,
      affectedNodeIds: createdNodes.map((node) => node.id).toList(),
    );
  }

  AICanvasActionResult _ungroupNodes(AICanvasAction action) {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final commands = <EditorCommand>[];
    for (final groupId in action.selectionIds) {
      final group = byId[groupId]!;
      final children = nodesNotifier.nodes
          .where((node) => node.parentId == groupId)
          .toList(growable: false);
      commands.add(
        UngroupNodesCommand(
          groupNode: group,
          childrenWithParent: children,
          childrenWithoutParent: children
              .map((child) => child.copyWith(parentId: null))
              .toList(growable: false),
        ),
      );
    }
    if (commands.length == 1) {
      nodesNotifier.executeCommand(commands.single);
    } else {
      nodesNotifier.executeCommand(
        CompositeEditorCommand(
          label: 'AI ungroup canvas objects',
          commands: commands,
        ),
      );
    }
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Ungrouped ${commands.length} group(s).',
      affectedNodeIds: action.selectionIds,
    );
  }

  AICanvasActionResult _transformCanvasObjects(AICanvasAction action) {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final before = action.nodeTransforms
        .map((transform) => byId[transform.nodeId]!)
        .toList(growable: false);
    final after = [
      for (var index = 0; index < action.nodeTransforms.length; index++)
        before[index].copyWith(
          width: action.nodeTransforms[index].width ?? before[index].width,
          height: action.nodeTransforms[index].height ?? before[index].height,
          rotation:
              action.nodeTransforms[index].rotation ?? before[index].rotation,
        ),
    ];
    nodesNotifier.executeCommand(
      ReplaceNodesCommand(
        label: 'AI transform canvas objects',
        beforeNodes: before,
        afterNodes: after,
      ),
    );
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Transformed ${after.length} canvas object(s).',
      affectedNodeIds: after.map((node) => node.id).toList(),
    );
  }

  AICanvasActionResult _updateCanvasObjects(AICanvasAction action) {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final before = action.nodePropertiesEdits
        .map((edit) => byId[edit.nodeId]!)
        .toList(growable: false);
    final after = [
      for (var index = 0; index < action.nodePropertiesEdits.length; index++)
        _withCanvasProperties(before[index], action.nodePropertiesEdits[index]),
    ];
    nodesNotifier.executeCommand(
      ReplaceNodesCommand(
        label: 'AI update canvas objects',
        beforeNodes: before,
        afterNodes: after,
      ),
    );
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Updated ${after.length} canvas object(s).',
      affectedNodeIds: after.map((node) => node.id).toList(),
    );
  }

  CanvasNode _withCanvasProperties(
    CanvasNode node,
    AICanvasNodePropertiesEdit edit,
  ) {
    var payload = node.payload;
    if (payload is ShapePayload) {
      payload = payload.copyWith(
        fill: edit.fillColor == null ? null : Color(edit.fillColor!),
        stroke: edit.strokeColor == null ? null : Color(edit.strokeColor!),
        strokeWidth: edit.strokeWidth,
        labelColor: edit.textColor == null ? null : Color(edit.textColor!),
      );
    } else if (payload is TextPayload) {
      payload = payload.copyWith(
        color: edit.textColor == null ? null : Color(edit.textColor!),
        backgroundColor: edit.fillColor == null ? null : Color(edit.fillColor!),
        strokeColor: edit.strokeColor == null ? null : Color(edit.strokeColor!),
        strokeWidth: edit.strokeWidth,
      );
    } else if (payload is StickyNotePayload) {
      payload = payload.copyWith(
        backgroundColor: edit.fillColor == null ? null : Color(edit.fillColor!),
        textColor: edit.textColor == null ? null : Color(edit.textColor!),
      );
    } else if (payload is FramePayload && edit.fillColor != null) {
      payload = payload.copyWith(background: Color(edit.fillColor!));
    }
    return node.copyWith(
      name: edit.name ?? node.name,
      visible: edit.visible ?? node.visible,
      opacity: edit.opacity ?? node.opacity,
      layerColor: edit.layerColor ?? node.layerColor,
      payload: payload,
    );
  }

  AICanvasActionResult _reorderCanvasLayers(AICanvasAction action) {
    final selectedIds = action.selectionIds.toSet();
    final ordered = List<CanvasNode>.from(nodesNotifier.nodes)
      ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
    _applyLayerOperation(ordered, selectedIds, action.layerOperation!);
    final reordered = [
      for (var index = 0; index < ordered.length; index++)
        ordered[index].copyWith(zIndex: index),
    ];
    nodesNotifier.executeCommand(
      ReorderNodeCommand(
        previousOrder: nodesNotifier.nodes,
        newOrder: reordered,
      ),
    );
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Reordered ${action.selectionIds.length} canvas layer(s).',
      affectedNodeIds: action.selectionIds,
    );
  }

  AICanvasActionResult _updateCanvasConnectors(AICanvasAction action) {
    final byId = {for (final edge in edgesNotifier.edges) edge.id: edge};
    final commands = <EditorCommand>[];
    final updatedEdges = <CanvasEdge>[];
    for (final edit in action.connectorEdits) {
      final oldEdge = byId[edit.edgeId]!;
      final newEdge = _withConnectorEdit(oldEdge, edit);
      if (oldEdge.toJson().toString() == newEdge.toJson().toString()) continue;
      commands.add(UpdateEdgeCommand(oldEdge: oldEdge, newEdge: newEdge));
      updatedEdges.add(newEdge);
    }
    if (commands.length == 1) {
      nodesNotifier.executeCommand(commands.single);
    } else if (commands.length > 1) {
      nodesNotifier.executeCommand(
        CompositeEditorCommand(
          label: 'AI update canvas connectors',
          commands: commands,
        ),
      );
    }
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Updated ${updatedEdges.length} canvas connector(s).',
      createdEdges: updatedEdges,
    );
  }

  AICanvasActionResult _deleteCanvasConnectors(AICanvasAction action) {
    nodesNotifier.deleteEdges(action.connectorIds);
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: 'Deleted ${action.connectorIds.length} canvas connector(s).',
    );
  }

  AICanvasActionResult _tidyNodes(AICanvasAction action) {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final selected = action.selectionIds.map((id) => byId[id]!).toList();
    final layout = _layout(selected, action.layout!);
    final changed = layout.any((node) {
      final previous = byId[node.id]!;
      return previous.x != node.x || previous.y != node.y;
    });
    if (changed) {
      nodesNotifier.executeCommand(
        AlignNodesCommand(previousNodes: selected, alignedNodes: layout),
      );
    }
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: changed
          ? 'Tidied the selected nodes.'
          : 'Selection is already tidy.',
      affectedNodeIds: action.selectionIds,
    );
  }

  AICanvasActionResult _suggestTitle(AICanvasAction action) {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final selected = action.selectionIds.isEmpty
        ? nodesNotifier.nodes
        : action.selectionIds.map((id) => byId[id]!);
    final labels = selected
        .map(_nodeLabel)
        .map((label) => label.trim())
        .where((label) => label.isNotEmpty)
        .toSet()
        .take(3)
        .toList();
    final title = labels.isEmpty
        ? 'Untitled Canvas'
        : labels.length == 1
        ? labels.first
        : labels.join(' · ');
    return _result(
      action,
      AICanvasActionStatus.completed,
      text: title,
      suggestedTitle: title,
    );
  }

  List<CanvasNode> _layout(List<CanvasNode> selected, AICanvasLayoutSpec spec) {
    final strategy = spec.strategy == 'grid' ? 'smart_grid' : spec.strategy;
    final bounds = AlignEngine.getSelectionBounds(selected);
    switch (strategy) {
      case 'align_left':
        return AlignEngine.align(selected, AlignmentType.left);
      case 'align_top':
        return AlignEngine.align(selected, AlignmentType.top);
      case 'horizontal':
        final sorted = List<CanvasNode>.from(
          selected,
        )..sort((a, b) => a.x == b.x ? a.y.compareTo(b.y) : a.x.compareTo(b.x));
        final maxHeight = sorted.fold<double>(
          0,
          (max, node) => math.max(max, node.height),
        );
        var x = bounds.left;
        final arranged = <CanvasNode>[];
        for (final node in sorted) {
          arranged.add(
            node.copyWith(x: x, y: bounds.top + (maxHeight - node.height) / 2),
          );
          x += node.width + spec.gap;
        }
        return arranged;
      case 'vertical':
        final sorted = List<CanvasNode>.from(
          selected,
        )..sort((a, b) => a.y == b.y ? a.x.compareTo(b.x) : a.y.compareTo(b.y));
        final maxWidth = sorted.fold<double>(
          0,
          (max, node) => math.max(max, node.width),
        );
        var y = bounds.top;
        final arranged = <CanvasNode>[];
        for (final node in sorted) {
          arranged.add(
            node.copyWith(x: bounds.left + (maxWidth - node.width) / 2, y: y),
          );
          y += node.height + spec.gap;
        }
        return arranged;
      case 'smart_grid':
        final sorted = List<CanvasNode>.from(
          selected,
        )..sort((a, b) => a.y == b.y ? a.x.compareTo(b.x) : a.y.compareTo(b.y));
        final columns = math.max(1, math.sqrt(sorted.length).ceil());
        final maxWidth = sorted.fold<double>(
          0,
          (max, node) => math.max(max, node.width),
        );
        final maxHeight = sorted.fold<double>(
          0,
          (max, node) => math.max(max, node.height),
        );
        return [
          for (var index = 0; index < sorted.length; index++)
            sorted[index].copyWith(
              x: bounds.left + (index % columns) * (maxWidth + spec.gap),
              y: bounds.top + (index ~/ columns) * (maxHeight + spec.gap),
            ),
        ];
      default:
        throw AICanvasActionValidationException(
          'Unsupported canvas layout strategy: ${spec.strategy}.',
        );
    }
  }

  String _nodeLabel(CanvasNode node) {
    if (node.name?.trim().isNotEmpty == true) return node.name!.trim();
    if (node.payload is StickyNotePayload) {
      final text = (node.payload as StickyNotePayload).text.trim();
      if (text.isNotEmpty) return text.split('\n').first;
    }
    return node.type.name;
  }

  String _boundedPrompt(List<String> noteTexts) {
    final joined = noteTexts
        .map((text) => text.length > 1000 ? text.substring(0, 1000) : text)
        .join('\n');
    final prompt = 'Summarize the following selected sticky notes:\n$joined';
    return prompt.length > 10000 ? prompt.substring(0, 10000) : prompt;
  }

  AICanvasActionResult _result(
    AICanvasAction action,
    AICanvasActionStatus status, {
    String? message,
    String? text,
    String? suggestedTitle,
    AIJob? job,
    List<CanvasNode> createdNodes = const [],
    List<CanvasEdge> createdEdges = const [],
    List<String> affectedNodeIds = const [],
  }) => AICanvasActionResult(
    id: const Uuid().v4(),
    action: action,
    status: status,
    message: message,
    text: text,
    suggestedTitle: suggestedTitle,
    job: job,
    createdNodes: createdNodes,
    createdEdges: createdEdges,
    affectedNodeIds: affectedNodeIds,
  );

  AICanvasActionPreview _previewSummarizeNotes(
    AICanvasAction action,
    String fingerprint,
  ) {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final notes = action.selectionIds.isEmpty
        ? nodesNotifier.nodes.where((node) => node.type == NodeType.stickyNote)
        : action.selectionIds.map((id) => byId[id]!);
    final noteTexts = notes
        .where((node) => node.payload is StickyNotePayload)
        .map((node) => (node.payload as StickyNotePayload).text.trim())
        .where((text) => text.isNotEmpty)
        .toList();
    final text = noteTexts.isEmpty
        ? 'No sticky notes found on the selected nodes.'
        : noteTexts.join('\n');
    return AICanvasActionPreview(
      action: action,
      status: AICanvasActionStatus.confirmationRequired,
      text: text,
      affectedNodeIds: notes.map((node) => node.id).toList(),
      documentFingerprint: fingerprint,
    );
  }

  AICanvasActionPreview _previewGenerateDiagram(
    AICanvasAction action,
    String fingerprint,
  ) {
    final diagram = action.diagram!;
    final (nodes, edges) = AIService.buildGeneratedDiagram(
      diagram.title,
      diagram.origin,
    );
    return AICanvasActionPreview(
      action: action,
      status: AICanvasActionStatus.confirmationRequired,
      text: 'Insert a connected three-node diagram.',
      plannedNodes: nodes,
      plannedEdges: edges,
      affectedNodeIds: nodes.map((node) => node.id).toList(),
      documentFingerprint: fingerprint,
    );
  }

  AICanvasActionPreview _previewConnectCanvasNodes(
    AICanvasAction action,
    String fingerprint,
  ) {
    final edges = action.connectionSpecs
        .map((connection) => connection.toEdge())
        .toList(growable: false);
    return AICanvasActionPreview(
      action: action,
      status: AICanvasActionStatus.confirmationRequired,
      text: 'Connect ${edges.length} pair(s) of canvas objects.',
      plannedEdges: edges,
      affectedNodeIds: action.connectionSpecs
          .expand(
            (connection) => [connection.sourceNodeId, connection.targetNodeId],
          )
          .toSet()
          .toList(growable: false),
      documentFingerprint: fingerprint,
    );
  }

  AICanvasActionPreview _previewCreateCanvasObjects(
    AICanvasAction action,
    String fingerprint,
  ) {
    final plannedNodes = action.objectSpecs
        .map((spec) => spec.toNode())
        .toList(growable: false);
    return AICanvasActionPreview(
      action: action,
      status: AICanvasActionStatus.confirmationRequired,
      text: 'Create ${plannedNodes.length} canvas object(s).',
      plannedNodes: plannedNodes,
      affectedNodeIds: plannedNodes.map((node) => node.id).toList(),
      documentFingerprint: fingerprint,
    );
  }

  AICanvasActionPreview _previewMoveCanvasObjects(
    AICanvasAction action,
    String fingerprint,
  ) {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final originals = action.nodeMoves
        .map((move) => byId[move.nodeId]!)
        .toList(growable: false);
    final plannedNodes = action.nodeMoves
        .map(
          (move) => byId[move.nodeId]!.copyWith(
            x: move.position.dx,
            y: move.position.dy,
          ),
        )
        .toList(growable: false);
    return AICanvasActionPreview(
      action: action,
      status: AICanvasActionStatus.confirmationRequired,
      text: 'Move ${plannedNodes.length} canvas object(s).',
      plannedNodes: plannedNodes,
      affectedNodeIds: originals.map((node) => node.id).toList(),
      documentFingerprint: fingerprint,
    );
  }

  AICanvasActionPreview _previewUpdateCanvasText(
    AICanvasAction action,
    String fingerprint,
  ) {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final plannedNodes = action.textEdits
        .map((edit) => _withCanvasObjectText(byId[edit.nodeId]!, edit.text))
        .toList(growable: false);
    return AICanvasActionPreview(
      action: action,
      status: AICanvasActionStatus.confirmationRequired,
      text: 'Update ${plannedNodes.length} canvas object(s).',
      plannedNodes: plannedNodes,
      affectedNodeIds: plannedNodes.map((node) => node.id).toList(),
      documentFingerprint: fingerprint,
    );
  }

  AICanvasActionPreview _previewGroupNodes(
    AICanvasAction action,
    String fingerprint,
  ) {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final selected = action.selectionIds.map((id) => byId[id]!).toList();
    final bounds = AlignEngine.getSelectionBounds(selected);
    final groupId = const Uuid().v4();
    final groupNode = CanvasNode(
      id: groupId,
      type: NodeType.group,
      x: bounds.left,
      y: bounds.top,
      width: bounds.width,
      height: bounds.height,
      payload: GroupPayload(
        name: 'Group ${groupId.substring(0, 4)}',
        childNodeIds: selected.map((node) => node.id).toList(),
      ),
    );
    final updatedChildren = selected
        .map((node) => node.copyWith(parentId: groupId))
        .toList();
    return AICanvasActionPreview(
      action: action,
      status: AICanvasActionStatus.confirmationRequired,
      text: 'Group ${selected.length} selected nodes.',
      plannedNodes: [...updatedChildren, groupNode],
      affectedNodeIds: [...action.selectionIds, groupId],
      documentFingerprint: fingerprint,
    );
  }

  AICanvasActionPreview _previewExtendedCanvasAction(
    AICanvasAction action,
    String fingerprint,
  ) {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final affected = <String>{
      ...action.selectionIds,
      ...action.nodeTransforms.map((item) => item.nodeId),
      ...action.nodePropertiesEdits.map((item) => item.nodeId),
      ...action.connectorEdits.map((item) => item.edgeId),
      ...action.connectorIds,
    };
    final plannedNodes = <CanvasNode>[];
    final plannedEdges = <CanvasEdge>[];
    String text;
    switch (action.type) {
      case AICanvasActionType.deleteNodes:
        final ids = CanvasSelectionMath.safeDeleteIds(
          action.selectionIds,
          nodesNotifier.nodes,
        );
        text = 'Delete ${ids.length} canvas object(s) and attached connectors.';
        affected.addAll(ids);
      case AICanvasActionType.duplicateNodes:
        final ids = action.selectionIds.toSet();
        var changed = true;
        while (changed) {
          changed = false;
          for (final node in nodesNotifier.nodes) {
            if (node.parentId != null && ids.contains(node.parentId)) {
              changed = ids.add(node.id) || changed;
            }
          }
        }
        text =
            'Duplicate ${ids.length} canvas object(s) with internal connectors.';
      case AICanvasActionType.ungroupNodes:
        final groups = action.selectionIds.toSet();
        plannedNodes.addAll(
          nodesNotifier.nodes
              .where(
                (node) =>
                    node.parentId != null && groups.contains(node.parentId),
              )
              .map((node) => node.copyWith(parentId: null)),
        );
        text = 'Ungroup ${groups.length} group(s).';
      case AICanvasActionType.transformCanvasObjects:
        for (final transform in action.nodeTransforms) {
          final node = byId[transform.nodeId]!;
          plannedNodes.add(
            node.copyWith(
              width: transform.width ?? node.width,
              height: transform.height ?? node.height,
              rotation: transform.rotation ?? node.rotation,
            ),
          );
        }
        text = 'Resize or rotate ${plannedNodes.length} canvas object(s).';
      case AICanvasActionType.updateCanvasObjects:
        for (final edit in action.nodePropertiesEdits) {
          plannedNodes.add(_withCanvasProperties(byId[edit.nodeId]!, edit));
        }
        text =
            'Rename or update the style and visibility of ${plannedNodes.length} canvas object(s).';
      case AICanvasActionType.reorderCanvasLayers:
        final selectedIds = action.selectionIds.toSet();
        final ordered = List<CanvasNode>.from(nodesNotifier.nodes)
          ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
        _applyLayerOperation(ordered, selectedIds, action.layerOperation!);
        for (var index = 0; index < ordered.length; index++) {
          if (selectedIds.contains(ordered[index].id)) {
            plannedNodes.add(ordered[index].copyWith(zIndex: index));
          }
        }
        text =
            'Move ${selectedIds.length} canvas layer(s) ${action.layerOperation}.';
      case AICanvasActionType.updateCanvasConnectors:
        final edgesById = {
          for (final edge in edgesNotifier.edges) edge.id: edge,
        };
        for (final edit in action.connectorEdits) {
          final edge = edgesById[edit.edgeId]!;
          plannedEdges.add(_withConnectorEdit(edge, edit));
        }
        text = 'Update ${plannedEdges.length} canvas connector(s).';
      case AICanvasActionType.deleteCanvasConnectors:
        text = 'Delete ${action.connectorIds.length} canvas connector(s).';
      default:
        throw StateError('Unexpected extended canvas action: ${action.type}.');
    }
    return AICanvasActionPreview(
      action: action,
      status: AICanvasActionStatus.confirmationRequired,
      text: text,
      plannedNodes: plannedNodes,
      plannedEdges: plannedEdges,
      affectedNodeIds: affected.toList(growable: false),
      documentFingerprint: fingerprint,
    );
  }

  void _applyLayerOperation(
    List<CanvasNode> ordered,
    Set<String> selectedIds,
    String operation,
  ) {
    switch (operation) {
      case 'front':
        final selected = ordered
            .where((node) => selectedIds.contains(node.id))
            .toList(growable: false);
        ordered
          ..removeWhere((node) => selectedIds.contains(node.id))
          ..addAll(selected);
      case 'back':
        final selected = ordered
            .where((node) => selectedIds.contains(node.id))
            .toList(growable: false);
        ordered
          ..removeWhere((node) => selectedIds.contains(node.id))
          ..insertAll(0, selected);
      case 'forward':
        for (var index = ordered.length - 2; index >= 0; index--) {
          if (selectedIds.contains(ordered[index].id) &&
              !selectedIds.contains(ordered[index + 1].id)) {
            final item = ordered.removeAt(index);
            ordered.insert(index + 1, item);
          }
        }
      case 'backward':
        for (var index = 1; index < ordered.length; index++) {
          if (selectedIds.contains(ordered[index].id) &&
              !selectedIds.contains(ordered[index - 1].id)) {
            final item = ordered.removeAt(index);
            ordered.insert(index - 1, item);
          }
        }
    }
  }

  CanvasEdge _withConnectorEdit(CanvasEdge edge, AICanvasConnectorEdit edit) =>
      edge.copyWith(
        sourceNodeId: edit.sourceNodeId ?? edge.sourceNodeId,
        targetNodeId: edit.targetNodeId ?? edge.targetNodeId,
        label: edit.label ?? edge.label,
        strokeColor: edit.strokeColor == null ? null : Color(edit.strokeColor!),
        strokeWidth: edit.strokeWidth,
        routing: edit.routing == null
            ? null
            : ConnectorRouting.values.byName(edit.routing!),
        strokeStyle: edit.strokeStyle == null
            ? null
            : StrokeStyle.values.byName(edit.strokeStyle!),
        startMarker: edit.startMarker == null
            ? null
            : LineMarker.values.byName(edit.startMarker!),
        endMarker: edit.endMarker == null
            ? null
            : LineMarker.values.byName(edit.endMarker!),
        isAnimated: edit.isAnimated,
      );

  AICanvasActionPreview _previewTidyNodes(
    AICanvasAction action,
    String fingerprint,
  ) {
    final byId = {for (final node in nodesNotifier.nodes) node.id: node};
    final selected = action.selectionIds.map((id) => byId[id]!).toList();
    final layout = _layout(selected, action.layout!);
    return AICanvasActionPreview(
      action: action,
      status: AICanvasActionStatus.confirmationRequired,
      text: 'Tidy ${selected.length} selected nodes.',
      plannedNodes: layout,
      affectedNodeIds: action.selectionIds,
      documentFingerprint: fingerprint,
    );
  }

  AICanvasActionPreview _previewSuggestTitle(
    AICanvasAction action,
    String fingerprint,
  ) {
    final result = _suggestTitle(action);
    return AICanvasActionPreview(
      action: action,
      status: AICanvasActionStatus.confirmationRequired,
      text: result.text,
      suggestedTitle: result.suggestedTitle,
      affectedNodeIds: action.selectionIds,
      documentFingerprint: fingerprint,
    );
  }

  AICanvasActionPreview _previewGeneratedOutput(
    AICanvasAction action,
    String fingerprint,
  ) {
    final job = action.generatedJob!;
    final sourceId = action.selectionIds.firstOrNull;
    final source = sourceId == null
        ? null
        : nodesNotifier.nodes.where((node) => node.id == sourceId).firstOrNull;
    if (job.outputMode == AIOutputMode.replace && source == null) {
      return AICanvasActionPreview(
        action: action,
        status: AICanvasActionStatus.rejected,
        message: 'Replace output requires an existing source node.',
        documentFingerprint: fingerprint,
      );
    }
    if (source != null &&
        job.outputMode == AIOutputMode.replace &&
        !_canReplaceGeneratedOutput(source, job)) {
      return AICanvasActionPreview(
        action: action,
        status: AICanvasActionStatus.rejected,
        message: 'This output cannot replace the selected node type.',
        documentFingerprint: fingerprint,
      );
    }

    final position = source == null
        ? action.outputPosition ?? const Offset(200, 200)
        : Offset(source.x, source.y);
    final planned = _previewGeneratedNode(
      job,
      position: position,
      variantOfNodeId: source?.variantOfNodeId,
    );
    if (planned == null) {
      return AICanvasActionPreview(
        action: action,
        status: AICanvasActionStatus.rejected,
        message: 'This output cannot replace the selected node type.',
        documentFingerprint: fingerprint,
      );
    }

    final replacement = source == null
        ? planned
        : source.copyWith(name: planned.name, payload: planned.payload);
    final isReplace = job.outputMode == AIOutputMode.replace;
    return AICanvasActionPreview(
      action: action,
      status: AICanvasActionStatus.confirmationRequired,
      text: isReplace
          ? 'Replace the selected node with generated output.'
          : 'Insert generated output into the canvas.',
      plannedNodes: [replacement],
      affectedNodeIds: [replacement.id],
      documentFingerprint: fingerprint,
    );
  }

  CanvasNode? _previewGeneratedNode(
    AIJob job, {
    required Offset position,
    String? variantOfNodeId,
  }) {
    final artifact = job.resultArtifact;
    if (artifact?.kind == AIArtifactKind.model3d) {
      final reference = validModel3DArtifactReference(artifact?.reference);
      if (reference == null) return null;
      return CanvasNode(
        id: const Uuid().v4(),
        type: NodeType.model3d,
        x: position.dx,
        y: position.dy,
        width: 320,
        height: 240,
        name:
            'AI 3D: ${job.prompt.isNotEmpty ? job.prompt : 'Generated Model'}',
        variantOfNodeId: variantOfNodeId,
        payload: Model3DPayload(
          fileName: artifact?.fileName?.trim().isNotEmpty == true
              ? artifact!.fileName!.trim()
              : 'generated-model.glb',
          fileSizeText: _formatArtifactSize(artifact?.byteLength),
          modelUrl: null,
          artifactReference: reference,
        ),
      );
    }
    if (job.category == AICreativeCategory.videoAI) {
      final reference = validVideoArtifactReference(
        job.resultArtifact?.kind == AIArtifactKind.video
            ? job.resultArtifact?.reference
            : job.resultVideoReference,
      );
      if (reference == null) return null;
      return CanvasNode(
        id: const Uuid().v4(),
        type: NodeType.videoCard,
        x: position.dx,
        y: position.dy,
        width: 540,
        height: 320,
        name:
            'AI Video: ${job.prompt.isNotEmpty ? job.prompt : job.capability.name}',
        variantOfNodeId: variantOfNodeId,
        payload: VideoPayload(
          title: job.prompt.isNotEmpty ? job.prompt : 'AI Generated Video',
          videoPath: null,
          videoUrl: null,
          videoArtifactReference: reference,
          isPlaying: false,
        ),
      );
    }
    final reference = validImageArtifactReference(
      job.resultArtifact?.kind == AIArtifactKind.image
          ? job.resultArtifact?.reference
          : null,
    );
    if (reference == null) return null;
    return CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.image,
      x: position.dx,
      y: position.dy,
      width: 480,
      height: 360,
      name: 'AI: ${job.prompt.isNotEmpty ? job.prompt : job.capability.name}',
      variantOfNodeId: variantOfNodeId,
      payload: ImagePayload(imageArtifactReference: reference),
    );
  }

  String _fingerprint(List<CanvasNode> nodes, List<CanvasEdge> edges) {
    final nodeFingerprint = nodes
        .map(
          (node) =>
              '${node.id}|${node.type.name}|${node.x}|${node.y}|${node.width}|${node.height}|${node.parentId}|${node.zIndex}|${node.locked}',
        )
        .join('||');
    final edgeFingerprint = jsonEncode(
      edges.map((edge) => edge.toJson()).toList(growable: false),
    );
    return '$nodeFingerprint##$edgeFingerprint';
  }
}

class AICanvasActionState {
  final bool isExecuting;
  final AICanvasActionResult? lastResult;
  final List<AICanvasActionResult> history;

  const AICanvasActionState({
    this.isExecuting = false,
    this.lastResult,
    this.history = const [],
  });

  AICanvasActionState copyWith({
    bool? isExecuting,
    AICanvasActionResult? lastResult,
    List<AICanvasActionResult>? history,
  }) => AICanvasActionState(
    isExecuting: isExecuting ?? this.isExecuting,
    lastResult: lastResult ?? this.lastResult,
    history: history ?? this.history,
  );
}

/// Riverpod entry point used by UI integrations. UI code submits typed actions
/// here instead of mutating document providers directly.
class AICanvasActionsNotifier extends StateNotifier<AICanvasActionState> {
  final Ref _ref;

  AICanvasActionsNotifier(this._ref) : super(const AICanvasActionState());

  Future<AICanvasActionResult> execute(
    AICanvasAction action, {
    String projectId = 'local-canvas',
    bool confirmed = false,
    bool readOnly = false,
  }) async {
    state = state.copyWith(isExecuting: true);
    final executor = AICanvasActionExecutor(
      nodesNotifier: _ref.read(documentNodesProvider.notifier),
      edgesNotifier: _ref.read(documentEdgesProvider.notifier),
      aiService: _ref.read(aiServiceProvider),
      projectId: projectId,
      readOnly: readOnly,
      // Per-instance inspect gate (security review, round 7):
      // this notifier's Ref; executor fails closed on throw.
      stackiInspectBlocksMutation: () =>
          _ref.read(workspaceStudioModeProvider) ==
              WorkspaceStudioMode.atelier &&
          !_ref.read(stackiInteractModeProvider),
    );
    final result = await executor.execute(action, confirmed: confirmed);
    final history = [result, ...state.history];
    state = state.copyWith(
      isExecuting: false,
      lastResult: result,
      history: history.length > 20 ? history.sublist(0, 20) : history,
    );
    return result;
  }

  Future<AICanvasActionResult> executeAssistantAction(
    AIAssistantAction proposal, {
    String projectId = 'local-canvas',
    bool confirmed = false,
    bool readOnly = false,
  }) async {
    try {
      final action = AICanvasAction.fromAssistant(proposal);
      return await execute(
        action,
        projectId: projectId,
        confirmed: confirmed,
        readOnly: readOnly,
      );
    } on AICanvasActionValidationException catch (error) {
      final action = AICanvasAction.suggestTitle(
        description: proposal.description,
      );
      final result = AICanvasActionResult(
        id: const Uuid().v4(),
        action: action,
        status: AICanvasActionStatus.rejected,
        message: error.message,
      );
      state = state.copyWith(
        lastResult: result,
        history: [result, ...state.history].take(20).toList(),
      );
      return result;
    }
  }
}

final aiCanvasActionsProvider =
    StateNotifierProvider<AICanvasActionsNotifier, AICanvasActionState>((ref) {
      return AICanvasActionsNotifier(ref);
    });

String _canonicalStrategy(String? raw) {
  final strategy = raw?.trim().isEmpty == true ? null : raw?.trim();
  switch (strategy) {
    case null:
      return 'smart_grid';
    case 'smart-grid':
    case 'smartGrid':
      return 'smart_grid';
    case 'alignLeft':
      return 'align_left';
    case 'alignTop':
      return 'align_top';
    case 'smart_grid':
    case 'grid':
    case 'horizontal':
    case 'vertical':
    case 'align_left':
    case 'align_top':
      return strategy;
    default:
      throw AICanvasActionValidationException(
        'Unsupported canvas layout strategy: $strategy.',
      );
  }
}

List<String> _selectionIds(Map<String, dynamic> payload) {
  final raw = payload['selectionIds'] ?? payload['nodeIds'];
  if (raw == null) return const [];
  if (raw is! List) {
    throw const AICanvasActionValidationException(
      'Selection IDs must be an array of strings.',
    );
  }
  return _normalizeIds(raw);
}

List<String> _stringList(Object? raw, String field) {
  if (raw is! List || raw.length > 100 || raw.any((item) => item is! String)) {
    throw AICanvasActionValidationException(
      '$field must be an array of at most 100 strings.',
    );
  }
  return _normalizeIds(raw);
}

List<String> _normalizeIds(Iterable<dynamic> ids) {
  final result = <String>[];
  final seen = <String>{};
  for (final raw in ids) {
    if (raw is! String) {
      throw const AICanvasActionValidationException(
        'Selection IDs must be strings.',
      );
    }
    final id = raw.trim();
    if (id.isEmpty || id.length > 200) {
      throw const AICanvasActionValidationException(
        'Selection IDs must be non-empty and at most 200 characters.',
      );
    }
    if (!seen.add(id)) {
      throw const AICanvasActionValidationException(
        'Selection IDs must not contain duplicates.',
      );
    }
    result.add(id);
    if (result.length > 100) {
      throw const AICanvasActionValidationException(
        'An AI canvas action may target at most 100 nodes.',
      );
    }
  }
  return List.unmodifiable(result);
}

void _ensureKeys(Map<String, dynamic> payload, Set<String> allowed) {
  final unknown = payload.keys.where((key) => !allowed.contains(key)).toList();
  if (unknown.isNotEmpty) {
    throw AICanvasActionValidationException(
      'Canvas action payload contains unsupported fields: ${unknown.join(', ')}.',
    );
  }
}

Offset _offset(Map<String, dynamic> payload) {
  final rawOrigin = payload['origin'];
  if (rawOrigin != null && rawOrigin is! Map) {
    throw const AICanvasActionValidationException(
      'Diagram origin must be an object.',
    );
  }
  final origin = rawOrigin == null
      ? const <String, dynamic>{}
      : Map<String, dynamic>.from(rawOrigin as Map);
  final rawX = payload['x'] ?? origin['x'] ?? 0;
  final rawY = payload['y'] ?? origin['y'] ?? 0;
  if (rawX is! num || rawY is! num) {
    throw const AICanvasActionValidationException(
      'Diagram origin coordinates must be numeric.',
    );
  }
  final result = Offset(rawX.toDouble(), rawY.toDouble());
  _validateOffset(result, field: 'origin');
  return result;
}

void _validateTitle(String value) {
  final title = value.trim();
  if (title.isEmpty || title.length > 120) {
    throw const AICanvasActionValidationException(
      'Canvas action title must be between 1 and 120 characters.',
    );
  }
}

void _validateOffset(Offset value, {required String field}) {
  if (!value.dx.isFinite ||
      !value.dy.isFinite ||
      value.dx.abs() > 1000000 ||
      value.dy.abs() > 1000000) {
    throw AICanvasActionValidationException(
      'Canvas action $field coordinates are out of range.',
    );
  }
}

bool _hasGeneratedOutput(AIJob job) {
  final artifact = job.resultArtifact;
  if (artifact?.kind == AIArtifactKind.model3d) {
    return validModel3DArtifactReference(artifact?.reference) != null;
  }
  if (job.category == AICreativeCategory.videoAI) {
    return validVideoArtifactReference(
          artifact?.kind == AIArtifactKind.video
              ? artifact?.reference
              : job.resultVideoReference,
        ) !=
        null;
  }
  return job.resultArtifact?.kind == AIArtifactKind.image &&
      validImageArtifactReference(job.resultArtifact?.reference) != null;
}

bool _canReplaceGeneratedOutput(CanvasNode source, AIJob job) {
  if (job.resultArtifact?.kind == AIArtifactKind.model3d) {
    return source.type == NodeType.model3d;
  }
  if (job.category == AICreativeCategory.videoAI) {
    return source.type == NodeType.videoCard;
  }
  return source.type == NodeType.image;
}

Offset _outputPosition(Map<String, dynamic> payload) {
  final rawPosition = payload['position'];
  if (rawPosition != null && rawPosition is! Map) {
    throw const AICanvasActionValidationException(
      'Generated output position must be an object.',
    );
  }
  final position = rawPosition == null
      ? const <String, dynamic>{}
      : Map<String, dynamic>.from(rawPosition as Map);
  final rawX = payload['x'] ?? position['x'] ?? 200;
  final rawY = payload['y'] ?? position['y'] ?? 200;
  if (rawX is! num || rawY is! num) {
    throw const AICanvasActionValidationException(
      'Generated output position coordinates must be numeric.',
    );
  }
  final result = Offset(rawX.toDouble(), rawY.toDouble());
  _validateOffset(result, field: 'position');
  return result;
}

String _formatArtifactSize(int? byteLength) {
  if (byteLength == null || byteLength < 1) return '0 B';
  if (byteLength < 1024) return '$byteLength B';
  if (byteLength < 1024 * 1024) {
    return '${(byteLength / 1024).toStringAsFixed(1)} KB';
  }
  if (byteLength < 1024 * 1024 * 1024) {
    return '${(byteLength / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(byteLength / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}
