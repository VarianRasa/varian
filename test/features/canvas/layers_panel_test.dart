import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../test_app.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/layers_panel.dart';
import 'package:varian/features/canvas/presentation/widgets/object_tree_branch_guide.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';

void main() {
  testWidgets('object actions are available from the overflow menu', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'node-1',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 120,
      height: 80,
      name: 'A long object name',
      payload: ShapePayload(),
      pins: [
        ImageAnnotationPin(
          id: 'pin-1',
          position: Offset.zero,
          text: 'Review this area',
        ),
      ],
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    container.read(selectionProvider.notifier).select(node.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const Scaffold(
            body: SizedBox(width: 250, height: 240, child: LayersPanel()),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(LayersPanel)), const Size(250, 240));
    final dividers = tester.widgetList<Divider>(find.byType(Divider));
    expect(dividers, hasLength(2));
    expect(
      dividers.every((divider) => divider.height == AppBorder.thin),
      isTrue,
    );

    expect(find.byTooltip('Object actions'), findsOneWidget);
    expect(find.text('A long object name'), findsOneWidget);
    expect(find.byIcon(LucideIcons.pin), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == '1 pinned annotations',
      ),
      findsOneWidget,
    );

    Future<void> openMenu() async {
      await tester.tap(find.byTooltip('Object actions'));
      await tester.pumpAndSettle();
    }

    await openMenu();
    expect(find.text('Hide'), findsOneWidget);
    expect(find.text('Lock'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Hide'));
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider).single.visible, isFalse);

    await openMenu();
    await tester.tap(find.text('Lock'));
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider).single.locked, isTrue);

    await openMenu();
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider).single.locked, isFalse);

    await openMenu();
    final deleteAction = find.text('Delete');
    for (
      var attempt = 0;
      attempt < 8 && deleteAction.hitTestable().evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -100));
      await tester.pumpAndSettle();
    }
    await tester.tap(deleteAction);
    await tester.pumpAndSettle();
    expect(container.read(documentNodesProvider), isEmpty);
    expect(container.read(selectionProvider), isEmpty);
  });

  testWidgets('layer row actions remain inside a compact panel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final node = CanvasNode(
      id: 'compact-layer',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 120,
      height: 80,
      name: 'Compact layer',
      payload: ShapePayload(),
    );
    final child = CanvasNode(
      id: 'compact-child',
      type: NodeType.rectangle,
      x: 4,
      y: 4,
      width: 24,
      height: 24,
      parentId: node.id,
      name: 'Nested layer',
      payload: ShapePayload(),
    );
    final secondRootNode = CanvasNode(
      id: 'compact-root-2',
      type: NodeType.rectangle,
      x: 140,
      y: 0,
      width: 24,
      height: 24,
      name: 'Second root',
      payload: ShapePayload(),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([
      node,
      child,
      secondRootNode,
    ]);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const Scaffold(
            body: SizedBox(width: 250, height: 568, child: LayersPanel()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nested layer'), findsOneWidget);
    final secondRoot = find.text('Second root');
    expect(secondRoot, findsOneWidget);
    expect(tester.getTopLeft(secondRoot).dy, greaterThan(130));
    final collapseAction = find.byTooltip('Collapse layer');
    final collapseRect = tester.getRect(collapseAction);
    expect(
      collapseRect.width,
      greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
    );
    expect(
      collapseRect.height,
      greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
    );
    await tester.tapAt(Offset(collapseRect.right - 1, collapseRect.bottom - 1));
    await tester.pumpAndSettle();
    expect(find.text('Nested layer'), findsNothing);

    final focusAction = find.byTooltip('Focus on canvas').first;
    final actionRect = tester.getRect(focusAction);
    expect(
      actionRect.width,
      greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
    );
    expect(
      actionRect.height,
      greaterThanOrEqualTo(AppControlSize.minimumHitTarget),
    );
    expect(actionRect.right, lessThanOrEqualTo(250));
    expect(tester.takeException(), isNull);

    await tester.tapAt(Offset(actionRect.right - 1, actionRect.bottom - 1));
    await tester.pumpAndSettle();
    expect(container.read(selectionProvider), {'compact-layer'});
    expect(tester.takeException(), isNull);
  });

  testWidgets('layer labels support keyboard selection and semantics', (
    tester,
  ) async {
    final nodes = [
      CanvasNode(
        id: 'node-a',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 120,
        height: 80,
        name: 'First layer',
        payload: ShapePayload(),
      ),
      CanvasNode(
        id: 'node-b',
        type: NodeType.rectangle,
        x: 140,
        y: 0,
        width: 120,
        height: 80,
        name: 'Second layer',
        payload: ShapePayload(),
      ),
    ];
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes(nodes);
    container.read(selectionProvider.notifier).select('node-b');

    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const Scaffold(
            body: SizedBox(width: 320, height: 300, child: LayersPanel()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final firstLayer = find.byKey(const ValueKey('layer-selection-node-a'));
    final secondLayer = find.byKey(const ValueKey('layer-selection-node-b'));
    expect(
      tester.getSemantics(secondLayer).flagsCollection.isSelected ==
          ui.Tristate.isTrue,
      isTrue,
    );
    final initialSemantics = tester.getSemantics(firstLayer);
    expect(initialSemantics.flagsCollection.isButton, isTrue);
    expect(
      initialSemantics.flagsCollection.isSelected == ui.Tristate.isFalse,
      isTrue,
    );
    expect(
      Focus.of(
        tester.element(find.byType(MergeSemantics).first),
      ).hasPrimaryFocus,
      isFalse,
    );
    final firstRowFocus = Focus.of(
      tester.element(find.byType(MergeSemantics).first),
    );
    firstRowFocus.requestFocus();
    await tester.pump();
    expect(firstRowFocus.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(container.read(selectionProvider), {'node-a'});
    expect(
      tester.getSemantics(firstLayer).flagsCollection.isSelected ==
          ui.Tristate.isTrue,
      isTrue,
    );
    expect(
      tester.getSemantics(secondLayer).flagsCollection.isSelected ==
          ui.Tristate.isFalse,
      isTrue,
    );
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('long locked layer labels wrap at 2x text scale', (tester) async {
    const layerName =
        'A long layer name that stays readable when text is enlarged';
    final node = CanvasNode(
      id: 'large-text-layer',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 120,
      height: 80,
      name: layerName,
      locked: true,
      payload: ShapePayload(),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(250, 320),
              devicePixelRatio: 1,
              textScaler: TextScaler.linear(2),
            ),
            child: const Scaffold(
              body: SizedBox(width: 250, height: 320, child: LayersPanel()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final layerText = find.byWidgetPredicate(
      (widget) => widget is Text && widget.data == layerName,
    );
    expect(layerText, findsOneWidget);
    expect(tester.widget<Text>(layerText).maxLines, isNull);
    expect(tester.widget<Text>(layerText).overflow, isNull);
    expect(tester.takeException(), isNull);

    expect(find.byTooltip('Locked layer'), findsOneWidget);
    final semanticsLabel = tester.widget<Text>(layerText).semanticsLabel!;
    expect(semanticsLabel, contains(layerName));
    expect(semanticsLabel, contains('locked'));
    expect(
      tester
          .getSize(
            find.byKey(const ValueKey('layer-selection-large-text-layer')),
          )
          .height,
      greaterThan(AppControlSize.minimumHitTarget),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('single-layer rename updates only the selected node', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'single-rename-node',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 120,
      height: 80,
      name: 'Original name',
      payload: ShapePayload(),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const Scaffold(
            body: SizedBox(width: 320, height: 568, child: LayersPanel()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Object actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();

    expect(find.text('Rename layer'), findsOneWidget);
    final renameField = find.byKey(const ValueKey('rename-layer-field'));
    expect(renameField, findsOneWidget);
    await tester.enterText(renameField, 'Updated name');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final updatedNodes = container.read(documentNodesProvider);
    expect(updatedNodes, hasLength(1));
    expect(updatedNodes.single.id, node.id);
    expect(updatedNodes.single.name, 'Updated name');
    expect(tester.takeException(), isNull);
  });

  testWidgets('selection actions batch rename and lock selected layers', (
    tester,
  ) async {
    final nodes = [
      CanvasNode(
        id: 'node-a',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 120,
        height: 80,
        zIndex: 1,
        payload: ShapePayload(),
      ),
      CanvasNode(
        id: 'node-b',
        type: NodeType.rectangle,
        x: 140,
        y: 0,
        width: 120,
        height: 80,
        zIndex: 0,
        payload: ShapePayload(),
      ),
    ];
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes(nodes);
    container.read(selectionProvider.notifier).selectAll(['node-a', 'node-b']);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          const Scaffold(
            body: SizedBox(width: 320, height: 300, child: LayersPanel()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Selection actions'));
    await tester.pumpAndSettle();
    expect(find.text('Rename selected'), findsOneWidget);
    await tester.tap(find.text('Rename selected'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bulk-rename-pattern')),
      'Card {index:02}',
    );
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(container.read(documentNodesProvider).map((node) => node.name), [
      'Card 01',
      'Card 02',
    ]);

    await tester.tap(find.byTooltip('Selection actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lock selected'));
    await tester.pumpAndSettle();
    expect(
      container.read(documentNodesProvider).every((node) => node.locked),
      isTrue,
    );
  });

  testWidgets(
    'nested hierarchy renders connected branch guides and supports style switching',
    (tester) async {
      final nodes = [
        CanvasNode(
          id: 'frame-root',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 400,
          height: 300,
          zIndex: 3,
          name: 'Hero Frame',
          payload: FramePayload(name: 'Hero Frame'),
        ),
        CanvasNode(
          id: 'group-child',
          type: NodeType.group,
          x: 20,
          y: 20,
          width: 200,
          height: 120,
          zIndex: 2,
          parentId: 'frame-root',
          name: 'Header Group',
          payload: GroupPayload(name: 'Header Group'),
        ),
        CanvasNode(
          id: 'title-grandchild',
          type: NodeType.text,
          x: 24,
          y: 24,
          width: 140,
          height: 32,
          zIndex: 1,
          parentId: 'group-child',
          name: 'Title Copy',
          payload: TextPayload(text: 'Title Copy'),
        ),
        CanvasNode(
          id: 'badge-sibling',
          type: NodeType.rectangle,
          x: 20,
          y: 160,
          width: 80,
          height: 32,
          zIndex: 0,
          parentId: 'frame-root',
          name: 'Action Pill',
          payload: ShapePayload(),
        ),
      ];
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes(nodes);
      container.read(selectionProvider.notifier).select('title-grandchild');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const Scaffold(
              body: SizedBox(width: 320, height: 520, child: LayersPanel()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default connected branch lines render for parent stem, child, and grandchild.
      final childPaint = tester.widget<CustomPaint>(
        find.byKey(const ValueKey('object-tree-guide-group-child')),
      );
      final childPainter = childPaint.painter! as ObjectTreeBranchPainter;
      expect(childPainter.style, ObjectTreeBranchStyle.path);
      expect(childPainter.depth, 1);
      expect(childPainter.isLastChild, isFalse);
      expect(childPainter.isActiveBranch, isTrue);

      final grandchildPaint = tester.widget<CustomPaint>(
        find.byKey(const ValueKey('object-tree-guide-title-grandchild')),
      );
      final grandchildPainter =
          grandchildPaint.painter! as ObjectTreeBranchPainter;
      expect(grandchildPainter.depth, 2);
      expect(grandchildPainter.ancestorHasNextSibling, [true]);
      expect(grandchildPainter.isLastChild, isTrue);
      expect(grandchildPainter.isActiveBranch, isTrue);

      final siblingPaint = tester.widget<CustomPaint>(
        find.byKey(const ValueKey('object-tree-guide-badge-sibling')),
      );
      final siblingPainter = siblingPaint.painter! as ObjectTreeBranchPainter;
      expect(siblingPainter.depth, 1);
      expect(siblingPainter.isLastChild, isTrue);
      expect(siblingPainter.isActiveBranch, isFalse);

      // Switch to vertical indent guides via header menu.
      await tester.tap(find.byKey(const Key('layers-selection-mode-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tree lines: Vertical guides'));
      await tester.pumpAndSettle();

      final verticalPainter =
          tester
                  .widget<CustomPaint>(
                    find.byKey(
                      const ValueKey('object-tree-guide-title-grandchild'),
                    ),
                  )
                  .painter!
              as ObjectTreeBranchPainter;
      expect(verticalPainter.style, ObjectTreeBranchStyle.line);

      // Switch to hidden lines.
      await tester.tap(find.byKey(const Key('layers-selection-mode-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tree lines: Hidden'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('object-tree-guide-title-grandchild')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'expand/collapse all, category filter chips, reset filters, and keyboard tree navigation work',
    (tester) async {
      final nodes = [
        CanvasNode(
          id: 'frame-1',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 300,
          height: 200,
          zIndex: 2,
          name: 'Card Frame',
          payload: FramePayload(name: 'Card Frame'),
        ),
        CanvasNode(
          id: 'text-1',
          type: NodeType.text,
          x: 16,
          y: 16,
          width: 120,
          height: 30,
          zIndex: 1,
          parentId: 'frame-1',
          name: 'Heading',
          payload: TextPayload(text: 'Heading'),
        ),
        CanvasNode(
          id: 'shape-1',
          type: NodeType.rectangle,
          x: 340,
          y: 0,
          width: 100,
          height: 80,
          zIndex: 0,
          name: 'Accent Box',
          payload: ShapePayload(),
        ),
      ];
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes(nodes);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const Scaffold(
              body: SizedBox(width: 420, height: 520, child: LayersPanel()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Count badge displays total layers.
      expect(find.byKey(const Key('layers-count-badge')), findsOneWidget);
      expect(find.text('3'), findsWidgets);

      // Collapse all layers hides nested child; expand all restores it.
      expect(find.text('Heading'), findsOneWidget);
      await tester.tap(find.byKey(const Key('layers-expand-collapse-all')));
      await tester.pumpAndSettle();
      expect(find.text('Heading'), findsNothing);
      await tester.tap(find.byKey(const Key('layers-expand-collapse-all')));
      await tester.pumpAndSettle();
      expect(find.text('Heading'), findsOneWidget);

      // Category filter strip filters by Text while preserving ancestor path.
      expect(
        find.byKey(const Key('layers-category-filter-strip')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('layers-filter-chip-text')));
      await tester.pumpAndSettle();
      expect(find.text('Heading'), findsOneWidget);
      expect(find.text('Card Frame'), findsOneWidget);
      expect(find.text('Accent Box'), findsNothing);

      // Non-matching search shows empty state with working Reset filters button.
      await tester.enterText(
        find.byKey(const Key('layers-filter-field')),
        'nonexistent-query',
      );
      await tester.pumpAndSettle();
      expect(find.text('No matching elements'), findsOneWidget);
      await tester.tap(find.byKey(const Key('layers-reset-filters-button')));
      await tester.pumpAndSettle();
      expect(find.text('Accent Box'), findsOneWidget);

      // Inline Move Up / Move Down row buttons are removed in favor of drag +
      // quick visibility and lock toggles.
      expect(find.byTooltip('Move Up (Bring Forward)'), findsNothing);
      expect(find.byTooltip('Move Down (Send Backward)'), findsNothing);
      expect(find.byTooltip('Drag to reorder'), findsWidgets);

      // Quick inline visibility and lock toggles work directly on the row.
      await tester.tap(
        find.byKey(const ValueKey('layer-quick-visibility-frame-1')),
      );
      await tester.pumpAndSettle();
      expect(
        container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'frame-1')
            .visible,
        isFalse,
      );

      await tester.tap(find.byKey(const ValueKey('layer-quick-lock-shape-1')));
      await tester.pumpAndSettle();
      expect(
        container
            .read(documentNodesProvider)
            .firstWhere((n) => n.id == 'shape-1')
            .locked,
        isTrue,
      );

      // Restore visibility & lock so all nodes remain visible for keyboard traversal.
      container.read(documentNodesProvider.notifier).setVisible([
        'frame-1',
      ], true);
      container.read(documentNodesProvider.notifier).setLocked([
        'shape-1',
      ], false);
      await tester.pumpAndSettle();

      // Keyboard navigation: focus root -> ArrowLeft collapses -> ArrowRight expands -> ArrowDown selects child.
      final rootFocus = Focus.of(
        tester.element(find.byType(MergeSemantics).first),
      );
      rootFocus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.text('Heading'), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('Heading'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(container.read(selectionProvider), {'text-1'});
      expect(tester.takeException(), isNull);
    },
  );
}
