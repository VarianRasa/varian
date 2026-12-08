import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

void main() {
  test('push promotes nested changes in slot fallback content', () {
    final nested = CanvasNode(
      id: 'nested',
      name: 'Badge',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 20,
      height: 20,
      payload: ComponentPayload(
        masterComponentId: 'badge',
        componentName: 'Badge',
        isMaster: false,
        properties: const [
          ComponentProperty(
            id: 'text',
            name: 'Text',
            type: ComponentPropType.text,
            defaultValue: 'Old',
          ),
        ],
      ),
    );
    final master = CanvasNode(
      id: 'parent',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 100,
      height: 100,
      payload: ComponentPayload(
        masterComponentId: 'parent',
        componentName: 'Parent',
        isMaster: true,
        exposeNestedInstances: true,
        slots: [
          ComponentSlot(
            id: 'slot',
            name: 'Slot',
            width: 30,
            height: 30,
            fallbackChildren: [nested],
          ),
        ],
      ),
    );
    final instance = ComponentInstanceFactory.createInstance(
      master,
      origin: Offset.zero,
      instanceId: 'instance',
      idFactory: () => 'child',
    );
    final edited = ComponentInstanceFactory.updateNestedInstanceProperty(
      instance.payload as ComponentPayload,
      nestedNodeId: 'child',
      propertyIdOrName: 'text',
      value: 'New',
    );
    final result = ComponentInstanceFactory.pushChangesToMaster(
      instance: instance.copyWith(payload: edited),
      master: master,
    );
    ComponentPayload nestedPayload(CanvasNode node) =>
        (node.payload as ComponentPayload)
                .resolvedSlotChildren('slot')
                .single
                .payload
            as ComponentPayload;
    expect(nestedPayload(result.master).resolvedPropertyValue('text'), 'New');
    expect(nestedPayload(result.instance).resolvedPropertyValue('text'), 'New');
    expect(
      ComponentInstanceFactory.hasNestedInstanceChanges(
        result.instance.payload as ComponentPayload,
        result.master.payload as ComponentPayload,
      ),
      isFalse,
    );
  });
  test('push promotes a swap inside an exposed nested component', () {
    CanvasNode icon(String id) => CanvasNode(
      id: id,
      name: id,
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 10,
      height: 10,
      payload: ComponentPayload(
        masterComponentId: id,
        componentName: id,
        isMaster: true,
      ),
    );
    final a = icon('A');
    final b = icon('B');
    final inner = ComponentInstanceFactory.createInstance(
      a,
      origin: Offset.zero,
      instanceId: 'inner',
    );
    final nested = CanvasNode(
      id: 'nested',
      name: 'Nested',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 20,
      height: 20,
      payload: ComponentPayload(
        masterComponentId: 'nested-main',
        componentName: 'Nested',
        isMaster: false,
        templateChildren: [inner],
        properties: const [
          ComponentProperty(
            id: 'swap',
            name: 'Icon',
            type: ComponentPropType.instanceSwap,
            defaultValue: 'A',
            options: ['A', 'B'],
            targetNodeId: 'inner',
          ),
        ],
      ),
    );
    final master = CanvasNode(
      id: 'parent',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 100,
      height: 100,
      payload: ComponentPayload(
        masterComponentId: 'parent',
        componentName: 'Parent',
        isMaster: true,
        exposeNestedInstances: true,
        templateChildren: [nested],
      ),
    );
    var counter = 0;
    final instance = ComponentInstanceFactory.createInstance(
      master,
      origin: Offset.zero,
      instanceId: 'instance',
      idFactory: () => 'child-${counter++}',
    );
    final nestedId =
        (instance.payload as ComponentPayload).templateChildren.single.id;
    final edited = ComponentInstanceFactory.updateNestedInstanceProperty(
      instance.payload as ComponentPayload,
      nestedNodeId: nestedId,
      propertyIdOrName: 'swap',
      value: 'B',
      availableMasters: [a, b],
    );
    final result = ComponentInstanceFactory.pushChangesToMaster(
      instance: instance.copyWith(payload: edited),
      master: master,
      availableMasters: [a, b],
    );
    ComponentPayload payload(CanvasNode node) =>
        (node.payload as ComponentPayload).templateChildren.single.payload
            as ComponentPayload;
    expect(payload(result.master).resolvedPropertyValue('swap'), 'B');
    expect(
      (payload(result.master).templateChildren.single.payload
              as ComponentPayload)
          .masterComponentId,
      'B',
    );
    expect(payload(result.instance).resolvedPropertyValue('swap'), 'B');
    expect(
      (payload(result.instance).templateChildren.single.payload
              as ComponentPayload)
          .masterComponentId,
      'B',
    );
  });
  test('push promotes an exposed nested variant', () {
    final nested = CanvasNode(
      id: 'nested',
      name: 'Button',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 20,
      height: 20,
      payload: ComponentPayload(
        masterComponentId: 'button',
        componentName: 'Button',
        isMaster: false,
        properties: const [
          ComponentProperty(
            id: 'state',
            name: 'State',
            type: ComponentPropType.variant,
            defaultValue: 'Normal',
            options: ['Normal', 'Hover'],
          ),
        ],
        variants: const [
          ComponentVariant(
            id: 'normal',
            name: 'Normal',
            isDefault: true,
            propertyValues: {'state': 'Normal'},
          ),
          ComponentVariant(
            id: 'hover',
            name: 'Hover',
            propertyValues: {'state': 'Hover'},
          ),
        ],
      ),
    );
    final master = CanvasNode(
      id: 'parent',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 100,
      height: 100,
      payload: ComponentPayload(
        masterComponentId: 'parent',
        componentName: 'Parent',
        isMaster: true,
        exposeNestedInstances: true,
        templateChildren: [nested],
      ),
    );
    final instance = ComponentInstanceFactory.createInstance(
      master,
      origin: Offset.zero,
      instanceId: 'instance',
      idFactory: () => 'child',
    );
    final edited = ComponentInstanceFactory.updateNestedInstanceProperty(
      instance.payload as ComponentPayload,
      nestedNodeId: 'child',
      propertyIdOrName: 'state',
      value: 'Hover',
    );
    final result = ComponentInstanceFactory.pushChangesToMaster(
      instance: instance.copyWith(payload: edited),
      master: master,
    );
    ComponentPayload payload(CanvasNode node) =>
        (node.payload as ComponentPayload).templateChildren.single.payload
            as ComponentPayload;
    expect(payload(result.master).resolvedPropertyValue('state'), 'Hover');
    expect(payload(result.instance).resolvedPropertyValue('state'), 'Hover');
    expect(
      ComponentInstanceFactory.hasNestedInstanceChanges(
        result.instance.payload as ComponentPayload,
        result.master.payload as ComponentPayload,
      ),
      isFalse,
    );
  });
  test(
    'provider pushes nested edits to siblings and undo restores all nodes',
    () {
      final nested = CanvasNode(
        id: 'nested',
        name: 'Icon',
        type: NodeType.component,
        x: 0,
        y: 0,
        width: 20,
        height: 20,
        payload: ComponentPayload(
          masterComponentId: 'icon',
          componentName: 'Icon',
          isMaster: false,
          properties: const [
            ComponentProperty(
              id: 'label',
              name: 'Label',
              type: ComponentPropType.text,
              defaultValue: 'Old',
            ),
          ],
        ),
      );
      final master = CanvasNode(
        id: 'parent',
        type: NodeType.component,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        payload: ComponentPayload(
          masterComponentId: 'parent',
          componentName: 'Parent',
          isMaster: true,
          exposeNestedInstances: true,
          templateChildren: [nested],
        ),
      );
      CanvasNode make(String id) => ComponentInstanceFactory.createInstance(
        master,
        origin: Offset.zero,
        instanceId: id,
        idFactory: () => '$id-child',
      );
      final origin = make('origin');
      final changed = origin.copyWith(
        payload: ComponentInstanceFactory.updateNestedInstanceProperty(
          origin.payload as ComponentPayload,
          nestedNodeId: 'origin-child',
          propertyIdOrName: 'label',
          value: 'New',
        ),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(documentNodesProvider.notifier);
      notifier.addNode(master);
      notifier.addNode(changed);
      notifier.addNode(make('sibling'));
      String value(String id) =>
          (((container
                                  .read(documentNodesProvider)
                                  .firstWhere((node) => node.id == id)
                                  .payload
                              as ComponentPayload)
                          .templateChildren
                          .single
                          .payload
                      as ComponentPayload)
                  .resolvedPropertyValue('label'))
              as String;
      notifier.pushComponentInstanceChangesToMaster('origin');
      expect(value('parent'), 'New');
      expect(value('origin'), 'New');
      expect(value('sibling'), 'New');
      notifier.undo();
      expect(value('parent'), 'Old');
      expect(value('origin'), 'New');
      expect(value('sibling'), 'Old');
      notifier.redo();
      expect(value('sibling'), 'New');
    },
  );
  test(
    'push promotes nested changes and rebases siblings without losing their edits',
    () {
      final nested = CanvasNode(
        id: 'nested',
        name: 'Icon',
        type: NodeType.component,
        x: 0,
        y: 0,
        width: 20,
        height: 20,
        payload: ComponentPayload(
          masterComponentId: 'icon',
          componentName: 'Icon',
          isMaster: false,
          properties: const [
            ComponentProperty(
              id: 'label',
              name: 'Label',
              type: ComponentPropType.text,
              defaultValue: 'Default',
            ),
            ComponentProperty(
              id: 'visible',
              name: 'Visible',
              type: ComponentPropType.boolean,
              defaultValue: true,
            ),
          ],
          overrides: const {'label': 'Old'},
        ),
      );
      final master = CanvasNode(
        id: 'parent',
        type: NodeType.component,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        payload: ComponentPayload(
          masterComponentId: 'parent',
          componentName: 'Parent',
          isMaster: true,
          exposeNestedInstances: true,
          templateChildren: [nested],
        ),
      );
      CanvasNode make(String id) => ComponentInstanceFactory.createInstance(
        master,
        origin: Offset.zero,
        instanceId: id,
        idFactory: () => '$id-child',
      );
      CanvasNode edit(CanvasNode node, String prop, Object value) =>
          node.copyWith(
            payload: ComponentInstanceFactory.updateNestedInstanceProperty(
              node.payload as ComponentPayload,
              nestedNodeId: '${node.id}-child',
              propertyIdOrName: prop,
              value: value,
            ),
          );
      final origin = edit(make('origin'), 'label', 'New');
      final untouched = make('sibling');
      final editedSibling = edit(make('edited'), 'label', 'Custom');
      final changedOther = edit(make('other'), 'visible', false);
      expect(
        ComponentInstanceFactory.hasNestedInstanceChanges(
          origin.payload as ComponentPayload,
          master.payload as ComponentPayload,
        ),
        isTrue,
      );
      final pushed = ComponentInstanceFactory.pushChangesToMaster(
        instance: origin,
        master: master,
      );
      ComponentPayload nestedPayload(CanvasNode node) =>
          (node.payload as ComponentPayload).templateChildren.single.payload
              as ComponentPayload;
      expect(
        nestedPayload(pushed.master).resolvedPropertyValue('label'),
        'New',
      );
      expect(
        nestedPayload(pushed.instance).resolvedPropertyValue('label'),
        'New',
      );
      expect(
        ComponentInstanceFactory.hasNestedInstanceChanges(
          pushed.instance.payload as ComponentPayload,
          pushed.master.payload as ComponentPayload,
        ),
        isFalse,
      );
      CanvasNode sync(CanvasNode node) =>
          ComponentInstanceFactory.synchronizeInstance(
            ComponentInstanceFactory.rebaseNestedInstanceOverrides(
              node,
              previousMaster: master,
              nextMaster: pushed.master,
            ),
            master: pushed.master,
          );
      expect(
        nestedPayload(sync(untouched)).resolvedPropertyValue('label'),
        'New',
      );
      expect(
        nestedPayload(sync(editedSibling)).resolvedPropertyValue('label'),
        'Custom',
      );
      final otherPayload = nestedPayload(sync(changedOther));
      expect(otherPayload.resolvedPropertyValue('label'), 'New');
      expect(otherPayload.resolvedPropertyValue('visible'), false);
    },
  );
  test('push promotes slot content and clears the instance override', () {
    final master = CanvasNode(
      id: 'main',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 100,
      height: 50,
      payload: ComponentPayload(
        masterComponentId: 'main',
        componentName: 'Card',
        isMaster: true,
        slots: const [
          ComponentSlot(id: 'body', name: 'Body', width: 50, height: 20),
        ],
      ),
    );
    final instance = ComponentInstanceFactory.createInstance(
      master,
      origin: Offset.zero,
      instanceId: 'instance',
    );
    final content = CanvasNode(
      id: 'text',
      type: NodeType.text,
      x: 0,
      y: 0,
      width: 20,
      height: 10,
      payload: TextPayload(text: 'Content'),
    );
    final changed = instance.copyWith(
      payload: ComponentInstanceFactory.setSlotContent(
        instance.payload as ComponentPayload,
        'body',
        [content],
      ),
    );
    final result = ComponentInstanceFactory.pushChangesToMaster(
      instance: changed,
      master: master,
    );
    expect(
      (result.master.payload as ComponentPayload)
          .slots
          .single
          .fallbackChildren
          .single
          .payload,
      isA<TextPayload>().having((text) => text.text, 'text', 'Content'),
    );
    expect((result.instance.payload as ComponentPayload).slotContent, isEmpty);
    expect(
      (result.instance.payload as ComponentPayload).resolvedSlotChildren(
        'body',
      ),
      hasLength(1),
    );
  });
  test(
    'parent synchronization retains overrides on a swapped nested instance',
    () {
      final iconMaster = CanvasNode(
        id: 'icon',
        name: 'Icon',
        type: NodeType.component,
        x: 0,
        y: 0,
        width: 20,
        height: 20,
        payload: ComponentPayload(
          masterComponentId: 'icon',
          componentName: 'Icon',
          isMaster: true,
          properties: const [
            ComponentProperty(
              id: 'label',
              name: 'Label',
              type: ComponentPropType.text,
              defaultValue: 'Default',
            ),
          ],
        ),
      );
      final nested = ComponentInstanceFactory.createInstance(
        iconMaster,
        origin: Offset.zero,
        instanceId: 'nested-master',
      );
      final parentMaster = CanvasNode(
        id: 'parent',
        type: NodeType.component,
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        payload: ComponentPayload(
          masterComponentId: 'parent',
          componentName: 'Parent',
          isMaster: true,
          exposeNestedInstances: true,
          templateChildren: [nested],
          properties: const [
            ComponentProperty(
              id: 'swap',
              name: 'Swap',
              type: ComponentPropType.instanceSwap,
              defaultValue: 'icon',
              options: ['icon'],
              targetNodeId: 'nested-master',
            ),
          ],
        ),
      );
      final instance = ComponentInstanceFactory.createInstance(
        parentMaster,
        origin: Offset.zero,
        instanceId: 'instance',
        idFactory: () => 'nested-instance',
      );
      final edited = ComponentInstanceFactory.updateNestedInstanceProperty(
        instance.payload as ComponentPayload,
        nestedNodeId: 'nested-instance',
        propertyIdOrName: 'label',
        value: 'Changed',
      );
      final synced = ComponentInstanceFactory.synchronizeInstance(
        instance.copyWith(payload: edited),
        master: parentMaster,
        availableMasters: [iconMaster],
      );
      final nestedPayload =
          (synced.payload as ComponentPayload).templateChildren.single.payload
              as ComponentPayload;
      expect(nestedPayload.resolvedPropertyValue('label'), 'Changed');
    },
  );
  test('nested overrides survive parent master synchronization', () {
    final nested = CanvasNode(
      id: 'nested',
      name: 'Icon',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 20,
      height: 20,
      payload: ComponentPayload(
        masterComponentId: 'icon',
        componentName: 'Icon',
        isMaster: false,
        properties: const [
          ComponentProperty(
            id: 'visible',
            name: 'Visible',
            type: ComponentPropType.boolean,
            defaultValue: true,
          ),
        ],
      ),
    );
    final master = CanvasNode(
      id: 'parent',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 100,
      height: 100,
      payload: ComponentPayload(
        masterComponentId: 'parent',
        componentName: 'Parent',
        isMaster: true,
        exposeNestedInstances: true,
        templateChildren: [nested],
      ),
    );
    final instance = ComponentInstanceFactory.createInstance(
      master,
      origin: Offset.zero,
      instanceId: 'instance',
      idFactory: () => 'nested-instance',
    );
    final payload = instance.payload as ComponentPayload;
    final edited = ComponentInstanceFactory.updateNestedInstanceProperty(
      payload,
      nestedNodeId: 'nested-instance',
      propertyIdOrName: 'visible',
      value: false,
    );
    final synced = ComponentInstanceFactory.synchronizeInstance(
      instance.copyWith(payload: edited),
      master: master,
    );
    final syncedNested =
        (synced.payload as ComponentPayload).templateChildren.single.payload
            as ComponentPayload;
    expect(syncedNested.resolvedPropertyValue('visible'), false);
  });
  test('push promotes instance overrides and clears them', () {
    final master = CanvasNode(
      id: 'main',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 100,
      height: 50,
      payload: ComponentPayload(
        masterComponentId: 'main',
        componentName: 'Button',
        isMaster: true,
        properties: const [
          ComponentProperty(
            id: 'label',
            name: 'Label',
            type: ComponentPropType.text,
            defaultValue: 'Old',
          ),
        ],
      ),
    );
    final instance = ComponentInstanceFactory.createInstance(
      master,
      origin: Offset.zero,
      instanceId: 'instance',
    );
    final changed = instance.copyWith(
      payload: ComponentInstanceFactory.setOverride(
        instance.payload as ComponentPayload,
        'label',
        'New',
      ),
    );
    final result = ComponentInstanceFactory.pushChangesToMaster(
      instance: changed,
      master: master,
    );
    expect(
      (result.master.payload as ComponentPayload).resolvedPropertyValue(
        'label',
      ),
      'New',
    );
    expect((result.instance.payload as ComponentPayload).overrides, isEmpty);
  });
  test('exposed nested property can be changed and reset', () {
    final nested = CanvasNode(
      id: 'nested',
      name: 'Icon',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 20,
      height: 20,
      payload: ComponentPayload(
        masterComponentId: 'icon',
        componentName: 'Icon',
        isMaster: false,
        properties: const [
          ComponentProperty(
            id: 'visible',
            name: 'Visible',
            type: ComponentPropType.boolean,
            defaultValue: true,
          ),
        ],
      ),
    );
    final parent = ComponentPayload(
      masterComponentId: 'parent',
      componentName: 'Parent',
      isMaster: false,
      exposeNestedInstances: true,
      templateChildren: [nested],
    );
    expect(
      ComponentInstanceFactory.exposedNestedInstances(parent).single.id,
      'nested',
    );
    final changed = ComponentInstanceFactory.updateNestedInstanceProperty(
      parent,
      nestedNodeId: 'nested',
      propertyIdOrName: 'visible',
      value: false,
    );
    expect(
      (changed.templateChildren.single.payload as ComponentPayload)
          .resolvedPropertyValue('visible'),
      false,
    );
    final reset = ComponentInstanceFactory.resetNestedInstanceProperty(
      changed,
      nestedNodeId: 'nested',
      propertyIdOrName: 'visible',
    );
    expect(
      (reset.templateChildren.single.payload as ComponentPayload)
          .resolvedPropertyValue('visible'),
      true,
    );
    expect(
      ComponentInstanceFactory.exposedNestedInstances(
        parent.copyWith(exposeNestedInstances: false),
      ),
      isEmpty,
    );
  });
  test(
    'component configuration and preferred values survive JSON and copy',
    () {
      final payload = ComponentPayload(
        masterComponentId: 'main',
        componentName: 'Button',
        isMaster: true,
        documentationUrl: 'https://example.test/docs',
        readyForDev: true,
        exposeNestedInstances: true,
        clipContent: false,
        properties: const [
          ComponentProperty(
            id: 'swap',
            name: 'Icon',
            type: ComponentPropType.instanceSwap,
            defaultValue: 'star',
            preferredValues: ['star', 'heart'],
          ),
        ],
      );
      final restored = ComponentPayload.fromJson(payload.toJson());
      expect(restored.documentationUrl, 'https://example.test/docs');
      expect(restored.readyForDev, isTrue);
      expect(restored.exposeNestedInstances, isTrue);
      expect(restored.clipContent, isFalse);
      expect(restored.properties.single.preferredValues, ['star', 'heart']);
      expect(restored.copyWith(readyForDev: false).readyForDev, isFalse);
      expect(restored.copyWith().properties.single.preferredValues, [
        'star',
        'heart',
      ]);
    },
  );
  group('Component Engine & Figma Properties Tests', () {
    test('ComponentPayload default initialization has correct values', () {
      final payload = ComponentPayload(
        masterComponentId: 'comp_1',
        componentName: 'Primary Button',
        isMaster: true,
      );

      expect(payload.masterComponentId, 'comp_1');
      expect(payload.componentName, 'Primary Button');
      expect(payload.isMaster, isTrue);
      expect(payload.properties, isEmpty);
      expect(payload.propertyValues, isEmpty);
      expect(payload.templateChildren, isEmpty);
      expect(payload.showBadge, isTrue);
    });

    test(
      'ComponentPayload serializes and deserializes properties and variants',
      () {
        const prop1 = ComponentProperty(
          id: 'p1',
          name: 'label',
          type: ComponentPropType.text,
          defaultValue: 'Click Me',
        );

        const prop2 = ComponentProperty(
          id: 'p2',
          name: 'hasIcon',
          type: ComponentPropType.boolean,
          defaultValue: true,
        );

        const prop3 = ComponentProperty(
          id: 'p3',
          name: 'variant',
          type: ComponentPropType.variant,
          defaultValue: 'Primary',
          options: ['Primary', 'Secondary', 'Danger'],
        );

        final childNode = CanvasNode(
          id: 'child_1',
          type: NodeType.text,
          name: 'Label Layer',
          x: 10,
          y: 10,
          width: 80,
          height: 20,
          payload: TextPayload(text: 'Button Text'),
        );

        final payload = ComponentPayload(
          masterComponentId: 'master_100',
          componentName: 'ActionButton',
          description: 'Design system primary button',
          isMaster: true,
          properties: [prop1, prop2, prop3],
          propertyValues: {
            'label': 'Submit Form',
            'hasIcon': false,
            'variant': 'Danger',
          },
          templateChildren: [childNode],
          themeColor: const Color(0xFF9333EA),
        );

        final json = payload.toJson();
        expect(json['componentName'], 'ActionButton');
        expect(json['isMaster'], isTrue);
        expect((json['properties'] as List).length, 3);
        expect((json['templateChildren'] as List).length, 1);
        expect(json['propertyValues']['label'], 'Submit Form');

        final deserialized = ComponentPayload.fromJson(json);
        expect(deserialized.componentName, 'ActionButton');
        expect(deserialized.properties.length, 3);
        expect(deserialized.properties[2].type, ComponentPropType.variant);
        expect(deserialized.properties[2].options, contains('Danger'));
        expect(deserialized.templateChildren.length, 1);
        expect(deserialized.templateChildren.first.name, 'Label Layer');
      },
    );

    test('Component clone and copyWith maintain property values', () {
      final original = ComponentPayload(
        masterComponentId: 'orig_1',
        componentName: 'Card Component',
        isMaster: false,
        propertyValues: {'title': 'Hero Title'},
      );

      final cloned = original.clone();
      expect(cloned.componentName, 'Card Component');
      expect(cloned.isMaster, isFalse);
      expect(cloned.propertyValues['title'], 'Hero Title');

      final updated = original.copyWith(
        componentName: 'Updated Card',
        isMaster: true,
      );
      expect(updated.componentName, 'Updated Card');
      expect(updated.isMaster, isTrue);
      expect(updated.propertyValues['title'], 'Hero Title');
    });
  });

  group('Component Painter Visual Tests', () {
    testWidgets(
      'NodePainter paints Master Component with nested child shapes (Rectangle, Ellipse, Text)',
      (tester) async {
        final rectLayer = CanvasNode(
          id: 'layer_rect',
          type: NodeType.rectangle,
          name: 'Btn Box',
          x: 0,
          y: 0,
          width: 140,
          height: 50,
          payload: ShapePayload(fill: const Color(0xFF4F46E5)),
        );

        final circleLayer = CanvasNode(
          id: 'layer_circle',
          type: NodeType.ellipse,
          name: 'Btn Icon',
          x: 10,
          y: 10,
          width: 30,
          height: 30,
          payload: ShapePayload(fill: const Color(0xFFEAB308)),
        );

        final textLayer = CanvasNode(
          id: 'layer_text',
          type: NodeType.text,
          name: 'Btn Label',
          x: 50,
          y: 15,
          width: 80,
          height: 20,
          payload: TextPayload(text: 'Submit', color: Colors.white),
        );

        final richCompNode = CanvasNode(
          id: 'rich_comp',
          type: NodeType.component,
          name: 'Action Button Master',
          x: 0,
          y: 0,
          width: 140,
          height: 50,
          payload: ComponentPayload(
            masterComponentId: 'rich_comp',
            componentName: 'Action Button',
            isMaster: true,
            templateChildren: [rectLayer, circleLayer, textLayer],
            propertyValues: {'label': 'Submit'},
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: _TestComponentPainterWidget(node: richCompNode),
            ),
          ),
        );

        expect(find.byType(_TestComponentPainterWidget), findsOneWidget);
      },
    );
  });
}

class _TestComponentPainterWidget extends StatelessWidget {
  final CanvasNode node;
  const _TestComponentPainterWidget({required this.node});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(200, 100),
      painter: _TestComponentPainter(node: node),
    );
  }
}

class _TestComponentPainter extends CustomPainter {
  final CanvasNode node;
  _TestComponentPainter({required this.node});

  @override
  void paint(Canvas canvas, Size size) {
    NodePainter.paint(canvas, node);
  }

  @override
  bool shouldRepaint(covariant _TestComponentPainter oldDelegate) => true;
}
