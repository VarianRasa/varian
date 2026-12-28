import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import 'design_tokens.dart';
import 'node.dart';
import 'node_payload.dart';
import 'stacki_style.dart';

enum ComponentPropType {
  text,
  richText,
  boolean,
  variant,
  instanceSwap,
  link,
  image,
  number,
  id,
  altText,
}

class ComponentProperty {
  final String id;
  final String name;
  final ComponentPropType type;
  final dynamic defaultValue;
  final List<String> options;
  final List<String> preferredValues;
  final String? tokenId;
  final String? targetNodeId;

  const ComponentProperty({
    required this.id,
    required this.name,
    required this.type,
    required this.defaultValue,
    this.options = const [],
    this.preferredValues = const [],
    this.tokenId,
    this.targetNodeId,
  });

  factory ComponentProperty.fromJson(Map<String, dynamic> json) {
    final typeStr = json['type'] as String? ?? 'text';
    final propType = switch (typeStr) {
      'richText' => ComponentPropType.richText,
      'boolean' => ComponentPropType.boolean,
      'variant' => ComponentPropType.variant,
      'instanceSwap' => ComponentPropType.instanceSwap,
      'link' => ComponentPropType.link,
      'image' => ComponentPropType.image,
      'number' => ComponentPropType.number,
      'id' => ComponentPropType.id,
      'altText' => ComponentPropType.altText,
      _ => ComponentPropType.text,
    };

    return ComponentProperty(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      type: propType,
      defaultValue: json['defaultValue'],
      options:
          (json['options'] as List<dynamic>?)
              ?.map((value) => value.toString())
              .toList(growable: false) ??
          const [],
      preferredValues:
          (json['preferredValues'] as List<dynamic>?)
              ?.map((value) => value.toString())
              .toList(growable: false) ??
          const [],
      tokenId: json['tokenId'] as String?,
      targetNodeId: json['targetNodeId'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'defaultValue': defaultValue,
    'options': options,
    if (preferredValues.isNotEmpty) 'preferredValues': preferredValues,
    if (tokenId != null) 'tokenId': tokenId,
    if (targetNodeId != null) 'targetNodeId': targetNodeId,
  };

  ComponentProperty copyWith({
    String? id,
    String? name,
    ComponentPropType? type,
    Object? defaultValue = _sentinel,
    List<String>? options,
    List<String>? preferredValues,
    Object? tokenId = _sentinel,
    Object? targetNodeId = _sentinel,
  }) {
    return ComponentProperty(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      defaultValue: defaultValue == _sentinel
          ? this.defaultValue
          : defaultValue,
      options: options ?? this.options,
      preferredValues: preferredValues ?? this.preferredValues,
      tokenId: tokenId == _sentinel ? this.tokenId : tokenId as String?,
      targetNodeId: targetNodeId == _sentinel
          ? this.targetNodeId
          : targetNodeId as String?,
    );
  }

  static const Object _sentinel = Object();
}

class ComponentVariant {
  final String id;
  final String name;
  final String description;
  final bool isDefault;
  final Map<String, dynamic> propertyValues;

  const ComponentVariant({
    required this.id,
    required this.name,
    this.description = '',
    this.isDefault = false,
    this.propertyValues = const {},
  });

  factory ComponentVariant.fromJson(Map<String, dynamic> json) {
    final rawValues = json['propertyValues'];
    return ComponentVariant(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Variant',
      description: json['description'] as String? ?? '',
      isDefault: json['isDefault'] as bool? ?? false,
      propertyValues: rawValues is Map
          ? Map<String, dynamic>.from(rawValues)
          : const {},
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'isDefault': isDefault,
    'propertyValues': propertyValues,
  };

  ComponentVariant copyWith({
    String? id,
    String? name,
    String? description,
    bool? isDefault,
    Map<String, dynamic>? propertyValues,
  }) => ComponentVariant(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    isDefault: isDefault ?? this.isDefault,
    propertyValues: propertyValues ?? this.propertyValues,
  );
}

class ComponentSlot {
  final String id;
  final String name;
  final double x;
  final double y;
  final double width;
  final double height;
  final bool required;
  final List<NodeType> allowedNodeTypes;
  final List<CanvasNode> fallbackChildren;

  const ComponentSlot({
    required this.id,
    required this.name,
    this.x = 0,
    this.y = 0,
    this.width = 100,
    this.height = 40,
    this.required = false,
    this.allowedNodeTypes = const [],
    this.fallbackChildren = const [],
  });

  factory ComponentSlot.fromJson(Map<String, dynamic> json) {
    final rawTypes = json['allowedNodeTypes'];
    final allowedTypes = rawTypes is List
        ? rawTypes
              .whereType<String>()
              .map(
                (value) => NodeType.values.where((type) => type.name == value),
              )
              .expand((matches) => matches)
              .toList(growable: false)
        : const <NodeType>[];
    final rawFallback = json['fallbackChildren'];
    final fallbackChildren = rawFallback is List
        ? rawFallback
              .whereType<Map>()
              .map(
                (child) =>
                    CanvasNode.fromJson(Map<String, dynamic>.from(child)),
              )
              .toList(growable: false)
        : const <CanvasNode>[];
    return ComponentSlot(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Slot',
      x: (json['x'] as num?)?.toDouble() ?? 0,
      y: (json['y'] as num?)?.toDouble() ?? 0,
      width: (json['width'] as num?)?.toDouble() ?? 100,
      height: (json['height'] as num?)?.toDouble() ?? 40,
      required: json['required'] as bool? ?? false,
      allowedNodeTypes: allowedTypes,
      fallbackChildren: fallbackChildren,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'required': required,
    'allowedNodeTypes': allowedNodeTypes.map((type) => type.name).toList(),
    'fallbackChildren': fallbackChildren
        .map((child) => child.toJson())
        .toList(),
  };

  ComponentSlot copyWith({
    String? id,
    String? name,
    double? x,
    double? y,
    double? width,
    double? height,
    bool? required,
    List<NodeType>? allowedNodeTypes,
    List<CanvasNode>? fallbackChildren,
  }) => ComponentSlot(
    id: id ?? this.id,
    name: name ?? this.name,
    x: x ?? this.x,
    y: y ?? this.y,
    width: width ?? this.width,
    height: height ?? this.height,
    required: required ?? this.required,
    allowedNodeTypes: allowedNodeTypes ?? this.allowedNodeTypes,
    fallbackChildren: fallbackChildren ?? this.fallbackChildren,
  );
}

class ComponentLibrarySourceRef {
  final String designSystemId;
  final String componentId;
  final int syncedVersion;

  const ComponentLibrarySourceRef({
    required this.designSystemId,
    required this.componentId,
    required this.syncedVersion,
  });

  factory ComponentLibrarySourceRef.fromJson(Map<String, dynamic> json) {
    final designSystemId = (json['designSystemId'] as String? ?? '').trim();
    final componentId = (json['componentId'] as String? ?? '').trim();
    final syncedVersion = (json['syncedVersion'] as num?)?.toInt() ?? 0;
    if (designSystemId.isEmpty || componentId.isEmpty || syncedVersion < 1) {
      throw const FormatException(
        'ComponentLibrarySourceRef requires designSystemId, componentId, and syncedVersion >= 1.',
      );
    }
    return ComponentLibrarySourceRef(
      designSystemId: designSystemId,
      componentId: componentId,
      syncedVersion: syncedVersion,
    );
  }

  static ComponentLibrarySourceRef? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    try {
      return ComponentLibrarySourceRef.fromJson(Map<String, dynamic>.from(raw));
    } on FormatException {
      return null;
    }
  }

  Map<String, dynamic> toJson() => {
    'designSystemId': designSystemId,
    'componentId': componentId,
    'syncedVersion': syncedVersion,
  };

  ComponentLibrarySourceRef copyWith({
    String? designSystemId,
    String? componentId,
    int? syncedVersion,
  }) => ComponentLibrarySourceRef(
    designSystemId: designSystemId ?? this.designSystemId,
    componentId: componentId ?? this.componentId,
    syncedVersion: syncedVersion ?? this.syncedVersion,
  );

  @override
  bool operator ==(Object other) =>
      other is ComponentLibrarySourceRef &&
      other.designSystemId == designSystemId &&
      other.componentId == componentId &&
      other.syncedVersion == syncedVersion;

  @override
  int get hashCode => Object.hash(designSystemId, componentId, syncedVersion);
}

class ComponentPayload extends NodePayload {
  final String masterComponentId;
  final String componentName;
  final String description;
  final String documentationUrl;
  final bool readyForDev;
  final bool exposeNestedInstances;
  final bool clipContent;
  final bool isMaster;
  final ComponentLibrarySourceRef? librarySourceRef;
  final Map<String, dynamic> overrides;
  final List<ComponentProperty> properties;
  final Map<String, dynamic> propertyValues;
  final List<ComponentVariant> variants;
  final String? variantId;
  final List<ComponentSlot> slots;
  final Map<String, List<CanvasNode>> slotContent;
  final Map<String, String> tokenBindings;
  final List<CanvasNode> templateChildren;
  final Color themeColor;
  final Color backgroundColor;
  final Color? backgroundGradientEnd;
  final double cornerRadius;
  final double borderWidth;
  final Color borderColor;
  final bool hasShadow;
  final Color shadowColor;
  final double shadowBlur;
  final double shadowOffsetX;
  final double shadowOffsetY;
  final bool showBadge;

  ComponentPayload({
    required this.masterComponentId,
    required this.componentName,
    this.description = '',
    this.documentationUrl = '',
    this.readyForDev = false,
    this.exposeNestedInstances = false,
    this.clipContent = true,
    this.isMaster = false,
    this.librarySourceRef,
    this.overrides = const {},
    this.properties = const [],
    this.propertyValues = const {},
    this.variants = const [],
    this.variantId,
    this.slots = const [],
    this.slotContent = const {},
    this.tokenBindings = const {},
    this.templateChildren = const [],
    this.themeColor = const Color(0xFF9333EA),
    this.backgroundColor = const Color(0xFF1E1B4B),
    this.backgroundGradientEnd,
    this.cornerRadius = 8.0,
    this.borderWidth = 1.5,
    this.borderColor = const Color(0xFFA855F7),
    this.hasShadow = false,
    this.shadowColor = const Color(0x66000000),
    this.shadowBlur = 10.0,
    this.shadowOffsetX = 0.0,
    this.shadowOffsetY = 4.0,
    this.showBadge = true,
    super.stackiStyle,
  });

  factory ComponentPayload.fromJson(Map<String, dynamic> json) {
    final rawProps = json['properties'];
    final parsedProps = rawProps is List
        ? rawProps
              .whereType<Map>()
              .map(
                (value) => ComponentProperty.fromJson(
                  Map<String, dynamic>.from(value),
                ),
              )
              .toList(growable: false)
        : const <ComponentProperty>[];
    final rawVariants = json['variants'];
    final parsedVariants = rawVariants is List
        ? rawVariants
              .whereType<Map>()
              .map(
                (value) =>
                    ComponentVariant.fromJson(Map<String, dynamic>.from(value)),
              )
              .toList(growable: false)
        : const <ComponentVariant>[];
    final rawSlots = json['slots'];
    final parsedSlots = rawSlots is List
        ? rawSlots
              .whereType<Map>()
              .map(
                (value) =>
                    ComponentSlot.fromJson(Map<String, dynamic>.from(value)),
              )
              .toList(growable: false)
        : const <ComponentSlot>[];
    final rawChildren = json['templateChildren'];
    final parsedChildren = rawChildren is List
        ? rawChildren
              .whereType<Map>()
              .map(
                (value) =>
                    CanvasNode.fromJson(Map<String, dynamic>.from(value)),
              )
              .toList(growable: false)
        : const <CanvasNode>[];
    final rawSlotContent = json['slotContent'];
    final parsedSlotContent = <String, List<CanvasNode>>{};
    if (rawSlotContent is Map) {
      for (final entry in rawSlotContent.entries) {
        if (entry.key is! String || entry.value is! List) continue;
        parsedSlotContent[entry.key as String] = (entry.value as List)
            .whereType<Map>()
            .map(
              (value) => CanvasNode.fromJson(Map<String, dynamic>.from(value)),
            )
            .toList(growable: false);
      }
    }
    final rawPropertyValues = json['propertyValues'];
    final rawOverrides = json['overrides'];
    final rawTokenBindings = json['tokenBindings'];
    return ComponentPayload(
      masterComponentId: json['masterComponentId'] as String? ?? '',
      componentName: json['componentName'] as String? ?? 'Component',
      description: json['description'] as String? ?? '',
      documentationUrl: json['documentationUrl'] as String? ?? '',
      readyForDev: json['readyForDev'] as bool? ?? false,
      exposeNestedInstances: json['exposeNestedInstances'] as bool? ?? false,
      clipContent: json['clipContent'] as bool? ?? true,
      isMaster: json['isMaster'] as bool? ?? false,
      librarySourceRef: ComponentLibrarySourceRef.tryFromJson(
        json['librarySourceRef'],
      ),
      overrides: rawOverrides is Map
          ? Map<String, dynamic>.from(rawOverrides)
          : const {},
      properties: parsedProps,
      propertyValues: rawPropertyValues is Map
          ? Map<String, dynamic>.from(rawPropertyValues)
          : const {},
      variants: parsedVariants,
      variantId: json['variantId'] as String?,
      slots: parsedSlots,
      slotContent: parsedSlotContent,
      tokenBindings: rawTokenBindings is Map
          ? rawTokenBindings.map(
              (key, value) => MapEntry(key.toString(), value.toString()),
            )
          : const {},
      templateChildren: parsedChildren,
      themeColor: json['themeColor'] != null
          ? Color(json['themeColor'] as int)
          : const Color(0xFF9333EA),
      backgroundColor: json['backgroundColor'] != null
          ? Color(json['backgroundColor'] as int)
          : const Color(0xFF1E1B4B),
      backgroundGradientEnd: json['backgroundGradientEnd'] is num
          ? Color((json['backgroundGradientEnd'] as num).toInt())
          : null,
      cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 8.0,
      borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 1.5,
      borderColor: json['borderColor'] != null
          ? Color(json['borderColor'] as int)
          : const Color(0xFFA855F7),
      hasShadow: json['hasShadow'] as bool? ?? false,
      shadowColor: json['shadowColor'] is num
          ? Color((json['shadowColor'] as num).toInt())
          : const Color(0x66000000),
      shadowBlur: (json['shadowBlur'] as num?)?.toDouble() ?? 10.0,
      shadowOffsetX: (json['shadowOffsetX'] as num?)?.toDouble() ?? 0.0,
      shadowOffsetY: (json['shadowOffsetY'] as num?)?.toDouble() ?? 4.0,
      showBadge: json['showBadge'] as bool? ?? true,
      stackiStyle: NodePayload.readStackiStyle(json['stackiStyle']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'masterComponentId': masterComponentId,
    'componentName': componentName,
    'description': description,
    if (documentationUrl.isNotEmpty) 'documentationUrl': documentationUrl,
    if (readyForDev) 'readyForDev': readyForDev,
    if (exposeNestedInstances) 'exposeNestedInstances': exposeNestedInstances,
    if (!clipContent) 'clipContent': clipContent,
    'isMaster': isMaster,
    if (librarySourceRef != null)
      'librarySourceRef': librarySourceRef!.toJson(),
    'overrides': overrides,
    'properties': properties.map((property) => property.toJson()).toList(),
    'propertyValues': propertyValues,
    'variants': variants.map((variant) => variant.toJson()).toList(),
    if (variantId != null) 'variantId': variantId,
    'slots': slots.map((slot) => slot.toJson()).toList(),
    'slotContent': {
      for (final entry in slotContent.entries)
        entry.key: entry.value.map((child) => child.toJson()).toList(),
    },
    'tokenBindings': tokenBindings,
    'templateChildren': templateChildren
        .map((child) => child.toJson())
        .toList(),
    'themeColor': themeColor.toARGB32(),
    'backgroundColor': backgroundColor.toARGB32(),
    if (backgroundGradientEnd != null)
      'backgroundGradientEnd': backgroundGradientEnd!.toARGB32(),
    'cornerRadius': cornerRadius,
    'borderWidth': borderWidth,
    'borderColor': borderColor.toARGB32(),
    if (hasShadow) 'hasShadow': true,
    if (shadowColor != const Color(0x66000000))
      'shadowColor': shadowColor.toARGB32(),
    if (shadowBlur != 10.0) 'shadowBlur': shadowBlur,
    if (shadowOffsetX != 0.0) 'shadowOffsetX': shadowOffsetX,
    if (shadowOffsetY != 4.0) 'shadowOffsetY': shadowOffsetY,
    'showBadge': showBadge,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  Map<String, dynamic> toPersistenceJson() => {
    'masterComponentId': masterComponentId,
    'componentName': componentName,
    'description': description,
    if (documentationUrl.isNotEmpty) 'documentationUrl': documentationUrl,
    if (readyForDev) 'readyForDev': readyForDev,
    if (exposeNestedInstances) 'exposeNestedInstances': exposeNestedInstances,
    if (!clipContent) 'clipContent': clipContent,
    'isMaster': isMaster,
    if (librarySourceRef != null)
      'librarySourceRef': librarySourceRef!.toJson(),
    'overrides': overrides,
    'properties': properties.map((property) => property.toJson()).toList(),
    'propertyValues': propertyValues,
    'variants': variants.map((variant) => variant.toJson()).toList(),
    if (variantId != null) 'variantId': variantId,
    'slots': slots
        .map(
          (slot) => {
            'id': slot.id,
            'name': slot.name,
            'x': slot.x,
            'y': slot.y,
            'width': slot.width,
            'height': slot.height,
            'required': slot.required,
            'allowedNodeTypes': slot.allowedNodeTypes
                .map((type) => type.name)
                .toList(),
            'fallbackChildren': slot.fallbackChildren
                .map((child) => child.toPersistenceJson())
                .toList(growable: false),
          },
        )
        .toList(growable: false),
    'slotContent': {
      for (final entry in slotContent.entries)
        entry.key: entry.value
            .map((child) => child.toPersistenceJson())
            .toList(growable: false),
    },
    'tokenBindings': tokenBindings,
    'templateChildren': templateChildren
        .map((child) => child.toPersistenceJson())
        .toList(growable: false),
    'themeColor': themeColor.toARGB32(),
    'backgroundColor': backgroundColor.toARGB32(),
    if (backgroundGradientEnd != null)
      'backgroundGradientEnd': backgroundGradientEnd!.toARGB32(),
    'cornerRadius': cornerRadius,
    'borderWidth': borderWidth,
    'borderColor': borderColor.toARGB32(),
    if (hasShadow) 'hasShadow': true,
    if (shadowColor != const Color(0x66000000))
      'shadowColor': shadowColor.toARGB32(),
    if (shadowBlur != 10.0) 'shadowBlur': shadowBlur,
    if (shadowOffsetX != 0.0) 'shadowOffsetX': shadowOffsetX,
    if (shadowOffsetY != 4.0) 'shadowOffsetY': shadowOffsetY,
    'showBadge': showBadge,
    if (stackiStyle != null) 'stackiStyle': stackiStyle!.toJson(),
  };

  @override
  ComponentPayload clone() => copyWith(
    overrides: Map<String, dynamic>.from(overrides),
    properties: List<ComponentProperty>.from(properties),
    propertyValues: Map<String, dynamic>.from(propertyValues),
    variants: variants
        .map(
          (variant) => variant.copyWith(
            propertyValues: Map<String, dynamic>.from(variant.propertyValues),
          ),
        )
        .toList(growable: false),
    slots: slots
        .map(
          (slot) => slot.copyWith(
            allowedNodeTypes: List<NodeType>.from(slot.allowedNodeTypes),
            fallbackChildren: slot.fallbackChildren
                .map(_cloneNodeTree)
                .toList(growable: false),
          ),
        )
        .toList(growable: false),
    slotContent: {
      for (final entry in slotContent.entries)
        entry.key: entry.value.map(_cloneNodeTree).toList(growable: false),
    },
    tokenBindings: Map<String, String>.from(tokenBindings),
    templateChildren: templateChildren
        .map(_cloneNodeTree)
        .toList(growable: false),
  );

  @override
  ComponentPayload withStackiStyle(StackiStyle style) =>
      copyWith(stackiStyle: style);

  ComponentPayload copyWith({
    String? masterComponentId,
    String? componentName,
    String? description,
    String? documentationUrl,
    bool? readyForDev,
    bool? exposeNestedInstances,
    bool? clipContent,
    bool? isMaster,
    Object? librarySourceRef = _sentinel,
    Map<String, dynamic>? overrides,
    List<ComponentProperty>? properties,
    Map<String, dynamic>? propertyValues,
    List<ComponentVariant>? variants,
    Object? variantId = _sentinel,
    List<ComponentSlot>? slots,
    Map<String, List<CanvasNode>>? slotContent,
    Map<String, String>? tokenBindings,
    List<CanvasNode>? templateChildren,
    Color? themeColor,
    Color? backgroundColor,
    Object? backgroundGradientEnd = _sentinel,
    double? cornerRadius,
    double? borderWidth,
    Color? borderColor,
    bool? hasShadow,
    Color? shadowColor,
    double? shadowBlur,
    double? shadowOffsetX,
    double? shadowOffsetY,
    bool? showBadge,
    StackiStyle? stackiStyle,
  }) => ComponentPayload(
    masterComponentId: masterComponentId ?? this.masterComponentId,
    componentName: componentName ?? this.componentName,
    description: description ?? this.description,
    documentationUrl: documentationUrl ?? this.documentationUrl,
    readyForDev: readyForDev ?? this.readyForDev,
    exposeNestedInstances: exposeNestedInstances ?? this.exposeNestedInstances,
    clipContent: clipContent ?? this.clipContent,
    isMaster: isMaster ?? this.isMaster,
    librarySourceRef: librarySourceRef == _sentinel
        ? this.librarySourceRef
        : librarySourceRef as ComponentLibrarySourceRef?,
    overrides: overrides ?? this.overrides,
    properties: properties ?? this.properties,
    propertyValues: propertyValues ?? this.propertyValues,
    variants: variants ?? this.variants,
    variantId: variantId == _sentinel ? this.variantId : variantId as String?,
    slots: slots ?? this.slots,
    slotContent: slotContent ?? this.slotContent,
    tokenBindings: tokenBindings ?? this.tokenBindings,
    templateChildren: templateChildren ?? this.templateChildren,
    themeColor: themeColor ?? this.themeColor,
    backgroundColor: backgroundColor ?? this.backgroundColor,
    backgroundGradientEnd: backgroundGradientEnd == _sentinel
        ? this.backgroundGradientEnd
        : backgroundGradientEnd as Color?,
    cornerRadius: cornerRadius ?? this.cornerRadius,
    borderWidth: borderWidth ?? this.borderWidth,
    borderColor: borderColor ?? this.borderColor,
    hasShadow: hasShadow ?? this.hasShadow,
    shadowColor: shadowColor ?? this.shadowColor,
    shadowBlur: shadowBlur ?? this.shadowBlur,
    shadowOffsetX: shadowOffsetX ?? this.shadowOffsetX,
    shadowOffsetY: shadowOffsetY ?? this.shadowOffsetY,
    showBadge: showBadge ?? this.showBadge,
    stackiStyle: stackiStyle ?? this.stackiStyle,
  );

  ComponentProperty? property(String propertyIdOrName) {
    final normalized = propertyIdOrName.trim().toLowerCase();
    return properties
        .where(
          (candidate) =>
              candidate.id.toLowerCase() == normalized ||
              candidate.name.toLowerCase() == normalized,
        )
        .firstOrNull;
  }

  Object? resolvedPropertyValue(
    String propertyIdOrName, {
    DesignTokenSet? designTokens,
    String? mode,
  }) {
    final definition = property(propertyIdOrName);
    if (definition == null) return null;

    final override = _readValue(overrides, definition);
    if (override.present) return _coerceValue(definition, override.value);

    final activeVariant = resolveVariant();
    if (activeVariant != null) {
      final variantValue = _readValue(activeVariant.propertyValues, definition);
      if (variantValue.present) {
        return _coerceValue(definition, variantValue.value);
      }
    }

    final tokenId =
        tokenBindings[definition.id] ??
        tokenBindings[definition.name] ??
        definition.tokenId;
    if (designTokens != null && tokenId != null) {
      final tokenValue = designTokens.resolve(tokenId, mode);
      if (tokenValue != null) return _coerceValue(definition, tokenValue);
    }

    final baseValue = _readValue(propertyValues, definition);
    return _coerceValue(
      definition,
      baseValue.present ? baseValue.value : definition.defaultValue,
    );
  }

  Map<String, dynamic> resolvedPropertyValues({
    DesignTokenSet? designTokens,
    String? mode,
  }) => {
    for (final definition in properties)
      definition.id: resolvedPropertyValue(
        definition.id,
        designTokens: designTokens,
        mode: mode,
      ),
  };

  Object? resolvedTargetValue(
    String target, {
    DesignTokenSet? designTokens,
    String? mode,
  }) {
    final definition = property(target);
    if (definition != null) {
      return resolvedPropertyValue(
        definition.id,
        designTokens: designTokens,
        mode: mode,
      );
    }
    if (overrides.containsKey(target)) return overrides[target];
    final activeVariant = resolveVariant();
    if (activeVariant?.propertyValues.containsKey(target) ?? false) {
      return activeVariant!.propertyValues[target];
    }
    final tokenId = tokenBindings[target];
    if (designTokens != null && tokenId != null) {
      return designTokens.resolve(tokenId, mode);
    }
    return propertyValues[target];
  }

  ComponentVariant? resolveVariant() {
    if (variants.isEmpty) return null;
    final selectedId = variantId ?? _storedVariantSelection();
    if (selectedId != null && selectedId.isNotEmpty) {
      final selected = variants
          .where(
            (variant) => variant.id == selectedId || variant.name == selectedId,
          )
          .firstOrNull;
      if (selected != null) return selected;
    }
    return variants.where((variant) => variant.isDefault).firstOrNull ??
        variants.first;
  }

  List<CanvasNode> resolvedSlotChildren(String slotId) {
    final content = slotContent[slotId];
    if (content != null) return content;
    return slots
            .where((slot) => slot.id == slotId)
            .firstOrNull
            ?.fallbackChildren ??
        const [];
  }

  String? tokenFor(String target) => tokenBindings[target];

  bool get hasOverrides =>
      overrides.isNotEmpty ||
      (variantId != null && variantId!.isNotEmpty) ||
      slotContent.isNotEmpty;

  bool get hasCustomPropValues {
    if (hasOverrides) return true;
    for (final prop in properties) {
      if (propertyValues.containsKey(prop.id) &&
          propertyValues[prop.id] != prop.defaultValue) {
        return true;
      }
      if (propertyValues.containsKey(prop.name) &&
          propertyValues[prop.name] != prop.defaultValue) {
        return true;
      }
    }
    return false;
  }

  /// Resolves a component-root HTML id from any root-bound [ComponentPropType.id]
  /// property, falling back to [stackiStyle.settingsAttributes.htmlId].
  String resolvedHtmlId({DesignTokenSet? designTokens, String? mode}) {
    for (final prop in properties) {
      if (prop.type != ComponentPropType.id) continue;
      if (prop.targetNodeId != null &&
          prop.targetNodeId != masterComponentId &&
          prop.targetNodeId!.isNotEmpty) {
        continue;
      }
      final val = resolvedPropertyValue(
        prop.id,
        designTokens: designTokens,
        mode: mode,
      );
      if (val != null) {
        final sanitized = StackiSettingsAttributes.sanitizeHtmlId(
          val.toString(),
        );
        if (sanitized.isNotEmpty) return sanitized;
      }
    }
    return StackiSettingsAttributes.sanitizeHtmlId(
      effectiveStackiStyle.settingsAttributes.htmlId,
    );
  }

  /// Validates and normalizes an image URL for component image properties.
  static String safeImageUrl(String raw) {
    final trimmed = raw.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '').trim();
    if (trimmed.isEmpty || trimmed.length > 2048) return '';
    if (RegExp(r'''[\s<>"'\\]''').hasMatch(trimmed)) return '';
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('javascript:') ||
        lower.startsWith('vbscript:') ||
        lower.startsWith('data:text/html') ||
        trimmed.startsWith('//')) {
      return '';
    }
    if (lower.startsWith('data:')) {
      final isSafeImageData = RegExp(
        r'^data:image/(png|jpeg|jpg|gif|webp|avif);base64,[A-Za-z0-9+/=]+$',
      ).hasMatch(trimmed);
      return isSafeImageData ? trimmed : '';
    }
    if (trimmed.startsWith('/') ||
        trimmed.startsWith('./') ||
        trimmed.startsWith('../')) {
      return trimmed;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri != null &&
        {'http', 'https'}.contains(uri.scheme.toLowerCase()) &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty) {
      return trimmed;
    }
    final colonIdx = lower.indexOf(':');
    if (colonIdx < 0) return trimmed;
    final slashIdx = lower.indexOf('/');
    if (slashIdx >= 0 && slashIdx < colonIdx) return trimmed;
    return '';
  }

  /// Formats a numeric component property value cleanly for display/HTML.
  static String formatNumberProp(Object? value) {
    if (value == null) return '';
    final parsed = value is num ? value : num.tryParse(value.toString().trim());
    if (parsed == null || !parsed.isFinite) return '';
    if (parsed is int) return parsed.toString();
    final d = parsed.toDouble();
    if (d == d.roundToDouble()) return d.toInt().toString();
    return d.toString();
  }

  /// Applies bound component [propValues] and [props] onto a template/slot child
  /// [node] without mutating inputs.
  static CanvasNode applyPropsToTemplateNode(
    CanvasNode node,
    Map<String, dynamic> propValues,
    List<ComponentProperty> props,
  ) {
    var resolvedNode = node;

    Object? readPropValue(ComponentProperty prop) {
      if (propValues.containsKey(prop.id)) {
        return _coerceValue(prop, propValues[prop.id]);
      }
      if (propValues.containsKey(prop.name)) {
        return _coerceValue(prop, propValues[prop.name]);
      }
      return _coerceValue(prop, prop.defaultValue);
    }

    bool matchesNode(
      ComponentProperty prop, {
      Set<String> fallbackKeys = const {},
    }) {
      if (prop.targetNodeId != null) {
        return prop.targetNodeId == resolvedNode.id;
      }
      if (fallbackKeys.isEmpty) return false;
      return fallbackKeys.contains(prop.id.toLowerCase()) ||
          fallbackKeys.contains(prop.name.toLowerCase());
    }

    final idLower = resolvedNode.id.trim().toLowerCase();
    final nameLower = resolvedNode.name?.trim().toLowerCase();

    for (final prop in props) {
      final value = readPropValue(prop);
      if (value == null) continue;

      switch (prop.type) {
        case ComponentPropType.text:
        case ComponentPropType.richText:
          final textFallbacks = <String>{
            idLower,
            if (nameLower != null && nameLower.isNotEmpty) nameLower,
            if (resolvedNode.payload is TextPayload) ...{
              'label',
              'text',
              'content',
            },
          };
          if (!matchesNode(prop, fallbackKeys: textFallbacks)) continue;
          final textStr = value.toString();
          final currentPayload = resolvedNode.payload;
          if (currentPayload is TextPayload) {
            resolvedNode = resolvedNode.copyWith(
              payload: currentPayload.copyWith(text: textStr),
            );
          } else if (currentPayload is ActionButtonPayload) {
            resolvedNode = resolvedNode.copyWith(
              payload: currentPayload.copyWith(label: textStr),
            );
          } else {
            resolvedNode = _withUpdatedAttr(resolvedNode, 'data-text', textStr);
          }
        case ComponentPropType.number:
          final numFallbacks = <String>{
            idLower,
            if (nameLower != null && nameLower.isNotEmpty) nameLower,
          };
          if (!matchesNode(prop, fallbackKeys: numFallbacks)) continue;
          final formatted = formatNumberProp(value);
          if (formatted.isEmpty) continue;
          final currentPayload = resolvedNode.payload;
          if (currentPayload is TextPayload) {
            resolvedNode = resolvedNode.copyWith(
              payload: currentPayload.copyWith(text: formatted),
            );
          } else if (currentPayload is ActionButtonPayload) {
            resolvedNode = resolvedNode.copyWith(
              payload: currentPayload.copyWith(label: formatted),
            );
          } else {
            resolvedNode = _withUpdatedAttr(
              resolvedNode,
              'data-text',
              formatted,
            );
          }
        case ComponentPropType.boolean:
          if (prop.targetNodeId != resolvedNode.id) continue;
          bool? boolVal;
          if (value is bool) {
            boolVal = value;
          } else if (value is String) {
            if (value.toLowerCase() == 'true') boolVal = true;
            if (value.toLowerCase() == 'false') boolVal = false;
          }
          if (boolVal != null) {
            resolvedNode = resolvedNode.copyWith(visible: boolVal);
          }
        case ComponentPropType.link:
          final linkFallbacks = <String>{
            idLower,
            if (nameLower != null && nameLower.isNotEmpty) nameLower,
            if (resolvedNode.payload is LinkPayload) ...{'link', 'href', 'url'},
          };
          if (!matchesNode(prop, fallbackKeys: linkFallbacks)) continue;
          final safeUrl =
              StackiSettingsAttributes.safeLinkDestination(value.toString()) ??
              '';
          var currentPayload = resolvedNode.payload;
          if (currentPayload is LinkPayload) {
            currentPayload = currentPayload.copyWith(url: safeUrl);
          }
          final style = currentPayload.effectiveStackiStyle;
          final attrs = style.settingsAttributes;
          final nextTag =
              attrs.tag.isEmpty &&
                  safeUrl.isNotEmpty &&
                  currentPayload is! LinkPayload
              ? 'a'
              : null;
          resolvedNode = resolvedNode.copyWith(
            payload: currentPayload.withStackiStyle(
              style.copyWith(
                settingsAttributes: attrs.copyWith(
                  tag: nextTag,
                  linkDestination: safeUrl,
                ),
              ),
            ),
          );
        case ComponentPropType.image:
          final imgFallbacks = <String>{
            idLower,
            if (nameLower != null && nameLower.isNotEmpty) nameLower,
            if (resolvedNode.payload is ImagePayload) ...{
              'image',
              'src',
              'photo',
            },
          };
          if (!matchesNode(prop, fallbackKeys: imgFallbacks)) continue;
          final safeImg = safeImageUrl(value.toString());
          final currentPayload = resolvedNode.payload;
          if (currentPayload is ImagePayload) {
            resolvedNode = resolvedNode.copyWith(
              payload: currentPayload.copyWith(url: safeImg),
            );
          }
        case ComponentPropType.id:
          if (prop.targetNodeId != resolvedNode.id) continue;
          final safeId = StackiSettingsAttributes.sanitizeHtmlId(
            value.toString(),
          );
          final currentPayload = resolvedNode.payload;
          final style = currentPayload.effectiveStackiStyle;
          resolvedNode = resolvedNode.copyWith(
            payload: currentPayload.withStackiStyle(
              style.copyWith(
                settingsAttributes: style.settingsAttributes.copyWith(
                  htmlId: safeId,
                ),
              ),
            ),
          );
        case ComponentPropType.altText:
          final altFallbacks = <String>{
            idLower,
            if (nameLower != null && nameLower.isNotEmpty) nameLower,
            if (resolvedNode.payload is ImagePayload) ...{
              'alt',
              'alttext',
              'alt_text',
            },
          };
          if (!matchesNode(prop, fallbackKeys: altFallbacks)) continue;
          final altStr = value.toString().trim();
          final currentPayload = resolvedNode.payload;
          if (currentPayload is ImagePayload) {
            resolvedNode = resolvedNode.copyWith(
              payload: currentPayload.copyWith(
                caption: altStr,
                description: altStr,
              ),
            );
          } else {
            resolvedNode = _withUpdatedAttr(resolvedNode, 'alt', altStr);
          }
        case ComponentPropType.variant:
        case ComponentPropType.instanceSwap:
          break;
      }
    }
    return resolvedNode;
  }

  static CanvasNode _withUpdatedAttr(
    CanvasNode node,
    String key,
    String value,
  ) {
    final payload = node.payload;
    final style = payload.effectiveStackiStyle;
    final attrs = style.settingsAttributes;
    final nextAttrs = [
      for (final entry in attrs.attributes)
        if (entry.key.trim().toLowerCase() != key.toLowerCase()) entry,
      MapEntry(key, value),
    ];
    return node.copyWith(
      payload: payload.withStackiStyle(
        style.copyWith(
          settingsAttributes: attrs.copyWith(attributes: nextAttrs),
        ),
      ),
    );
  }

  static ({bool present, Object? value}) _readValue(
    Map<String, dynamic> values,
    ComponentProperty definition,
  ) {
    if (values.containsKey(definition.id)) {
      return (present: true, value: values[definition.id]);
    }
    if (values.containsKey(definition.name)) {
      return (present: true, value: values[definition.name]);
    }
    return (present: false, value: null);
  }

  String? _storedVariantSelection() {
    final definition = properties
        .where(
          (property) =>
              property.type == ComponentPropType.variant &&
              (property.id.toLowerCase() == 'variant' ||
                  property.name.toLowerCase() == 'variant'),
        )
        .firstOrNull;
    if (definition == null) return null;
    final override = _readValue(overrides, definition);
    if (override.present) return override.value?.toString();
    final value = _readValue(propertyValues, definition);
    if (value.present) return value.value?.toString();
    return definition.defaultValue?.toString();
  }

  static Object? _coerceValue(ComponentProperty definition, Object? value) {
    if (value == null) return null;
    switch (definition.type) {
      case ComponentPropType.boolean:
        if (value is bool) return value;
        if (value is String) {
          if (value.toLowerCase() == 'true') return true;
          if (value.toLowerCase() == 'false') return false;
        }
        return definition.defaultValue is bool
            ? definition.defaultValue
            : value;
      case ComponentPropType.variant:
        final stringValue = value.toString();
        return definition.options.isEmpty ||
                definition.options.contains(stringValue)
            ? stringValue
            : definition.defaultValue;
      case ComponentPropType.instanceSwap:
        final componentId = value.toString();
        return definition.options.isEmpty ||
                definition.options.contains(componentId)
            ? componentId
            : definition.defaultValue;
      case ComponentPropType.link:
        return StackiSettingsAttributes.safeLinkDestination(value.toString()) ??
            '';
      case ComponentPropType.image:
        return safeImageUrl(value.toString());
      case ComponentPropType.number:
        if (value is num) {
          return value.isFinite ? value : definition.defaultValue;
        }
        final parsed = num.tryParse(value.toString().trim());
        return parsed != null && parsed.isFinite
            ? parsed
            : definition.defaultValue;
      case ComponentPropType.id:
        return StackiSettingsAttributes.sanitizeHtmlId(value.toString());
      case ComponentPropType.text:
      case ComponentPropType.richText:
      case ComponentPropType.altText:
        return value.toString();
    }
  }

  static CanvasNode _cloneNodeTree(CanvasNode node) {
    final payload = node.payload;
    final clonedPayload = payload is ComponentPayload
        ? payload.clone()
        : payload.clone();
    return node.copyWith(payload: clonedPayload);
  }

  static const Object _sentinel = Object();
}

class ComponentInstanceFactory {
  const ComponentInstanceFactory._();

  static CanvasNode createInstance(
    CanvasNode master, {
    required Offset origin,
    String? instanceId,
    String Function()? idFactory,
  }) {
    final payload = master.payload;
    if (master.type != NodeType.component || payload is! ComponentPayload) {
      throw ArgumentError.value(master, 'master', 'Node is not a component');
    }
    final makeId = idFactory ?? () => const Uuid().v4();
    final childIds = <String, String>{};
    for (final child in payload.templateChildren) {
      _reserveChildIds(child, childIds, makeId);
    }
    for (final slot in payload.slots) {
      for (final child in slot.fallbackChildren) {
        _reserveChildIds(child, childIds, makeId);
      }
    }
    final nextPayload = payload.copyWith(
      masterComponentId: payload.masterComponentId.isEmpty
          ? master.id
          : payload.masterComponentId,
      isMaster: false,
      overrides: const {},
      properties: payload.properties
          .map(
            (property) => property.copyWith(
              targetNodeId: property.targetNodeId == null
                  ? null
                  : childIds[property.targetNodeId!] ?? property.targetNodeId,
            ),
          )
          .toList(growable: false),
      propertyValues: {
        for (final property in payload.properties)
          property.id: payload.resolvedPropertyValue(property.id),
      },
      slotContent: const {},
      templateChildren: payload.templateChildren
          .map((child) => _remapChild(child, childIds))
          .toList(growable: false),
      slots: payload.slots
          .map(
            (slot) => slot.copyWith(
              fallbackChildren: slot.fallbackChildren
                  .map((child) => _remapChild(child, childIds))
                  .toList(growable: false),
            ),
          )
          .toList(growable: false),
    );
    return master.copyWith(
      id: instanceId ?? makeId(),
      x: origin.dx,
      y: origin.dy,
      payload: nextPayload,
    );
  }

  static Object? resolvedValue(
    ComponentPayload payload,
    String propertyId, {
    DesignTokenSet? designTokens,
    String? mode,
  }) => payload.resolvedPropertyValue(
    propertyId,
    designTokens: designTokens,
    mode: mode,
  );

  static ComponentPayload setPropertyValue(
    ComponentPayload payload,
    String propertyIdOrName,
    Object? value,
  ) {
    final property = payload.property(propertyIdOrName);
    if (property == null) {
      throw ArgumentError.value(propertyIdOrName, 'propertyIdOrName');
    }
    final values = Map<String, dynamic>.from(payload.propertyValues)
      ..remove(property.name)
      ..[property.id] = value;
    return payload.copyWith(propertyValues: values);
  }

  static ComponentPayload setOverride(
    ComponentPayload payload,
    String propertyIdOrName,
    Object? value,
  ) {
    final property = payload.property(propertyIdOrName);
    if (property == null) {
      throw ArgumentError.value(propertyIdOrName, 'propertyIdOrName');
    }
    final overrides = Map<String, dynamic>.from(payload.overrides)
      ..remove(property.name)
      ..[property.id] = value;
    return payload.copyWith(overrides: overrides);
  }

  static ComponentPayload resetOverride(
    ComponentPayload payload,
    String propertyIdOrName,
  ) {
    final property = payload.property(propertyIdOrName);
    if (property == null) {
      throw ArgumentError.value(propertyIdOrName, 'propertyIdOrName');
    }
    final overrides = Map<String, dynamic>.from(payload.overrides)
      ..remove(property.id)
      ..remove(property.name);
    return payload.copyWith(overrides: overrides);
  }

  static ComponentPayload setVariant(
    ComponentPayload payload,
    String? variantId,
  ) => payload.copyWith(variantId: variantId);

  static ComponentPayload setVariantPropertyValue(
    ComponentPayload payload,
    String propertyIdOrName,
    Object? value,
  ) {
    final property = payload.property(propertyIdOrName);
    if (property == null || property.type != ComponentPropType.variant) {
      throw ArgumentError.value(propertyIdOrName, 'propertyIdOrName');
    }

    final selectedVariant = _variantForPropertyValue(payload, property, value);
    if (selectedVariant == null) {
      return setOverride(payload, property.id, value);
    }

    final overrides = Map<String, dynamic>.from(payload.overrides)
      ..remove(property.id)
      ..remove(property.name);
    return payload.copyWith(
      variantId: selectedVariant.id,
      overrides: overrides,
    );
  }

  static ComponentVariant? _variantForPropertyValue(
    ComponentPayload payload,
    ComponentProperty property,
    Object? value, {
    ComponentVariant? preferredVariant,
  }) {
    if (value == null) return null;
    final matchingVariants = payload.variants
        .where(
          (variant) =>
              _variantPropertyValue(variant, property) == value.toString(),
        )
        .toList();
    if (matchingVariants.isEmpty) return null;

    final currentVariant = preferredVariant ?? payload.resolveVariant();
    final otherVariantProperties = payload.properties.where(
      (candidate) =>
          candidate.type == ComponentPropType.variant &&
          candidate.id != property.id,
    );
    matchingVariants.sort((left, right) {
      int score(ComponentVariant variant) {
        var result = 0;
        for (final other in otherVariantProperties) {
          final currentValue = currentVariant == null
              ? null
              : _variantPropertyValue(currentVariant, other);
          if (currentValue != null &&
              _variantPropertyValue(variant, other) == currentValue) {
            result++;
          }
        }
        return result;
      }

      final scoreDifference = score(right).compareTo(score(left));
      if (scoreDifference != 0) return scoreDifference;
      if (left.id == currentVariant?.id) return -1;
      if (right.id == currentVariant?.id) return 1;
      if (left.isDefault != right.isDefault) {
        return left.isDefault ? -1 : 1;
      }
      return 0;
    });
    return matchingVariants.first;
  }

  static List<CanvasNode> _preserveNestedOverrides(
    List<CanvasNode> next,
    List<CanvasNode> previous,
  ) {
    return next
        .map((node) {
          final old = previous
              .where((candidate) => candidate.id == node.id)
              .firstOrNull;
          final payload = node.payload;
          final oldPayload = old?.payload;
          if (payload is! ComponentPayload ||
              oldPayload is! ComponentPayload ||
              payload.masterComponentId != oldPayload.masterComponentId) {
            return node;
          }
          final children = _preserveNestedOverrides(
            payload.templateChildren,
            oldPayload.templateChildren,
          );
          final slots = payload.slots
              .map((slot) {
                final oldSlot = oldPayload.slots
                    .where((candidate) => candidate.id == slot.id)
                    .firstOrNull;
                return slot.copyWith(
                  fallbackChildren: _preserveNestedOverrides(
                    slot.fallbackChildren,
                    oldSlot?.fallbackChildren ?? const [],
                  ),
                );
              })
              .toList(growable: false);
          return node.copyWith(
            payload: payload.copyWith(
              templateChildren: children,
              slots: slots,
              overrides: {
                ...payload.overrides,
                ..._preservedOverrides(oldPayload, payload.properties),
              },
              variantId: oldPayload.variantId,
              slotContent: {
                for (final entry in oldPayload.slotContent.entries)
                  if (slots.any((slot) => slot.id == entry.key))
                    entry.key: entry.value,
              },
            ),
          );
        })
        .toList(growable: false);
  }

  static CanvasNode synchronizeInstance(
    CanvasNode instance, {
    required CanvasNode master,
    Iterable<CanvasNode> availableMasters = const [],
    String Function()? idFactory,
  }) {
    final instancePayload = instance.payload;
    final masterPayload = master.payload;
    if (instance.type != NodeType.component ||
        instancePayload is! ComponentPayload ||
        master.type != NodeType.component ||
        masterPayload is! ComponentPayload ||
        instance.id == master.id) {
      return instance;
    }

    final makeId = idFactory ?? () => const Uuid().v4();
    final childIds = <String, String>{};
    _reserveStableChildIds(
      masterPayload.templateChildren,
      instancePayload.templateChildren,
      childIds,
      makeId,
    );
    for (final slot in masterPayload.slots) {
      final previousSlot = instancePayload.slots
          .where((candidate) => candidate.id == slot.id)
          .firstOrNull;
      _reserveStableChildIds(
        slot.fallbackChildren,
        previousSlot?.fallbackChildren ?? const [],
        childIds,
        makeId,
      );
    }

    final properties = _remapPropertyTargets(
      masterPayload.properties,
      childIds,
    );
    final overrides = _preservedOverrides(instancePayload, properties);
    final previousVariant = instancePayload.variantId == null
        ? null
        : instancePayload.resolveVariant();
    final variantId = previousVariant == null
        ? null
        : masterPayload.variants
              .where(
                (variant) =>
                    variant.id == instancePayload.variantId ||
                    variant.name == previousVariant.name,
              )
              .firstOrNull
              ?.id;
    final slotIds = masterPayload.slots.map((slot) => slot.id).toSet();
    final nextPayload = masterPayload.copyWith(
      masterComponentId: masterPayload.masterComponentId.isEmpty
          ? master.id
          : masterPayload.masterComponentId,
      isMaster: false,
      properties: properties,
      propertyValues: {
        for (final property in masterPayload.properties)
          property.id:
              masterPayload.propertyValues[property.id] ??
              masterPayload.propertyValues[property.name] ??
              property.defaultValue,
      },
      overrides: overrides,
      variantId: variantId,
      templateChildren: _preserveNestedOverrides(
        masterPayload.templateChildren
            .map((child) => _remapChild(child, childIds))
            .toList(growable: false),
        instancePayload.templateChildren,
      ),
      slots: masterPayload.slots
          .map(
            (slot) => slot.copyWith(
              fallbackChildren: _preserveNestedOverrides(
                slot.fallbackChildren
                    .map((child) => _remapChild(child, childIds))
                    .toList(growable: false),
                instancePayload.slots
                        .where((previous) => previous.id == slot.id)
                        .firstOrNull
                        ?.fallbackChildren ??
                    const [],
              ),
            ),
          )
          .toList(growable: false),
      slotContent: {
        for (final entry in instancePayload.slotContent.entries)
          if (slotIds.contains(entry.key))
            entry.key: entry.value
                .map(ComponentPayload._cloneNodeTree)
                .toList(growable: false),
      },
    );

    var resolvedPayload = nextPayload;
    for (final property in properties.where(
      (property) => property.type == ComponentPropType.instanceSwap,
    )) {
      final selectedId = resolvedPayload
          .resolvedPropertyValue(property.id)
          ?.toString();
      if (selectedId == null || property.targetNodeId == null) continue;
      final replacement = _masterForId(availableMasters, selectedId);
      if (replacement == null) continue;
      final currentTarget = _findTemplateNode(
        resolvedPayload,
        property.targetNodeId!,
      );
      final currentPayload = currentTarget?.payload;
      if (currentPayload is ComponentPayload &&
          currentPayload.masterComponentId == componentId(replacement)) {
        continue;
      }
      final previousTarget = _findTemplateNode(
        instancePayload,
        property.targetNodeId!,
      );
      final previousPayload = previousTarget?.payload;
      if (previousTarget != null &&
          previousPayload is ComponentPayload &&
          !previousPayload.isMaster &&
          previousPayload.masterComponentId == componentId(replacement)) {
        resolvedPayload = _replaceTemplateNode(
          resolvedPayload,
          property.targetNodeId!,
          synchronizeInstance(
            previousTarget,
            master: replacement,
            availableMasters: availableMasters,
            idFactory: makeId,
          ),
        );
      } else {
        resolvedPayload = replaceNestedComponent(
          resolvedPayload,
          targetNodeId: property.targetNodeId!,
          master: replacement,
        );
      }
    }

    return master.copyWith(
      id: instance.id,
      x: instance.x,
      y: instance.y,
      width: instance.width,
      height: instance.height,
      rotation: instance.rotation,
      opacity: instance.opacity,
      zIndex: instance.zIndex,
      visible: instance.visible,
      locked: instance.locked,
      layerColor: instance.layerColor,
      parentId: instance.parentId,
      pageId: instance.pageId,
      name: masterPayload.componentName,
      pins: instance.pins,
      constraints: instance.constraints,
      payload: resolvedPayload,
    );
  }

  static CanvasNode swapInstance(
    CanvasNode instance, {
    required CanvasNode master,
    Iterable<CanvasNode> availableMasters = const [],
  }) {
    final previousPayload = instance.payload;
    final masterPayload = master.payload;
    if (instance.type != NodeType.component ||
        previousPayload is! ComponentPayload ||
        master.type != NodeType.component ||
        masterPayload is! ComponentPayload ||
        !masterPayload.isMaster) {
      return instance;
    }

    final swapped = createInstance(
      master,
      origin: Offset(instance.x, instance.y),
      instanceId: instance.id,
    );
    final swappedPayload = swapped.payload as ComponentPayload;
    final overrides = <String, dynamic>{};
    for (final property in swappedPayload.properties) {
      final previousProperty =
          previousPayload.property(property.id) ??
          previousPayload.properties
              .where(
                (candidate) =>
                    candidate.name.trim().toLowerCase() ==
                    property.name.trim().toLowerCase(),
              )
              .firstOrNull;
      if (previousProperty == null || previousProperty.type != property.type) {
        continue;
      }
      final previousOverride = ComponentPayload._readValue(
        previousPayload.overrides,
        previousProperty,
      );
      if (!previousOverride.present) continue;
      final value = ComponentPayload._coerceValue(
        property,
        previousOverride.value,
      );
      if (value != null) overrides[property.id] = value;
    }

    var nextPayload = swappedPayload.copyWith(
      overrides: overrides,
      variantId: _matchingVariantId(previousPayload, swappedPayload),
    );
    for (final property in nextPayload.properties.where(
      (property) => property.type == ComponentPropType.instanceSwap,
    )) {
      final selectedId = nextPayload
          .resolvedPropertyValue(property.id)
          ?.toString();
      if (selectedId == null || property.targetNodeId == null) continue;
      final replacement = _masterForId(availableMasters, selectedId);
      if (replacement == null) continue;
      nextPayload = replaceNestedComponent(
        nextPayload,
        targetNodeId: property.targetNodeId!,
        master: replacement,
      );
    }

    return swapped.copyWith(
      rotation: instance.rotation,
      opacity: instance.opacity,
      zIndex: instance.zIndex,
      visible: instance.visible,
      locked: instance.locked,
      layerColor: instance.layerColor,
      parentId: instance.parentId,
      pageId: instance.pageId,
      pins: instance.pins,
      constraints: instance.constraints,
      payload: nextPayload,
    );
  }

  /// Resets all overrides, active variant, slot content, and restores default
  /// property values on [payload] without requiring a separate master node.
  static ComponentPayload resetAllProps(
    ComponentPayload payload, {
    ComponentPayload? master,
  }) {
    final source = master ?? payload;
    final restoredValues = <String, dynamic>{
      for (final prop in source.properties)
        prop.id: source.propertyValues.containsKey(prop.id)
            ? source.propertyValues[prop.id]
            : (source.propertyValues.containsKey(prop.name)
                  ? source.propertyValues[prop.name]
                  : prop.defaultValue),
    };
    return payload.copyWith(
      overrides: const {},
      variantId: null,
      slotContent: const {},
      propertyValues: master != null
          ? restoredValues
          : {for (final prop in payload.properties) prop.id: prop.defaultValue},
    );
  }

  static CanvasNode resetInstance(
    CanvasNode instance, {
    required CanvasNode master,
    Iterable<CanvasNode> availableMasters = const [],
  }) {
    final payload = instance.payload;
    if (payload is! ComponentPayload) return instance;
    final clearedInstance = instance.copyWith(
      payload: payload.copyWith(
        overrides: const {},
        variantId: null,
        slotContent: const {},
      ),
    );
    return synchronizeInstance(
      clearedInstance,
      master: master,
      availableMasters: availableMasters,
    );
  }

  static CanvasNode resetInstanceProperty(
    CanvasNode instance, {
    required CanvasNode master,
    required String propertyIdOrName,
    Iterable<CanvasNode> availableMasters = const [],
  }) {
    final payload = instance.payload;
    if (payload is! ComponentPayload) return instance;
    final property = payload.property(propertyIdOrName);
    if (property == null) return instance;
    final nextOverrides = Map<String, dynamic>.from(payload.overrides)
      ..remove(property.id)
      ..remove(property.name);
    var nextPayload = payload.copyWith(overrides: nextOverrides);
    if (property.type == ComponentPropType.variant &&
        master.payload is ComponentPayload) {
      final masterPayload = master.payload as ComponentPayload;
      final selectedVariant = _variantForPropertyValue(
        masterPayload,
        property,
        masterPayload.resolvedPropertyValue(property.id),
        preferredVariant: payload.resolveVariant(),
      );
      nextPayload = nextPayload.copyWith(
        variantId: selectedVariant?.id ?? masterPayload.resolveVariant()?.id,
      );
    }
    final clearedInstance = instance.copyWith(payload: nextPayload);
    return synchronizeInstance(
      clearedInstance,
      master: master,
      availableMasters: availableMasters,
    );
  }

  static ComponentPayload replaceNestedComponent(
    ComponentPayload payload, {
    required String targetNodeId,
    required CanvasNode master,
  }) {
    final target = _findTemplateNode(payload, targetNodeId);
    if (target == null ||
        target.type != NodeType.component ||
        target.payload is! ComponentPayload) {
      return payload;
    }
    final replacement =
        createInstance(
          master,
          origin: Offset(target.x, target.y),
          instanceId: target.id,
        ).copyWith(
          zIndex: target.zIndex,
          parentId: target.parentId,
          pageId: target.pageId,
          name: (master.payload as ComponentPayload).componentName,
        );
    return _replaceTemplateNode(payload, target.id, replacement);
  }

  static List<CanvasNode> materializedChildren(CanvasNode instance) {
    final payload = instance.payload;
    if (payload is! ComponentPayload) return const [];
    final children = <CanvasNode>[];
    var zIndex = instance.zIndex + 1;

    void materializeGroup(List<CanvasNode> source, Offset origin) {
      final sourceIds = source.map((child) => child.id).toSet();
      for (final child in source) {
        final parentId = child.parentId;
        children.add(
          resolveChildForRendering(child, payload).copyWith(
            x: origin.dx + child.x,
            y: origin.dy + child.y,
            zIndex: zIndex++,
            parentId: parentId != null && sourceIds.contains(parentId)
                ? parentId
                : instance.id,
            pageId: instance.pageId,
          ),
        );
      }
    }

    materializeGroup(payload.templateChildren, Offset(instance.x, instance.y));
    for (final slot in payload.slots) {
      materializeGroup(
        payload.resolvedSlotChildren(slot.id),
        Offset(instance.x + slot.x, instance.y + slot.y),
      );
    }
    return children;
  }

  static String? _variantPropertyValue(
    ComponentVariant variant,
    ComponentProperty property,
  ) {
    final value = variant.propertyValues.containsKey(property.id)
        ? variant.propertyValues[property.id]
        : variant.propertyValues[property.name];
    return value?.toString();
  }

  static CanvasNode resolveChildForRendering(
    CanvasNode child,
    ComponentPayload component, {
    DesignTokenSet? designTokens,
  }) {
    var resolvedNode = ComponentPayload.applyPropsToTemplateNode(
      child,
      component.resolvedPropertyValues(designTokens: designTokens),
      component.properties,
    );
    final childPayload = resolvedNode.payload;
    if (childPayload is TextPayload) {
      final color = _componentColor(
        component.resolvedTargetValue(
          '${child.id}.color',
          designTokens: designTokens,
        ),
      );
      if (color != null) {
        resolvedNode = resolvedNode.copyWith(
          payload: childPayload.copyWith(color: color),
        );
      }
    } else if (childPayload is ShapePayload) {
      final fill = _componentColor(
        component.resolvedTargetValue(
          '${child.id}.fill',
          designTokens: designTokens,
        ),
      );
      final stroke = _componentColor(
        component.resolvedTargetValue(
          '${child.id}.stroke',
          designTokens: designTokens,
        ),
      );
      final label = component.resolvedTargetValue(
        '${child.id}.label',
        designTokens: designTokens,
      );
      resolvedNode = resolvedNode.copyWith(
        payload: childPayload.copyWith(
          fill: fill,
          stroke: stroke,
          label: label?.toString(),
        ),
      );
    }

    final hasBoolProp = component.properties.any(
      (property) =>
          property.type == ComponentPropType.boolean &&
          property.targetNodeId == child.id,
    );
    final visible = hasBoolProp
        ? null
        : _componentBool(
            component.resolvedTargetValue(
              '${child.id}.visible',
              designTokens: designTokens,
            ),
          );
    final opacity = _componentNumber(
      component.resolvedTargetValue(
        '${child.id}.opacity',
        designTokens: designTokens,
      ),
    );
    if (opacity != null || visible != null) {
      resolvedNode = resolvedNode.copyWith(
        opacity: opacity?.clamp(0.0, 1.0),
        visible: visible,
      );
    }
    return resolvedNode;
  }

  static ComponentPayload setTokenBinding(
    ComponentPayload payload,
    String target,
    String? tokenId,
  ) {
    final property = payload.property(target);
    final canonicalTarget = property?.id ?? target;
    final bindings = Map<String, String>.from(payload.tokenBindings);
    if (tokenId == null || tokenId.trim().isEmpty) {
      bindings.remove(canonicalTarget);
    } else {
      bindings[canonicalTarget] = tokenId.trim();
    }
    return payload.copyWith(tokenBindings: bindings);
  }

  static ComponentPayload setSlotContent(
    ComponentPayload payload,
    String slotId,
    Iterable<CanvasNode> content,
  ) {
    final slot = payload.slots
        .where((candidate) => candidate.id == slotId)
        .firstOrNull;
    if (slot == null) throw ArgumentError.value(slotId, 'slotId');
    final nodes = content.toList(growable: false);
    if (slot.allowedNodeTypes.isNotEmpty &&
        nodes.any((node) => !slot.allowedNodeTypes.contains(node.type))) {
      throw ArgumentError.value(
        content,
        'content',
        'Slot contains a disallowed node type',
      );
    }
    return payload.copyWith(
      slotContent: {
        ...payload.slotContent,
        slotId: nodes
            .map(ComponentPayload._cloneNodeTree)
            .toList(growable: false),
      },
    );
  }

  static ComponentPayload clearSlotContent(
    ComponentPayload payload,
    String slotId,
  ) {
    if (!payload.slots.any((slot) => slot.id == slotId)) {
      throw ArgumentError.value(slotId, 'slotId');
    }
    final content = Map<String, List<CanvasNode>>.from(payload.slotContent)
      ..remove(slotId);
    return payload.copyWith(slotContent: content);
  }

  static void _reserveStableChildIds(
    List<CanvasNode> sourceChildren,
    List<CanvasNode> previousChildren,
    Map<String, String> childIds,
    String Function() makeId,
  ) {
    final usedIds = <String>{};
    for (final sourceChild in sourceChildren) {
      final sourceName = sourceChild.name?.trim().toLowerCase() ?? '';
      final previousChild = previousChildren
          .where(
            (candidate) =>
                !usedIds.contains(candidate.id) &&
                candidate.type == sourceChild.type &&
                (sourceName.isEmpty ||
                    candidate.name?.trim().toLowerCase() == sourceName),
          )
          .firstOrNull;
      if (previousChild != null) usedIds.add(previousChild.id);
      childIds[sourceChild.id] = previousChild?.id ?? makeId();

      final sourcePayload = sourceChild.payload;
      if (sourcePayload is! ComponentPayload) continue;
      final previousPayload = previousChild?.payload;
      final previousComponent = previousPayload is ComponentPayload
          ? previousPayload
          : null;
      _reserveStableChildIds(
        sourcePayload.templateChildren,
        previousComponent?.templateChildren ?? const [],
        childIds,
        makeId,
      );
      for (final slot in sourcePayload.slots) {
        final previousSlot = previousComponent?.slots
            .where((candidate) => candidate.id == slot.id)
            .firstOrNull;
        _reserveStableChildIds(
          slot.fallbackChildren,
          previousSlot?.fallbackChildren ?? const [],
          childIds,
          makeId,
        );
      }
    }
  }

  static List<ComponentProperty> _remapPropertyTargets(
    List<ComponentProperty> properties,
    Map<String, String> childIds,
  ) => properties
      .map(
        (property) => property.copyWith(
          targetNodeId: property.targetNodeId == null
              ? null
              : childIds[property.targetNodeId!] ?? property.targetNodeId,
        ),
      )
      .toList(growable: false);

  static Map<String, dynamic> _preservedOverrides(
    ComponentPayload previous,
    List<ComponentProperty> nextProperties,
  ) {
    final propertyKeys = <String>{
      for (final property in previous.properties) property.id,
      for (final property in previous.properties) property.name,
    };
    final result = <String, dynamic>{
      for (final entry in previous.overrides.entries)
        if (!propertyKeys.contains(entry.key)) entry.key: entry.value,
    };
    for (final property in nextProperties) {
      final previousProperty =
          previous.property(property.id) ??
          previous.properties
              .where(
                (candidate) =>
                    candidate.name.trim().toLowerCase() ==
                    property.name.trim().toLowerCase(),
              )
              .firstOrNull;
      if (previousProperty == null || previousProperty.type != property.type) {
        continue;
      }
      final override = ComponentPayload._readValue(
        previous.overrides,
        previousProperty,
      );
      if (!override.present) continue;
      final value = ComponentPayload._coerceValue(property, override.value);
      if (value != null) result[property.id] = value;
    }
    return result;
  }

  static String? _matchingVariantId(
    ComponentPayload previous,
    ComponentPayload next,
  ) {
    final selectedId = previous.variantId;
    if (selectedId == null) return null;
    final previousVariant = previous.resolveVariant();
    return next.variants
        .where(
          (variant) =>
              variant.id == selectedId ||
              (previousVariant != null && variant.name == previousVariant.name),
        )
        .firstOrNull
        ?.id;
  }

  static String componentId(CanvasNode node) {
    final payload = node.payload;
    if (payload is ComponentPayload &&
        payload.masterComponentId.trim().isNotEmpty) {
      return payload.masterComponentId;
    }
    return node.id;
  }

  static CanvasNode? _masterForId(
    Iterable<CanvasNode> masters,
    String componentId,
  ) => masters
      .where(
        (node) =>
            node.type == NodeType.component &&
            node.payload is ComponentPayload &&
            (node.payload as ComponentPayload).isMaster &&
            (node.id == componentId ||
                ComponentInstanceFactory.componentId(node) == componentId),
      )
      .firstOrNull;

  static CanvasNode? _findTemplateNode(
    ComponentPayload payload,
    String nodeId,
  ) {
    final candidates = <CanvasNode>[
      ...payload.templateChildren,
      for (final slot in payload.slots) ...slot.fallbackChildren,
      for (final children in payload.slotContent.values) ...children,
    ];
    for (final candidate in candidates) {
      final found = _findNestedNode(candidate, nodeId);
      if (found != null) return found;
    }
    return null;
  }

  static CanvasNode? _findNestedNode(CanvasNode node, String nodeId) {
    if (node.id == nodeId) return node;
    final payload = node.payload;
    if (payload is! ComponentPayload) return null;
    for (final child in payload.templateChildren) {
      final found = _findNestedNode(child, nodeId);
      if (found != null) return found;
    }
    for (final slot in payload.slots) {
      for (final child in slot.fallbackChildren) {
        final found = _findNestedNode(child, nodeId);
        if (found != null) return found;
      }
    }
    for (final children in payload.slotContent.values) {
      for (final child in children) {
        final found = _findNestedNode(child, nodeId);
        if (found != null) return found;
      }
    }
    return null;
  }

  static ComponentPayload _replaceTemplateNode(
    ComponentPayload payload,
    String nodeId,
    CanvasNode replacement,
  ) {
    List<CanvasNode> replaceChildren(List<CanvasNode> children) => children
        .map((child) {
          if (child.id == nodeId) return replacement;
          final childPayload = child.payload;
          if (childPayload is! ComponentPayload) return child;
          return child.copyWith(
            payload: _replaceTemplateNode(childPayload, nodeId, replacement),
          );
        })
        .toList(growable: false);

    return payload.copyWith(
      templateChildren: replaceChildren(payload.templateChildren),
      slots: payload.slots
          .map(
            (slot) => slot.copyWith(
              fallbackChildren: replaceChildren(slot.fallbackChildren),
            ),
          )
          .toList(growable: false),
      slotContent: {
        for (final entry in payload.slotContent.entries)
          entry.key: replaceChildren(entry.value),
      },
    );
  }

  static Map<String, Map<String, Object?>> _nestedPropertyChanges(
    ComponentPayload instance,
    ComponentPayload master,
  ) {
    if (!master.exposeNestedInstances || !instance.exposeNestedInstances) {
      return {};
    }
    final ids = <String, String>{};
    _reserveStableChildIds(
      master.templateChildren,
      instance.templateChildren,
      ids,
      () => '',
    );
    for (final slot in master.slots) {
      final previous = instance.slots
          .where((candidate) => candidate.id == slot.id)
          .firstOrNull;
      _reserveStableChildIds(
        slot.fallbackChildren,
        previous?.fallbackChildren ?? const [],
        ids,
        () => '',
      );
    }
    final result = <String, Map<String, Object?>>{};
    for (final source in exposedNestedInstances(master)) {
      final sourcePayload = source.payload as ComponentPayload;
      final instanceId = ids[source.id];
      if (instanceId == null || instanceId.isEmpty) continue;
      final nested = _findTemplateNode(instance, instanceId);
      final payload = nested?.payload;
      if (payload is! ComponentPayload ||
          payload.masterComponentId != sourcePayload.masterComponentId) {
        continue;
      }
      for (final property in sourcePayload.properties) {
        final instanceProperty = payload.property(property.id);
        if (instanceProperty == null ||
            instanceProperty.type != property.type) {
          continue;
        }
        final value = payload.resolvedPropertyValue(property.id);
        if (value != sourcePayload.resolvedPropertyValue(property.id) &&
            value != null) {
          result.putIfAbsent(source.id, () => {})[property.id] = value;
        }
      }
    }
    return result;
  }

  static bool hasNestedInstanceChanges(
    ComponentPayload instance,
    ComponentPayload master,
  ) => _nestedPropertyChanges(instance, master).isNotEmpty;

  static CanvasNode rebaseNestedInstanceOverrides(
    CanvasNode instance, {
    required CanvasNode previousMaster,
    required CanvasNode nextMaster,
  }) {
    final originalPayload = instance.payload;
    final oldMaster = previousMaster.payload;
    final newMaster = nextMaster.payload;
    if (originalPayload is! ComponentPayload ||
        oldMaster is! ComponentPayload ||
        newMaster is! ComponentPayload ||
        !oldMaster.exposeNestedInstances) {
      return instance;
    }
    var instancePayload = originalPayload;
    final ids = <String, String>{};
    _reserveStableChildIds(
      oldMaster.templateChildren,
      instancePayload.templateChildren,
      ids,
      () => '',
    );
    for (final slot in oldMaster.slots) {
      final previous = instancePayload.slots
          .where((candidate) => candidate.id == slot.id)
          .firstOrNull;
      _reserveStableChildIds(
        slot.fallbackChildren,
        previous?.fallbackChildren ?? const [],
        ids,
        () => '',
      );
    }
    for (final source in exposedNestedInstances(oldMaster)) {
      final old = source.payload as ComponentPayload;
      final next = _findTemplateNode(newMaster, source.id)?.payload;
      final node = _findTemplateNode(instancePayload, ids[source.id] ?? '');
      final current = node?.payload;
      if (next is! ComponentPayload ||
          node == null ||
          current is! ComponentPayload ||
          current.masterComponentId != old.masterComponentId ||
          next.masterComponentId != old.masterComponentId) {
        continue;
      }
      var updated = current;
      for (final property in old.properties) {
        final nextProperty = next.property(property.id);
        if (nextProperty == null ||
            current.property(property.id)?.type != property.type ||
            nextProperty.type != property.type) {
          continue;
        }
        if (current.resolvedPropertyValue(property.id) ==
            old.resolvedPropertyValue(property.id)) {
          updated = resetOverride(updated, property.id);
          if (property.type == ComponentPropType.variant) {
            updated = updated.copyWith(variantId: next.variantId);
          }
        }
      }
      instancePayload = _replaceTemplateNode(
        instancePayload,
        node.id,
        node.copyWith(payload: updated),
      );
    }
    return instance.copyWith(payload: instancePayload);
  }

  static ({CanvasNode master, CanvasNode instance}) pushChangesToMaster({
    required CanvasNode instance,
    required CanvasNode master,
    Iterable<CanvasNode> availableMasters = const [],
  }) {
    final instancePayload = instance.payload;
    final masterPayload = master.payload;
    if (instance.type != NodeType.component ||
        instancePayload is! ComponentPayload ||
        instancePayload.isMaster ||
        master.type != NodeType.component ||
        masterPayload is! ComponentPayload ||
        !masterPayload.isMaster) {
      return (master: master, instance: instance);
    }

    final nextPropertyValues = Map<String, dynamic>.from(
      masterPayload.propertyValues,
    );
    for (final property in masterPayload.properties) {
      final resolved = instancePayload.resolvedPropertyValue(property.id);
      if (resolved != null) {
        nextPropertyValues
          ..remove(property.name)
          ..[property.id] = resolved;
      }
    }

    final activeVariant = instancePayload.resolveVariant();
    final nextVariants = masterPayload.variants
        .map((variant) {
          if (activeVariant == null || variant.id != activeVariant.id) {
            return variant;
          }
          final mergedVariantValues = Map<String, dynamic>.from(
            variant.propertyValues,
          );
          for (final property in masterPayload.properties) {
            final override = ComponentPayload._readValue(
              instancePayload.overrides,
              property,
            );
            if (override.present) {
              mergedVariantValues
                ..remove(property.name)
                ..[property.id] = override.value;
            }
          }
          return variant.copyWith(propertyValues: mergedVariantValues);
        })
        .toList(growable: false);

    var nextMasterPayload = masterPayload.copyWith(
      propertyValues: nextPropertyValues,
      variants: nextVariants,
      slots: masterPayload.slots
          .map((slot) {
            final content = instancePayload.slotContent[slot.id];
            return content == null
                ? slot
                : slot.copyWith(
                    fallbackChildren: content
                        .map(ComponentPayload._cloneNodeTree)
                        .toList(growable: false),
                  );
          })
          .toList(growable: false),
    );

    for (final property in nextMasterPayload.properties.where(
      (candidate) => candidate.type == ComponentPropType.instanceSwap,
    )) {
      final selectedId = nextMasterPayload
          .resolvedPropertyValue(property.id)
          ?.toString();
      if (selectedId == null || property.targetNodeId == null) continue;
      final swapMaster = _masterForId(availableMasters, selectedId);
      if (swapMaster == null) continue;
      final existing = _findTemplateNode(
        nextMasterPayload,
        property.targetNodeId!,
      );
      if (existing?.payload is ComponentPayload &&
          componentId(existing!) == componentId(swapMaster)) {
        continue;
      }
      nextMasterPayload = replaceNestedComponent(
        nextMasterPayload,
        targetNodeId: property.targetNodeId!,
        master: swapMaster,
      );
    }

    final nestedChanges = _nestedPropertyChanges(
      instancePayload,
      nextMasterPayload,
    );
    final childIds = <String, String>{};
    _reserveStableChildIds(
      nextMasterPayload.templateChildren,
      instancePayload.templateChildren,
      childIds,
      () => '',
    );
    for (final slot in nextMasterPayload.slots) {
      final previous = instancePayload.slots
          .where((candidate) => candidate.id == slot.id)
          .firstOrNull;
      _reserveStableChildIds(
        slot.fallbackChildren,
        previous?.fallbackChildren ?? const [],
        childIds,
        () => '',
      );
    }
    var clearedPayload = instancePayload.copyWith(
      overrides: const {},
      slotContent: const {},
    );
    for (final entry in nestedChanges.entries) {
      final masterNode = _findTemplateNode(nextMasterPayload, entry.key);
      final instanceNode = _findTemplateNode(
        clearedPayload,
        childIds[entry.key] ?? '',
      );
      if (masterNode == null || instanceNode == null) continue;
      var masterNested = masterNode.payload as ComponentPayload;
      var instanceNested = instanceNode.payload as ComponentPayload;
      for (final change in entry.value.entries) {
        final property = masterNested.property(change.key)!;
        masterNested = property.type == ComponentPropType.variant
            ? setVariantPropertyValue(masterNested, property.id, change.value)
            : setOverride(masterNested, property.id, change.value);
        instanceNested = resetOverride(instanceNested, property.id);
        if (property.type == ComponentPropType.variant) {
          instanceNested = instanceNested.copyWith(
            variantId: masterNested.variantId,
          );
        }
      }
      for (final swap in masterNested.properties.where(
        (property) => property.type == ComponentPropType.instanceSwap,
      )) {
        final selectedId = masterNested
            .resolvedPropertyValue(swap.id)
            ?.toString();
        final targetId = swap.targetNodeId;
        if (selectedId == null || targetId == null) continue;
        final replacement = _masterForId(availableMasters, selectedId);
        final target = _findTemplateNode(masterNested, targetId);
        if (replacement != null &&
            (target == null ||
                componentId(target) != componentId(replacement))) {
          masterNested = replaceNestedComponent(
            masterNested,
            targetNodeId: targetId,
            master: replacement,
          );
        }
      }
      nextMasterPayload = _replaceTemplateNode(
        nextMasterPayload,
        masterNode.id,
        masterNode.copyWith(payload: masterNested),
      );
      clearedPayload = _replaceTemplateNode(
        clearedPayload,
        instanceNode.id,
        instanceNode.copyWith(payload: instanceNested),
      );
    }
    final updatedMaster = master.copyWith(payload: nextMasterPayload);
    final clearedInstance = instance.copyWith(payload: clearedPayload);
    final syncedInstance = synchronizeInstance(
      clearedInstance,
      master: updatedMaster,
      availableMasters: availableMasters,
    );
    return (master: updatedMaster, instance: syncedInstance);
  }

  static List<CanvasNode> exposedNestedInstances(ComponentPayload payload) {
    if (!payload.exposeNestedInstances) return const [];
    final result = <CanvasNode>[];
    final visited = <String>{};
    void visit(CanvasNode node) {
      if (!visited.add(node.id)) return;
      final nodePayload = node.payload;
      if (node.type == NodeType.component && nodePayload is ComponentPayload) {
        result.add(node);
        if (nodePayload.exposeNestedInstances) {
          for (final child in nodePayload.templateChildren) {
            visit(child);
          }
        }
      }
    }

    for (final child in payload.templateChildren) {
      visit(child);
    }
    for (final slot in payload.slots) {
      for (final child in payload.resolvedSlotChildren(slot.id)) {
        visit(child);
      }
    }
    return result;
  }

  static ComponentPayload updateNestedInstanceProperty(
    ComponentPayload payload, {
    required String nestedNodeId,
    required String propertyIdOrName,
    required Object? value,
    Iterable<CanvasNode> availableMasters = const [],
  }) {
    final nested = _findTemplateNode(payload, nestedNodeId);
    final nestedPayload = nested?.payload;
    if (nested == null ||
        nested.type != NodeType.component ||
        nestedPayload is! ComponentPayload) {
      return payload;
    }
    final property = nestedPayload.property(propertyIdOrName);
    if (property == null) return payload;
    var updatedNestedPayload = property.type == ComponentPropType.variant
        ? setVariantPropertyValue(nestedPayload, property.id, value)
        : setOverride(nestedPayload, property.id, value);
    if (property.type == ComponentPropType.instanceSwap &&
        property.targetNodeId != null &&
        value != null) {
      final swapMaster = _masterForId(availableMasters, value.toString());
      if (swapMaster != null) {
        updatedNestedPayload = replaceNestedComponent(
          updatedNestedPayload,
          targetNodeId: property.targetNodeId!,
          master: swapMaster,
        );
      }
    }
    return _replaceTemplateNode(
      payload,
      nested.id,
      nested.copyWith(payload: updatedNestedPayload),
    );
  }

  static ComponentPayload resetNestedInstanceProperty(
    ComponentPayload payload, {
    required String nestedNodeId,
    required String propertyIdOrName,
    Iterable<CanvasNode> availableMasters = const [],
  }) {
    final nested = _findTemplateNode(payload, nestedNodeId);
    final nestedPayload = nested?.payload;
    if (nested == null ||
        nested.type != NodeType.component ||
        nestedPayload is! ComponentPayload) {
      return payload;
    }
    final nestedMaster = _masterForId(
      availableMasters,
      nestedPayload.masterComponentId,
    );
    final updatedNested = nestedMaster != null
        ? resetInstanceProperty(
            nested,
            master: nestedMaster,
            propertyIdOrName: propertyIdOrName,
            availableMasters: availableMasters,
          )
        : nested.copyWith(
            payload: resetOverride(nestedPayload, propertyIdOrName),
          );
    return _replaceTemplateNode(payload, nested.id, updatedNested);
  }

  static Color? _componentColor(Object? value) {
    if (value is Color) return value;
    if (value is num) return Color(value.toInt());
    if (value is! String) return null;
    var hex = value.trim().replaceFirst('#', '');
    if (hex.length == 6) hex = 'FF$hex';
    final parsed = int.tryParse(hex, radix: 16);
    return parsed == null ? null : Color(parsed);
  }

  static bool? _componentBool(Object? value) {
    if (value is bool) return value;
    if (value is String) {
      if (value.toLowerCase() == 'true') return true;
      if (value.toLowerCase() == 'false') return false;
    }
    return null;
  }

  static double? _componentNumber(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  static void _reserveChildIds(
    CanvasNode child,
    Map<String, String> childIds,
    String Function() makeId,
  ) {
    childIds.putIfAbsent(child.id, makeId);
    final payload = child.payload;
    if (payload is ComponentPayload) {
      for (final nested in payload.templateChildren) {
        _reserveChildIds(nested, childIds, makeId);
      }
      for (final slot in payload.slots) {
        for (final nested in slot.fallbackChildren) {
          _reserveChildIds(nested, childIds, makeId);
        }
      }
    }
  }

  static CanvasNode _remapChild(
    CanvasNode child,
    Map<String, String> childIds,
  ) {
    final childPayload = child.payload;
    final remappedPayload = childPayload is ComponentPayload
        ? childPayload.copyWith(
            properties: childPayload.properties
                .map(
                  (property) => property.copyWith(
                    targetNodeId: property.targetNodeId == null
                        ? null
                        : childIds[property.targetNodeId!] ??
                              property.targetNodeId,
                  ),
                )
                .toList(growable: false),
            templateChildren: childPayload.templateChildren
                .map((nested) => _remapChild(nested, childIds))
                .toList(growable: false),
            slots: childPayload.slots
                .map(
                  (slot) => slot.copyWith(
                    fallbackChildren: slot.fallbackChildren
                        .map((nested) => _remapChild(nested, childIds))
                        .toList(growable: false),
                  ),
                )
                .toList(growable: false),
          )
        : childPayload.clone();
    return child.copyWith(
      id: childIds[child.id] ?? child.id,
      parentId: child.parentId == null
          ? null
          : childIds[child.parentId!] ?? child.parentId,
      payload: remappedPayload,
    );
  }
}
