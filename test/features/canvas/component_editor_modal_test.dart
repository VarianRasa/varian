import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/component_editor_modal.dart';

import '../../test_app.dart';

void main() {
  testWidgets('nested changes enable push to main component', (tester) async {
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
    final changed = instance.copyWith(
      payload: ComponentInstanceFactory.updateNestedInstanceProperty(
        instance.payload as ComponentPayload,
        nestedNodeId: 'nested-instance',
        propertyIdOrName: 'label',
        value: 'Changed',
      ),
    );
    var pushes = 0;
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 600,
                child: ComponentEditorModal(
                  node: changed,
                  inline: true,
                  availableComponents: [master],
                  onUpdate: (_) {},
                  onPushChangesToMaster: () => pushes++,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Push changes to main component'));
    expect(pushes, 1);
  });
  testWidgets(
    'instance swap property stores preferences without restricting options',
    (tester) async {
      CanvasNode master(String id, String name) => CanvasNode(
        id: id,
        type: NodeType.component,
        x: 0,
        y: 0,
        width: 40,
        height: 40,
        payload: ComponentPayload(
          masterComponentId: id,
          componentName: name,
          isMaster: true,
        ),
      );
      final node = master('parent', 'Parent');
      CanvasNode? updated;
      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 600,
                  child: ComponentEditorModal(
                    node: node,
                    inline: true,
                    availableComponents: [
                      master('alpha', 'Alpha'),
                      master('beta', 'Beta'),
                    ],
                    onUpdate: (value) => updated = value,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('New component property'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byWidgetPredicate(
          (widget) => widget is UiTextField && widget.label == 'Property Name',
        ),
        'Icon',
      );
      tester
          .widget<UiSelect<String>>(
            find.byWidgetPredicate(
              (widget) => widget is UiSelect<String> && widget.label == 'Type',
            ),
          )
          .onChanged('instanceSwap');
      await tester.pump();
      tester
          .widget<UiCheckbox>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is UiCheckbox && widget.semanticsLabel == 'Beta',
            ),
          )
          .onChange!(true);
      await tester.pump();
      await tester.tap(find.text('Add Property'));
      await tester.pumpAndSettle();
      final property = (updated!.payload as ComponentPayload).properties.single;
      expect(property.preferredValues, ['beta']);
      expect(property.options, ['alpha', 'beta']);
    },
  );
  testWidgets('master property controls fit a narrow inspector', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'main',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 200,
      height: 100,
      payload: ComponentPayload(
        masterComponentId: 'main',
        componentName: 'Button',
        isMaster: true,
        properties: const [
          ComponentProperty(
            id: 'label',
            name: 'Label',
            type: ComponentPropType.text,
            defaultValue: 'Hello',
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 300,
                child: ComponentEditorModal(
                  node: node,
                  inline: true,
                  onUpdate: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'instance swap lists preferred first without hiding other choices',
    (tester) async {
      CanvasNode master(String id, String name) => CanvasNode(
        id: id,
        type: NodeType.component,
        x: 0,
        y: 0,
        width: 40,
        height: 40,
        payload: ComponentPayload(
          masterComponentId: id,
          componentName: name,
          isMaster: true,
        ),
      );
      final alpha = master('alpha', 'Alpha');
      final beta = master('beta', 'Beta');
      final parent = CanvasNode(
        id: 'instance',
        type: NodeType.component,
        x: 0,
        y: 0,
        width: 200,
        height: 100,
        payload: ComponentPayload(
          masterComponentId: 'parent',
          componentName: 'Parent',
          isMaster: false,
          properties: const [
            ComponentProperty(
              id: 'icon',
              name: 'Icon',
              type: ComponentPropType.instanceSwap,
              defaultValue: 'alpha',
              options: ['alpha', 'beta'],
              preferredValues: ['beta'],
            ),
          ],
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 600,
                  child: ComponentEditorModal(
                    node: parent,
                    inline: true,
                    availableComponents: [alpha, beta],
                    onUpdate: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final select = tester.widget<UiSelect<String>>(
        find.byWidgetPredicate(
          (widget) => widget is UiSelect<String> && widget.label == 'Icon',
        ),
      );
      expect(select.items.keys.toList(), ['beta', 'alpha']);
      expect(select.value, 'alpha');
    },
  );
  testWidgets('create property dialog creates a required slot', (tester) async {
    final node = CanvasNode(
      id: 'main',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 200,
      height: 100,
      payload: ComponentPayload(
        masterComponentId: 'main',
        componentName: 'Button',
        isMaster: true,
      ),
    );
    CanvasNode? updated;
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 600,
                child: ComponentEditorModal(
                  node: node,
                  inline: true,
                  onUpdate: (value) => updated = value,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('New component property'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) => widget is UiTextField && widget.label == 'Property Name',
      ),
      'Content',
    );
    final type = tester.widget<UiSelect<String>>(
      find.byWidgetPredicate(
        (widget) => widget is UiSelect<String> && widget.label == 'Type',
      ),
    );
    type.onChanged('slot');
    await tester.pump();
    tester
        .widget<UiSwitch>(
          find.byWidgetPredicate(
            (widget) =>
                widget is UiSwitch && widget.semanticsLabel == 'Required slot',
          ),
        )
        .onChange!(true);
    await tester.pump();
    await tester.tap(find.text('Add Property'));
    await tester.pumpAndSettle();
    final slot = (updated!.payload as ComponentPayload).slots.single;
    expect(slot.name, 'Content');
    expect(slot.required, isTrue);
  });
  testWidgets('exposed nested text changes and resets in the instance editor', (
    tester,
  ) async {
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
            name: 'Icon label',
            type: ComponentPropType.text,
            defaultValue: 'Default',
          ),
        ],
      ),
    );
    final node = CanvasNode(
      id: 'instance',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 200,
      height: 100,
      payload: ComponentPayload(
        masterComponentId: 'parent',
        componentName: 'Parent',
        isMaster: false,
        exposeNestedInstances: true,
        templateChildren: [nested],
      ),
    );
    CanvasNode? updated;
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 600,
                child: ComponentEditorModal(
                  node: node,
                  inline: true,
                  onUpdate: (value) => updated = value,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final editor = find.byWidgetPredicate(
      (widget) => widget is UiTextField && widget.controller?.text == 'Default',
    );
    await tester.enterText(editor, 'Changed');
    expect(
      ((updated!.payload as ComponentPayload).templateChildren.single.payload
              as ComponentPayload)
          .resolvedPropertyValue('label'),
      'Changed',
    );
    await tester.tap(find.byTooltip('Reset nested Icon label'));
    await tester.pump();
    expect(
      ((updated!.payload as ComponentPayload).templateChildren.single.payload
              as ComponentPayload)
          .resolvedPropertyValue('label'),
      'Default',
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is UiTextField && widget.controller?.text == 'Default',
      ),
      findsOneWidget,
    );
  });
  testWidgets('edits and reorders component properties', (tester) async {
    final node = CanvasNode(
      id: 'main',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 200,
      height: 100,
      payload: ComponentPayload(
        masterComponentId: 'main',
        componentName: 'Button',
        isMaster: true,
        properties: const [
          ComponentProperty(
            id: 'first',
            name: 'First',
            type: ComponentPropType.text,
            defaultValue: 'One',
          ),
          ComponentProperty(
            id: 'second',
            name: 'Second',
            type: ComponentPropType.text,
            defaultValue: 'Two',
          ),
        ],
      ),
    );
    CanvasNode? updated;
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 600,
                child: ComponentEditorModal(
                  node: node,
                  inline: true,
                  onUpdate: (value) => updated = value,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Edit First'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find
          .byWidgetPredicate(
            (widget) =>
                widget is UiTextField && widget.label == 'Property Name',
          )
          .last,
      'Renamed',
    );
    await tester.tap(find.text('Save property'));
    await tester.pumpAndSettle();
    expect(
      (updated!.payload as ComponentPayload).properties.first.name,
      'Renamed',
    );
    await tester.tap(find.byTooltip('Move Second up'));
    await tester.pumpAndSettle();
    expect(
      (updated!.payload as ComponentPayload).properties.map((p) => p.name),
      ['Second', 'Renamed'],
    );
  });
  testWidgets('component configuration saves description and documentation', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'main',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 240,
      height: 120,
      payload: ComponentPayload(
        masterComponentId: 'main',
        componentName: 'Action',
        isMaster: true,
      ),
    );
    CanvasNode? updated;
    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Scaffold(
            body: SingleChildScrollView(
              child: ComponentEditorModal(
                node: node,
                inline: true,
                onUpdate: (value) => updated = value,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Component configuration'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) => widget is UiTextField && widget.label == 'Description',
      ),
      'Usage notes',
    );
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is UiTextField && widget.label == 'Documentation Link',
      ),
      'https://example.test/docs',
    );
    await tester.tap(find.text('Save configuration'));
    await tester.pumpAndSettle();
    final result = updated!.payload as ComponentPayload;
    expect(result.description, 'Usage notes');
    expect(result.documentationUrl, 'https://example.test/docs');
  });
  testWidgets('adds a component property and saves it to the node', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final node = CanvasNode(
      id: 'component-master',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 240,
      height: 120,
      payload: ComponentPayload(
        masterComponentId: 'component-master',
        componentName: 'Action',
        isMaster: true,
      ),
    );
    CanvasNode? updated;

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Builder(
            builder: (context) => UiButton(
              onPressed: () => ComponentEditorModal.show(
                context,
                node: node,
                onUpdate: (value) => updated = value,
              ),
              child: const Text('Edit component'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit component'));
    await tester.pumpAndSettle();
    expect(find.byIcon(LucideIcons.box), findsOneWidget);

    await tester.tap(find.text('New Prop'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Add component property'), findsOneWidget);

    final propertyName = find.byWidgetPredicate(
      (widget) => widget is UiTextField && widget.label == 'Property Name',
    );
    await tester.enterText(propertyName, 'label');
    await tester.tap(find.text('Add Property'));
    await tester.pumpAndSettle();

    final updatedPayload = updated!.payload as ComponentPayload;
    expect(updatedPayload.properties, hasLength(1));
    expect(updatedPayload.properties.single.name, 'label');
    expect(updatedPayload.propertyValues.values, contains('Button Label'));
  });

  testWidgets('component instances use the linked-component icon', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final node = CanvasNode(
      id: 'component-instance',
      type: NodeType.component,
      x: 0,
      y: 0,
      width: 240,
      height: 120,
      payload: ComponentPayload(
        masterComponentId: 'component-master',
        componentName: 'Action instance',
        isMaster: false,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          Builder(
            builder: (context) => UiButton(
              onPressed: () => ComponentEditorModal.show(
                context,
                node: node,
                onUpdate: (_) {},
              ),
              child: const Text('Edit component instance'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit component instance'));
    await tester.pumpAndSettle();

    expect(find.byIcon(LucideIcons.link), findsOneWidget);
    expect(find.byIcon(LucideIcons.box), findsNothing);
  });

  testWidgets(
    'compact component dialogs add variants, slots, and shape layers',
    (tester) async {
      tester.view.physicalSize = const Size(390, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final node = CanvasNode(
        id: 'compact-component',
        type: NodeType.component,
        x: 0,
        y: 0,
        width: 240,
        height: 120,
        payload: ComponentPayload(
          masterComponentId: 'compact-component',
          componentName: 'Compact action',
          isMaster: true,
        ),
      );
      CanvasNode? updated;

      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            Builder(
              builder: (context) => UiButton(
                onPressed: () => ComponentEditorModal.show(
                  context,
                  node: node,
                  onUpdate: (value) => updated = value,
                ),
                child: const Text('Edit compact component'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Edit compact component'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final dialogBounds = tester.getRect(find.byType(UiDialog).last);
      expect(dialogBounds.left, greaterThanOrEqualTo(0));
      expect(dialogBounds.top, greaterThanOrEqualTo(0));
      expect(dialogBounds.right, lessThanOrEqualTo(390));
      expect(dialogBounds.bottom, lessThanOrEqualTo(480));

      await tester.drag(find.byType(ListView).first, const Offset(0, -350));
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.text('New Variant')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('New Variant'));
      await tester.pumpAndSettle();
      expect(find.text('Add Component Variant'), findsOneWidget);
      await tester.enterText(
        find.byWidgetPredicate(
          (widget) => widget is UiTextField && widget.label == 'Variant Name',
        ),
        'Compact',
      );
      await tester.tap(find.text('Add Variant'));
      await tester.pumpAndSettle();
      expect(
        (updated!.payload as ComponentPayload).variants.single.name,
        'Compact',
      );

      await Scrollable.ensureVisible(
        tester.element(find.text('New Slot')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('New Slot'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byWidgetPredicate(
          (widget) => widget is UiTextField && widget.label == 'Slot Name',
        ),
        'Label',
      );
      await tester.tap(find.text('Add Slot'));
      await tester.pumpAndSettle();
      expect((updated!.payload as ComponentPayload).slots.single.name, 'Label');

      await tester.ensureVisible(find.text('Layers / Shapes'));
      await tester.tap(find.text('Layers / Shapes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Shape Layer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rectangle (R)'));
      await tester.pumpAndSettle();
      final layerId =
          (updated!.payload as ComponentPayload).templateChildren.single.id;
      await tester.ensureVisible(find.byKey(ValueKey(layerId)));
      await tester.pumpAndSettle();
      final layerRow = tester.widget<Padding>(find.byKey(ValueKey(layerId)));
      expect(
        layerRow.padding,
        const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      );
      expect(
        (updated!.payload as ComponentPayload).templateChildren.single.type,
        NodeType.rectangle,
      );
      expect(
        (updated!.payload as ComponentPayload).templateChildren,
        hasLength(1),
      );
      expect(find.text('Add Shape Layer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
