import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/nodes/node_morpher.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/object_context_toolbar.dart';
import 'package:varian/features/canvas/presentation/widgets/tool_launcher_popover.dart';
import 'package:varian/features/canvas/presentation/widgets/workspace_studio_switcher.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import '../../test_app.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('atelier adalah anggota enum terakhir dengan metadata yang benar', () {
    expect(WorkspaceStudioMode.values.last, WorkspaceStudioMode.atelier);
    expect(WorkspaceStudioMode.atelier.id, 'atelier');
    expect(WorkspaceStudioMode.atelier.title, 'Atelier');
    expect(WorkspaceStudioMode.atelier.shortLabel, 'Atelier');
    expect(
      WorkspaceStudioMode.atelier.description,
      "Workshop for this page's design system: framed page building with variables, selectors, components and assets",
    );
    expect(WorkspaceStudioMode.atelier.icon, LucideIcons.grid2x2);
    expect(WorkspaceStudioMode.fromId('atelier'), WorkspaceStudioMode.atelier);
    // Legacy alias: the mode formerly had id 'stacki'.
    expect(WorkspaceStudioMode.fromId('stacki'), WorkspaceStudioMode.atelier);
    expect(WorkspaceStudioMode.fromId('tidak-ada'), WorkspaceStudioMode.canvas);
  });

  group('NodeMorpher polymorphic card conversions', () {
    test('morphs Note family preserving text and color', () {
      final sticky = CanvasNode(
        id: 'note-1',
        type: NodeType.stickyNote,
        x: 0,
        y: 0,
        width: 200,
        height: 160,
        payload: StickyNotePayload(
          text: 'User research insights\nSynthesize patterns',
          backgroundColor: const Color(0xFFDBEAFE),
        ),
      );

      final asStack = NodeMorpher.morph(sticky, NodeType.stickyStack);
      expect(asStack.type, NodeType.stickyStack);
      final stackPayload = asStack.payload as StickyStackPayload;
      expect(stackPayload.items.length, 2);
      expect(stackPayload.items.first.text, 'User research insights');
      expect(stackPayload.color, const Color(0xFFDBEAFE));

      final asFlip = NodeMorpher.morph(asStack, NodeType.flipCard);
      expect(asFlip.type, NodeType.flipCard);
      final flipPayload = asFlip.payload as FlipCardPayload;
      expect(flipPayload.frontText, contains('User research insights'));
      expect(flipPayload.frontColor, const Color(0xFFDBEAFE));

      final backToSticky = NodeMorpher.morph(asFlip, NodeType.stickyNote);
      expect(backToSticky.type, NodeType.stickyNote);
      expect(
        (backToSticky.payload as StickyNotePayload).text,
        contains('User research insights'),
      );
    });

    test(
      'morphs Board family across Table, TodoList, Column, Matrix2x2, and Timeline',
      () {
        final table = CanvasNode(
          id: 'board-1',
          type: NodeType.tableGrid,
          x: 10,
          y: 20,
          width: 360,
          height: 220,
          payload: TablePayload(
            name: 'Q3 Roadmap',
            columns: const ['Deliverable', 'Status'],
            rows: const [
              ['Auth Flow', 'Done'],
              ['Studio Switcher', 'Active'],
            ],
          ),
        );

        final asTodo = NodeMorpher.morph(table, NodeType.todoList);
        expect(asTodo.type, NodeType.todoList);
        final todoPayload = asTodo.payload as TodoListPayload;
        expect(todoPayload.title, 'Q3 Roadmap');
        expect(todoPayload.items.length, 2);
        expect(todoPayload.items.first.isDone, isTrue);

        final asColumn = NodeMorpher.morph(asTodo, NodeType.columnContainer);
        expect(asColumn.type, NodeType.columnContainer);
        final colPayload = asColumn.payload as ColumnPayload;
        expect(colPayload.headerTitle, 'Q3 Roadmap');
        expect(colPayload.cards.last.title, 'Studio Switcher');

        final asMatrix = NodeMorpher.morph(asColumn, NodeType.matrix2x2);
        expect(asMatrix.type, NodeType.matrix2x2);
        final matrixPayload = asMatrix.payload as Matrix2x2Payload;
        expect(matrixPayload.title, 'Q3 Roadmap');
        expect(matrixPayload.quadrantLabels.first, 'Auth Flow');

        final asTimeline = NodeMorpher.morph(asMatrix, NodeType.timeline);
        expect(asTimeline.type, NodeType.timeline);
        expect((asTimeline.payload as TimelinePayload).title, 'Q3 Roadmap');
      },
    );

    test('morphs Block family and Activity family cleanly', () {
      final doc = CanvasNode(
        id: 'block-1',
        type: NodeType.document,
        x: 0,
        y: 0,
        width: 320,
        height: 240,
        payload: DocumentPayload(title: 'API Spec'),
      );
      final asCode = NodeMorpher.morph(doc, NodeType.codeBlock);
      expect(asCode.type, NodeType.codeBlock);
      expect((asCode.payload as CodeBlockPayload).title, 'API Spec');

      final asButton = NodeMorpher.morph(asCode, NodeType.actionButton);
      expect(asButton.type, NodeType.actionButton);
      expect((asButton.payload as ActionButtonPayload).label, 'API Spec');

      final poll = CanvasNode(
        id: 'act-1',
        type: NodeType.poll,
        x: 0,
        y: 0,
        width: 300,
        height: 220,
        payload: PollPayload(question: 'Pick sprint focus'),
      );
      final asSpinner = NodeMorpher.morph(poll, NodeType.spinnerWheel);
      expect(asSpinner.type, NodeType.spinnerWheel);
      expect(
        (asSpinner.payload as SpinnerWheelPayload).title,
        'Pick sprint focus',
      );
      expect((asSpinner.payload as SpinnerWheelPayload).segments.length, 3);
    });
  });

  testWidgets(
    'ObjectContextToolbar morphs polymorphic cards directly from floating popover',
    (tester) async {
      CanvasNode? updatedNode;
      final sticky = CanvasNode(
        id: 'sticky-morph-test',
        type: NodeType.stickyNote,
        x: 100,
        y: 100,
        width: 220,
        height: 180,
        payload: StickyNotePayload(text: 'Brainstorm card'),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            SizedBox(
              width: 960,
              height: 600,
              child: Center(
                child: CanvasObjectContextToolbar(
                  node: sticky,
                  readOnly: false,
                  canComment: true,
                  onUpdateNode: (n) => updatedNode = n,
                  onPrimaryEdit: () {},
                  onAddComment: () {},
                  onToggleLock: () {},
                  onDuplicate: () {},
                  onDelete: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final trigger = find.byKey(const ValueKey('context-bar-morph-trigger'));
      expect(trigger, findsOneWidget);
      await tester.tap(trigger);
      await tester.pumpAndSettle();

      final flipOption = find.byKey(
        const ValueKey('context-bar-morph-option-flipCard'),
      );
      expect(flipOption, findsOneWidget);
      await tester.tap(flipOption);
      await tester.pumpAndSettle();

      expect(updatedNode, isNotNull);
      expect(updatedNode!.type, NodeType.flipCard);
      expect(
        (updatedNode!.payload as FlipCardPayload).frontText,
        'Brainstorm card',
      );
    },
  );

  testWidgets(
    'CanvasToolLauncherPopover displays 1 unified category in browse mode',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: testApp(
            Center(child: CanvasToolLauncherPopover(onToolSelected: (_) {})),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Only one primary section besides PINNED.
      expect(find.text('CANVAS TOOLS'), findsOneWidget);
      expect(find.text('DRAW & VECTOR'), findsNothing);
      expect(find.text('DEV & MEDIA'), findsNothing);
      expect(
        CanvasToolRegistry.compactCatalog().any(
          (d) => d.tool == CanvasTool.drawingPaper,
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'WorkspaceStudioSwitcher adapts dock and contextual panels inside the live Canvas Page across all 6 studio modes',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            const CanvasEditorSurface(
              projectId: 'studio-switch-project',
              services: CanvasEditorServices.embedded,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Starts on unified Canvas mode with 5 default pinned tools.
      expect(
        container.read(workspaceStudioModeProvider),
        WorkspaceStudioMode.canvas,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-rectangle')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-frame')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-tableGrid')),
        findsNothing,
      );

      // Switching to Drawing keeps the live Canvas Page and dock mounted while
      // switching dock items to Drawing/Vector tools (Figma Draw style).
      await tester.tap(
        find.byKey(const ValueKey('workspace-studio-tab-drawing')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(workspaceStudioModeProvider),
        WorkspaceStudioMode.drawing,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-pen')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-brush')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-tableGrid')),
        findsNothing,
      );

      // Switching to Dev keeps the live Canvas Page mounted and opens the right
      // Dev Inspector rail beside the canvas (Figma Dev Mode style).
      await tester.tap(find.byKey(const ValueKey('workspace-studio-tab-dev')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('dev-inspector-rail-panel')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('dev-studio-framework-react')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(workspaceDevFrameworkProvider),
        WorkspaceDevFramework.react,
      );

      // Switching to Motion keeps Canvas & dock above the bottom timeline strip.
      await tester.tap(
        find.byKey(const ValueKey('workspace-studio-tab-motion')),
      );
      await tester.pumpAndSettle();
      final timeline = find.byKey(const ValueKey('motion-timeline-dock-strip'));
      expect(timeline, findsOneWidget);
      final dockRect = tester.getRect(
        find.byKey(const ValueKey('canvas-toolbar-sidebar-scroll')),
      );
      final timelineRect = tester.getRect(timeline);
      expect(dockRect.bottom, lessThanOrEqualTo(timelineRect.top));

      // Switching to Decks keeps Canvas & dock and lets user add Slide frames.
      await tester.tap(
        find.byKey(const ValueKey('workspace-studio-tab-decks')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('decks-format-dock-strip')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('decks-studio-format-slide16x9')),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 slides'), findsOneWidget);

      // Switching to Atelier keeps Canvas & dock with the Atelier
      // page-first tool set (merge plan, batch 8): only the base
      // pointer tools stay in the dock — creation happens from the
      // Insert/Components panels, never Figma-style dock tools.
      await tester.tap(
        find.byKey(const ValueKey('workspace-studio-tab-atelier')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(workspaceStudioModeProvider),
        WorkspaceStudioMode.atelier,
      );
      for (final expectedTool in const ['select', 'hand']) {
        expect(
          find.byKey(ValueKey('canvas-toolbar-tool-$expectedTool')),
          findsOneWidget,
          reason: 'Expected Atelier dock tool $expectedTool',
        );
      }
      for (final removedTool in const [
        'frame',
        'component',
        'rectangle',
        'text',
        'stickyNote',
      ]) {
        expect(
          find.byKey(ValueKey('canvas-toolbar-tool-$removedTool')),
          findsNothing,
          reason: 'Atelier dock must not ship creation tool $removedTool',
        );
      }

      // Returning to Canvas restores the default pinned Canvas dock and closes extra strips.
      await tester.tap(
        find.byKey(const ValueKey('workspace-studio-tab-canvas')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-frame')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('canvas-toolbar-tool-tableGrid')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('motion-timeline-dock-strip')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('decks-format-dock-strip')),
        findsNothing,
      );
      expect(container.read(selectionProvider), isNotEmpty);
    },
  );

  testWidgets(
    'WorkspaceStudioSwitcher tooltips show only category title without long description',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        testApp(
          Center(
            child: WorkspaceStudioSwitcher(
              selectedMode: WorkspaceStudioMode.canvas,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tooltips = tester
          .widgetList<UiFollowerSafeTooltip>(find.byType(UiFollowerSafeTooltip))
          .toList(growable: false);
      expect(tooltips, hasLength(WorkspaceStudioMode.values.length));
      for (var i = 0; i < WorkspaceStudioMode.values.length; i++) {
        final mode = WorkspaceStudioMode.values[i];
        expect(
          tooltips[i].message,
          mode.title,
          reason: 'Expected short tooltip ${mode.title}',
        );
      }

      // Hover over Canvas tab to confirm the rendered tooltip overlay shows only 'Canvas'.
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(
        tester.getCenter(
          find.byKey(const ValueKey('workspace-studio-tab-canvas')),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Canvas'), findsOneWidget);
      expect(
        find.textContaining(WorkspaceStudioMode.canvas.description),
        findsNothing,
      );
    },
  );
}
