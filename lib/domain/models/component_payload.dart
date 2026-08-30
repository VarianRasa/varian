import 'package:flutter/material.dart';
import 'node.dart';
import 'node_payload.dart';

enum ComponentPropType { text, boolean, variant }

class ComponentProperty {
  final String id;
  final String name;
  final ComponentPropType type;
  final dynamic defaultValue;
  final List<String> options; // For variant dropdowns

  const ComponentProperty({
    required this.id,
    required this.name,
    required this.type,
    required this.defaultValue,
    this.options = const [],
  });

  factory ComponentProperty.fromJson(Map<String, dynamic> json) {
    final typeStr = json['type'] as String? ?? 'text';
    ComponentPropType propType;
    switch (typeStr) {
      case 'boolean':
        propType = ComponentPropType.boolean;
        break;
      case 'variant':
        propType = ComponentPropType.variant;
        break;
      default:
        propType = ComponentPropType.text;
    }

    return ComponentProperty(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      type: propType,
      defaultValue: json['defaultValue'],
      options:
          (json['options'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'defaultValue': defaultValue,
    'options': options,
  };

  ComponentProperty copyWith({
    String? id,
    String? name,
    ComponentPropType? type,
    dynamic defaultValue,
    List<String>? options,
  }) {
    return ComponentProperty(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      defaultValue: defaultValue ?? this.defaultValue,
      options: options ?? this.options,
    );
  }
}

class ComponentPayload extends NodePayload {
  final String masterComponentId;
  final String componentName;
  final String description;
  final bool isMaster;
  final Map<String, dynamic> overrides;
  final List<ComponentProperty> properties;
  final Map<String, dynamic> propertyValues;
  final List<CanvasNode> templateChildren;
  final Color themeColor;
  final Color backgroundColor;
  final double cornerRadius;
  final double borderWidth;
  final Color borderColor;
  final bool showBadge;

  ComponentPayload({
    required this.masterComponentId,
    required this.componentName,
    this.description = '',
    this.isMaster = false,
    this.overrides = const {},
    this.properties = const [],
    this.propertyValues = const {},
    this.templateChildren = const [],
    this.themeColor = const Color(0xFF9333EA), // Figma Component Purple
    this.backgroundColor = const Color(0xFF1E1B4B),
    this.cornerRadius = 8.0,
    this.borderWidth = 1.5,
    this.borderColor = const Color(0xFFA855F7),
    this.showBadge = true,
  });

  factory ComponentPayload.fromJson(Map<String, dynamic> json) {
    final rawProps = json['properties'] as List<dynamic>?;
    final parsedProps = rawProps != null
        ? rawProps
              .map((e) => ComponentProperty.fromJson(e as Map<String, dynamic>))
              .toList()
        : <ComponentProperty>[];

    final rawChildren = json['templateChildren'] as List<dynamic>?;
    final parsedChildren = rawChildren != null
        ? rawChildren
              .map((e) => CanvasNode.fromJson(e as Map<String, dynamic>))
              .toList()
        : <CanvasNode>[];

    return ComponentPayload(
      masterComponentId: json['masterComponentId'] as String? ?? '',
      componentName: json['componentName'] as String? ?? 'Component',
      description: json['description'] as String? ?? '',
      isMaster: json['isMaster'] as bool? ?? false,
      overrides: json['overrides'] as Map<String, dynamic>? ?? {},
      properties: parsedProps,
      propertyValues: json['propertyValues'] as Map<String, dynamic>? ?? {},
      templateChildren: parsedChildren,
      themeColor: json['themeColor'] != null
          ? Color(json['themeColor'] as int)
          : const Color(0xFF9333EA),
      backgroundColor: json['backgroundColor'] != null
          ? Color(json['backgroundColor'] as int)
          : const Color(0xFF1E1B4B),
      cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 8.0,
      borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 1.5,
      borderColor: json['borderColor'] != null
          ? Color(json['borderColor'] as int)
          : const Color(0xFFA855F7),
      showBadge: json['showBadge'] as bool? ?? true,
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'masterComponentId': masterComponentId,
    'componentName': componentName,
    'description': description,
    'isMaster': isMaster,
    'overrides': overrides,
    'properties': properties.map((e) => e.toJson()).toList(),
    'propertyValues': propertyValues,
    'templateChildren': templateChildren.map((e) => e.toJson()).toList(),
    'themeColor': themeColor.toARGB32(),
    'backgroundColor': backgroundColor.toARGB32(),
    'cornerRadius': cornerRadius,
    'borderWidth': borderWidth,
    'borderColor': borderColor.toARGB32(),
    'showBadge': showBadge,
  };

  @override
  ComponentPayload clone() => ComponentPayload(
    masterComponentId: masterComponentId,
    componentName: componentName,
    description: description,
    isMaster: isMaster,
    overrides: Map.of(overrides),
    properties: List<ComponentProperty>.from(properties),
    propertyValues: Map.of(propertyValues),
    templateChildren: templateChildren.map((n) => n.copyWith()).toList(),
    themeColor: themeColor,
    backgroundColor: backgroundColor,
    cornerRadius: cornerRadius,
    borderWidth: borderWidth,
    borderColor: borderColor,
    showBadge: showBadge,
  );

  ComponentPayload copyWith({
    String? masterComponentId,
    String? componentName,
    String? description,
    bool? isMaster,
    Map<String, dynamic>? overrides,
    List<ComponentProperty>? properties,
    Map<String, dynamic>? propertyValues,
    List<CanvasNode>? templateChildren,
    Color? themeColor,
    Color? backgroundColor,
    double? cornerRadius,
    double? borderWidth,
    Color? borderColor,
    bool? showBadge,
  }) {
    return ComponentPayload(
      masterComponentId: masterComponentId ?? this.masterComponentId,
      componentName: componentName ?? this.componentName,
      description: description ?? this.description,
      isMaster: isMaster ?? this.isMaster,
      overrides: overrides ?? this.overrides,
      properties: properties ?? this.properties,
      propertyValues: propertyValues ?? this.propertyValues,
      templateChildren: templateChildren ?? this.templateChildren,
      themeColor: themeColor ?? this.themeColor,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      borderWidth: borderWidth ?? this.borderWidth,
      borderColor: borderColor ?? this.borderColor,
      showBadge: showBadge ?? this.showBadge,
    );
  }
}
