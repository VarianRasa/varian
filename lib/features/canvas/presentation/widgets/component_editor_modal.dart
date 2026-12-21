import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../../../../app/theme.dart';
import '../../../../app/responsive.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/component_payload.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';
import '../../../../domain/models/stacki_style.dart';
import 'color_picker_dialog.dart';

class ComponentEditorModal extends StatefulWidget {
  final CanvasNode node;
  final ValueChanged<CanvasNode> onUpdate;
  final bool inline;
  final bool showEditorActions;
  final List<CanvasNode> availableComponents;
  final VoidCallback? onDetach;
  final VoidCallback? onGoToMainComponent;
  final VoidCallback? onPushChangesToMaster;
  final VoidCallback? onCreateInstance;

  const ComponentEditorModal({
    super.key,
    required this.node,
    required this.onUpdate,
    this.inline = false,
    this.showEditorActions = true,
    this.availableComponents = const [],
    this.onDetach,
    this.onGoToMainComponent,
    this.onPushChangesToMaster,
    this.onCreateInstance,
  });

  static Future<void> show(
    BuildContext context, {
    required CanvasNode node,
    required ValueChanged<CanvasNode> onUpdate,
    List<CanvasNode> availableComponents = const [],
    VoidCallback? onDetach,
    VoidCallback? onGoToMainComponent,
    VoidCallback? onPushChangesToMaster,
    VoidCallback? onCreateInstance,
  }) {
    return showUiDialog<void>(
      context: context,
      builder: (context) => ComponentEditorModal(
        node: node,
        onUpdate: onUpdate,
        availableComponents: availableComponents,
        onDetach: onDetach,
        onGoToMainComponent: onGoToMainComponent,
        onPushChangesToMaster: onPushChangesToMaster,
        onCreateInstance: onCreateInstance,
      ),
    );
  }

  @override
  State<ComponentEditorModal> createState() => _ComponentEditorModalState();
}

class _ComponentEditorModalState extends State<ComponentEditorModal>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late TextEditingController _nameController;
  late TextEditingController _descController;
  late TextEditingController _docUrlController;
  late ComponentPayload _payload;
  late List<ComponentProperty> _properties;
  late Map<String, dynamic> _propertyValues;
  late List<CanvasNode> _templateChildren;
  final Map<String, TextEditingController> _tokenBindingControllers = {};
  final Map<String, TextEditingController> _propertyValueControllers = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _payload = widget.node.payload is ComponentPayload
        ? (widget.node.payload as ComponentPayload).clone()
        : ComponentPayload(
            masterComponentId: widget.node.id,
            componentName: widget.node.name ?? 'New Component',
            isMaster: true,
          );
    _nameController = TextEditingController(text: _payload.componentName);
    _descController = TextEditingController(text: _payload.description);
    _docUrlController = TextEditingController(text: _payload.documentationUrl);
    _properties = List<ComponentProperty>.from(_payload.properties);
    _propertyValues = {
      for (final property in _properties)
        property.id:
            _payload.propertyValues[property.id] ??
            _payload.propertyValues[property.name] ??
            property.defaultValue,
    };
    _templateChildren = List<CanvasNode>.from(_payload.templateChildren);
  }

  @override
  void didUpdateWidget(covariant ComponentEditorModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incomingPayload = widget.node.payload;
    if (incomingPayload is! ComponentPayload) return;
    if (oldWidget.node.id != widget.node.id ||
        (!identical(incomingPayload, oldWidget.node.payload) &&
            !identical(incomingPayload, _payload))) {
      _adoptNode(widget.node);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameController.dispose();
    _descController.dispose();
    _docUrlController.dispose();
    for (final controller in _tokenBindingControllers.values) {
      controller.dispose();
    }
    for (final controller in _propertyValueControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _syncChanges() {
    final isMaster = _payload.isMaster;
    final updatedPayload = _payload.copyWith(
      componentName: isMaster
          ? (_nameController.text.isEmpty ? 'Component' : _nameController.text)
          : _payload.componentName,
      description: isMaster ? _descController.text : _payload.description,
      documentationUrl: isMaster
          ? _docUrlController.text
          : _payload.documentationUrl,
      properties: isMaster ? _properties : _payload.properties,
      propertyValues: isMaster ? _propertyValues : _payload.propertyValues,
      templateChildren: _templateChildren,
    );
    _payload = updatedPayload;
    final updatedNode = widget.node.copyWith(
      name: updatedPayload.componentName,
      payload: updatedPayload,
    );
    widget.onUpdate(updatedNode);
  }

  dynamic _currentPropertyValue(ComponentProperty property) {
    if (_payload.isMaster) {
      return _propertyValues[property.id] ??
          _propertyValues[property.name] ??
          property.defaultValue;
    }
    return _payload.resolvedPropertyValue(property.id) ??
        _propertyValues[property.id] ??
        property.defaultValue;
  }

  bool _hasPropertyOverride(ComponentProperty property) {
    if (_payload.overrides.containsKey(property.id) ||
        _payload.overrides.containsKey(property.name)) {
      return true;
    }
    if (_payload.isMaster || property.type != ComponentPropType.variant) {
      return false;
    }
    final masterPayload = _currentMaster?.payload;
    if (masterPayload is! ComponentPayload) return false;
    return _currentPropertyValue(property)?.toString() !=
        masterPayload.resolvedPropertyValue(property.id)?.toString();
  }

  void _setPropertyValue(ComponentProperty property, Object? value) {
    final isMaster = _payload.isMaster;
    var nextPayload = isMaster
        ? ComponentInstanceFactory.setPropertyValue(
            _payload,
            property.id,
            value,
          )
        : property.type == ComponentPropType.variant
        ? ComponentInstanceFactory.setVariantPropertyValue(
            _payload,
            property.id,
            value,
          )
        : ComponentInstanceFactory.setOverride(_payload, property.id, value);
    if (!isMaster && property.type == ComponentPropType.variant) {
      nextPayload = _applyInstanceSwapValues(nextPayload);
    }
    if (property.type == ComponentPropType.instanceSwap &&
        property.targetNodeId != null &&
        value != null) {
      final master = _masterForId(value.toString());
      if (master != null &&
          _componentSwapOptions.any((option) => option.id == master.id)) {
        nextPayload = ComponentInstanceFactory.replaceNestedComponent(
          nextPayload,
          targetNodeId: property.targetNodeId!,
          master: master,
        );
      }
    }
    setState(() {
      if (isMaster) _propertyValues[property.id] = value;
      _payload = nextPayload;
      _templateChildren = List<CanvasNode>.from(nextPayload.templateChildren);
    });
    _syncChanges();
  }

  ComponentPayload _applyInstanceSwapValues(ComponentPayload payload) {
    if (payload.isMaster) return payload;
    var result = payload;
    for (final property in payload.properties.where(
      (candidate) => candidate.type == ComponentPropType.instanceSwap,
    )) {
      final targetNodeId = property.targetNodeId;
      final selectedId = payload.resolvedPropertyValue(property.id)?.toString();
      if (targetNodeId == null ||
          selectedId == null ||
          (property.options.isNotEmpty &&
              !property.options.contains(selectedId))) {
        continue;
      }
      final master = _masterForId(selectedId);
      if (master == null ||
          !_componentSwapOptions.any(
            (candidate) => candidate.id == master.id,
          )) {
        continue;
      }
      final target = _templateNodes
          .where((candidate) => candidate.id == targetNodeId)
          .firstOrNull;
      if (target != null && _componentId(target) == selectedId) continue;
      result = ComponentInstanceFactory.replaceNestedComponent(
        result,
        targetNodeId: targetNodeId,
        master: master,
      );
    }
    return result;
  }

  List<CanvasNode> get _componentMasters => widget.availableComponents
      .where(
        (node) =>
            node.type == NodeType.component &&
            node.payload is ComponentPayload &&
            (node.payload as ComponentPayload).isMaster,
      )
      .toList(growable: false);

  List<CanvasNode> get _componentSwapOptions => _componentMasters
      .where(
        (node) =>
            _componentId(node) != _componentId(widget.node) &&
            !_masterContainsComponent(
              _componentId(node),
              _componentId(widget.node),
              <String>{},
            ),
      )
      .toList(growable: false);

  List<CanvasNode> get _mainComponentSwapOptions => _componentMasters
      .where((node) => _componentId(node) != _componentId(widget.node))
      .toList(growable: false);

  bool _masterContainsComponent(
    String masterId,
    String targetComponentId,
    Set<String> visited,
  ) {
    if (masterId == targetComponentId) return true;
    if (!visited.add(masterId)) return false;
    final payload = _masterForId(masterId)?.payload;
    if (payload is! ComponentPayload) return false;
    final children = <CanvasNode>[
      ...payload.templateChildren,
      for (final slot in payload.slots) ...slot.fallbackChildren,
      for (final slotChildren in payload.slotContent.values) ...slotChildren,
    ];
    for (final child in children) {
      final childPayload = child.payload;
      if (child.type != NodeType.component ||
          childPayload is! ComponentPayload) {
        continue;
      }
      final childMasterId = _componentId(child);
      if (childMasterId == targetComponentId ||
          _masterContainsComponent(childMasterId, targetComponentId, visited)) {
        return true;
      }
    }
    return false;
  }

  List<CanvasNode> get _templateNodes {
    final result = <CanvasNode>[];
    final visited = <String>{};
    void visit(CanvasNode node) {
      if (!visited.add(node.id)) return;
      result.add(node);
      final payload = node.payload;
      if (payload is! ComponentPayload) return;
      for (final child in payload.templateChildren) {
        visit(child);
      }
      for (final slot in payload.slots) {
        for (final child in slot.fallbackChildren) {
          visit(child);
        }
      }
      for (final children in payload.slotContent.values) {
        for (final child in children) {
          visit(child);
        }
      }
    }

    for (final child in _templateChildren) {
      visit(child);
    }
    for (final slot in _payload.slots) {
      for (final child in slot.fallbackChildren) {
        visit(child);
      }
    }
    for (final children in _payload.slotContent.values) {
      for (final child in children) {
        visit(child);
      }
    }
    return result;
  }

  List<CanvasNode> _targetLayers(ComponentPropType type) => _templateNodes
      .where((node) {
        return switch (type) {
          ComponentPropType.text ||
          ComponentPropType.richText => node.payload is TextPayload,
          ComponentPropType.boolean || ComponentPropType.id => true,
          ComponentPropType.link =>
            node.payload is LinkPayload ||
                node.payload is FramePayload ||
                node.payload is TextPayload,
          ComponentPropType.image ||
          ComponentPropType.altText => node.payload is ImagePayload,
          ComponentPropType.number =>
            node.payload is TextPayload || node.payload is FramePayload,
          ComponentPropType.instanceSwap =>
            node.type == NodeType.component && node.payload is ComponentPayload,
          ComponentPropType.variant => false,
        };
      })
      .toList(growable: false);

  static bool _isTextEditableProp(ComponentPropType type) => switch (type) {
    ComponentPropType.text ||
    ComponentPropType.richText ||
    ComponentPropType.link ||
    ComponentPropType.image ||
    ComponentPropType.number ||
    ComponentPropType.id ||
    ComponentPropType.altText => true,
    ComponentPropType.boolean ||
    ComponentPropType.variant ||
    ComponentPropType.instanceSwap => false,
  };

  static ({bool valid, Object? value, String? error})
  _parseAndValidatePropInput(
    ComponentPropType type,
    String raw, {
    Object? fallback,
  }) {
    switch (type) {
      case ComponentPropType.link:
        final safe = StackiSettingsAttributes.safeLinkDestination(raw);
        if (safe == null) {
          return (
            valid: false,
            value: null,
            error: 'Enter a valid http(s), /path, #id, mailto:, or tel: URL.',
          );
        }
        return (valid: true, value: safe, error: null);
      case ComponentPropType.image:
        final trimmed = raw.trim();
        if (trimmed.isEmpty) {
          return (valid: true, value: '', error: null);
        }
        final safe = ComponentPayload.safeImageUrl(trimmed);
        if (safe.isEmpty) {
          return (
            valid: false,
            value: null,
            error: 'Enter a valid http(s), /path, or image data URL.',
          );
        }
        return (valid: true, value: safe, error: null);
      case ComponentPropType.id:
        final trimmed = raw.trim();
        if (trimmed.isEmpty) {
          return (valid: true, value: '', error: null);
        }
        final safe = StackiSettingsAttributes.sanitizeHtmlId(trimmed);
        if (safe.isEmpty) {
          return (
            valid: false,
            value: null,
            error: 'Use 1–64 letters, digits, - or _, starting with a letter.',
          );
        }
        return (valid: true, value: safe, error: null);
      case ComponentPropType.number:
        final trimmed = raw.trim();
        if (trimmed.isEmpty) {
          return (valid: true, value: fallback ?? 0, error: null);
        }
        final parsed = num.tryParse(trimmed);
        if (parsed == null || !parsed.isFinite) {
          return (
            valid: false,
            value: null,
            error: 'Enter a valid finite number.',
          );
        }
        return (valid: true, value: parsed, error: null);
      case ComponentPropType.text:
      case ComponentPropType.richText:
      case ComponentPropType.altText:
        return (valid: true, value: raw, error: null);
      case ComponentPropType.boolean:
      case ComponentPropType.variant:
      case ComponentPropType.instanceSwap:
        return (valid: true, value: fallback, error: null);
    }
  }

  static String _propDefaultHint(ComponentPropType type) => switch (type) {
    ComponentPropType.richText => 'Rich content...',
    ComponentPropType.link => 'https://example.com or /pricing',
    ComponentPropType.image => 'https://example.com/photo.png',
    ComponentPropType.number => '42',
    ComponentPropType.id => 'hero-cta',
    ComponentPropType.altText => 'Product preview',
    _ => 'Button Label',
  };

  static ComponentPropType _parsePropType(String raw) => switch (raw) {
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

  String _componentId(CanvasNode node) =>
      ComponentInstanceFactory.componentId(node);

  CanvasNode? _masterForId(String componentId) => _componentMasters
      .where(
        (node) => _componentId(node) == componentId || node.id == componentId,
      )
      .firstOrNull;

  CanvasNode? get _currentMaster => _masterForId(_payload.masterComponentId);

  void _adoptNode(CanvasNode node) {
    final payload = node.payload;
    if (payload is! ComponentPayload) return;
    _payload = payload;
    _properties = List<ComponentProperty>.from(payload.properties);
    _propertyValues = Map<String, dynamic>.from(payload.propertyValues);
    _templateChildren = List<CanvasNode>.from(payload.templateChildren);
    if (_nameController.text != payload.componentName) {
      _nameController.text = payload.componentName;
    }
    if (_descController.text != payload.description) {
      _descController.text = payload.description;
    }
    if (_docUrlController.text != payload.documentationUrl) {
      _docUrlController.text = payload.documentationUrl;
    }
  }

  bool get _hasAnyInstanceChanges {
    if (_payload.isMaster) return false;
    if (_payload.overrides.isNotEmpty || _payload.slotContent.isNotEmpty) {
      return true;
    }
    final masterPayload = _currentMaster?.payload;
    if (masterPayload is! ComponentPayload) return _payload.variantId != null;
    return _payload.resolveVariant()?.id !=
            masterPayload.resolveVariant()?.id ||
        ComponentInstanceFactory.hasNestedInstanceChanges(
          _payload,
          masterPayload,
        );
  }

  void _toggleReadyForDev() {
    if (!_payload.isMaster) return;
    setState(() {
      _payload = _payload.copyWith(readyForDev: !_payload.readyForDev);
    });
    _syncChanges();
  }

  void _showComponentConfigurationDialog() {
    if (!_payload.isMaster) return;
    final descCtrl = TextEditingController(text: _descController.text);
    final docCtrl = TextEditingController(text: _docUrlController.text);
    var readyForDev = _payload.readyForDev;
    var exposeNested = _payload.exposeNestedInstances;
    var clipContent = _payload.clipContent;

    void wrapSelection(String prefix, [String suffix = '']) {
      final text = descCtrl.text;
      final sel = descCtrl.selection;
      final start = sel.isValid ? sel.start : text.length;
      final end = sel.isValid ? sel.end : text.length;
      final selected = text.substring(start, end);
      final replacement = '$prefix$selected$suffix';
      final nextText = text.replaceRange(start, end, replacement);
      descCtrl.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(
          offset: start + prefix.length + selected.length,
        ),
      );
    }

    showUiDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final tokens = context.appTokens;
          return UiDialog(
            semanticsLabel: 'Component configuration',
            constraints: AppResponsive.dialogConstraints(
              context,
              maxWidth: 460,
              maxHeight: 580,
            ),
            builder: (context, style) => SizedBox(
              width: AppResponsive.dialogWidth(context, preferred: 460),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: AppResponsive.dialogHeight(
                    context,
                    preferred: 580,
                  ),
                ),
                child: Padding(
                  padding: AppResponsive.dialogPadding(context),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Component configuration',
                              style: style.titleTextStyle,
                            ),
                          ),
                          UiIconButton(
                            icon: LucideIcons.x,
                            tooltip: 'Close configuration',
                            onPressed: () => Navigator.pop(dialogContext),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              UiTextField(
                                controller: descCtrl,
                                label: 'Description',
                                hint: 'How to use this component',
                                minLines: 3,
                                maxLines: 5,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Wrap(
                                spacing: AppSpacing.xs,
                                runSpacing: AppSpacing.xs,
                                children: [
                                  UiIconButton(
                                    icon: LucideIcons.bold,
                                    tooltip: 'Bold',
                                    size: UiButtonSize.sm,
                                    onPressed: () => wrapSelection('**', '**'),
                                  ),
                                  UiIconButton(
                                    icon: LucideIcons.italic,
                                    tooltip: 'Italic',
                                    size: UiButtonSize.sm,
                                    onPressed: () => wrapSelection('_', '_'),
                                  ),
                                  UiIconButton(
                                    icon: LucideIcons.strikethrough,
                                    tooltip: 'Strikethrough',
                                    size: UiButtonSize.sm,
                                    onPressed: () => wrapSelection('~~', '~~'),
                                  ),
                                  UiIconButton(
                                    icon: LucideIcons.list,
                                    tooltip: 'Bulleted list',
                                    size: UiButtonSize.sm,
                                    onPressed: () => wrapSelection('\n- '),
                                  ),
                                  UiIconButton(
                                    icon: LucideIcons.code,
                                    tooltip: 'Inline code',
                                    size: UiButtonSize.sm,
                                    onPressed: () => wrapSelection('`', '`'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.md),
                              UiTextField(
                                controller: docCtrl,
                                label: 'Documentation Link',
                                hint: 'https://design-system.example/button',
                              ),
                              const SizedBox(height: AppSpacing.md),
                              const AppDivider(
                                padding: EdgeInsets.symmetric(
                                  vertical: AppSpacing.xs,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Ready for dev',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelMedium
                                              ?.copyWith(color: tokens.text),
                                        ),
                                        Text(
                                          'Show </> dev-ready status badge on canvas',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: tokens.textMuted,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  UiSwitch(
                                    semanticsLabel: 'Ready for dev',
                                    value: readyForDev,
                                    onChange: (value) => setDialogState(
                                      () => readyForDev = value,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Expose nested instances',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelMedium
                                              ?.copyWith(color: tokens.text),
                                        ),
                                        Text(
                                          'Surface nested component properties in parent instances',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: tokens.textMuted,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  UiSwitch(
                                    semanticsLabel: 'Expose nested instances',
                                    value: exposeNested,
                                    onChange: (value) => setDialogState(
                                      () => exposeNested = value,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Clip content',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelMedium
                                              ?.copyWith(color: tokens.text),
                                        ),
                                        Text(
                                          'Clip child layers to component bounds',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: tokens.textMuted,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  UiSwitch(
                                    semanticsLabel: 'Clip content',
                                    value: clipContent,
                                    onChange: (value) => setDialogState(
                                      () => clipContent = value,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: AppSpacing.sm,
                        children: [
                          UiButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            variant: UiButtonVariant.ghost,
                            child: const Text('Cancel'),
                          ),
                          UiButton(
                            onPressed: () {
                              setState(() {
                                _descController.text = descCtrl.text.trim();
                                _docUrlController.text = docCtrl.text.trim();
                                _payload = _payload.copyWith(
                                  description: _descController.text,
                                  documentationUrl: _docUrlController.text,
                                  readyForDev: readyForDev,
                                  exposeNestedInstances: exposeNested,
                                  clipContent: clipContent,
                                );
                              });
                              _syncChanges();
                              Navigator.pop(dialogContext);
                            },
                            variant: UiButtonVariant.primary,
                            child: const Text('Save configuration'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ).whenComplete(() {
      descCtrl.dispose();
      docCtrl.dispose();
    });
  }

  void _resetAllOverrides() {
    if (_payload.isMaster) return;
    final master = _currentMaster;
    if (master == null) {
      setState(() {
        _payload = _payload.copyWith(overrides: const {}, variantId: null);
      });
      _syncChanges();
      return;
    }
    final reset = ComponentInstanceFactory.resetInstance(
      widget.node.copyWith(payload: _payload),
      master: master,
      availableMasters: _componentMasters,
    );
    setState(() => _adoptNode(reset));
    widget.onUpdate(reset);
  }

  void _resetPropertyOverride(ComponentProperty property) {
    if (_payload.isMaster) return;
    final master = _currentMaster;
    if (master == null) {
      setState(
        () => _payload = ComponentInstanceFactory.resetOverride(
          _payload,
          property.id,
        ),
      );
      _syncChanges();
      return;
    }
    final reset = ComponentInstanceFactory.resetInstanceProperty(
      widget.node.copyWith(payload: _payload),
      master: master,
      propertyIdOrName: property.id,
      availableMasters: _componentMasters,
    );
    setState(() => _adoptNode(reset));
    widget.onUpdate(reset);
  }

  void _swapMainComponent(String componentId) {
    final master = _masterForId(componentId);
    if (master == null || _payload.isMaster) return;
    final swapped = ComponentInstanceFactory.swapInstance(
      widget.node.copyWith(payload: _payload),
      master: master,
      availableMasters: _componentMasters,
    );
    setState(() => _adoptNode(swapped));
    widget.onUpdate(swapped);
  }

  void _addPropertyDialog() {
    if (!_payload.isMaster) return;
    final nameCtrl = TextEditingController();
    final defaultCtrl = TextEditingController();
    String selectedKind = ComponentPropType.text.name;
    String? targetNodeId;
    final selectedPreferred = <String>{};
    var slotRequired = false;
    final optionsCtrl = TextEditingController(
      text: 'Primary, Secondary, Danger, Ghost',
    );
    String? validationError;

    showUiDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final isSlot = selectedKind == 'slot';
          final selectedType = _parsePropType(selectedKind);
          final targetLayers = isSlot
              ? const <CanvasNode>[]
              : _targetLayers(selectedType);
          return UiDialog(
            semanticsLabel: 'Add component property',
            constraints: AppResponsive.dialogConstraints(
              context,
              maxWidth: 440,
              maxHeight: 560,
            ),
            builder: (context, style) => SizedBox(
              width: AppResponsive.dialogWidth(context, preferred: 440),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: AppResponsive.dialogHeight(
                    context,
                    preferred: 560,
                  ),
                ),
                child: Padding(
                  padding: AppResponsive.dialogPadding(context),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Add Component Property (Figma Prop)',
                        style: style.titleTextStyle,
                      ),
                      const SizedBox(height: AppSpacing.lg - AppSpacing.xxs),
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              UiTextField(
                                controller: nameCtrl,
                                autofocus: true,
                                label: 'Property Name',
                                hint: isSlot
                                    ? 'Content, Header, Footer'
                                    : 'label, hasIcon, variant',
                              ),
                              const SizedBox(height: AppSpacing.md),
                              UiSelect<String>(
                                items: const {
                                  'text': 'Text Prop',
                                  'richText': 'Rich Text',
                                  'boolean': 'Boolean Switch',
                                  'variant': 'Variant Options',
                                  'instanceSwap': 'Instance Swap',
                                  'link': 'Link URL',
                                  'image': 'Image URL',
                                  'number': 'Number',
                                  'id': 'HTML ID',
                                  'altText': 'Alt Text',
                                  'slot': 'Content Slot',
                                },
                                value: selectedKind,
                                label: 'Type',
                                onChanged: (value) {
                                  if (value != null) {
                                    setDialogState(() {
                                      selectedKind = value;
                                      targetNodeId = null;
                                      validationError = null;
                                    });
                                  }
                                },
                              ),
                              if (isSlot) ...[
                                const SizedBox(height: AppSpacing.md),
                                UiSwitch(
                                  label: const Text('Required slot'),
                                  semanticsLabel: 'Required slot',
                                  value: slotRequired,
                                  onChange: (value) => setDialogState(
                                    () => slotRequired = value,
                                  ),
                                ),
                              ],
                              if (!isSlot &&
                                  _isTextEditableProp(selectedType)) ...[
                                const SizedBox(
                                  height: AppSpacing.md - AppSpacing.xxs,
                                ),
                                UiTextField(
                                  controller: defaultCtrl,
                                  label: 'Default Value',
                                  hint: _propDefaultHint(selectedType),
                                  minLines:
                                      selectedType == ComponentPropType.richText
                                      ? 2
                                      : 1,
                                  maxLines:
                                      selectedType == ComponentPropType.richText
                                      ? 4
                                      : 1,
                                  keyboardType:
                                      selectedType == ComponentPropType.number
                                      ? const TextInputType.numberWithOptions(
                                          decimal: true,
                                          signed: true,
                                        )
                                      : null,
                                  onChanged: (_) {
                                    if (validationError != null) {
                                      setDialogState(
                                        () => validationError = null,
                                      );
                                    }
                                  },
                                ),
                                if (validationError != null) ...[
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    validationError!,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: context.appTokens.danger,
                                        ),
                                  ),
                                ],
                              ],
                              if (!isSlot &&
                                  selectedType ==
                                      ComponentPropType.variant) ...[
                                const SizedBox(
                                  height: AppSpacing.md - AppSpacing.xxs,
                                ),
                                UiTextField(
                                  controller: optionsCtrl,
                                  label: 'Options',
                                  hint: 'Primary, Secondary, Danger, Ghost',
                                ),
                              ],
                              if (!isSlot &&
                                  selectedType !=
                                      ComponentPropType.variant) ...[
                                const SizedBox(
                                  height: AppSpacing.md - AppSpacing.xxs,
                                ),
                                UiSelect<String>(
                                  items: {
                                    for (final layer in targetLayers)
                                      layer.id: layer.name ?? layer.type.name,
                                  },
                                  value:
                                      targetLayers.any(
                                        (layer) => layer.id == targetNodeId,
                                      )
                                      ? targetNodeId
                                      : null,
                                  label: 'Bind to layer',
                                  enabled: targetLayers.isNotEmpty,
                                  onChanged: (value) {
                                    setDialogState(() => targetNodeId = value);
                                  },
                                ),
                              ],
                              if (!isSlot &&
                                  selectedType ==
                                      ComponentPropType.instanceSwap &&
                                  _componentSwapOptions.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.md),
                                Text(
                                  'Preferred values (optional)',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: context.appTokens.textMuted,
                                      ),
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                for (final master in _componentSwapOptions)
                                  Row(
                                    children: [
                                      Text(
                                        (master.payload as ComponentPayload)
                                            .componentName,
                                      ),
                                      UiCheckbox(
                                        value: selectedPreferred.contains(
                                          _componentId(master),
                                        ),
                                        semanticsLabel:
                                            (master.payload as ComponentPayload)
                                                .componentName,
                                        onChange: (checked) {
                                          setDialogState(() {
                                            final id = _componentId(master);
                                            if (checked) {
                                              selectedPreferred.add(id);
                                            } else {
                                              selectedPreferred.remove(id);
                                            }
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                              ],
                              const SizedBox(height: AppSpacing.lg),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          UiButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            variant: UiButtonVariant.ghost,
                            child: const Text('Cancel'),
                          ),
                          UiButton(
                            onPressed: () {
                              final propName = nameCtrl.text.trim();
                              if (propName.isEmpty) return;
                              if (isSlot) {
                                setState(() {
                                  _payload = _payload.copyWith(
                                    slots: [
                                      ..._payload.slots,
                                      ComponentSlot(
                                        id: const Uuid().v4().substring(0, 8),
                                        name: propName,
                                        width: widget.node.width,
                                        height: 40,
                                        required: slotRequired,
                                      ),
                                    ],
                                  );
                                });
                                _syncChanges();
                                Navigator.pop(dialogContext);
                                return;
                              }
                              if (selectedType ==
                                      ComponentPropType.instanceSwap &&
                                  targetNodeId == null &&
                                  targetLayers.isNotEmpty) {
                                return;
                              }
                              final newPropId = const Uuid().v4().substring(
                                0,
                                6,
                              );
                              dynamic defaultVal;
                              List<String> options = [];
                              List<String> preferred = const [];
                              final targetLayer = targetNodeId == null
                                  ? null
                                  : _templateNodes
                                        .where(
                                          (node) => node.id == targetNodeId,
                                        )
                                        .firstOrNull;

                              if (selectedType == ComponentPropType.boolean) {
                                defaultVal = targetLayer?.visible ?? true;
                              } else if (selectedType ==
                                  ComponentPropType.variant) {
                                options = optionsCtrl.text
                                    .split(',')
                                    .map((value) => value.trim())
                                    .where((value) => value.isNotEmpty)
                                    .toList();
                                defaultVal = options.isNotEmpty
                                    ? options.first
                                    : 'Default';
                              } else if (selectedType ==
                                  ComponentPropType.instanceSwap) {
                                preferred = selectedPreferred.toList(
                                  growable: false,
                                );
                                options = _componentSwapOptions
                                    .map(_componentId)
                                    .toList(growable: false);
                                if (options.isEmpty) return;
                                final currentId =
                                    targetLayer?.type == NodeType.component &&
                                        targetLayer?.payload is ComponentPayload
                                    ? _componentId(targetLayer!)
                                    : null;
                                defaultVal = options.contains(currentId)
                                    ? currentId
                                    : options.first;
                              } else if (_isTextEditableProp(selectedType)) {
                                final rawDefault = defaultCtrl.text;
                                if (rawDefault.trim().isNotEmpty) {
                                  final parsed = _parseAndValidatePropInput(
                                    selectedType,
                                    rawDefault,
                                  );
                                  if (!parsed.valid) {
                                    setDialogState(
                                      () => validationError = parsed.error,
                                    );
                                    return;
                                  }
                                  defaultVal =
                                      selectedType == ComponentPropType.number
                                      ? parsed.value
                                      : (selectedType ==
                                                    ComponentPropType.link ||
                                                selectedType ==
                                                    ComponentPropType.image ||
                                                selectedType ==
                                                    ComponentPropType.id
                                            ? parsed.value
                                            : rawDefault.trim());
                                } else if (selectedType ==
                                    ComponentPropType.number) {
                                  defaultVal = 0;
                                } else if (selectedType ==
                                        ComponentPropType.link &&
                                    targetLayer?.payload is LinkPayload) {
                                  defaultVal =
                                      (targetLayer!.payload as LinkPayload).url;
                                } else if (selectedType ==
                                        ComponentPropType.image &&
                                    targetLayer?.payload is ImagePayload) {
                                  defaultVal =
                                      (targetLayer!.payload as ImagePayload)
                                          .url ??
                                      '';
                                } else if (selectedType ==
                                        ComponentPropType.altText &&
                                    targetLayer?.payload is ImagePayload) {
                                  final img =
                                      targetLayer!.payload as ImagePayload;
                                  defaultVal =
                                      img.caption ?? img.description ?? '';
                                } else if ((selectedType ==
                                            ComponentPropType.text ||
                                        selectedType ==
                                            ComponentPropType.richText) &&
                                    targetLayer?.payload is TextPayload) {
                                  defaultVal =
                                      (targetLayer!.payload as TextPayload)
                                          .text;
                                } else if (selectedType ==
                                        ComponentPropType.text ||
                                    selectedType ==
                                        ComponentPropType.richText) {
                                  defaultVal = 'Button Label';
                                } else {
                                  defaultVal = '';
                                }
                              }

                              final newProp = ComponentProperty(
                                id: newPropId,
                                name: propName,
                                type: selectedType,
                                defaultValue: defaultVal,
                                options: options,
                                preferredValues: preferred,
                                targetNodeId: targetNodeId,
                              );

                              var nextPayload = _payload.copyWith(
                                properties: [..._properties, newProp],
                                propertyValues: {
                                  ..._propertyValues,
                                  newProp.id: defaultVal,
                                },
                                variants: _payload.variants
                                    .map(
                                      (variant) => variant.copyWith(
                                        propertyValues: {
                                          ...variant.propertyValues,
                                          newProp.id: defaultVal,
                                        },
                                      ),
                                    )
                                    .toList(growable: false),
                              );
                              if (selectedType ==
                                      ComponentPropType.instanceSwap &&
                                  targetNodeId != null) {
                                final swapMaster = _masterForId(
                                  defaultVal.toString(),
                                );
                                if (swapMaster != null) {
                                  nextPayload =
                                      ComponentInstanceFactory.replaceNestedComponent(
                                        nextPayload,
                                        targetNodeId: targetNodeId!,
                                        master: swapMaster,
                                      );
                                }
                              }

                              setState(() {
                                _properties.add(newProp);
                                _propertyValues[newProp.id] = defaultVal;
                                _payload = nextPayload;
                                _templateChildren = List<CanvasNode>.from(
                                  nextPayload.templateChildren,
                                );
                              });
                              _syncChanges();
                              Navigator.pop(dialogContext);
                            },
                            variant: UiButtonVariant.primary,
                            child: const Text('Add Property'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      defaultCtrl.dispose();
      optionsCtrl.dispose();
    });
  }

  void _editPropertyDialog(ComponentProperty property) {
    if (!_payload.isMaster) return;
    final nameCtrl = TextEditingController(text: property.name);
    final defaultCtrl = TextEditingController(
      text: property.defaultValue?.toString() ?? '',
    );
    final optionsCtrl = TextEditingController(
      text: property.options.join(', '),
    );
    var boolDefault = property.defaultValue is bool
        ? property.defaultValue as bool
        : true;
    var targetNodeId = property.targetNodeId;
    final selectedPreferred = Set<String>.from(property.preferredValues);
    String? validationError;

    showUiDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final targetLayers = _targetLayers(property.type);
          return UiDialog(
            semanticsLabel: 'Edit component property',
            constraints: AppResponsive.dialogConstraints(
              context,
              maxWidth: 440,
              maxHeight: 540,
            ),
            builder: (context, style) => SizedBox(
              width: AppResponsive.dialogWidth(context, preferred: 440),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: AppResponsive.dialogHeight(
                    context,
                    preferred: 540,
                  ),
                ),
                child: Padding(
                  padding: AppResponsive.dialogPadding(context),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Edit property', style: style.titleTextStyle),
                      const SizedBox(height: AppSpacing.md),
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              UiTextField(
                                controller: nameCtrl,
                                label: 'Property Name',
                              ),
                              const SizedBox(height: AppSpacing.md),
                              if (_isTextEditableProp(property.type)) ...[
                                UiTextField(
                                  controller: defaultCtrl,
                                  label: 'Default Value',
                                  hint: _propDefaultHint(property.type),
                                  minLines:
                                      property.type ==
                                          ComponentPropType.richText
                                      ? 2
                                      : 1,
                                  maxLines:
                                      property.type ==
                                          ComponentPropType.richText
                                      ? 4
                                      : 1,
                                  keyboardType:
                                      property.type == ComponentPropType.number
                                      ? const TextInputType.numberWithOptions(
                                          decimal: true,
                                          signed: true,
                                        )
                                      : null,
                                  onChanged: (_) {
                                    if (validationError != null) {
                                      setDialogState(
                                        () => validationError = null,
                                      );
                                    }
                                  },
                                ),
                                if (validationError != null) ...[
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    validationError!,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: context.appTokens.danger,
                                        ),
                                  ),
                                ],
                              ],
                              if (property.type == ComponentPropType.boolean)
                                UiSwitch(
                                  label: const Text('Default enabled'),
                                  semanticsLabel: 'Default enabled',
                                  value: boolDefault,
                                  onChange: (value) =>
                                      setDialogState(() => boolDefault = value),
                                ),
                              if (property.type == ComponentPropType.variant)
                                UiTextField(
                                  controller: optionsCtrl,
                                  label: 'Options (comma-separated)',
                                ),
                              if (property.type !=
                                  ComponentPropType.variant) ...[
                                const SizedBox(height: AppSpacing.md),
                                UiSelect<String>(
                                  items: {
                                    for (final layer in targetLayers)
                                      layer.id: layer.name ?? layer.type.name,
                                  },
                                  value:
                                      targetLayers.any(
                                        (layer) => layer.id == targetNodeId,
                                      )
                                      ? targetNodeId
                                      : null,
                                  label: 'Bind to layer',
                                  enabled: targetLayers.isNotEmpty,
                                  onChanged: (value) {
                                    setDialogState(() => targetNodeId = value);
                                  },
                                ),
                              ],
                              if (property.type ==
                                      ComponentPropType.instanceSwap &&
                                  _componentSwapOptions.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.md),
                                Text(
                                  'Preferred values',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: context.appTokens.textMuted,
                                      ),
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                for (final master in _componentSwapOptions)
                                  Row(
                                    children: [
                                      Text(
                                        (master.payload as ComponentPayload)
                                            .componentName,
                                      ),
                                      UiCheckbox(
                                        value: selectedPreferred.contains(
                                          _componentId(master),
                                        ),
                                        semanticsLabel:
                                            (master.payload as ComponentPayload)
                                                .componentName,
                                        onChange: (checked) {
                                          setDialogState(() {
                                            final id = _componentId(master);
                                            if (checked) {
                                              selectedPreferred.add(id);
                                            } else {
                                              selectedPreferred.remove(id);
                                            }
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: AppSpacing.sm,
                        children: [
                          UiButton(
                            onPressed: () => Navigator.pop(dialogContext),
                            variant: UiButtonVariant.ghost,
                            child: const Text('Cancel'),
                          ),
                          UiButton(
                            onPressed: () {
                              final nextName = nameCtrl.text.trim();
                              if (nextName.isEmpty) return;
                              List<String> nextOptions = property.options;
                              List<String> nextPreferred =
                                  property.preferredValues;
                              Object? nextDefault = property.defaultValue;
                              if (_isTextEditableProp(property.type)) {
                                final parsed = _parseAndValidatePropInput(
                                  property.type,
                                  defaultCtrl.text,
                                  fallback: property.defaultValue,
                                );
                                if (!parsed.valid) {
                                  setDialogState(
                                    () => validationError = parsed.error,
                                  );
                                  return;
                                }
                                nextDefault = parsed.value;
                              } else if (property.type ==
                                  ComponentPropType.boolean) {
                                nextDefault = boolDefault;
                              } else if (property.type ==
                                  ComponentPropType.variant) {
                                nextOptions = optionsCtrl.text
                                    .split(',')
                                    .map((v) => v.trim())
                                    .where((v) => v.isNotEmpty)
                                    .toList(growable: false);
                                if (nextOptions.isNotEmpty &&
                                    !nextOptions.contains(
                                      nextDefault?.toString(),
                                    )) {
                                  nextDefault = nextOptions.first;
                                }
                              } else if (property.type ==
                                  ComponentPropType.instanceSwap) {
                                nextPreferred = selectedPreferred.toList(
                                  growable: false,
                                );
                                nextOptions = _componentSwapOptions
                                    .map(_componentId)
                                    .toList(growable: false);
                                if (nextOptions.isNotEmpty &&
                                    !nextOptions.contains(
                                      nextDefault?.toString(),
                                    )) {
                                  nextDefault = nextOptions.first;
                                }
                              }
                              final updatedProp = property.copyWith(
                                name: nextName,
                                defaultValue: nextDefault,
                                options: nextOptions,
                                preferredValues: nextPreferred,
                                targetNodeId: targetNodeId,
                              );
                              setState(() {
                                _properties = _properties
                                    .map(
                                      (candidate) => candidate.id == property.id
                                          ? updatedProp
                                          : candidate,
                                    )
                                    .toList();
                                _propertyValues[property.id] = nextDefault;
                                _payload = _payload.copyWith(
                                  properties: _properties,
                                  propertyValues: _propertyValues,
                                );
                              });
                              _syncChanges();
                              Navigator.pop(dialogContext);
                            },
                            variant: UiButtonVariant.primary,
                            child: const Text('Save property'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      defaultCtrl.dispose();
      optionsCtrl.dispose();
    });
  }

  void _moveProperty(int index, int delta) {
    final nextIndex = index + delta;
    if (nextIndex < 0 || nextIndex >= _properties.length) return;
    setState(() {
      final item = _properties.removeAt(index);
      _properties.insert(nextIndex, item);
      _payload = _payload.copyWith(properties: List.of(_properties));
    });
    _syncChanges();
  }

  void _addTemplateChild(NodeType type) {
    final count = _templateChildren.length;
    final childId = const Uuid().v4().substring(0, 6);
    CanvasNode childNode;

    switch (type) {
      case NodeType.text:
        childNode = CanvasNode(
          id: childId,
          type: type,
          name: 'Text Label',
          x: 16,
          y: 12 + (count * 18).toDouble(),
          width: (widget.node.width - 32).clamp(40.0, 400.0),
          height: 28,
          payload: TextPayload(
            text: 'Component Title',
            color: Colors.white,
            fontSize: 13,
          ),
        );
        break;
      case NodeType.rectangle:
        childNode = CanvasNode(
          id: childId,
          type: type,
          name: 'Box Background',
          x: 0,
          y: 0,
          width: widget.node.width,
          height: widget.node.height,
          payload: ShapePayload(
            fill: const Color(0xFF4F46E5),
            stroke: const Color(0xFF818CF8),
            strokeWidth: 1.5,
            cornerRadius: 6.0,
          ),
        );
        break;
      case NodeType.ellipse:
        childNode = CanvasNode(
          id: childId,
          type: type,
          name: 'Circle Badge / Icon',
          x: 12,
          y: 12,
          width: 32,
          height: 32,
          payload: ShapePayload(
            fill: const Color(0xFFA855F7),
            stroke: Colors.white,
            strokeWidth: 1.5,
          ),
        );
        break;
      case NodeType.diamond:
        childNode = CanvasNode(
          id: childId,
          type: type,
          name: 'Decision Indicator',
          x: 14,
          y: 14,
          width: 36,
          height: 36,
          payload: ShapePayload(
            fill: const Color(0xFFEAB308),
            stroke: Colors.white,
            strokeWidth: 1.5,
          ),
        );
        break;
      case NodeType.cylinder:
        childNode = CanvasNode(
          id: childId,
          type: type,
          name: 'Database Container',
          x: 10,
          y: 10,
          width: 50,
          height: 50,
          payload: ShapePayload(
            fill: const Color(0xFF0EA5E9),
            stroke: const Color(0xFF7DD3FC),
            strokeWidth: 1.5,
          ),
        );
        break;
      case NodeType.parallelogram:
        childNode = CanvasNode(
          id: childId,
          type: type,
          name: 'Data IO Shape',
          x: 10,
          y: 10,
          width: 60,
          height: 35,
          payload: ShapePayload(
            fill: const Color(0xFF10B981),
            stroke: const Color(0xFF6EE7B7),
            strokeWidth: 1.5,
          ),
        );
        break;
      case NodeType.frame:
        childNode = CanvasNode(
          id: childId,
          type: type,
          name: 'Inner Auto-Layout Frame',
          x: 4,
          y: 4,
          width: widget.node.width - 8,
          height: widget.node.height - 8,
          payload: FramePayload(
            name: 'Frame Container',
            background: const Color(0xFF1E293B),
            borderColor: const Color(0xFF6366F1),
            borderWidth: 1.0,
            cornerRadius: 4.0,
          ),
        );
        break;
      default:
        childNode = CanvasNode(
          id: childId,
          type: NodeType.rectangle,
          name: 'Layer #${count + 1}',
          x: 10,
          y: 10,
          width: 80,
          height: 40,
          payload: ShapePayload(fill: const Color(0xFF334155)),
        );
    }

    setState(() {
      _templateChildren.add(childNode);
    });
    _syncChanges();
  }

  void _showAddLayerMenu(BuildContext context, Offset globalPos) {
    showUiDialog<NodeType>(
      context: context,
      builder: (dialogContext) => UiDialog(
        constraints: AppResponsive.dialogConstraints(
          dialogContext,
          maxWidth: 420,
          maxHeight: 500,
        ),
        builder: (context, style) => SizedBox(
          width: AppResponsive.dialogWidth(context, preferred: 420),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: AppResponsive.dialogHeight(context, preferred: 500),
            ),
            child: Padding(
              padding: AppResponsive.dialogPadding(context),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Add Shape Layer', style: style.titleTextStyle),
                  const SizedBox(height: AppSpacing.sm),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final entry
                              in const <(NodeType, IconData, String)>[
                                (
                                  NodeType.rectangle,
                                  LucideIcons.square,
                                  'Rectangle (R)',
                                ),
                                (
                                  NodeType.ellipse,
                                  LucideIcons.circle,
                                  'Ellipse (O)',
                                ),
                                (
                                  NodeType.diamond,
                                  LucideIcons.triangle,
                                  'Diamond (Decision)',
                                ),
                                (
                                  NodeType.cylinder,
                                  LucideIcons.inbox,
                                  'Cylinder (Database)',
                                ),
                                (
                                  NodeType.parallelogram,
                                  LucideIcons.panelLeft,
                                  'Data / IO',
                                ),
                                (
                                  NodeType.text,
                                  LucideIcons.type,
                                  'Text Layer (T)',
                                ),
                                (
                                  NodeType.frame,
                                  LucideIcons.focus,
                                  'Frame Container (F)',
                                ),
                              ])
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.xs,
                              ),
                              child: UiButton(
                                onPressed: () {
                                  Navigator.pop(dialogContext);
                                  _addTemplateChild(entry.$1);
                                },
                                variant: UiButtonVariant.outline,
                                prefix: Icon(entry.$2, size: 16),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(entry.$3),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _editLayerDialog(int index) {
    final layer = _templateChildren[index];
    final nameCtrl = TextEditingController(text: layer.name);
    final xCtrl = TextEditingController(text: layer.x.toStringAsFixed(0));
    final yCtrl = TextEditingController(text: layer.y.toStringAsFixed(0));
    final wCtrl = TextEditingController(text: layer.width.toStringAsFixed(0));
    final hCtrl = TextEditingController(text: layer.height.toStringAsFixed(0));
    final textCtrl = TextEditingController(
      text: layer.payload is TextPayload
          ? (layer.payload as TextPayload).text
          : '',
    );

    showUiDialog<void>(
      context: context,
      builder: (dialogContext) => UiDialog(
        constraints: AppResponsive.dialogConstraints(
          dialogContext,
          maxWidth: 520,
          maxHeight: 560,
        ),
        builder: (context, style) => SizedBox(
          width: AppResponsive.dialogWidth(context, preferred: 520),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: AppResponsive.dialogHeight(context, preferred: 560),
            ),
            child: Padding(
              padding: AppResponsive.dialogPadding(context),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Edit Layer: ${layer.name}',
                    style: style.titleTextStyle,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Flexible(
                    child: SingleChildScrollView(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final compact = constraints.maxWidth < 440;
                          final coordinates = compact
                              ? Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    UiTextField(
                                      controller: xCtrl,
                                      label: 'X Pos',
                                      keyboardType: TextInputType.number,
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    UiTextField(
                                      controller: yCtrl,
                                      label: 'Y Pos',
                                      keyboardType: TextInputType.number,
                                    ),
                                  ],
                                )
                              : Row(
                                  children: [
                                    Expanded(
                                      child: UiTextField(
                                        controller: xCtrl,
                                        label: 'X Pos',
                                        keyboardType: TextInputType.number,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: UiTextField(
                                        controller: yCtrl,
                                        label: 'Y Pos',
                                        keyboardType: TextInputType.number,
                                      ),
                                    ),
                                  ],
                                );
                          final dimensions = compact
                              ? Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    UiTextField(
                                      controller: wCtrl,
                                      label: 'Width',
                                      keyboardType: TextInputType.number,
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    UiTextField(
                                      controller: hCtrl,
                                      label: 'Height',
                                      keyboardType: TextInputType.number,
                                    ),
                                  ],
                                )
                              : Row(
                                  children: [
                                    Expanded(
                                      child: UiTextField(
                                        controller: wCtrl,
                                        label: 'Width',
                                        keyboardType: TextInputType.number,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: UiTextField(
                                        controller: hCtrl,
                                        label: 'Height',
                                        keyboardType: TextInputType.number,
                                      ),
                                    ),
                                  ],
                                );
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              UiTextField(
                                controller: nameCtrl,
                                label: 'Layer Name',
                              ),
                              if (layer.payload is TextPayload) ...[
                                const SizedBox(height: AppSpacing.sm),
                                UiTextField(
                                  controller: textCtrl,
                                  label: 'Text Content',
                                ),
                              ],
                              const SizedBox(height: AppSpacing.sm),
                              coordinates,
                              const SizedBox(height: AppSpacing.sm),
                              dimensions,
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      UiButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        variant: UiButtonVariant.ghost,
                        child: const Text('Cancel'),
                      ),
                      UiButton(
                        onPressed: () {
                          final newX = double.tryParse(xCtrl.text) ?? layer.x;
                          final newY = double.tryParse(yCtrl.text) ?? layer.y;
                          final newW =
                              double.tryParse(wCtrl.text) ?? layer.width;
                          final newH =
                              double.tryParse(hCtrl.text) ?? layer.height;
                          NodePayload? updatedPayload = layer.payload;
                          if (layer.payload is TextPayload) {
                            updatedPayload = (layer.payload as TextPayload)
                                .copyWith(text: textCtrl.text);
                          }
                          setState(() {
                            _templateChildren[index] = layer.copyWith(
                              name: nameCtrl.text.trim().isEmpty
                                  ? layer.name
                                  : nameCtrl.text.trim(),
                              x: newX,
                              y: newY,
                              width: newW,
                              height: newH,
                              payload: updatedPayload,
                            );
                          });
                          _syncChanges();
                          Navigator.pop(dialogContext);
                        },
                        variant: UiButtonVariant.primary,
                        child: const Text('Apply'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      xCtrl.dispose();
      yCtrl.dispose();
      wCtrl.dispose();
      hCtrl.dispose();
      textCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.inline) return _buildInlineEditor(context);
    final tokens = context.appTokens;
    final dialogWidth = AppResponsive.dialogWidth(context, preferred: 720);
    final dialogHeight = AppResponsive.dialogHeight(context, preferred: 620);
    final compact = AppResponsive.isNarrow(context);
    return UiDialog(
      semanticsLabel: 'Component editor',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 720,
        maxHeight: 620,
      ),
      builder: (context, style) => SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: UiSurface(
          padding: AppResponsive.dialogPadding(context),
          color: tokens.panel,
          child: Column(
            children: [
              Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.accentSoft,
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(color: tokens.accent),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(
                        AppSpacing.xs + AppSpacing.xxs,
                      ),
                      child: Icon(
                        _payload.isMaster ? LucideIcons.box : LucideIcons.link,
                        color: tokens.accent,
                        size: AppIconSize.regular,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm + AppSpacing.xxs),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _payload.isMaster
                              ? 'Main Component Settings (Figma-Engine)'
                              : 'Component Instance Overrides',
                          style: style.titleTextStyle,
                        ),
                        Text(
                          _payload.isMaster
                              ? 'Define master properties, variants & nested shape templates'
                              : 'Linked to Master ID: ${_payload.masterComponentId}',
                          style: Theme.of(context).textTheme.labelSmall!
                              .copyWith(color: tokens.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (_payload.isMaster) ...[
                    UiIconButton(
                      icon: LucideIcons.settings,
                      tooltip: 'Component configuration',
                      onPressed: _showComponentConfigurationDialog,
                    ),
                    UiIconButton(
                      icon: LucideIcons.code,
                      tooltip: 'Toggle ready for dev',
                      onPressed: _toggleReadyForDev,
                    ),
                    if (widget.onCreateInstance != null)
                      UiIconButton(
                        icon: LucideIcons.copy,
                        tooltip: 'Create instance',
                        onPressed: widget.onCreateInstance,
                      ),
                  ] else ...[
                    if (widget.onGoToMainComponent != null)
                      UiIconButton(
                        icon: LucideIcons.externalLink,
                        tooltip: 'Go to main component',
                        onPressed: widget.onGoToMainComponent,
                      ),
                    if (widget.onPushChangesToMaster != null &&
                        _hasAnyInstanceChanges)
                      UiIconButton(
                        icon: LucideIcons.upload,
                        tooltip: 'Push changes to main component',
                        onPressed: widget.onPushChangesToMaster,
                      ),
                  ],
                  UiIconButton(
                    icon: LucideIcons.x,
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              SizedBox(height: compact ? AppSpacing.sm : AppSpacing.lg),
              Expanded(
                child: UiTabs(
                  scrollable: compact,
                  index: _tabController.index,
                  onChanged: (index) {
                    if (_tabController.index != index) {
                      setState(() => _tabController.animateTo(index));
                    }
                  },
                  expands: true,
                  tabs: [
                    UiTabEntry(
                      label: const Text('Properties & Props'),
                      child: _buildPropertiesTab(),
                    ),
                    UiTabEntry(
                      label: const Text('Layers / Shapes'),
                      child: _buildLayersTab(),
                    ),
                    UiTabEntry(
                      label: const Text('Styling'),
                      child: _buildStylingTab(),
                    ),
                  ],
                ),
              ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  if (!_payload.isMaster)
                    compact
                        ? UiIconButton(
                            icon: LucideIcons.rotateCcw,
                            tooltip: 'Reset all changes',
                            onPressed: _resetAllOverrides,
                          )
                        : UiButton(
                            onPressed: _resetAllOverrides,
                            variant: UiButtonVariant.outline,
                            prefix: const Icon(LucideIcons.rotateCcw, size: 14),
                            child: const Text('Reset all changes'),
                          ),
                  if (compact)
                    UiIconButton(
                      icon: LucideIcons.x,
                      tooltip: 'Close component editor',
                      onPressed: () => Navigator.pop(context),
                    )
                  else
                    UiButton(
                      onPressed: () => Navigator.pop(context),
                      variant: UiButtonVariant.ghost,
                      child: const Text('Close'),
                    ),
                  UiButton(
                    onPressed: () {
                      _syncChanges();
                      Navigator.pop(context);
                    },
                    variant: UiButtonVariant.primary,
                    prefix: const Icon(LucideIcons.check, size: 14),
                    child: Text(compact ? 'Save' : 'Save Changes'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInlineEditor(BuildContext context) {
    final tokens = context.appTokens;
    return Column(
      key: ValueKey('component-card-editor-${widget.node.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.accentSoft,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  child: Icon(
                    _payload.isMaster ? LucideIcons.box : LucideIcons.link,
                    color: tokens.accent,
                    size: AppIconSize.regular,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _payload.isMaster
                          ? 'Main component'
                          : 'Component instance',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      _payload.isMaster
                          ? 'Changes sync to every instance'
                          : 'Overrides apply to this instance',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                    ),
                  ],
                ),
              ),
              if (widget.showEditorActions && _payload.isMaster) ...[
                UiIconButton(
                  icon: LucideIcons.settings,
                  tooltip: 'Component configuration',
                  onPressed: _showComponentConfigurationDialog,
                ),
                UiIconButton(
                  icon: LucideIcons.code,
                  tooltip: 'Toggle ready for dev',
                  onPressed: _toggleReadyForDev,
                ),
                if (widget.onCreateInstance != null)
                  UiIconButton(
                    icon: LucideIcons.copy,
                    tooltip: 'Create instance',
                    onPressed: widget.onCreateInstance,
                  ),
              ],
              if (widget.showEditorActions && !_payload.isMaster) ...[
                if (widget.onGoToMainComponent != null)
                  UiIconButton(
                    icon: LucideIcons.externalLink,
                    tooltip: 'Go to main component',
                    onPressed: widget.onGoToMainComponent,
                  ),
                if (widget.onPushChangesToMaster != null &&
                    _hasAnyInstanceChanges)
                  UiIconButton(
                    icon: LucideIcons.upload,
                    tooltip: 'Push changes to main component',
                    onPressed: widget.onPushChangesToMaster,
                  ),
                UiIconButton(
                  icon: LucideIcons.rotateCcw,
                  tooltip: 'Reset all changes',
                  onPressed: _resetAllOverrides,
                ),
                if (widget.onDetach != null)
                  UiIconButton(
                    icon: LucideIcons.unlink,
                    tooltip: 'Detach instance',
                    onPressed: () {
                      _syncChanges();
                      widget.onDetach!.call();
                    },
                  ),
              ],
            ],
          ),
        ),
        const AppDivider(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
        ),
        UiSectionHeader(title: _payload.isMaster ? 'COMPONENT' : 'INSTANCE'),
        const SizedBox(height: AppSpacing.sm),
        _buildPropertiesTab(),
        const AppDivider(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
        ),
        _buildLayersTab(),
        const AppDivider(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
        ),
        UiSectionHeader(title: 'APPEARANCE'),
        const SizedBox(height: AppSpacing.xs),
        _buildStylingTab(),
      ],
    );
  }

  Widget _buildPropertiesTab() {
    return ListView(
      primary: widget.inline ? false : null,
      shrinkWrap: widget.inline,
      physics: widget.inline ? const NeverScrollableScrollPhysics() : null,
      children: _propertiesTabChildren(),
    );
  }

  List<Widget> _propertiesTabChildren() {
    final tokens = context.appTokens;
    if (!_payload.isMaster) {
      final description = _payload.description.trim();
      return [
        _buildSwapComponentSection(),
        if (description.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            description,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          ),
        ],
        if (_payload.documentationUrl.trim().isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          SelectableText(
            _payload.documentationUrl,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.accent),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        UiSectionHeader(title: 'COMPONENT PROPERTIES'),
        const SizedBox(height: AppSpacing.sm),
        if (_properties.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(
              'This component has no exposed properties.',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
            ),
          )
        else
          ..._properties.map(_buildPropertyItemCard),
        const SizedBox(height: AppSpacing.lg),
        _buildVariantsSection(),
        const SizedBox(height: AppSpacing.lg),
        _buildSlotsSection(),
        for (final nested in ComponentInstanceFactory.exposedNestedInstances(
          _payload,
        )) ...[
          const SizedBox(height: AppSpacing.lg),
          UiSectionHeader(title: 'NESTED INSTANCE: ${nested.name}'),
          for (final property
              in (nested.payload as ComponentPayload).properties)
            _nestedPropertyControl(nested, property),
        ],
      ];
    }

    return [
      UiTextField(
        controller: _nameController,
        label: 'Component Name',
        onChanged: (_) => _syncChanges(),
      ),
      const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
      UiTextField(
        controller: _descController,
        label: 'Description / Usage Instructions',
        minLines: 2,
        maxLines: 2,
        onChanged: (_) => _syncChanges(),
      ),
      const SizedBox(height: AppSpacing.lg),
      Row(
        children: [
          Expanded(
            child: UiSectionHeader(
              title: widget.inline
                  ? 'COMPONENT PROPS'
                  : 'COMPONENT PROPS (Figma-Style)',
            ),
          ),
          if (widget.inline)
            UiIconButton(
              icon: LucideIcons.plus,
              tooltip: 'New component property',
              onPressed: _addPropertyDialog,
            )
          else
            UiButton(
              onPressed: _addPropertyDialog,
              variant: UiButtonVariant.outline,
              size: UiButtonSize.sm,
              prefix: const Icon(LucideIcons.plus, size: 13),
              child: const Text('New Prop'),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
      if (_properties.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Text(
            'No custom props configured. Add Text, Boolean switch, or Variant props to expose editable controls for instances.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          ),
        )
      else
        ..._properties.map(_buildPropertyItemCard),
      const SizedBox(height: AppSpacing.lg),
      _buildVariantsSection(),
      const SizedBox(height: AppSpacing.lg),
      _buildSlotsSection(),
      if (_payload.isMaster) ...[
        const SizedBox(height: AppSpacing.lg),
        _buildTokenBindingsSection(),
      ],
    ];
  }

  Widget _buildSwapComponentSection() {
    final masters = _mainComponentSwapOptions;
    final items = {
      for (final master in masters)
        _componentId(master):
            (master.payload as ComponentPayload).componentName,
    };
    return UiSelect<String>(
      label: 'Main component',
      items: items,
      value: items.containsKey(_payload.masterComponentId)
          ? _payload.masterComponentId
          : null,
      enabled: items.isNotEmpty,
      onChanged: (value) {
        if (value != null && value != _payload.masterComponentId) {
          _swapMainComponent(value);
        }
      },
    );
  }

  Widget _buildVariantsSection() {
    final tokens = context.appTokens;
    if (!_payload.isMaster) {
      final options = {
        for (final variant in _payload.variants) variant.id: variant.name,
      };
      return Row(
        children: [
          Expanded(
            child: UiSelect<String>(
              label: 'Component variant',
              items: options,
              value: options.containsKey(_payload.variantId)
                  ? _payload.variantId
                  : _payload.resolveVariant()?.id,
              enabled: options.isNotEmpty,
              onChanged: (value) {
                setState(() {
                  _payload = _applyInstanceSwapValues(
                    ComponentInstanceFactory.setVariant(_payload, value),
                  );
                });
                _syncChanges();
              },
            ),
          ),
          if (_payload.variantId != null)
            UiIconButton(
              icon: LucideIcons.rotateCcw,
              tooltip: 'Reset variant',
              onPressed: () {
                setState(() {
                  _payload = _applyInstanceSwapValues(
                    ComponentInstanceFactory.setVariant(_payload, null),
                  );
                });
                _syncChanges();
              },
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: UiSectionHeader(
                title: widget.inline ? 'VARIANTS' : 'COMPONENT VARIANTS',
              ),
            ),
            if (widget.inline)
              UiIconButton(
                icon: LucideIcons.plus,
                tooltip: 'New component variant',
                onPressed: _addVariantDialog,
              )
            else
              UiButton(
                onPressed: _addVariantDialog,
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 13),
                child: const Text('New Variant'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_payload.variants.isEmpty)
          Text(
            'Create named visual states and select them per instance.',
            style: Theme.of(
              context,
            ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
          )
        else
          ..._payload.variants.asMap().entries.map((entry) {
            final index = entry.key;
            final variant = entry.value;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                children: [
                  Icon(LucideIcons.option, size: 15, color: tokens.accent),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      '${variant.name}${variant.isDefault ? ' · default' : ''}',
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: AppTypography.labelSize,
                      ),
                    ),
                  ),
                  UiIconButton(
                    icon: LucideIcons.arrowUp,
                    tooltip: 'Move ${variant.name} up',
                    onPressed: index > 0 ? () => _moveVariant(index, -1) : null,
                  ),
                  UiIconButton(
                    icon: LucideIcons.arrowDown,
                    tooltip: 'Move ${variant.name} down',
                    onPressed: index < _payload.variants.length - 1
                        ? () => _moveVariant(index, 1)
                        : null,
                  ),
                  UiIconButton(
                    icon: LucideIcons.pencil,
                    tooltip: 'Edit variant values',
                    onPressed: () => _editVariantDialog(variant),
                  ),
                  UiIconButton(
                    icon: LucideIcons.trash2,
                    tooltip: 'Delete Variant',
                    variant: UiButtonVariant.destructive,
                    onPressed: () {
                      final variants = _payload.variants
                          .where((candidate) => candidate.id != variant.id)
                          .toList(growable: false);
                      setState(() {
                        _payload = _payload.copyWith(
                          variants: variants,
                          variantId: _payload.variantId == variant.id
                              ? null
                              : _payload.variantId,
                        );
                      });
                      _syncChanges();
                    },
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  void _moveVariant(int index, int delta) {
    final nextIndex = index + delta;
    if (nextIndex < 0 || nextIndex >= _payload.variants.length) return;
    final variants = List<ComponentVariant>.from(_payload.variants);
    final item = variants.removeAt(index);
    variants.insert(nextIndex, item);
    setState(() {
      _payload = _payload.copyWith(variants: variants);
    });
    _syncChanges();
  }

  void _addVariantDialog() {
    showUiDialog<void>(
      context: context,
      builder: (_) => _AddComponentVariantDialog(
        onAdd: (name) {
          final variant = ComponentVariant(
            id: const Uuid().v4().substring(0, 8),
            name: name,
            isDefault: _payload.variants.isEmpty,
            propertyValues: {
              for (final property in _properties)
                property.id: property.defaultValue,
            },
          );
          setState(() {
            _payload = _payload.copyWith(
              variants: [..._payload.variants, variant],
            );
          });
          _syncChanges();
        },
      ),
    );
  }

  void _editVariantDialog(ComponentVariant variant) {
    final nameController = TextEditingController(text: variant.name);
    final values = Map<String, dynamic>.from(variant.propertyValues);
    final textControllers = <String, TextEditingController>{};
    showUiDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => UiDialog(
          semanticsLabel: 'Edit component variant',
          constraints: AppResponsive.dialogConstraints(
            context,
            maxWidth: 460,
            maxHeight: 620,
          ),
          builder: (context, style) => SizedBox(
            width: AppResponsive.dialogWidth(context, preferred: 460),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: AppResponsive.dialogHeight(context, preferred: 620),
              ),
              child: Padding(
                padding: AppResponsive.dialogPadding(context),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Edit variant', style: style.titleTextStyle),
                    const SizedBox(height: AppSpacing.md),
                    UiTextField(
                      controller: nameController,
                      label: 'Variant name',
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final property in _properties)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.sm,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      property.name,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.labelMedium,
                                    ),
                                  ),
                                  Expanded(
                                    child: _variantValueEditor(
                                      property,
                                      values,
                                      setDialogState,
                                      textControllers,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: AppSpacing.sm,
                      children: [
                        UiButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          variant: UiButtonVariant.ghost,
                          child: const Text('Cancel'),
                        ),
                        UiButton(
                          onPressed: () {
                            final name = nameController.text.trim();
                            if (name.isEmpty) return;
                            final nextVariants = _payload.variants
                                .map(
                                  (candidate) => candidate.id == variant.id
                                      ? candidate.copyWith(
                                          name: name,
                                          propertyValues: values,
                                        )
                                      : candidate,
                                )
                                .toList(growable: false);
                            setState(
                              () => _payload = _payload.copyWith(
                                variants: nextVariants,
                              ),
                            );
                            _syncChanges();
                            Navigator.pop(dialogContext);
                          },
                          variant: UiButtonVariant.primary,
                          child: const Text('Save variant'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      nameController.dispose();
      for (final controller in textControllers.values) {
        controller.dispose();
      }
    });
  }

  Widget _variantValueEditor(
    ComponentProperty property,
    Map<String, dynamic> values,
    StateSetter setDialogState,
    Map<String, TextEditingController> textControllers,
  ) {
    final current = values[property.id] ?? property.defaultValue;
    switch (property.type) {
      case ComponentPropType.boolean:
        return UiSwitch(
          semanticsLabel: property.name,
          value: current is bool ? current : false,
          onChange: (value) {
            setDialogState(() => values[property.id] = value);
          },
        );
      case ComponentPropType.variant:
        final options = property.options;
        return UiSelect<String>(
          items: {for (final option in options) option: option},
          value: options.contains(current)
              ? current.toString()
              : (options.isNotEmpty ? options.first : null),
          enabled: options.isNotEmpty,
          onChanged: (value) {
            if (value != null) {
              setDialogState(() => values[property.id] = value);
            }
          },
        );
      case ComponentPropType.instanceSwap:
        final allowedIds = property.options.toSet();
        final items = {
          for (final master in _componentSwapOptions)
            if (allowedIds.isEmpty || allowedIds.contains(_componentId(master)))
              _componentId(master):
                  (master.payload as ComponentPayload).componentName,
        };
        final selected = current?.toString();
        return UiSelect<String>(
          items: items,
          value: items.containsKey(selected) ? selected : null,
          enabled: items.isNotEmpty,
          onChanged: (value) {
            if (value != null) {
              setDialogState(() => values[property.id] = value);
            }
          },
        );
      case ComponentPropType.text:
      case ComponentPropType.richText:
      case ComponentPropType.link:
      case ComponentPropType.image:
      case ComponentPropType.number:
      case ComponentPropType.id:
      case ComponentPropType.altText:
        final text = current?.toString() ?? '';
        final controller = textControllers.putIfAbsent(
          property.id,
          () => TextEditingController(text: text),
        );
        if (controller.text != text) controller.text = text;
        return UiTextField(
          controller: controller,
          hint: _propDefaultHint(property.type),
          minLines: property.type == ComponentPropType.richText ? 2 : 1,
          maxLines: property.type == ComponentPropType.richText ? 4 : 1,
          keyboardType: property.type == ComponentPropType.number
              ? const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                )
              : null,
          onChanged: (value) {
            final parsed = _parseAndValidatePropInput(
              property.type,
              value,
              fallback: property.defaultValue,
            );
            if (parsed.valid) {
              values[property.id] = parsed.value;
            }
          },
        );
    }
  }

  Widget _buildSlotsSection() {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: UiSectionHeader(title: 'CONTENT SLOTS')),
            if (_payload.isMaster && widget.inline)
              UiIconButton(
                icon: LucideIcons.plus,
                tooltip: 'New content slot',
                onPressed: _addSlotDialog,
              )
            else if (_payload.isMaster)
              UiButton(
                onPressed: _addSlotDialog,
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 13),
                child: const Text('New Slot'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_payload.slots.isEmpty)
          Text(
            'Slots let instances replace a defined content region.',
            style: Theme.of(
              context,
            ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
          )
        else
          ..._payload.slots.map(
            (slot) => Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                children: [
                  Icon(LucideIcons.layers, size: 15, color: tokens.accent),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      '${slot.name} · ${slot.width.toInt()}×${slot.height.toInt()}',
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: AppTypography.labelSize,
                      ),
                    ),
                  ),
                  if (!_payload.isMaster &&
                      _payload.slotContent.containsKey(slot.id))
                    UiIconButton(
                      icon: LucideIcons.rotateCcw,
                      tooltip: 'Use Slot Fallback',
                      onPressed: () {
                        setState(() {
                          _payload = ComponentInstanceFactory.clearSlotContent(
                            _payload,
                            slot.id,
                          );
                        });
                        _syncChanges();
                      },
                    ),
                  if (_payload.isMaster)
                    UiIconButton(
                      icon: LucideIcons.trash2,
                      tooltip: 'Delete Slot',
                      variant: UiButtonVariant.destructive,
                      onPressed: () {
                        setState(() {
                          _payload = _payload.copyWith(
                            slots: _payload.slots
                                .where((candidate) => candidate.id != slot.id)
                                .toList(growable: false),
                            slotContent: Map<String, List<CanvasNode>>.from(
                              _payload.slotContent,
                            )..remove(slot.id),
                          );
                        });
                        _syncChanges();
                      },
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  void _addSlotDialog() {
    showUiDialog<void>(
      context: context,
      builder: (_) => _AddComponentSlotDialog(
        onAdd: (name) {
          setState(() {
            _payload = _payload.copyWith(
              slots: [
                ..._payload.slots,
                ComponentSlot(
                  id: const Uuid().v4().substring(0, 8),
                  name: name,
                  width: widget.node.width,
                  height: 40,
                ),
              ],
            );
          });
          _syncChanges();
        },
      ),
    );
  }

  TextEditingController _tokenControllerFor(String tokenId) {
    return _tokenBindingControllers.putIfAbsent(
      tokenId,
      () => TextEditingController(text: _payload.tokenBindings[tokenId] ?? ''),
    );
  }

  Widget _buildTokenBindingsSection() {
    final tokens = context.appTokens;
    final targets = <String>['backgroundColor', 'borderColor'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiSectionHeader(title: 'DESIGN TOKEN BINDINGS'),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Use token IDs from the document token manager. Overrides still win on instances.',
          style: Theme.of(
            context,
          ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
        ),
        const SizedBox(height: AppSpacing.sm),
        ...[
          ..._properties.map((property) => (property.id, property.name)),
          ...targets.map((target) => (target, target)),
        ].map(
          (target) => Padding(
            padding: const EdgeInsets.only(
              bottom: AppSpacing.xs + AppSpacing.xxs,
            ),
            child: UiTextField(
              key: ValueKey('component-token-${target.$1}'),
              controller: _tokenControllerFor(target.$1),
              label: '${target.$2} token ID',
              onChanged: (value) {
                setState(() {
                  _payload = ComponentInstanceFactory.setTokenBinding(
                    _payload,
                    target.$1,
                    value,
                  );
                });
                _syncChanges();
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _nestedPropertyControl(CanvasNode nested, ComponentProperty property) {
    final payload = nested.payload as ComponentPayload;
    final value =
        payload.resolvedPropertyValue(property.id) ?? property.defaultValue;
    void update(Object? next) {
      setState(() {
        _payload = ComponentInstanceFactory.updateNestedInstanceProperty(
          _payload,
          nestedNodeId: nested.id,
          propertyIdOrName: property.id,
          value: next,
          availableMasters: widget.availableComponents,
        );
        _templateChildren = List<CanvasNode>.from(_payload.templateChildren);
      });
      _syncChanges();
    }

    final options = property.type == ComponentPropType.instanceSwap
        ? {
            for (final master in _componentSwapOptions)
              _componentId(master):
                  (master.payload as ComponentPayload).componentName,
          }
        : {for (final option in property.options) option: option};
    return Row(
      children: [
        Expanded(child: Text(property.name)),
        Expanded(
          child: property.type == ComponentPropType.boolean
              ? UiSwitch(
                  semanticsLabel: property.name,
                  value: value == true,
                  onChange: update,
                )
              : _isTextEditableProp(property.type)
              ? UiTextField(
                  controller: _propertyController(
                    property.copyWith(id: 'nested-${nested.id}-${property.id}'),
                    value,
                  ),
                  hint: _propDefaultHint(property.type),
                  onChanged: (raw) {
                    final parsed = _parseAndValidatePropInput(
                      property.type,
                      raw,
                      fallback: property.defaultValue,
                    );
                    if (parsed.valid) {
                      update(parsed.value);
                    }
                  },
                )
              : UiSelect<String>(
                  label: property.name,
                  items: options,
                  value: options.containsKey(value?.toString())
                      ? value.toString()
                      : null,
                  enabled: options.isNotEmpty,
                  onChanged: update,
                ),
        ),
        UiIconButton(
          icon: LucideIcons.rotateCcw,
          tooltip: 'Reset nested ${property.name}',
          onPressed: () {
            setState(() {
              _payload = ComponentInstanceFactory.resetNestedInstanceProperty(
                _payload,
                nestedNodeId: nested.id,
                propertyIdOrName: property.id,
                availableMasters: widget.availableComponents,
              );
              _templateChildren = List<CanvasNode>.from(
                _payload.templateChildren,
              );
            });
            _syncChanges();
          },
        ),
      ],
    );
  }

  Widget _buildPropertyItemCard(ComponentProperty prop) {
    final tokens = context.appTokens;
    final icon = switch (prop.type) {
      ComponentPropType.boolean => LucideIcons.files,
      ComponentPropType.variant => LucideIcons.list,
      ComponentPropType.instanceSwap => LucideIcons.link,
      ComponentPropType.text => LucideIcons.type,
      ComponentPropType.richText => LucideIcons.alignLeft,
      ComponentPropType.link => LucideIcons.externalLink,
      ComponentPropType.image => LucideIcons.image,
      ComponentPropType.number => LucideIcons.hash,
      ComponentPropType.id => LucideIcons.tag,
      ComponentPropType.altText => LucideIcons.fileText,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: tokens.accent),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      prop.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: AppTypography.labelSize,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Type: ${prop.type.name}',
                      style: TextStyle(
                        color: tokens.textMuted,
                        fontSize: AppTypography.metadataSize,
                      ),
                    ),
                  ],
                ),
              ),
              if (!_payload.isMaster && _hasPropertyOverride(prop))
                UiIconButton(
                  icon: LucideIcons.rotateCcw,
                  tooltip: 'Reset ${prop.name}',
                  onPressed: () => _resetPropertyOverride(prop),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          _buildPropValueWidget(prop, _currentPropertyValue(prop)),
          if (_payload.isMaster)
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                UiIconButton(
                  icon: LucideIcons.pencil,
                  tooltip: 'Edit ${prop.name}',
                  onPressed: () => _editPropertyDialog(prop),
                ),
                UiIconButton(
                  icon: LucideIcons.arrowUp,
                  tooltip: 'Move ${prop.name} up',
                  onPressed: _properties.indexOf(prop) > 0
                      ? () => _moveProperty(_properties.indexOf(prop), -1)
                      : null,
                ),
                UiIconButton(
                  icon: LucideIcons.arrowDown,
                  tooltip: 'Move ${prop.name} down',
                  onPressed: _properties.indexOf(prop) < _properties.length - 1
                      ? () => _moveProperty(_properties.indexOf(prop), 1)
                      : null,
                ),
                UiIconButton(
                  icon: LucideIcons.trash2,
                  tooltip: 'Remove property',
                  variant: UiButtonVariant.destructive,
                  onPressed: () {
                    setState(() {
                      _properties.removeWhere(
                        (candidate) => candidate.id == prop.id,
                      );
                      _propertyValues.remove(prop.id);
                      _payload = _payload.copyWith(
                        properties: _properties,
                        propertyValues: _propertyValues,
                        overrides: Map<String, dynamic>.from(_payload.overrides)
                          ..remove(prop.id)
                          ..remove(prop.name),
                      );
                    });
                    _syncChanges();
                  },
                ),
              ],
            ),
        ],
      ),
    );
  }

  TextEditingController _propertyController(
    ComponentProperty property,
    Object? value,
  ) {
    final text = value?.toString() ?? '';
    final controller = _propertyValueControllers.putIfAbsent(
      property.id,
      () => TextEditingController(text: text),
    );
    if (controller.text != text) {
      controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    return controller;
  }

  Widget _buildPropValueWidget(ComponentProperty prop, dynamic currentVal) {
    switch (prop.type) {
      case ComponentPropType.boolean:
        final boolVal = currentVal is bool ? currentVal : true;
        return UiSwitch(
          semanticsLabel: prop.name,
          value: boolVal,
          onChange: (val) => _setPropertyValue(prop, val),
        );
      case ComponentPropType.variant:
        final options = prop.options;
        return UiSelect<String>(
          items: {for (final option in options) option: option},
          value: options.contains(currentVal)
              ? currentVal.toString()
              : (options.isNotEmpty ? options.first : null),
          label: prop.name,
          enabled: options.isNotEmpty,
          onChanged: (val) {
            if (val != null) {
              _setPropertyValue(prop, val);
            }
          },
        );
      case ComponentPropType.instanceSwap:
        final allowedIds = prop.options.toSet();
        final options = _componentSwapOptions
            .where(
              (master) =>
                  allowedIds.isEmpty ||
                  allowedIds.contains(_componentId(master)),
            )
            .toList(growable: false);
        options.sort((a, b) {
          final ai = prop.preferredValues.indexOf(_componentId(a));
          final bi = prop.preferredValues.indexOf(_componentId(b));
          return (ai < 0 ? prop.preferredValues.length : ai).compareTo(
            bi < 0 ? prop.preferredValues.length : bi,
          );
        });
        final items = {
          for (final master in options)
            _componentId(master):
                (master.payload as ComponentPayload).componentName,
        };
        final selected = currentVal?.toString();
        return UiSelect<String>(
          items: items,
          value: items.containsKey(selected) ? selected : null,
          label: prop.name,
          enabled: items.isNotEmpty,
          onChanged: (value) {
            if (value != null) _setPropertyValue(prop, value);
          },
        );
      case ComponentPropType.text:
      case ComponentPropType.richText:
      case ComponentPropType.link:
      case ComponentPropType.image:
      case ComponentPropType.number:
      case ComponentPropType.id:
      case ComponentPropType.altText:
        return UiTextField(
          controller: _propertyController(prop, currentVal),
          hint: _propDefaultHint(prop.type),
          minLines: prop.type == ComponentPropType.richText ? 2 : 1,
          maxLines: prop.type == ComponentPropType.richText ? 4 : 1,
          keyboardType: prop.type == ComponentPropType.number
              ? const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                )
              : null,
          onChanged: (val) {
            final parsed = _parseAndValidatePropInput(
              prop.type,
              val,
              fallback: prop.defaultValue,
            );
            if (parsed.valid) {
              _setPropertyValue(prop, parsed.value);
            }
          },
        );
    }
  }

  Widget _buildLayersTab() {
    final tokens = context.appTokens;
    if (!_payload.isMaster) {
      return ListView(
        primary: widget.inline ? false : null,
        shrinkWrap: widget.inline,
        physics: widget.inline ? const NeverScrollableScrollPhysics() : null,
        children: [
          const UiSectionHeader(title: 'LINKED LAYERS'),
          const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
          if (_templateChildren.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.page),
                child: Icon(
                  LucideIcons.layers,
                  color: tokens.textMuted,
                  size: AppIconSize.large,
                ),
              ),
            )
          else
            ..._templateChildren.asMap().entries.map((entry) {
              final idx = entry.key;
              final child = entry.value;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  children: [
                    Icon(
                      _getShapeIcon(child.type),
                      size: 15,
                      color: tokens.accent,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        child.name ?? 'Layer ${idx + 1}',
                        style: TextStyle(
                          color: tokens.text,
                          fontSize: AppTypography.labelSize,
                        ),
                      ),
                    ),
                    Icon(LucideIcons.lock, size: 14, color: tokens.textMuted),
                  ],
                ),
              );
            }),
        ],
      );
    }

    return ListView(
      primary: widget.inline ? false : null,
      shrinkWrap: widget.inline,
      physics: widget.inline ? const NeverScrollableScrollPhysics() : null,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: UiSectionHeader(
                title: widget.inline
                    ? 'SHAPE LAYERS'
                    : 'INNER TEMPLATE SHAPES & LAYERS',
              ),
            ),
            if (widget.inline)
              UiIconButton(
                icon: LucideIcons.plus,
                tooltip: 'Add shape layer',
                onPressed: () => _showAddLayerMenu(context, Offset.zero),
              )
            else
              UiButton(
                onPressed: () => _showAddLayerMenu(context, Offset.zero),
                variant: UiButtonVariant.primary,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 14),
                child: const Text('Add Shape Layer'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm + AppSpacing.xxs),
        if (_templateChildren.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Row(
              children: [
                Icon(
                  LucideIcons.layers,
                  color: tokens.textMuted,
                  size: AppIconSize.regular,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'No component layers',
                        style: Theme.of(
                          context,
                        ).textTheme.labelMedium?.copyWith(color: tokens.text),
                      ),
                      Text(
                        'Add a layer to define the content shared by instances.',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else
          ..._templateChildren.asMap().entries.map((entry) {
            final idx = entry.key;
            final child = entry.value;
            return Padding(
              key: ValueKey(child.id),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                children: [
                  Icon(
                    _getShapeIcon(child.type),
                    size: 15,
                    color: tokens.accent,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          child.name ?? 'Layer #${idx + 1}',
                          style: TextStyle(
                            color: tokens.text,
                            fontSize: AppTypography.labelSize,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${child.type.name} • pos: (${child.x.toInt()}, ${child.y.toInt()}) • size: ${child.width.toInt()}x${child.height.toInt()}',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: AppTypography.metadataSize,
                          ),
                        ),
                      ],
                    ),
                  ),
                  UiIconButton(
                    icon: LucideIcons.pencil,
                    tooltip: 'Edit Shape Properties',
                    onPressed: () => _editLayerDialog(idx),
                  ),
                  UiIconButton(
                    icon: LucideIcons.trash2,
                    tooltip: 'Delete Shape Layer',
                    variant: UiButtonVariant.destructive,
                    onPressed: () {
                      setState(() => _templateChildren.removeAt(idx));
                      _syncChanges();
                    },
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  IconData _getShapeIcon(NodeType type) {
    switch (type) {
      case NodeType.rectangle:
        return LucideIcons.square;
      case NodeType.ellipse:
        return LucideIcons.circle;
      case NodeType.diamond:
        return LucideIcons.triangle;
      case NodeType.cylinder:
        return LucideIcons.inbox;
      case NodeType.parallelogram:
        return LucideIcons.panelLeft;
      case NodeType.text:
        return LucideIcons.type;
      case NodeType.frame:
        return LucideIcons.focus;
      default:
        return LucideIcons.layers;
    }
  }

  Widget _buildStylingTab() {
    final tokens = context.appTokens;
    if (!_payload.isMaster) {
      return ListView(
        primary: widget.inline ? false : null,
        shrinkWrap: widget.inline,
        physics: widget.inline ? const NeverScrollableScrollPhysics() : null,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(
              'Style follows the main component. Detach this instance to edit its style independently.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
          ),
        ],
      );
    }

    return ListView(
      primary: widget.inline ? false : null,
      shrinkWrap: widget.inline,
      physics: widget.inline ? const NeverScrollableScrollPhysics() : null,
      children: [
        _buildColorPickerRow('Fill', _payload.backgroundColor, (color) {
          setState(() => _payload = _payload.copyWith(backgroundColor: color));
          _syncChanges();
        }),
        _buildColorPickerRow('Stroke', _payload.borderColor, (color) {
          setState(() => _payload = _payload.copyWith(borderColor: color));
          _syncChanges();
        }),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Stroke width',
          style: Theme.of(
            context,
          ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
        ),
        UiSlider(
          value: _payload.borderWidth.clamp(0.0, 12.0) / 12,
          onChanged: (value) {
            setState(
              () => _payload = _payload.copyWith(borderWidth: value * 12),
            );
            _syncChanges();
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  'Show Component Badge Indicator',
                  style: Theme.of(
                    context,
                  ).textTheme.labelMedium!.copyWith(color: tokens.text),
                ),
              ),
            ),
            UiSwitch(
              semanticsLabel: 'Show Component Badge Indicator',
              value: _payload.showBadge,
              onChange: (val) {
                setState(() => _payload = _payload.copyWith(showBadge: val));
                _syncChanges();
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Corner Radius',
          style: Theme.of(
            context,
          ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
        ),
        UiSlider(
          value: _payload.cornerRadius.clamp(0.0, 32.0) / 32,
          onChanged: (value) {
            setState(
              () => _payload = _payload.copyWith(cornerRadius: value * 32),
            );
            _syncChanges();
          },
        ),
      ],
    );
  }

  Widget _buildColorPickerRow(
    String label,
    Color color,
    ValueChanged<Color> onColorChanged,
  ) {
    final tokens = context.appTokens;
    final argb = color.toARGB32();
    final hexColor = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    final opacityPercent = (((argb >> 24) & 0xFF) * 100 / 255).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.labelSmall!.copyWith(color: tokens.text),
            ),
          ),
          UiButton(
            semanticsLabel: 'Choose $label color',
            variant: UiButtonVariant.ghost,
            size: UiButtonSize.sm,
            iconOnly: true,
            onPressed: () {
              showUiDialog<void>(
                context: context,
                builder: (dialogContext) => ColorPickerDialog(
                  dialogContext: dialogContext,
                  dialogLabel: 'Choose $label color',
                  title: label,
                  currentColor: color,
                  onColorChanged: onColorChanged,
                ),
              );
            },
            child: Container(
              width: 24,
              height: 20,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: tokens.panelBorder),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            '#${hexColor.toUpperCase()}',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: tokens.textMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const Spacer(),
          Text(
            '$opacityPercent%',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: tokens.textMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddComponentVariantDialog extends StatefulWidget {
  const _AddComponentVariantDialog({required this.onAdd});

  final ValueChanged<String> onAdd;

  @override
  State<_AddComponentVariantDialog> createState() =>
      _AddComponentVariantDialogState();
}

class _AddComponentVariantDialogState
    extends State<_AddComponentVariantDialog> {
  late final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _buildComponentNameDialog(
    context: context,
    title: 'Add Component Variant',
    label: 'Variant Name',
    hint: 'Primary, Secondary, Disabled',
    actionLabel: 'Add Variant',
    controller: _controller,
    onAdd: widget.onAdd,
  );
}

class _AddComponentSlotDialog extends StatefulWidget {
  const _AddComponentSlotDialog({required this.onAdd});

  final ValueChanged<String> onAdd;

  @override
  State<_AddComponentSlotDialog> createState() =>
      _AddComponentSlotDialogState();
}

class _AddComponentSlotDialogState extends State<_AddComponentSlotDialog> {
  late final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _buildComponentNameDialog(
    context: context,
    title: 'Add Content Slot',
    label: 'Slot Name',
    hint: 'Body, icon, footer',
    actionLabel: 'Add Slot',
    controller: _controller,
    onAdd: widget.onAdd,
  );
}

Widget _buildComponentNameDialog({
  required BuildContext context,
  required String title,
  required String label,
  required String hint,
  required String actionLabel,
  required TextEditingController controller,
  required ValueChanged<String> onAdd,
}) {
  return UiDialog(
    constraints: AppResponsive.dialogConstraints(
      context,
      maxWidth: 420,
      maxHeight: 420,
    ),
    builder: (context, style) => SizedBox(
      width: AppResponsive.dialogWidth(context, preferred: 420),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: AppResponsive.dialogHeight(context, preferred: 420),
        ),
        child: Padding(
          padding: AppResponsive.dialogPadding(context),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: style.titleTextStyle),
                const SizedBox(height: AppSpacing.md),
                UiTextField(
                  controller: controller,
                  autofocus: true,
                  label: label,
                  hint: hint,
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    UiButton(
                      onPressed: () => Navigator.of(context).pop(),
                      variant: UiButtonVariant.ghost,
                      child: const Text('Cancel'),
                    ),
                    UiButton(
                      onPressed: () {
                        final name = controller.text.trim();
                        if (name.isEmpty) return;
                        onAdd(name);
                        Navigator.of(context).pop();
                      },
                      variant: UiButtonVariant.primary,
                      child: Text(actionLabel),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
