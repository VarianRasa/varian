import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_panel_controller.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_collage.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_explorer.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_presentation.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_tray.dart';
import 'package:varian/features/canvas/presentation/widgets/nested_board_editor_host.dart';
import 'package:varian/features/canvas/state/canvas_selection_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';

import '../../test_app.dart';

/// Seeds a moodboard cover with 5 visible items (2 cached photos, 1
/// document, 1 todo, 1 text) and 2 hidden items=7 total.
CanvasNode seedBoard({bool locked = false}) => CanvasNode(
  id: 'cover',
  type: NodeType.nestedBoard,
  x: 0,
  y: 0,
  width: 240,
  height: 180,
  locked: locked,
  payload: NestedBoardPayload(
    isMoodboard: true,
    boardName: 'Client 001',
    subNodes: [
      CanvasNode(
        id: 'photo-1',
        type: NodeType.image,
        x: 0,
        y: 0,
        width: 120,
        height: 160,
        payload: ImagePayload(localPath: 'source:photo1', caption: 'Photo One'),
      ),
      CanvasNode(
        id: 'photo-2',
        type: NodeType.image,
        x: 140,
        y: 0,
        width: 120,
        height: 160,
        payload: ImagePayload(localPath: 'source:photo2', caption: 'Photo Two'),
      ),
      CanvasNode(
        id: 'doc-1',
        type: NodeType.document,
        x: 280,
        y: 0,
        width: 200,
        height: 260,
        payload: DocumentPayload(
          title: 'Brief',
          blocks: [
            RichTextBlock(
              type: RichTextBlockType.heading,
              spans: const [RichTextSpan(text: 'Kitchen')],
            ),
            RichTextBlock(
              type: RichTextBlockType.paragraph,
              spans: const [RichTextSpan(text: 'Oak table')],
              checked: false,
            ),
          ],
        ),
      ),
      CanvasNode(
        id: 'todo-1',
        type: NodeType.todoList,
        x: 500,
        y: 0,
        width: 200,
        height: 250,
        payload: TodoListPayload(
          title: 'Tasks',
          items: [TodoItem(id: 'a', text: 'Buy rug')],
        ),
      ),
      CanvasNode(
        id: 'text-1',
        type: NodeType.text,
        x: 720,
        y: 0,
        width: 180,
        height: 120,
        payload: TextPayload(text: 'A note'),
      ),
      CanvasNode(
        id: 'hidden-1',
        type: NodeType.text,
        x: 920,
        y: 0,
        width: 180,
        height: 120,
        visible: false,
        payload: TextPayload(text: 'Hidden One'),
      ),
      CanvasNode(
        id: 'hidden-2',
        type: NodeType.text,
        x: 920,
        y: 140,
        width: 180,
        height: 120,
        visible: false,
        payload: TextPayload(text: 'Hidden Two'),
      ),
    ],
  ),
);

Future<({ProviderContainer container, Rect pointerSurface})> pumpCanvas(
  WidgetTester tester, {
  CanvasNode? seed,
  bool readOnly = false,
}) async {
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
          projectId: 'moodboard-presentation-test',
          panelController: panelController,
          services: CanvasEditorServices.embedded,
          readOnly: readOnly,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  // Seed AFTER mount: the surface's initial project load would otherwise
  // replace the pre-seeded nodes with its stored (empty) document.
  if (seed != null) {
    // addNode (not updateNode): the surface's persisted document starts
    // empty, and updateNode only replaces existing ids.
    container.read(documentNodesProvider.notifier).addNode(seed);
    container.read(activeToolProvider.notifier).setTool(CanvasTool.select);
    await tester.pumpAndSettle();
  }
  if (seed != null) {
    // A hero fake image must be cached before the photo detail opens.
    final surfaceState =
        tester.state(find.byType(CanvasEditorSurface)) as dynamic;
    final cache = surfaceState.debugImageCache;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(const Color(0xffcf4939), BlendMode.src);
    final pic = recorder.endRecording();
    final img = pic.toImageSync(120, 160);
    pic.dispose();
    cache.cacheImage('source:photo1', img);
    cache.cacheImage('source:photo2', img);
    await tester.pump();
  }
  final pointerSurface = tester.getRect(
    find.byKey(const ValueKey('canvas-pointer-surface')),
  );
  return (container: container, pointerSurface: pointerSurface);
}

Future<void> tapFooterBrowse(
  WidgetTester tester,
  ({ProviderContainer container, Rect pointerSurface}) fx,
  CanvasNode cover,
) async {
  final bottomRightOpenTap =
      fx.pointerSurface.topLeft +
      fx.container
          .read(viewportProvider.notifier)
          .toScreen(
            Offset(cover.x + cover.width - 32, cover.y + cover.height - 16),
          );
  await tester.tapAt(bottomRightOpenTap, kind: PointerDeviceKind.mouse);
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
}

/// Taps the cover body (not the painted footer strip, which starts at
/// y=146 on the 240x180 seed board) with the select tool. Flushes the
/// 400ms double-tap deadline so the tap recognizer fires.
Future<void> tapCoverBody(
  WidgetTester tester,
  ({ProviderContainer container, Rect pointerSurface}) fx,
  CanvasNode cover,
) async {
  final center =
      fx.pointerSurface.topLeft +
      fx.container
          .read(viewportProvider.notifier)
          .toScreen(
            Offset(cover.x + cover.width / 2, cover.y + cover.height / 2),
          );
  await tester.tapAt(center, kind: PointerDeviceKind.mouse);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

/// Double-taps the cover body (mouse), flushing the 400ms deadline so
/// `_handleDoubleTap` resolves (mirrors the helper in
/// `nested_board_editor_test.dart`).
Future<void> doubleTapCoverBody(
  WidgetTester tester,
  ({ProviderContainer container, Rect pointerSurface}) fx,
  CanvasNode cover,
) async {
  final center =
      fx.pointerSurface.topLeft +
      fx.container
          .read(viewportProvider.notifier)
          .toScreen(
            Offset(cover.x + cover.width / 2, cover.y + cover.height / 2),
          );
  final first = await tester.startGesture(
    center,
    kind: PointerDeviceKind.mouse,
  );
  await first.up();
  await tester.pump(const Duration(milliseconds: 50));
  final second = await tester.startGesture(
    center,
    kind: PointerDeviceKind.mouse,
  );
  await second.up();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('footer tap opens tray with 5 visible thumbs and CLIENT label', (
    tester,
  ) async {
    final cover = seedBoard();
    final fx = await pumpCanvas(tester, seed: cover);
    await tapFooterBrowse(tester, fx, cover);
    expect(find.byType(MoodboardTray), findsOneWidget);
    expect(find.text('CLIENT 001'), findsOneWidget);
    // Sheet height ≈ 0.35*900 = 315 clamped to [220,420]. The tray
    // widget fills the viewport (scrim + sheet), so measure the sheet
    // Material whose height is the clamped 35%.
    final sheet = find.ancestor(
      of: find.byKey(const ValueKey('moodboard-tray-scroller')),
      matching: find.byType(Material),
    );
    expect(find.byType(Material), findsWidgets);
    final sheetH = tester.getSize(sheet.first).height;
    expect(sheetH, inInclusiveRange(314, 316));
    // 5 visible thumbs; hidden excluded.
    expect(
      find.byWidgetPredicate((w) => w is MoodboardThumbnail),
      findsNWidgets(5),
    );
    expect(find.text('Hidden One'), findsNothing);
    expect(find.text('Hidden Two'), findsNothing);
    expect(find.byKey(const ValueKey('moodboard-tray-scroller')), findsWidgets);
  });

  testWidgets('photo opens the canvas, Esc tiers back, selection restored', (
    tester,
  ) async {
    final cover = seedBoard();
    final fx = await pumpCanvas(tester, seed: cover);
    // Pre-open selection distinct from the cover (footer tap selects cover).
    final other = CanvasNode(
      id: 'other',
      type: NodeType.rectangle,
      x: 400,
      y: 400,
      width: 80,
      height: 80,
      payload: ShapePayload(),
    );
    fx.container.read(documentNodesProvider.notifier).addNode(other);
    fx.container.read(selectionProvider.notifier).select('other');
    await tester.pump();
    await tapFooterBrowse(tester, fx, cover);
    expect(find.byType(MoodboardTray), findsOneWidget);
    // Tap the first photo thumb (hits the tray InkWell above the thumb).
    await tester.tap(
      find
          .ancestor(
            of: find.byWidgetPredicate((w) => w is MoodboardThumbnail).first,
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(NestedBoardEditorHost), findsOneWidget);
    final host = tester.widget<NestedBoardEditorHost>(
      find.byType(NestedBoardEditorHost),
    );
    expect(host.focusItemId, 'photo-1');
    final scope = ProviderScope.containerOf(
      tester.element(
        find.descendant(
          of: find.byType(NestedBoardEditorHost),
          matching: find.byType(CanvasEditorSurface),
        ),
      ),
    );
    expect(scope.read(selectionProvider), {'photo-1'});
    expect(scope.read(documentNodesProvider), hasLength(7));
    // Esc -> back at tray.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(MoodboardTray), findsOneWidget);
    // Esc -> tray gone, selection restored to pre-open 'other'.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(MoodboardTray), findsNothing);
    expect(fx.container.read(selectionProvider), {'other'});
  });

  testWidgets('collaborator deletes open item -> Item unavailable, no crash', (
    tester,
  ) async {
    final cover = seedBoard();
    final fx = await pumpCanvas(tester, seed: cover);
    await tapFooterBrowse(tester, fx, cover);
    await tester.tap(
      find
          .ancestor(
            of: find.byWidgetPredicate((w) => w is MoodboardThumbnail).first,
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(NestedBoardEditorHost), findsOneWidget);
    // Collaborator removes photo-1 from the board.
    final stored = fx.container
        .read(documentNodesProvider)
        .singleWhere((n) => n.id == cover.id);
    final payload = stored.payload as NestedBoardPayload;
    fx.container
        .read(documentNodesProvider.notifier)
        .updateNode(
          stored.copyWith(
            payload: payload.copyWith(
              subNodes: payload.subNodes
                  .where((n) => n.id != 'photo-1')
                  .toList(),
            ),
          ),
        );
    await tester.pumpAndSettle();
    expect(find.text('Item unavailable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty board tray: Add content gated by editable', (
    tester,
  ) async {
    // Read-only surface (locked root is not the gate; update null path via
    // readOnly surface so _canMutateCanvas is false).
    final empty = CanvasNode(
      id: 'cover',
      type: NodeType.nestedBoard,
      x: 0,
      y: 0,
      width: 240,
      height: 180,
      payload: NestedBoardPayload(
        isMoodboard: true,
        boardName: 'Empty Board',
        subNodes: const [],
      ),
    );
    final fx = await pumpCanvas(tester, seed: empty, readOnly: true);
    await tapFooterBrowse(tester, fx, empty);
    // Footer Browse is gated by !_collaborationReadOnly; a read-only
    // surface must not reach the tray via the footer. Assert no crash and
    // no Add content affordance is reachable.
    expect(find.text('Add content'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tray suppresses Add content when canAddContent is false', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cache = CanvasImageCache.scoped();
    addTearDown(cache.dispose);
    final board = NestedBoardPayload(
      isMoodboard: true,
      boardName: 'Empty Board',
      subNodes: const [],
    );
    await tester.pumpWidget(
      testApp(
        MoodboardTray(
          board: board,
          items: const [],
          cache: cache,
          scrollController: ScrollController(),
          onItemTap: (_) {},
          onBrowseAll: () {},
          onClose: () {},
          onAddContent: () {},
          canAddContent: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MoodboardTray), findsOneWidget);
    expect(find.text('Add content'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tray lays out shape-preview items without exception', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cache = CanvasImageCache.scoped();
    addTearDown(cache.dispose);
    // A shape item exercises MoodboardThumbnail's preview branch, whose
    // SizedBox.expand needs the tray's bounded width (AspectRatio).
    final shape = CanvasNode(
      id: 'shape-1',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 140,
      height: 90,
      payload: ShapePayload(),
    );
    final text = CanvasNode(
      id: 'text-1',
      type: NodeType.text,
      x: 160,
      y: 0,
      width: 180,
      height: 120,
      payload: TextPayload(text: 'A note'),
    );
    final board = NestedBoardPayload(
      isMoodboard: true,
      boardName: 'Client 001',
      subNodes: [shape, text],
    );
    await tester.pumpWidget(
      testApp(
        MoodboardTray(
          board: board,
          items: [shape, text],
          cache: cache,
          scrollController: ScrollController(),
          onItemTap: (_) {},
          onBrowseAll: () {},
          onClose: () {},
          onAddContent: () {},
          canAddContent: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MoodboardTray), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is MoodboardThumbnail),
      findsNWidgets(2),
    );
    expect(find.bySemanticsLabel('A note'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'phone hold opens quick tools and saves a drawing in the folder',
    (tester) async {
      final board = seedBoard().copyWith(
        x: 70,
        y: 160,
        payload: NestedBoardPayload(isMoodboard: true),
      );
      final fx = await pumpCanvas(tester, seed: board);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      final surface = tester.getRect(
        find.byKey(const ValueKey('canvas-pointer-surface')),
      );
      final center =
          surface.topLeft +
          fx.container
              .read(viewportProvider.notifier)
              .toScreen(board.bounds.center);
      await tester.longPressAt(center);
      await tester.pumpAndSettle();
      expect(find.text('More tools'), findsOneWidget);
      await tester.tap(find.text('Drawing').last);
      await tester.pumpAndSettle();
      final host = find.byType(NestedBoardEditorHost);
      expect(host, findsOneWidget);
      final nested = find.descendant(
        of: host,
        matching: find.byType(CanvasEditorSurface),
      );
      final scope = ProviderScope.containerOf(tester.element(nested));
      final sketch = scope.read(documentNodesProvider).single;
      expect(scope.read(selectionProvider), {sketch.id});
      final canvas = tester.getRect(
        find.descendant(
          of: host,
          matching: find.byKey(const ValueKey('canvas-pointer-surface')),
        ),
      );
      final point =
          canvas.topLeft +
          scope.read(viewportProvider.notifier).toScreen(sketch.bounds.center);
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('sketch-card-editor-header')),
        findsOneWidget,
      );
      final pad = find.byWidgetPredicate(
        (widget) =>
            widget is GestureDetector &&
            widget.onPanUpdate != null &&
            widget.child is CustomPaint,
      );
      await tester.drag(pad.last, const Offset(76, 32));
      await tester.pump();
      await tester.tap(find.text('Apply').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done').last);
      await tester.pumpAndSettle();
      final payload =
          fx.container.read(documentNodesProvider).single.payload
              as NestedBoardPayload;
      expect(
        (payload.subNodes.single.payload as SketchCardPayload).strokes,
        isNotEmpty,
      );
      expect(find.byType(NestedBoardEditorHost), findsNothing);
    },
  );

  testWidgets('locked folder never exposes quick tools on hold', (
    tester,
  ) async {
    final board = seedBoard(
      locked: true,
    ).copyWith(payload: NestedBoardPayload(isMoodboard: true));
    final fx = await pumpCanvas(tester, seed: board);
    await tester.longPressAt(
      fx.pointerSurface.topLeft +
          fx.container
              .read(viewportProvider.notifier)
              .toScreen(board.bounds.center),
    );
    await tester.pumpAndSettle();
    expect(find.text('More tools'), findsNothing);
    expect(find.byType(MoodboardTray), findsNothing);
  });

  testWidgets(
    'tray and collage focus the selected sticky on its original canvas',
    (tester) async {
      final sticky = CanvasNode(
        id: 'yellow',
        type: NodeType.stickyNote,
        x: 450,
        y: 250,
        width: 144,
        height: 155,
        payload: StickyNotePayload(text: 'Ideas for the room'),
      );
      final cover = seedBoard().copyWith(
        payload: NestedBoardPayload(
          isMoodboard: true,
          subNodes: [
            sticky,
            (seedBoard().payload as NestedBoardPayload).subNodes.first,
          ],
        ),
      );
      final fx = await pumpCanvas(tester, seed: cover);
      await tapCoverBody(tester, fx, cover);
      for (final view in [MoodboardTray, MoodboardCollage]) {
        if (view == MoodboardCollage) {
          await tester.tap(find.text('Browse all'));
          await tester.pumpAndSettle();
        }
        final preview = find.descendant(
          of: find.byType(view),
          matching: find.byWidgetPredicate(
            (w) => w is MoodboardThumbnail && w.node.id == 'yellow',
          ),
        );
        expect(
          find.descendant(of: preview, matching: find.byType(CustomPaint)),
          paints
            ..rect(hasMaskFilter: true)
            ..rect(
              color: (sticky.payload as StickyNotePayload).backgroundColor,
              rect: Offset.zero & sticky.bounds.size,
            )
            ..paragraph(),
        );
        await tester.tap(preview);
        await tester.pumpAndSettle();
        final nested = find.descendant(
          of: find.byType(NestedBoardEditorHost),
          matching: find.byType(CanvasEditorSurface),
        );
        final scope = ProviderScope.containerOf(tester.element(nested));
        expect(scope.read(selectionProvider), {'yellow'});
        expect(scope.read(documentNodesProvider).first.bounds, sticky.bounds);
        expect(
          find.descendant(
            of: nested,
            matching: find.byKey(const ValueKey('canvas-right-style-panel')),
          ),
          findsOneWidget,
        );
        expect(find.byType(AlertDialog), findsNothing);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.byType(view), findsOneWidget);
      }
    },
  );

  testWidgets(
    'catalog creates and selects a map in the board without opening a viewer',
    (tester) async {
      final cover = seedBoard().copyWith(
        payload: NestedBoardPayload(isMoodboard: true),
      );
      final fx = await pumpCanvas(tester, seed: cover);
      await tapCoverBody(tester, fx, cover);
      await tester.tap(find.text('Add content'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Map').last);
      await tester.pumpAndSettle();
      final nested = find.descendant(
        of: find.byType(NestedBoardEditorHost),
        matching: find.byType(CanvasEditorSurface),
      );
      final scope = ProviderScope.containerOf(tester.element(nested));
      final map = scope.read(documentNodesProvider).single;
      expect(map.type, NodeType.mapCard);
      expect(scope.read(selectionProvider), {map.id});
      expect(find.text('Map Location'), findsNothing);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(
        (fx.container.read(documentNodesProvider).single.payload
                as NestedBoardPayload)
            .subNodes
            .single
            .id,
        map.id,
      );
    },
  );

  testWidgets('empty board tray: Add content present when editable', (
    tester,
  ) async {
    final empty = CanvasNode(
      id: 'cover',
      type: NodeType.nestedBoard,
      x: 0,
      y: 0,
      width: 240,
      height: 180,
      payload: NestedBoardPayload(
        isMoodboard: true,
        boardName: 'Empty Board',
        subNodes: const [],
      ),
    );
    await pumpCanvas(tester, seed: empty);
    final fxContainer = tester.element(find.byType(CanvasEditorSurface));
    final container = ProviderScope.containerOf(fxContainer);
    final pointerSurface = tester.getRect(
      find.byKey(const ValueKey('canvas-pointer-surface')),
    );
    final bottomRightOpenTap =
        pointerSurface.topLeft +
        container
            .read(viewportProvider.notifier)
            .toScreen(
              Offset(empty.x + empty.width - 32, empty.y + empty.height - 16),
            );
    await tester.tapAt(bottomRightOpenTap, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byType(MoodboardTray), findsOneWidget);
    expect(find.text('Add content'), findsOneWidget);
    await tester.tap(find.text('Add content'));
    await tester.pumpAndSettle();
    expect(find.byType(NestedBoardEditorHost), findsNothing);
    expect(find.byType(MoodboardTray), findsNothing);
    expect(find.text('Add to Moodboard'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // ---- Task 7: cover single-tap opens tray (select + open, guarded) ----

  testWidgets('cover body tap selects board and opens tray; close restores '
      'pre-tap selection', (tester) async {
    final cover = seedBoard();
    final fx = await pumpCanvas(tester, seed: cover);
    // Pre-tap selection distinct from the cover.
    final other = CanvasNode(
      id: 'other',
      type: NodeType.rectangle,
      x: 400,
      y: 400,
      width: 80,
      height: 80,
      payload: ShapePayload(),
    );
    fx.container.read(documentNodesProvider.notifier).addNode(other);
    fx.container.read(selectionProvider.notifier).select('other');
    await tester.pump();
    expect(fx.container.read(selectionProvider), {'other'});

    await tapCoverBody(tester, fx, cover);
    // Normal canvas selection preserved AND tray open.
    expect(fx.container.read(selectionProvider), {'cover'});
    expect(find.byType(MoodboardTray), findsOneWidget);

    // Close via scrim tap (top of the dimmed canvas, above the sheet).
    await tester.tapAt(const Offset(640, 60), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.byType(MoodboardTray), findsNothing);
    // Pre-tap selection restored.
    expect(fx.container.read(selectionProvider), {'other'});
    expect(tester.takeException(), isNull);
  });

  testWidgets('cover body tap with hand tool opens no tray', (tester) async {
    final cover = seedBoard();
    final fx = await pumpCanvas(tester, seed: cover);
    fx.container.read(activeToolProvider.notifier).setTool(CanvasTool.hand);
    await tester.pump();
    final center =
        fx.pointerSurface.topLeft +
        fx.container
            .read(viewportProvider.notifier)
            .toScreen(
              Offset(cover.x + cover.width / 2, cover.y + cover.height / 2),
            );
    await tester.tapAt(center, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.byType(MoodboardTray), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('drag starting on cover body moves node and opens no tray', (
    tester,
  ) async {
    final cover = seedBoard();
    final fx = await pumpCanvas(tester, seed: cover);
    final start =
        fx.pointerSurface.topLeft +
        fx.container
            .read(viewportProvider.notifier)
            .toScreen(
              Offset(cover.x + cover.width / 2, cover.y + cover.height / 2),
            );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: start);
    await mouse.down(start);
    await tester.pump();
    await mouse.moveTo(start + const Offset(80, 60));
    await tester.pump();
    await mouse.moveTo(start + const Offset(140, 100));
    await tester.pump();
    await mouse.up();
    await tester.pumpAndSettle();
    await mouse.removePointer();
    expect(find.byType(MoodboardTray), findsNothing);
    // Existing drag behavior intact: the node moved with the pointer.
    final moved = fx.container
        .read(documentNodesProvider)
        .singleWhere((n) => n.id == cover.id);
    expect(moved.x, greaterThan(cover.x));
    expect(moved.y, greaterThan(cover.y));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'locked cover body tap opens tray read-only (checkbox disabled)',
    (tester) async {
      final cover = seedBoard(locked: true);
      final fx = await pumpCanvas(tester, seed: cover);
      // Locked nodes are only hit-testable when the user opts in
      // (showLocked defaults false); enable it so the tap lands.
      fx.container
          .read(
            canvasSelectionPreferencesProvider(
              'moodboard-presentation-test',
            ).notifier,
          )
          .setShowLocked(true);
      await tester.pump();
      await tapCoverBody(tester, fx, cover);
      // Browsing a locked board is allowed (spec §5.1); only mutations gate.
      expect(find.byType(MoodboardTray), findsOneWidget);
      expect(fx.container.read(selectionProvider), {'cover'});
      // Open the document item; its checklist must be disabled.
      await tester.tap(
        find
            .ancestor(
              of: find.byWidgetPredicate(
                (w) => w is MoodboardThumbnail && w.node.id == 'doc-1',
              ),
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pumpAndSettle();
      final checkbox = find.byWidgetPredicate((w) => w is CheckboxListTile);
      expect(checkbox, findsOneWidget);
      expect(
        tester.widget<CheckboxListTile>(checkbox).onChanged,
        isNull,
        reason: 'locked board checklist must be disabled',
      );
      expect(tester.takeException(), isNull);
    },
  );

  CanvasNode duplicateProneChild() => CanvasNode(
    id: 'photo-dup',
    type: NodeType.image,
    x: 0,
    y: 0,
    width: 120,
    height: 160,
    payload: ImagePayload(localPath: 'source:photo1', caption: 'First copy'),
  );

  testWidgets(
    'collage->photo detail->duplicate returns to the collage, copy added',
    (tester) async {
      final cover = seedBoard();
      final fx = await pumpCanvas(tester, seed: cover);
      await tapCoverBody(tester, fx, cover);
      expect(find.byType(MoodboardTray), findsOneWidget);
      await tester.tap(find.text('Browse all'));
      await tester.pumpAndSettle();
      expect(find.byType(MoodboardCollage), findsOneWidget);
      // Long press the first photo for its detail actions.
      await tester.longPress(
        find
            .descendant(
              of: find.byType(MoodboardCollage),
              matching: find.byWidgetPredicate((w) => w is MoodboardThumbnail),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('RESOLUTION'), findsOneWidget);
      // Duplicate from the detail: must land back on the collage (not skip
      // it) with the copy present in the stored board.
      await tester.tap(find.byTooltip('Duplicate'));
      await tester.pumpAndSettle();
      expect(find.byType(MoodboardCollage), findsOneWidget);
      final stored = fx.container
          .read(documentNodesProvider)
          .singleWhere((n) => n.id == cover.id);
      final subNodes = (stored.payload as NestedBoardPayload).subNodes;
      expect(
        subNodes.where((n) => n.payload is ImagePayload).length,
        3,
        reason: 'the duplicate must append to the stored board',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('collage->photo detail->delete returns to the collage', (
    tester,
  ) async {
    final cover = seedBoard();
    final fx = await pumpCanvas(tester, seed: cover);
    await tapCoverBody(tester, fx, cover);
    await tester.tap(find.text('Browse all'));
    await tester.pumpAndSettle();
    expect(find.byType(MoodboardCollage), findsOneWidget);
    await tester.longPress(
      find
          .descendant(
            of: find.byType(MoodboardCollage),
            matching: find.byWidgetPredicate((w) => w is MoodboardThumbnail),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('RESOLUTION'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove'));
    await tester.pumpAndSettle();
    // BoardImage.remove() asks for confirmation first; confirm the dialog.
    await tester.tap(
      find
          .ancestor(
            of: find.text('Remove'),
            matching: find.byType(FilledButton),
          )
          .last,
    );
    await tester.pumpAndSettle();
    expect(find.byType(MoodboardCollage), findsOneWidget);
    final stored = fx.container
        .read(documentNodesProvider)
        .singleWhere((n) => n.id == cover.id);
    final subNodes = (stored.payload as NestedBoardPayload).subNodes;
    expect(
      subNodes.where((n) => n.id == 'photo-1'),
      isEmpty,
      reason: 'the deleted photo must be gone from the stored board',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tray long press on nested-board item opens the child stack; Esc returns',
    (tester) async {
      final child = CanvasNode(
        id: 'child-cover',
        type: NodeType.nestedBoard,
        x: 0,
        y: 300,
        width: 240,
        height: 180,
        payload: NestedBoardPayload(
          isMoodboard: true,
          boardName: 'Child Board',
          subNodes: const [],
        ),
      );
      final cover = seedBoard().copyWith(
        payload: NestedBoardPayload(
          isMoodboard: true,
          boardName: 'Client 001',
          subNodes: [
            ...(seedBoard().payload as NestedBoardPayload).subNodes,
            child,
          ],
        ),
      );
      final fx = await pumpCanvas(tester, seed: cover);
      await tapCoverBody(tester, fx, cover);
      expect(find.byType(MoodboardTray), findsOneWidget);
      // Long press keeps access to the child collection.
      await tester.longPress(
        find
            .ancestor(
              of: find.byWidgetPredicate(
                (w) => w is MoodboardThumbnail && w.node.id == 'child-cover',
              ),
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pumpAndSettle();
      // Child stack opened: the child board's (empty) tray is visible.
      expect(find.text('CHILD BOARD'), findsWidgets);
      expect(find.byType(MoodboardTray), findsWidgets);
      expect(tester.takeException(), isNull);
      // Esc pops the child stack back to the parent tray.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('CLIENT 001'), findsOneWidget);
      expect(find.byType(MoodboardTray), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('duplicate subNode ids open tray and collage without exception', (
    tester,
  ) async {
    final first = duplicateProneChild();
    final second = duplicateProneChild();
    final cover = seedBoard().copyWith(
      payload: NestedBoardPayload(
        isMoodboard: true,
        boardName: 'Client 001',
        subNodes: [first, second],
      ),
    );
    final fx = await pumpCanvas(tester, seed: cover);
    await tapCoverBody(tester, fx, cover);
    expect(find.byType(MoodboardTray), findsOneWidget);
    // First occurrence wins: only one thumb for the duplicated id.
    expect(
      find.byWidgetPredicate((w) => w is MoodboardThumbnail),
      findsNWidgets(1),
    );
    await tester.tap(find.text('Browse all'));
    await tester.pumpAndSettle();
    expect(find.byType(MoodboardCollage), findsOneWidget);
    // The covered tray stays mounted underneath (no Hero endpoints),
    // so scope the count to the active collage level.
    expect(
      find.descendant(
        of: find.byType(MoodboardCollage),
        matching: find.byWidgetPredicate((w) => w is MoodboardThumbnail),
      ),
      findsNWidgets(1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('double-tap cover body opens explorer, tray not found', (
    tester,
  ) async {
    final cover = seedBoard();
    final fx = await pumpCanvas(tester, seed: cover);
    await doubleTapCoverBody(tester, fx, cover);
    expect(find.byType(MoodboardExplorer), findsOneWidget);
    expect(find.byType(MoodboardTray), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('browse all pushes collage placeholder and back returns', (
    tester,
  ) async {
    final cover = seedBoard();
    final fx = await pumpCanvas(tester, seed: cover);
    await tapFooterBrowse(tester, fx, cover);
    expect(find.byType(MoodboardTray), findsOneWidget);
    await tester.tap(find.text('Browse all'));
    await tester.pumpAndSettle();
    // Placeholder collage body.
    expect(find.text('Client 001'), findsWidgets);
    // Esc -> back to tray.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(MoodboardTray), findsOneWidget);
  });

  testWidgets('showMoodboardPresentation missing root -> Item unavailable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: testApp(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showMoodboardPresentation(
                context,
                container: container,
                boardId: 'missing',
                cache: CanvasImageCache.scoped(),
                canEdit: (_) => false,
                update: (_, _) => false,
                onEditBoard: (_) {},
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Item unavailable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tray uses blur scrim and slides up (instant under disableAnimations)',
    (tester) async {
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
      final scroller = ScrollController();
      addTearDown(scroller.dispose);
      final payload = NestedBoardPayload(
        boardName: 'Client 001',
        isMoodboard: true,
        subNodes: [
          CanvasNode(
            id: 't1',
            type: NodeType.text,
            x: 0,
            y: 0,
            width: 160,
            height: 100,
            payload: TextPayload(text: 'Note 1'),
          ),
        ],
      );
      await tester.pumpWidget(
        testApp(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MoodboardTray(
              board: payload,
              items: payload.subNodes,
              cache: cache,
              scrollController: scroller,
              onItemTap: (_) {},
              onBrowseAll: () {},
              onClose: () {},
              onAddContent: () {},
              canAddContent: false,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(BackdropFilter), findsOneWidget);
      final slide = tester.widget<SlideTransition>(
        find.descendant(
          of: find.byType(MoodboardTray),
          matching: find.byType(SlideTransition),
        ),
      );
      expect(slide.position.value, Offset.zero);
      expect(tester.takeException(), isNull);
    },
  );
}
