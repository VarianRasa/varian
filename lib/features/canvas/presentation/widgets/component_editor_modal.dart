import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:uuid/uuid.dart';
import '../../../../app/theme.dart';
import '../../../../app/widgets/forui_primitives.dart';
import '../../../../domain/models/component_payload.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';

class ComponentEditorModal extends StatefulWidget {
  final CanvasNode node;
  final ValueChanged<CanvasNode> onUpdate;

  const ComponentEditorModal({
    super.key,
    required this.node,
    required this.onUpdate,
  });

  static Future<void> show(
    BuildContext context, {
    required CanvasNode node,
    required ValueChanged<CanvasNode> onUpdate,
  }) {
    return showUiDialog<void>(
      context: context,
      builder: (context) =>
          ComponentEditorModal(node: node, onUpdate: onUpdate),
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
  late ComponentPayload _payload;
  late List<ComponentProperty> _properties;
  late Map<String, dynamic> _propertyValues;
  late List<CanvasNode> _templateChildren;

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
    _properties = List<ComponentProperty>.from(_payload.properties);
    _propertyValues = Map<String, dynamic>.from(_payload.propertyValues);
    _templateChildren = List<CanvasNode>.from(_payload.templateChildren);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _syncChanges() {
    final updatedPayload = _payload.copyWith(
      componentName: _nameController.text.trim().isEmpty
          ? 'Component'
          : _nameController.text.trim(),
      description: _descController.text.trim(),
      properties: _properties,
      propertyValues: _propertyValues,
      templateChildren: _templateChildren,
    );
    _payload = updatedPayload;
    final updatedNode = widget.node.copyWith(
      name: updatedPayload.componentName,
      payload: updatedPayload,
    );
    widget.onUpdate(updatedNode);
  }

  void _addPropertyDialog() {
    final nameCtrl = TextEditingController();
    ComponentPropType selectedType = ComponentPropType.text;
    final optionsCtrl = TextEditingController(
      text: 'Primary, Secondary, Danger, Ghost',
    );

    showUiDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          return FDialog(
            builder: (context, style) => SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Add Component Property (Figma Prop)',
                    style: style.titleTextStyle,
                  ),
                  const SizedBox(height: 14),
                  UiTextField(
                    controller: nameCtrl,
                    autofocus: true,
                    label: 'Property Name',
                    hint: 'label, hasIcon, variant',
                  ),
                  const SizedBox(height: 12),
                  UiSelect<ComponentPropType>(
                    items: const {
                      'Text Prop': ComponentPropType.text,
                      'Boolean Switch': ComponentPropType.boolean,
                      'Variant Options': ComponentPropType.variant,
                    },
                    value: selectedType,
                    label: 'Type',
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedType = val);
                      }
                    },
                  ),
                  if (selectedType == ComponentPropType.variant) ...[
                    const SizedBox(height: 10),
                    UiTextField(
                      controller: optionsCtrl,
                      label: 'Options',
                      hint: 'Primary, Secondary, Danger, Ghost',
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      UiButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        variant: FButtonVariant.ghost,
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 8),
                      UiButton(
                        onPressed: () {
                          final propName = nameCtrl.text.trim();
                          if (propName.isEmpty) return;
                          final newPropId = const Uuid().v4().substring(0, 6);
                          dynamic defaultVal;
                          List<String> options = [];

                          if (selectedType == ComponentPropType.boolean) {
                            defaultVal = true;
                          } else if (selectedType ==
                              ComponentPropType.variant) {
                            options = optionsCtrl.text
                                .split(',')
                                .map((e) => e.trim())
                                .where((e) => e.isNotEmpty)
                                .toList();
                            defaultVal = options.isNotEmpty
                                ? options.first
                                : 'Default';
                          } else {
                            defaultVal = 'Button Label';
                          }

                          final newProp = ComponentProperty(
                            id: newPropId,
                            name: propName,
                            type: selectedType,
                            defaultValue: defaultVal,
                            options: options,
                          );

                          setState(() {
                            _properties.add(newProp);
                            _propertyValues[propName] = defaultVal;
                          });
                          _syncChanges();
                          Navigator.pop(dialogContext);
                        },
                        variant: FButtonVariant.primary,
                        child: const Text('Add Property'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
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
      builder: (dialogContext) => FDialog(
        builder: (context, style) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add Shape Layer', style: style.titleTextStyle),
            const SizedBox(height: 10),
            for (final entry in const <(NodeType, IconData, String)>[
              (NodeType.rectangle, Icons.crop_square, 'Rectangle (R)'),
              (NodeType.ellipse, Icons.circle_outlined, 'Ellipse (O)'),
              (NodeType.diamond, Icons.change_history, 'Diamond (Decision)'),
              (
                NodeType.cylinder,
                Icons.storage_outlined,
                'Cylinder (Database)',
              ),
              (
                NodeType.parallelogram,
                Icons.view_sidebar_outlined,
                'Data / IO',
              ),
              (NodeType.text, Icons.title, 'Text Layer (T)'),
              (NodeType.frame, Icons.crop_free, 'Frame Container (F)'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: UiButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                    _addTemplateChild(entry.$1);
                  },
                  variant: FButtonVariant.outline,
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
      builder: (dialogContext) => FDialog(
        builder: (context, style) => SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Edit Layer: ${layer.name}', style: style.titleTextStyle),
              const SizedBox(height: 14),
              UiTextField(controller: nameCtrl, label: 'Layer Name'),
              if (layer.payload is TextPayload) ...[
                const SizedBox(height: 8),
                UiTextField(controller: textCtrl, label: 'Text Content'),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: UiTextField(
                      controller: xCtrl,
                      label: 'X Pos',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: UiTextField(
                      controller: yCtrl,
                      label: 'Y Pos',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: UiTextField(
                      controller: wCtrl,
                      label: 'Width',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: UiTextField(
                      controller: hCtrl,
                      label: 'Height',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    variant: FButtonVariant.ghost,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  UiButton(
                    onPressed: () {
                      final newX = double.tryParse(xCtrl.text) ?? layer.x;
                      final newY = double.tryParse(yCtrl.text) ?? layer.y;
                      final newW = double.tryParse(wCtrl.text) ?? layer.width;
                      final newH = double.tryParse(hCtrl.text) ?? layer.height;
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
                    variant: FButtonVariant.primary,
                    child: const Text('Apply'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return FDialog(
      builder: (context, style) => SizedBox(
        width: 720,
        height: 620,
        child: UiSurface(
          padding: const EdgeInsets.all(20),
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
                      padding: const EdgeInsets.all(6),
                      child: Text(
                        _payload.isMaster ? '❖' : '◇',
                        style: TextStyle(
                          fontSize: 16,
                          color: tokens.accent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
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
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  UiIconButton(
                    icon: Icons.close,
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: FTabs(
                  control: FTabControl.managed(
                    initial: _tabController.index,
                    onChange: (index) {
                      if (_tabController.index != index) {
                        _tabController.animateTo(index);
                      }
                    },
                  ),
                  expands: true,
                  children: [
                    FTabEntry(
                      label: const Text('Properties & Props'),
                      child: _buildPropertiesTab(),
                    ),
                    FTabEntry(
                      label: const Text('Layers / Shapes'),
                      child: _buildLayersTab(),
                    ),
                    FTabEntry(
                      label: const Text('Styling'),
                      child: _buildStylingTab(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Divider(color: tokens.panelBorder),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (!_payload.isMaster)
                    UiButton(
                      onPressed: () {
                        setState(() {
                          _payload = _payload.copyWith(
                            overrides: {},
                            propertyValues: {},
                          );
                        });
                        _syncChanges();
                        showUiToast(
                          context,
                          'All overrides reset to master!',
                          variant: UiToastVariant.success,
                        );
                      },
                      variant: FButtonVariant.outline,
                      prefix: const Icon(Icons.restore, size: 14),
                      child: const Text('Reset Overrides'),
                    ),
                  const Spacer(),
                  UiButton(
                    onPressed: () => Navigator.pop(context),
                    variant: FButtonVariant.ghost,
                    child: const Text('Close'),
                  ),
                  const SizedBox(width: 8),
                  UiButton(
                    onPressed: () {
                      _syncChanges();
                      Navigator.pop(context);
                    },
                    variant: FButtonVariant.primary,
                    prefix: const Icon(Icons.check, size: 14),
                    child: const Text('Save Changes'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPropertiesTab() {
    return ListView(
      children: [
        // Component Name & Description
        UiTextField(
          controller: _nameController,
          label: 'Component Name',
          onChanged: (_) => _syncChanges(),
        ),
        const SizedBox(height: 10),
        UiTextField(
          controller: _descController,
          label: 'Description / Usage Instructions',
          minLines: 2,
          maxLines: 2,
          onChanged: (_) => _syncChanges(),
        ),
        const SizedBox(height: 16),

        // Props Header & Add Button
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'COMPONENT PROPS (Figma-Style)',
              style: TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.1,
              ),
            ),
            UiButton(
              onPressed: _addPropertyDialog,
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              prefix: const Icon(Icons.add, size: 13),
              child: const Text('New Prop'),
            ),
          ],
        ),
        const SizedBox(height: 10),

        if (_properties.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: const Center(
              child: Text(
                'No custom props configured.\nAdd Text, Boolean switch, or Variant props to expose editable controls for instances.',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          ..._properties.map((prop) => _buildPropertyItemCard(prop)),
      ],
    );
  }

  Widget _buildPropertyItemCard(ComponentProperty prop) {
    final currentVal = _propertyValues[prop.name] ?? prop.defaultValue;
    final tokens = context.theme.appTokens;

    return UiSurface(
      padding: const EdgeInsets.all(10),
      color: tokens.panelElevated,
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      child: Row(
        children: [
          Icon(
            prop.type == ComponentPropType.boolean
                ? Icons.toggle_on_outlined
                : (prop.type == ComponentPropType.variant
                      ? Icons.list_alt
                      : Icons.text_fields),
            size: 16,
            color: tokens.accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  prop.name,
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Type: ${prop.type.name}',
                  style: TextStyle(color: tokens.textMuted, fontSize: 10),
                ),
              ],
            ),
          ),
          Expanded(flex: 3, child: _buildPropValueWidget(prop, currentVal)),
          UiIconButton(
            icon: Icons.delete_outline,
            tooltip: 'Remove Prop',
            variant: FButtonVariant.destructive,
            onPressed: () {
              setState(() {
                _properties.removeWhere((p) => p.id == prop.id);
                _propertyValues.remove(prop.name);
              });
              _syncChanges();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPropValueWidget(ComponentProperty prop, dynamic currentVal) {
    switch (prop.type) {
      case ComponentPropType.boolean:
        final boolVal = currentVal is bool ? currentVal : true;
        return FSwitch(
          value: boolVal,
          onChange: (val) {
            setState(() => _propertyValues[prop.name] = val);
            _syncChanges();
          },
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
              setState(() => _propertyValues[prop.name] = val);
              _syncChanges();
            }
          },
        );
      case ComponentPropType.text:
        return UiTextField(
          controller: TextEditingController(text: currentVal?.toString() ?? ''),
          onChanged: (val) {
            _propertyValues[prop.name] = val;
            _syncChanges();
          },
        );
    }
  }

  Widget _buildLayersTab() {
    return ListView(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'INNER TEMPLATE SHAPES & LAYERS',
              style: TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.1,
              ),
            ),
            UiButton(
              onPressed: () => _showAddLayerMenu(context, Offset.zero),
              variant: FButtonVariant.primary,
              size: FButtonSizeVariant.sm,
              prefix: const Icon(Icons.add, size: 14),
              child: const Text('Add Shape Layer'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_templateChildren.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: const Center(
              child: Text(
                'No internal template layers added yet.\nClick "Add Shape Layer ▾" to insert Rectangle, Ellipse, Diamond, Cylinder, Parallelogram, Text, or Frame layers into this component!',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          ..._templateChildren.asMap().entries.map((entry) {
            final idx = entry.key;
            final child = entry.value;
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFF334155)),
              ),
              child: Row(
                children: [
                  Icon(
                    _getShapeIcon(child.type),
                    size: 15,
                    color: const Color(0xFFC084FC),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          child.name ?? 'Layer #${idx + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${child.type.name} • pos: (${child.x.toInt()}, ${child.y.toInt()}) • size: ${child.width.toInt()}x${child.height.toInt()}',
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  UiIconButton(
                    icon: Icons.edit_outlined,
                    tooltip: 'Edit Shape Properties',
                    onPressed: () => _editLayerDialog(idx),
                  ),
                  UiIconButton(
                    icon: Icons.delete_outline,
                    tooltip: 'Delete Shape Layer',
                    variant: FButtonVariant.destructive,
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
        return Icons.crop_square;
      case NodeType.ellipse:
        return Icons.circle_outlined;
      case NodeType.diamond:
        return Icons.change_history;
      case NodeType.cylinder:
        return Icons.storage_outlined;
      case NodeType.parallelogram:
        return Icons.view_sidebar_outlined;
      case NodeType.text:
        return Icons.title;
      case NodeType.frame:
        return Icons.crop_free;
      default:
        return Icons.layers_outlined;
    }
  }

  Widget _buildStylingTab() {
    final tokens = context.theme.appTokens;
    return ListView(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Show Component Badge Indicator',
              style: TextStyle(color: tokens.text, fontSize: 12),
            ),
            FSwitch(
              value: _payload.showBadge,
              onChange: (val) {
                setState(() => _payload = _payload.copyWith(showBadge: val));
                _syncChanges();
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Is Master Component',
          style: TextStyle(color: tokens.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: UiButton(
                onPressed: () {
                  setState(() => _payload = _payload.copyWith(isMaster: true));
                  _syncChanges();
                },
                variant: _payload.isMaster
                    ? FButtonVariant.primary
                    : FButtonVariant.outline,
                child: const Text('❖ Master'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: UiButton(
                onPressed: () {
                  setState(() => _payload = _payload.copyWith(isMaster: false));
                  _syncChanges();
                },
                variant: !_payload.isMaster
                    ? FButtonVariant.primary
                    : FButtonVariant.outline,
                child: const Text('◇ Instance'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Corner Radius',
          style: TextStyle(color: tokens.textMuted, fontSize: 11),
        ),
        FSlider(
          control: FSliderControl.managedContinuous(
            initial: FSliderValue(
              max: _payload.cornerRadius.clamp(0.0, 32.0) / 32,
            ),
            onChange: (value) {
              setState(
                () =>
                    _payload = _payload.copyWith(cornerRadius: value.max * 32),
              );
              _syncChanges();
            },
          ),
          tooltipControls: const FSliderTooltipControls.disabled(),
        ),
      ],
    );
  }
}
