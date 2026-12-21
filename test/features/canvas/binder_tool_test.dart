import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_turning_leaf.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_card.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_cover_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_scrap_catalog.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_scrap_painter.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

void main() {
  group('BinderPayload & catalog', () {
    test('round-trips JSON through NodePayload.fromJson', () {
      final spreads = buildDefaultBinderSpreads();
      final original = BinderPayload(
        title: 'my journal book',
        currentSpread: 2,
        mode: BinderMode.stick,
        spreads: spreads,
      );
      final json = original.toJson();
      final restored =
          NodePayload.fromJson(NodeType.binder, json) as BinderPayload;

      expect(restored.title, 'my journal book');
      expect(restored.currentSpread, 2);
      expect(restored.mode, BinderMode.stick);
      expect(restored.spreads.length, spreads.length);
      expect(restored.spreads[2].scraps.length, spreads[2].scraps.length);
      expect(restored.clone().title, original.title);
    });

    test('registers CanvasTool.binder inside Canvas Tools category', () {
      final descriptor = CanvasToolRegistry.all.firstWhere(
        (d) => d.tool == CanvasTool.binder,
      );
      expect(descriptor.categoryId, 'canvas');
      expect(descriptor.categoryTitle, 'Canvas Tools');
      expect(descriptor.showInCompactCatalog, isTrue);
      expect(descriptor.label, 'Binder');
    });

    test('exposes all 9 exact scrap tray categories with non-empty items', () {
      expect(BinderScrapCategory.values.map((c) => c.label).toList(), const [
        'all',
        'photos',
        'stamps',
        'tapes',
        'tickets & receipts',
        'labels & notes',
        'envelopes',
        'stickers',
        'fabric',
      ]);
      for (final category in BinderScrapCategory.values) {
        expect(
          BinderScrapCatalog.forCategory(category),
          isNotEmpty,
          reason: 'Category ${category.label} should provide scraps',
        );
      }
    });
  });

  group('BinderNode widget', () {
    CanvasNode makeNode({
      int currentSpread = -1,
      BinderMode mode = BinderMode.turn,
    }) {
      return CanvasNode(
        id: 'binder-1',
        type: NodeType.binder,
        x: 0,
        y: 0,
        width: 620,
        height: 450,
        payload: BinderPayload(
          title: 'my journal book',
          currentSpread: currentSpread,
          mode: mode,
          spreads: buildDefaultBinderSpreads(),
        ),
      );
    }

    Widget wrap(
      CanvasNode node,
      ProviderContainer container, {
      bool reduced = false,
      bool dark = false,
      bool editable = true,
      double width = 620,
      double height = 450,
    }) {
      return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          home: Scaffold(
            backgroundColor: Colors.transparent,
            body: Center(
              child: SizedBox(
                width: width,
                height: height,
                child: Consumer(
                  builder: (context, ref, _) {
                    final nodes = ref.watch(documentNodesProvider);
                    final live = nodes.firstWhere(
                      (n) => n.id == node.id,
                      orElse: () => node,
                    );
                    return MediaQuery(
                      data: MediaQuery.of(
                        context,
                      ).copyWith(disableAnimations: reduced),
                      child: BinderNode(
                        node: live,
                        editable: editable,
                        active: true,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
    }

    test('selection paints no rectangle, handles or dimensions', () async {
      final node = makeNode();
      Future<Uint8List> pixels(bool selected) async {
        final recorder = ui.PictureRecorder();
        CanvasPainter(
          nodes: [node],
          viewport: const Viewport(x: 40, y: 40, zoom: 1),
          selectedNodeIds: selected ? {node.id} : {},
          showObjectDimensions: true,
          showRotationHandle: true,
        ).paint(Canvas(recorder), const Size(720, 550));
        final picture = recorder.endRecording();
        final image = await picture.toImage(720, 550);
        final bytes = await image.toByteData();
        image.dispose();
        picture.dispose();
        return bytes!.buffer.asUint8List();
      }

      expect(listEquals(await pixels(true), await pixels(false)), isTrue);
    });

    testWidgets('turns forward and back repeatedly, including both limits', (
      tester,
    ) async {
      final node = makeNode();
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).addNode(node);
      await tester.pumpWidget(wrap(node, container));
      final book = find.byType(BinderNode);
      final last = buildDefaultBinderSpreads().length - 1;
      for (final forward in [true, false]) {
        for (var i = 0; i <= last + 1; i++) {
          final dx = forward ? -160.0 : 160.0;
          await tester.dragFrom(
            tester.getCenter(book) - Offset(dx / 2, 0),
            Offset(dx, 0),
          );
          await tester.pumpAndSettle();
          final saved =
              container.read(documentNodesProvider).first.payload
                  as BinderPayload;
          expect(
            saved.currentSpread,
            (forward ? i : last - i - 1).clamp(-1, last),
          );
          expect(find.byType(BinderTurningLeaf), findsNothing);
          expect(find.text('stick'), findsNothing);
        }
      }
    });

    testWidgets('cover stays inside a compact canvas node near mid-turn', (
      tester,
    ) async {
      final node = makeNode();
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).addNode(node);
      await tester.pumpWidget(wrap(node, container, width: 480, height: 340));
      final bounds = tester.getRect(find.byType(BinderNode));
      final drag = await tester.startGesture(
        bounds.center + const Offset(75, 0),
      );
      await drag.moveBy(const Offset(-126, 0));
      await tester.pump();
      final cover = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is BinderPlushCoverPainter,
      );
      expect(tester.getTopRight(cover).dy, greaterThan(bounds.top));
      expect(tester.getBottomRight(cover).dy, lessThan(bounds.bottom));
      await drag.cancel();
      await tester.pumpAndSettle();
      expect(
        (container.read(documentNodesProvider).first.payload as BinderPayload)
            .isClosed,
        isTrue,
      );
      expect(find.text('stick'), findsNothing);
    });

    testWidgets(
      'reversal, cancel and fast second drag preserve the correct sheet',
      (tester) async {
        final node = makeNode(currentSpread: 1);
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).addNode(node);
        await tester.pumpWidget(wrap(node, container));
        final start =
            tester.getCenter(find.byType(BinderNode)) + const Offset(140, 0);
        int saved() =>
            (container.read(documentNodesProvider).first.payload
                    as BinderPayload)
                .currentSpread;
        final g = await tester.startGesture(start);
        await g.moveBy(const Offset(-175, 0));
        await tester.pump();
        final leaf = tester.widget<BinderTurningLeaf>(
          find.byType(BinderTurningLeaf),
        );
        expect(leaf.front.id, 'spread-0');
        expect(leaf.back.id, 'spread-1');
        expect(leaf.progress, greaterThan(0.4));
        await g.moveBy(const Offset(130, 0));
        await tester.pump();
        expect(
          tester
              .widget<BinderTurningLeaf>(find.byType(BinderTurningLeaf))
              .progress,
          lessThan(leaf.progress),
        );
        await g.moveBy(const Offset(-130, 0));
        await g.cancel();
        await tester.pumpAndSettle();
        expect(saved(), 1);
        await tester.dragFrom(start, const Offset(-155, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        await tester.dragFrom(start, const Offset(-150, 0));
        await tester.pumpAndSettle();
        expect(saved(), 3);
      },
    );

    testWidgets('reduced motion, keyboard and compact dark editing', (
      tester,
    ) async {
      final node = makeNode(currentSpread: 0);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).addNode(node);
      await tester.pumpWidget(
        wrap(
          node,
          container,
          reduced: true,
          dark: true,
          width: 360,
          height: 340,
        ),
      );
      final drag = await tester.startGesture(
        tester.getCenter(find.byType(BinderNode)),
      );
      await drag.moveBy(const Offset(-100, 0));
      await tester.pump();
      expect(find.byType(BinderTurningLeaf), findsNothing);
      await drag.up();
      await tester.pump();
      expect(
        (container.read(documentNodesProvider).first.payload as BinderPayload)
            .currentSpread,
        1,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(
        (container.read(documentNodesProvider).first.payload as BinderPayload)
            .currentSpread,
        0,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.pumpAndSettle();
      await tester.tap(find.text('stick'));
      await tester.pumpAndSettle();
      expect(find.text('+ note'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('stick'), findsNothing);
    });

    testWidgets(
      'edit tools place, move and reorder scraps, then return to reading',
      (tester) async {
        final node = makeNode(currentSpread: 2);
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).addNode(node);
        await tester.pumpWidget(wrap(node, container, dark: true));
        final book = find.byType(BinderNode);
        BinderPayload saved() =>
            container.read(documentNodesProvider).first.payload
                as BinderPayload;
        List<BinderScrap> scraps() => saved().spreads.last.scraps;
        Future<void> press(String name) async {
          await tester.ensureVisible(find.text(name));
          await tester.pumpAndSettle();
          await tester.tap(find.text(name));
          await tester.pumpAndSettle();
        }

        await tester.longPress(book);
        await tester.pumpAndSettle();
        await press('orbit');
        expect(saved().mode, BinderMode.orbit);
        await tester.drag(book, const Offset(40, 60));
        await press('+');
        await press('−');
        await press('front');
        await press('stick');
        await press('+ page');
        expect(saved().currentSpread, buildDefaultBinderSpreads().length);
        for (final category in BinderScrapCategory.values) {
          await press(category.label);
          if (category == BinderScrapCategory.photos) {
            expect(find.text('photo'), findsOneWidget);
          }
        }
        await press('tickets & receipts');
        Finder painted(String id) => find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter is BinderScrapPainter &&
              (w.painter! as BinderScrapPainter).scrap.id == id,
        );
        await tester.tap(painted('tray-pink_ticket'));
        await tester.pumpAndSettle();
        final first = scraps().single.id;
        await tester.tap(painted('tray-fare_ticket'));
        await tester.pumpAndSettle();
        await press('backward');
        expect(scraps().first.zIndex, 1);
        await press('forward');
        expect(scraps().first.zIndex, 0);
        await press('remove');
        expect(scraps().single.id, first);
        await tester.drag(painted(first), const Offset(-125, 0));
        await tester.pumpAndSettle();
        expect(scraps().single.side, BinderPageSide.left);
        await press('larger');
        expect(scraps().single.scale, greaterThan(1));
        await press('smaller');
        await press('rotate ↻');
        expect(scraps().single.rotation, greaterThan(0));
        await press('↺ rotate');
        await press('edit');
        await tester.enterText(find.byType(TextField), 'Admit one');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(scraps().single.text, 'Admit one');
        await press('done');
        expect(find.text('orbit'), findsNothing);
        await tester.drag(book, const Offset(170, 0));
        await tester.pumpAndSettle();
        expect(saved().currentSpread, buildDefaultBinderSpreads().length - 1);
        await tester.longPress(book);
        await tester.pumpAndSettle();
        await press('turn');
        expect(find.text('orbit'), findsNothing);
      },
    );

    testWidgets('locked book can be read locally without saving or editing', (
      tester,
    ) async {
      final node = makeNode();
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).addNode(node);
      await tester.pumpWidget(wrap(node, container, editable: false));
      final book = find.byType(BinderNode);
      await tester.drag(book, const Offset(-160, 0));
      await tester.pumpAndSettle();
      await tester.longPress(book);
      await tester.pumpAndSettle();
      expect(find.text('stick'), findsNothing);
      expect(find.bySemanticsLabel('my journal book'), findsOneWidget);
      expect(
        (container.read(documentNodesProvider).first.payload as BinderPayload)
            .currentSpread,
        -1,
      );
    });

    testWidgets(
      'floats directly on canvas with no white frame and requires drag to open',
      (tester) async {
        final node = makeNode(currentSpread: -1);
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).addNode(node);

        await tester.pumpWidget(wrap(node, container));
        await tester.pumpAndSettle();

        expect(find.text('my journal book'), findsNothing);
        expect(find.text('drag the cover to open'), findsNothing);
        expect(find.text('stick'), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);

        // Verify no white boxed outer card wraps BinderNode
        final whiteContainers = tester.widgetList<Container>(
          find.descendant(
            of: find.byType(BinderNode),
            matching: find.byType(Container),
          ),
        );
        for (final c in whiteContainers) {
          final dec = c.decoration;
          if (dec is BoxDecoration) {
            expect(dec.color, isNot(Colors.white));
          }
        }

        // Plain click/tap must NOT open the closed cover
        final center = tester.getCenter(find.byType(BinderNode));
        await tester.tapAt(center);
        await tester.pumpAndSettle();
        final afterTap =
            container.read(documentNodesProvider).first.payload
                as BinderPayload;
        expect(afterTap.currentSpread, -1);

        // Holding left mouse button and dragging left DOES open the cover
        final gesture = await tester.startGesture(
          center + const Offset(60, 0),
          kind: PointerDeviceKind.mouse,
          buttons: kPrimaryMouseButton,
        );
        await gesture.moveBy(const Offset(-140, 0));
        await tester.pump(const Duration(milliseconds: 16));
        await gesture.up();
        await tester.pumpAndSettle();

        final afterDrag =
            container.read(documentNodesProvider).first.payload
                as BinderPayload;
        expect(afterDrag.currentSpread, 0);
      },
    );

    testWidgets(
      'switches to stick mode from closed, supports + note inline edit and cascade close',
      (tester) async {
        final node = makeNode(currentSpread: -1, mode: BinderMode.turn);
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).addNode(node);

        await tester.pumpWidget(wrap(node, container));
        await tester.pumpAndSettle();

        await tester.longPress(find.byType(BinderNode));
        await tester.pumpAndSettle();
        await tester.tap(find.text('stick'));
        await tester.pumpAndSettle();

        expect(find.text('tickets & receipts'), findsOneWidget);
        expect(find.text('labels & notes'), findsOneWidget);
        expect(find.text('fabric'), findsOneWidget);
        expect(find.text('+ note'), findsOneWidget);
        expect(find.text('+ page'), findsOneWidget);

        // Add inline note directly onto the page with no dialog
        await tester.tap(find.text('+ note'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(TextField), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'catatan halaman');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        final withNote =
            container.read(documentNodesProvider).first.payload
                as BinderPayload;
        expect(
          withNote.spreads[withNote.currentSpread].scraps.any(
            (s) => s.text == 'catatan halaman',
          ),
          isTrue,
        );

        // Clear the scrap selection and rename the journal in edit mode.
        await tester.tapAt(
          tester.getCenter(find.byType(BinderNode)) + const Offset(-60, -50),
        );
        await tester.pump(kDoubleTapTimeout);
        await tester.pumpAndSettle();
        await tester.tap(find.text('my journal book'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'studio scrapbook');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        expect(find.text('studio scrapbook'), findsOneWidget);

        // Cascade close returns to closed cover (-1)
        await tester.tap(find.text('close'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 520));
        await tester.pump(const Duration(milliseconds: 560));
        await tester.pumpAndSettle();

        final closed =
            container.read(documentNodesProvider).first.payload
                as BinderPayload;
        expect(closed.currentSpread, -1);
      },
    );
  });
}
