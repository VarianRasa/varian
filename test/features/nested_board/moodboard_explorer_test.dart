import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_panel_controller.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_explorer.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_tray.dart';
import 'package:varian/features/canvas/presentation/widgets/nested_board_editor_host.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';

import '../../test_app.dart';

void main() {
  testWidgets('Moodboard previews and adds items by hover, hold and tray', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final panelController = CanvasEditorPanelController(
      initialShowLayers: false,
      initialShowInspector: false,
    );
    addTearDown(panelController.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          CanvasEditorSurface(
            projectId: 'nested-open-test',
            panelController: panelController,
            services: CanvasEditorServices.embedded,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    container.read(activeToolProvider.notifier).setTool(CanvasTool.moodboard);
    await tester.pump();

    final pointerSurface = tester.getRect(
      find.byKey(const ValueKey('canvas-pointer-surface')),
    );
    // Flush the 400ms double-tap deadline so the tap recognizer fires;
    // pumpAndSettle alone stops short of the pending tap timer.
    await tester.tapAt(pointerSurface.topLeft + const Offset(280, 220));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    final created = container.read(documentNodesProvider).single;
    expect(created.type, NodeType.nestedBoard);
    final createdPayload = created.payload as NestedBoardPayload;
    expect(createdPayload.childNodeCount, 0);
    expect(createdPayload.subNodes, isEmpty);

    // The lower strip opens the collection in Select mode.
    container.read(activeToolProvider.notifier).setTool(CanvasTool.select);
    container.read(selectionProvider.notifier).select(created.id);
    await tester.pump();

    final note = CanvasNode(
      id: 'example',
      type: NodeType.stickyNote,
      x: 0,
      y: 0,
      width: 120,
      height: 120,
      payload: StickyNotePayload(text: 'First idea'),
    );
    container
        .read(documentNodesProvider.notifier)
        .updateNode(
          created.copyWith(payload: createdPayload.copyWith(subNodes: [note])),
        );
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    final cover = container
        .read(viewportProvider.notifier)
        .toScreenRect(created.bounds)
        .shift(pointerSurface.topLeft);
    await mouse.moveTo(cover.center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    // Cross the gutter while the card is still sliding out. Pause in it
    // longer than a full close animation, then continue onto the card.
    await mouse.moveTo(cover.centerRight + const Offset(4, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('example')), findsOneWidget);
    final cardCenter = tester.getCenter(find.byKey(const ValueKey('example')));
    expect(cardCenter.dx, greaterThan(cover.right));
    await mouse.moveTo(cardCenter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('example')), findsOneWidget);
    await mouse.moveTo(cover.center);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('example')), findsOneWidget);
    await mouse.moveTo(cardCenter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('example')), findsOneWidget);
    await mouse.moveTo(pointerSurface.topLeft + const Offset(22, 22));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('example')), findsNothing);
    container.read(documentNodesProvider.notifier).updateNode(created);
    await tester.pumpAndSettle();
    await mouse.moveTo(cover.center);
    await tester.pumpAndSettle();
    for (final label in [
      'Drawing',
      'Image',
      'Video',
      'Map',
      'Notes',
      'Docs',
      'More tools',
    ]) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('Edit Nested Board'), findsNothing);
    await mouse.moveTo(tester.getCenter(find.text('Notes').last));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notes').last, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.byType(NestedBoardEditorHost), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.enterText(
      find
          .descendant(
            of: find.byType(NestedBoardEditorHost),
            matching: find.byType(TextField),
          )
          .last,
      'Inside the folder',
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final updated =
        container.read(documentNodesProvider).single.payload
            as NestedBoardPayload;
    expect(updated.childNodeCount, 1);
    expect(
      (updated.subNodes.single.payload as StickyNotePayload).text,
      'Inside the folder',
    );
    await mouse.removePointer();
    await tester.longPressAt(cover.center);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey(updated.subNodes.single.id)), findsOneWidget);
    expect(find.byType(MoodboardTray), findsNothing);
    await tester.tap(find.byKey(ValueKey(updated.subNodes.single.id)));
    await tester.pumpAndSettle();
    final nested = find.descendant(
      of: find.byType(NestedBoardEditorHost),
      matching: find.byType(CanvasEditorSurface),
    );
    final scope = ProviderScope.containerOf(tester.element(nested));
    expect(scope.read(selectionProvider), {updated.subNodes.single.id});
    final rect = tester.getRect(
      find.descendant(
        of: nested,
        matching: find.byKey(const ValueKey('canvas-pointer-surface')),
      ),
    );
    final point =
        rect.topLeft +
        scope
            .read(viewportProvider.notifier)
            .toScreen(updated.subNodes.single.bounds.center);
    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(point);
    await tester.pumpAndSettle();
    expect(find.byType(NestedBoardEditorHost), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.enterText(
      find
          .descendant(
            of: find.byType(NestedBoardEditorHost),
            matching: find.byType(TextField),
          )
          .last,
      'Updated',
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final edited =
        container.read(documentNodesProvider).single.payload
            as NestedBoardPayload;
    expect(
      (edited.subNodes.single.payload as StickyNotePayload).text,
      'Updated',
    );
    container.read(documentNodesProvider.notifier).updateNode(created);
    container
        .read(documentNodesProvider.notifier)
        .addNode(note.copyWith(x: 680, y: 320));
    await tester.pumpAndSettle();
    final bottomRightOpenTap =
        pointerSurface.topLeft +
        container
            .read(viewportProvider.notifier)
            .toScreen(
              Offset(
                created.x + created.width - 32,
                created.y + created.height - 16,
              ),
            );
    await tester.tapAt(bottomRightOpenTap, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(createdPayload.isMoodboard, isTrue);
    expect(
      NestedBoardPayload.fromJson(
        createdPayload.clone().toPersistenceJson(),
      ).isMoodboard,
      isTrue,
    );
    expect(NestedBoardPayload.fromJson({}).isMoodboard, isFalse);

    expect(find.byType(MoodboardTray), findsOneWidget);
    await tester.tap(find.text('Add content'));
    await tester.pumpAndSettle();
    expect(find.byType(NestedBoardEditorHost), findsNothing);
    expect(find.text('Add to Moodboard'), findsOneWidget);
    await tester.tap(find.text('Copy from canvas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).last);
    await tester.pumpAndSettle();
    expect(find.byType(NestedBoardEditorHost), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final nodes = container.read(documentNodesProvider);
    expect(nodes, hasLength(2));
    final copy =
        (nodes.firstWhere((n) => n.id == created.id).payload
                as NestedBoardPayload)
            .subNodes
            .single;
    expect(copy.id, isNot(note.id));
    expect((copy.payload as StickyNotePayload).text, 'First idea');
  });

  test('palette merges similar colors and drops transparent pixels', () {
    expect(
      moodboardColors(
        Uint8List.fromList([
          255,
          0,
          0,
          255,
          255,
          0,
          0,
          255,
          0,
          0,
          255,
          0,
          0,
          255,
          0,
          255,
        ]),
      ),
      [const Color(0xffff0000), const Color(0xff00ff00)],
    );
  });

  for (final editable in [false, true]) {
    testWidgets('browse checklist and return, editable = $editable', (
      tester,
    ) async {
      tester.view.physicalSize = editable
          ? const Size(1100, 700)
          : const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
      final todo = CanvasNode(
        id: 'list',
        type: NodeType.todoList,
        x: 23,
        y: 37,
        width: 200,
        height: 250,
        payload: TodoListPayload(
          title: 'Things I need',
          items: [TodoItem(id: 'a', text: 'Sofa')],
        ),
      );
      final root = CanvasNode(
        id: 'board',
        type: NodeType.nestedBoard,
        x: 0,
        y: 0,
        width: 240,
        height: 180,
        payload: NestedBoardPayload(
          isMoodboard: true,
          boardName: 'The Cottage',
          subNodes: [todo],
        ),
      );
      NestedBoardPayload? changed;
      await tester.pumpWidget(
        testApp(
          MoodboardExplorer(
            root: root,
            cache: cache,
            update: !editable
                ? null
                : (original, next) {
                    changed = next as NestedBoardPayload;
                    return true;
                  },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byTooltip('Settings'),
        editable ? findsOneWidget : findsNothing,
      );
      await tester.tapAt(
        tester.getCenter(find.byKey(const ValueKey('moodboard-card-list'))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sofa'));
      await tester.pumpAndSettle();
      if (editable) {
        expect(
          (changed!.subNodes.single.payload as TodoListPayload)
              .items
              .single
              .isDone,
          isTrue,
        );
        expect(changed!.subNodes.single.bounds, todo.bounds);
      } else {
        expect(changed, isNull);
      }
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('moodboard-card-list')), findsOneWidget);
      expect(find.bySemanticsLabel('Things I need'), findsWidgets);
      if (editable) {
        await tester.tap(find.byTooltip('Settings'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, 'New title');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(changed!.boardName, 'New title');
      }
    });
  }
}
