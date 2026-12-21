import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/tool_registry.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_card.dart';
import 'package:varian/features/canvas/presentation/widgets/binder/binder_scrap_catalog.dart';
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

    Widget wrap(CanvasNode node, ProviderContainer container) {
      return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.transparent,
            body: Center(
              child: SizedBox(
                width: 620,
                height: 450,
                child: Consumer(
                  builder: (context, ref, _) {
                    final nodes = ref.watch(documentNodesProvider);
                    final live = nodes.firstWhere(
                      (n) => n.id == node.id,
                      orElse: () => node,
                    );
                    return BinderNode(node: live, editable: true, active: true);
                  },
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets(
      'floats directly on canvas with no white frame and requires drag to open',
      (tester) async {
        final node = makeNode(currentSpread: -1);
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(documentNodesProvider.notifier).addNode(node);

        await tester.pumpWidget(wrap(node, container));
        await tester.pumpAndSettle();

        expect(find.text('my journal book'), findsOneWidget);
        expect(find.text('drag the cover to open'), findsOneWidget);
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

        await tester.tap(find.text('stick'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'drag a scrap onto the page, drag empty space to move the view',
          ),
          findsOneWidget,
        );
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

        // Rename title inline without opening any dialog
        await tester.tap(find.text('my journal book'));
        await tester.pump(const Duration(milliseconds: 60));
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
