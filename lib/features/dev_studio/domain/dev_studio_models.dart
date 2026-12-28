import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Measurement display unit used throughout Dev Studio inspection and codegen.
enum DevMeasurementUnit {
  px('px', 'Pixels'),
  rem('rem', 'Root em'),
  dp('dp', 'Density-independent px'),
  pt('pt', 'Apple points'),
  percent('%', 'Relative percent');

  final String symbol;
  final String label;

  const DevMeasurementUnit(this.symbol, this.label);

  /// Formats a logical pixel value [valuePx] in this unit.
  String format(
    double valuePx, {
    double remBase = 16.0,
    double scale = 1.0,
    double? parentExtent,
  }) {
    final safeBase = remBase > 0 ? remBase : 16.0;
    final scaled = valuePx * scale;
    return switch (this) {
      DevMeasurementUnit.px => '${_trimNum(scaled)}px',
      DevMeasurementUnit.rem =>
        '${_trimNum(scaled / safeBase, decimals: 3)}rem',
      DevMeasurementUnit.dp => '${_trimNum(scaled)}dp',
      DevMeasurementUnit.pt => '${_trimNum(scaled)}pt',
      DevMeasurementUnit.percent =>
        parentExtent != null && parentExtent > 0
            ? '${_trimNum((valuePx / parentExtent) * 100, decimals: 1)}%'
            : '${_trimNum(scaled)}px',
    };
  }

  /// Formats a font size using platform-appropriate text unit (`sp` for Android/dp).
  String formatFont(
    double fontSizePx, {
    double remBase = 16.0,
    double scale = 1.0,
  }) {
    final safeBase = remBase > 0 ? remBase : 16.0;
    final scaled = fontSizePx * scale;
    return switch (this) {
      DevMeasurementUnit.px => '${_trimNum(scaled)}px',
      DevMeasurementUnit.rem =>
        '${_trimNum(scaled / safeBase, decimals: 3)}rem',
      DevMeasurementUnit.dp => '${_trimNum(scaled)}sp',
      DevMeasurementUnit.pt => '${_trimNum(scaled)}pt',
      DevMeasurementUnit.percent => '${_trimNum((scaled / safeBase) * 100)}%',
    };
  }

  static String _trimNum(double value, {int decimals = 1}) {
    if (!value.isFinite) return '0';
    final rounded =
        (value * math.pow(10, decimals)).roundToDouble() /
        math.pow(10, decimals);
    if ((rounded - rounded.roundToDouble()).abs() < 0.0005) {
      return '${rounded.round()}';
    }
    var text = rounded.toStringAsFixed(decimals);
    while (text.contains('.') && (text.endsWith('0') || text.endsWith('.'))) {
      text = text.substring(0, text.length - 1);
    }
    return text;
  }
}

/// Dev handoff lifecycle status for frames, components, and sections.
enum DevReadyStatus {
  none('Not Set', 'No handoff status assigned'),
  draft('Draft', 'Work in progress'),
  readyForDev('Ready for Dev', 'Approved for engineering implementation'),
  inProgress('In Progress', 'Actively being implemented'),
  inReview('In Review', 'Code review or design QA'),
  shipped('Shipped', 'Implemented and verified'),
  changedSinceHandoff('Changed', 'Design changed after Ready for Dev snapshot');

  final String label;
  final String description;

  const DevReadyStatus(this.label, this.description);

  bool get isDevQueueVisible =>
      this == DevReadyStatus.readyForDev ||
      this == DevReadyStatus.inProgress ||
      this == DevReadyStatus.inReview ||
      this == DevReadyStatus.changedSinceHandoff;

  static DevReadyStatus fromName(Object? raw) {
    if (raw is String) {
      for (final value in values) {
        if (value.name == raw) return value;
      }
    }
    return DevReadyStatus.none;
  }
}

/// Category for developer spec annotations pinned to canvas nodes.
enum DevAnnotationCategory {
  behavior('Behavior'),
  api('API'),
  a11y('A11y'),
  analytics('Analytics'),
  edgeCase('Edge Case');

  final String label;

  const DevAnnotationCategory(this.label);

  static DevAnnotationCategory fromName(Object? raw) {
    if (raw is String) {
      for (final value in values) {
        if (value.name == raw) return value;
      }
    }
    return DevAnnotationCategory.behavior;
  }
}

/// Persistent engineering note pinned to a specific canvas node.
@immutable
class DevSpecAnnotation {
  final String id;
  final String nodeId;
  final DevAnnotationCategory category;
  final String title;
  final String body;
  final bool resolved;
  final String createdAtIso;

  const DevSpecAnnotation({
    required this.id,
    required this.nodeId,
    this.category = DevAnnotationCategory.behavior,
    required this.title,
    this.body = '',
    this.resolved = false,
    required this.createdAtIso,
  });

  DevSpecAnnotation copyWith({
    String? id,
    String? nodeId,
    DevAnnotationCategory? category,
    String? title,
    String? body,
    bool? resolved,
    String? createdAtIso,
  }) => DevSpecAnnotation(
    id: id ?? this.id,
    nodeId: nodeId ?? this.nodeId,
    category: category ?? this.category,
    title: title ?? this.title,
    body: body ?? this.body,
    resolved: resolved ?? this.resolved,
    createdAtIso: createdAtIso ?? this.createdAtIso,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nodeId': nodeId,
    'category': category.name,
    'title': title,
    'body': body,
    'resolved': resolved,
    'createdAtIso': createdAtIso,
  };

  factory DevSpecAnnotation.fromJson(Map<String, dynamic> json) =>
      DevSpecAnnotation(
        id: json['id']?.toString() ?? '',
        nodeId: json['nodeId']?.toString() ?? '',
        category: DevAnnotationCategory.fromName(json['category']),
        title: json['title']?.toString() ?? '',
        body: json['body']?.toString() ?? '',
        resolved: json['resolved'] as bool? ?? false,
        createdAtIso:
            json['createdAtIso']?.toString() ??
            DateTime.fromMillisecondsSinceEpoch(
              0,
              isUtc: true,
            ).toIso8601String(),
      );
}

/// Maps a canvas node or component to a real production codebase component
/// (Code Connect). Uses durable-safe keys without `url`/`path`/`token` suffixes.
@immutable
class DevCodeConnectMapping {
  final String nodeOrComponentKey;
  final String componentName;
  final String packageImport;
  final Map<String, String> propBindings;
  final String snippetTemplate;
  final String docsReference;

  const DevCodeConnectMapping({
    required this.nodeOrComponentKey,
    required this.componentName,
    required this.packageImport,
    this.propBindings = const {},
    this.snippetTemplate = '',
    this.docsReference = '',
  });

  DevCodeConnectMapping copyWith({
    String? nodeOrComponentKey,
    String? componentName,
    String? packageImport,
    Map<String, String>? propBindings,
    String? snippetTemplate,
    String? docsReference,
  }) => DevCodeConnectMapping(
    nodeOrComponentKey: nodeOrComponentKey ?? this.nodeOrComponentKey,
    componentName: componentName ?? this.componentName,
    packageImport: packageImport ?? this.packageImport,
    propBindings: propBindings ?? this.propBindings,
    snippetTemplate: snippetTemplate ?? this.snippetTemplate,
    docsReference: docsReference ?? this.docsReference,
  );

  Map<String, dynamic> toJson() => {
    'key': nodeOrComponentKey,
    'componentName': componentName,
    'packageImport': packageImport,
    'propBindings': propBindings,
    if (snippetTemplate.isNotEmpty) 'snippetTemplate': snippetTemplate,
    if (docsReference.isNotEmpty) 'docsReference': docsReference,
  };

  factory DevCodeConnectMapping.fromJson(Map<String, dynamic> json) {
    final rawBindings = json['propBindings'];
    final bindings = <String, String>{};
    if (rawBindings is Map) {
      for (final entry in rawBindings.entries) {
        bindings[entry.key.toString()] = entry.value.toString();
      }
    }
    return DevCodeConnectMapping(
      nodeOrComponentKey: json['key']?.toString() ?? '',
      componentName: json['componentName']?.toString() ?? '',
      packageImport: json['packageImport']?.toString() ?? '',
      propBindings: Map.unmodifiable(bindings),
      snippetTemplate: json['snippetTemplate']?.toString() ?? '',
      docsReference: json['docsReference']?.toString() ?? '',
    );
  }
}

/// Checklist item tracked per frame/screen in Dev Handoff.
@immutable
class DevHandoffChecklistItem {
  final String id;
  final String nodeId;
  final String label;
  final bool done;

  const DevHandoffChecklistItem({
    required this.id,
    required this.nodeId,
    required this.label,
    this.done = false,
  });

  DevHandoffChecklistItem copyWith({
    String? id,
    String? nodeId,
    String? label,
    bool? done,
  }) => DevHandoffChecklistItem(
    id: id ?? this.id,
    nodeId: nodeId ?? this.nodeId,
    label: label ?? this.label,
    done: done ?? this.done,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nodeId': nodeId,
    'label': label,
    'done': done,
  };

  factory DevHandoffChecklistItem.fromJson(Map<String, dynamic> json) =>
      DevHandoffChecklistItem(
        id: json['id']?.toString() ?? '',
        nodeId: json['nodeId']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        done: json['done'] as bool? ?? false,
      );
}

/// Frozen baseline snapshot of a node subtree used for Compare Changes diffing.
@immutable
class DevNodeSnapshotEntry {
  final String id;
  final String name;
  final String type;
  final double width;
  final double height;
  final double x;
  final double y;
  final double opacity;
  final String fillHex;
  final String borderHex;
  final double cornerRadius;
  final String text;
  final double fontSize;
  final double itemSpacing;

  const DevNodeSnapshotEntry({
    required this.id,
    required this.name,
    required this.type,
    required this.width,
    required this.height,
    required this.x,
    required this.y,
    required this.opacity,
    required this.fillHex,
    required this.borderHex,
    required this.cornerRadius,
    required this.text,
    required this.fontSize,
    required this.itemSpacing,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type,
    'w': width,
    'h': height,
    'x': x,
    'y': y,
    'opacity': opacity,
    'fill': fillHex,
    'border': borderHex,
    'radius': cornerRadius,
    'text': text,
    'fontSize': fontSize,
    'gap': itemSpacing,
  };

  factory DevNodeSnapshotEntry.fromJson(Map<String, dynamic> json) =>
      DevNodeSnapshotEntry(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        type: json['type']?.toString() ?? 'rectangle',
        width: (json['w'] as num?)?.toDouble() ?? 0,
        height: (json['h'] as num?)?.toDouble() ?? 0,
        x: (json['x'] as num?)?.toDouble() ?? 0,
        y: (json['y'] as num?)?.toDouble() ?? 0,
        opacity: (json['opacity'] as num?)?.toDouble() ?? 1,
        fillHex: json['fill']?.toString() ?? '',
        borderHex: json['border']?.toString() ?? '',
        cornerRadius: (json['radius'] as num?)?.toDouble() ?? 0,
        text: json['text']?.toString() ?? '',
        fontSize: (json['fontSize'] as num?)?.toDouble() ?? 0,
        itemSpacing: (json['gap'] as num?)?.toDouble() ?? 0,
      );
}

/// Snapshot of a frame at a specific point in time (for handoff diffing).
@immutable
class DevFrameSnapshot {
  final String frameId;
  final String capturedAtIso;
  final String frameworkId;
  final String generatedCode;
  final List<DevNodeSnapshotEntry> nodes;

  const DevFrameSnapshot({
    required this.frameId,
    required this.capturedAtIso,
    required this.frameworkId,
    required this.generatedCode,
    required this.nodes,
  });

  Map<String, dynamic> toJson() => {
    'frameId': frameId,
    'capturedAtIso': capturedAtIso,
    'frameworkId': frameworkId,
    'generatedCode': generatedCode,
    'nodes': [for (final n in nodes) n.toJson()],
  };

  factory DevFrameSnapshot.fromJson(Map<String, dynamic> json) {
    final rawNodes = json['nodes'];
    return DevFrameSnapshot(
      frameId: json['frameId']?.toString() ?? '',
      capturedAtIso: json['capturedAtIso']?.toString() ?? '',
      frameworkId: json['frameworkId']?.toString() ?? 'flutter',
      generatedCode: json['generatedCode']?.toString() ?? '',
      nodes: rawNodes is List
          ? [
              for (final item in rawNodes)
                if (item is Map)
                  DevNodeSnapshotEntry.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
            ]
          : const [],
    );
  }
}

/// Single property change between a baseline snapshot and the live node.
@immutable
class DevPropertyDiff {
  final String nodeId;
  final String nodeName;
  final String property;
  final String before;
  final String after;
  final String kind; // 'added' | 'removed' | 'changed'

  const DevPropertyDiff({
    required this.nodeId,
    required this.nodeName,
    required this.property,
    required this.before,
    required this.after,
    required this.kind,
  });
}

/// Single unified diff line for source code comparison.
@immutable
class DevCodeDiffLine {
  final String prefix; // '+', '-', ' '
  final String text;
  final int? oldLine;
  final int? newLine;

  const DevCodeDiffLine({
    required this.prefix,
    required this.text,
    this.oldLine,
    this.newLine,
  });
}

/// Codegen customization options active inside Dev Studio.
@immutable
class DevCodegenOptions {
  final bool useDesignTokens;
  final bool includeComments;
  final bool useCodeConnect;
  final bool includeMotion;
  final bool includeDataBindings;
  final DevMeasurementUnit unit;
  final double remBase;
  final double scale;

  const DevCodegenOptions({
    this.useDesignTokens = true,
    this.includeComments = true,
    this.useCodeConnect = true,
    this.includeMotion = true,
    this.includeDataBindings = true,
    this.unit = DevMeasurementUnit.px,
    this.remBase = 16.0,
    this.scale = 1.0,
  });

  DevCodegenOptions copyWith({
    bool? useDesignTokens,
    bool? includeComments,
    bool? useCodeConnect,
    bool? includeMotion,
    bool? includeDataBindings,
    DevMeasurementUnit? unit,
    double? remBase,
    double? scale,
  }) => DevCodegenOptions(
    useDesignTokens: useDesignTokens ?? this.useDesignTokens,
    includeComments: includeComments ?? this.includeComments,
    useCodeConnect: useCodeConnect ?? this.useCodeConnect,
    includeMotion: includeMotion ?? this.includeMotion,
    includeDataBindings: includeDataBindings ?? this.includeDataBindings,
    unit: unit ?? this.unit,
    remBase: remBase ?? this.remBase,
    scale: scale ?? this.scale,
  );
}

/// Document-level Dev Studio metadata persisted under
/// `CanvasDocument.metadata['devStudio']`.
@immutable
class DevStudioDocumentMeta {
  final Map<String, DevReadyStatus> nodeStatuses;
  final List<DevSpecAnnotation> annotations;
  final Map<String, DevCodeConnectMapping> codeConnectMappings;
  final Map<String, DevFrameSnapshot> snapshots;
  final Map<String, String> mockJsonPayloads;
  final List<DevHandoffChecklistItem> checklist;
  final Map<String, String> issueReferences;

  const DevStudioDocumentMeta({
    this.nodeStatuses = const {},
    this.annotations = const [],
    this.codeConnectMappings = const {},
    this.snapshots = const {},
    this.mockJsonPayloads = const {},
    this.checklist = const [],
    this.issueReferences = const {},
  });

  static const DevStudioDocumentMeta empty = DevStudioDocumentMeta();

  DevReadyStatus statusOf(String nodeId) =>
      nodeStatuses[nodeId] ?? DevReadyStatus.none;

  List<DevSpecAnnotation> annotationsFor(String nodeId) => [
    for (final a in annotations)
      if (a.nodeId == nodeId) a,
  ];

  List<DevHandoffChecklistItem> checklistFor(String nodeId) => [
    for (final item in checklist)
      if (item.nodeId == nodeId) item,
  ];

  DevCodeConnectMapping? codeConnectFor(String key) => codeConnectMappings[key];

  Map<String, dynamic>? parsedMockJsonFor(String nodeId) {
    final raw = mockJsonPayloads[nodeId];
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return null;
  }

  DevStudioDocumentMeta copyWith({
    Map<String, DevReadyStatus>? nodeStatuses,
    List<DevSpecAnnotation>? annotations,
    Map<String, DevCodeConnectMapping>? codeConnectMappings,
    Map<String, DevFrameSnapshot>? snapshots,
    Map<String, String>? mockJsonPayloads,
    List<DevHandoffChecklistItem>? checklist,
    Map<String, String>? issueReferences,
  }) => DevStudioDocumentMeta(
    nodeStatuses: nodeStatuses ?? this.nodeStatuses,
    annotations: annotations ?? this.annotations,
    codeConnectMappings: codeConnectMappings ?? this.codeConnectMappings,
    snapshots: snapshots ?? this.snapshots,
    mockJsonPayloads: mockJsonPayloads ?? this.mockJsonPayloads,
    checklist: checklist ?? this.checklist,
    issueReferences: issueReferences ?? this.issueReferences,
  );

  Map<String, dynamic> toJson() => {
    if (nodeStatuses.isNotEmpty)
      'statuses': {
        for (final e in nodeStatuses.entries)
          if (e.value != DevReadyStatus.none) e.key: e.value.name,
      },
    if (annotations.isNotEmpty)
      'annotations': [for (final a in annotations) a.toJson()],
    if (codeConnectMappings.isNotEmpty)
      'codeConnect': {
        for (final e in codeConnectMappings.entries) e.key: e.value.toJson(),
      },
    if (snapshots.isNotEmpty)
      'snapshots': {for (final e in snapshots.entries) e.key: e.value.toJson()},
    if (mockJsonPayloads.isNotEmpty) 'mockPayloads': mockJsonPayloads,
    if (checklist.isNotEmpty)
      'checklist': [for (final item in checklist) item.toJson()],
    if (issueReferences.isNotEmpty) 'issueRefs': issueReferences,
  };

  factory DevStudioDocumentMeta.fromJson(Object? raw) {
    if (raw is! Map) return DevStudioDocumentMeta.empty;
    final statuses = <String, DevReadyStatus>{};
    if (raw['statuses'] is Map) {
      for (final entry in (raw['statuses'] as Map).entries) {
        final status = DevReadyStatus.fromName(entry.value);
        if (status != DevReadyStatus.none) {
          statuses[entry.key.toString()] = status;
        }
      }
    }
    final annotations = <DevSpecAnnotation>[];
    if (raw['annotations'] is List) {
      for (final item in raw['annotations'] as List) {
        if (item is Map) {
          annotations.add(
            DevSpecAnnotation.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    final codeConnect = <String, DevCodeConnectMapping>{};
    if (raw['codeConnect'] is Map) {
      for (final entry in (raw['codeConnect'] as Map).entries) {
        if (entry.value is Map) {
          final mapping = DevCodeConnectMapping.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
          if (mapping.componentName.isNotEmpty) {
            codeConnect[entry.key.toString()] = mapping;
          }
        }
      }
    }
    final snapshots = <String, DevFrameSnapshot>{};
    if (raw['snapshots'] is Map) {
      for (final entry in (raw['snapshots'] as Map).entries) {
        if (entry.value is Map) {
          snapshots[entry.key.toString()] = DevFrameSnapshot.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }
    final mocks = <String, String>{};
    if (raw['mockPayloads'] is Map) {
      for (final entry in (raw['mockPayloads'] as Map).entries) {
        mocks[entry.key.toString()] = entry.value.toString();
      }
    }
    final checklist = <DevHandoffChecklistItem>[];
    if (raw['checklist'] is List) {
      for (final item in raw['checklist'] as List) {
        if (item is Map) {
          checklist.add(
            DevHandoffChecklistItem.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    final issueRefs = <String, String>{};
    if (raw['issueRefs'] is Map) {
      for (final entry in (raw['issueRefs'] as Map).entries) {
        issueRefs[entry.key.toString()] = entry.value.toString();
      }
    }
    return DevStudioDocumentMeta(
      nodeStatuses: Map.unmodifiable(statuses),
      annotations: List.unmodifiable(annotations),
      codeConnectMappings: Map.unmodifiable(codeConnect),
      snapshots: Map.unmodifiable(snapshots),
      mockJsonPayloads: Map.unmodifiable(mocks),
      checklist: List.unmodifiable(checklist),
      issueReferences: Map.unmodifiable(issueRefs),
    );
  }
}
