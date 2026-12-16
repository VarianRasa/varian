import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/moodboard_peek_state.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_explorer.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';

import '../../test_app.dart';

void main() {
  late ValueNotifier<CanvasNode?> hover;
  late CanvasImageCache cache;
  setUp(() {
    hover = ValueNotifier(null);
    cache = CanvasImageCache.scoped();
  });
  tearDown(() {
    hover.dispose();
    cache.dispose();
  });
  CanvasNode board(Rect bounds, {int count = 1, double rotation = 0}) =>
      CanvasNode(
        id: 'collection',
        type: NodeType.nestedBoard,
        x: bounds.left,
        y: bounds.top,
        rotation: rotation,
        width: bounds.width,
        height: bounds.height,
        payload: NestedBoardPayload(
          isMoodboard: true,
          boardName: 'My board',
          subNodes: [
            for (int i = 0; i < count; i++)
              CanvasNode(
                id: 'item-$i',
                type: NodeType.rectangle,
                x: 40,
                y: 72,
                width: 140,
                height: 70,
                payload: ShapePayload(),
              ),
          ],
        ),
      );
  Widget scene(CanvasNode n, {bool reduced = false, double zoom = 1}) =>
      testApp(
        MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Stack(
            fit: StackFit.expand,
            children: [
              MoodboardPeek(
                boards: [n],
                hover: hover,
                cache: cache,
                toScreen: (p) => p * zoom,
              ),
            ],
          ),
        ),
        data: AppTheme.lightTheme,
      );

  // Measure the painted sheet inside its animated transform.
  Finder card(int i) => find.descendant(
    of: find.byKey(ValueKey('item-$i')),
    matching: find.byType(Material),
  );
  testWidgets(
    'a shape emerges beside the original cover and retracts on exit',
    (tester) async {
      final n = board(const Rect.fromLTWH(122, 87, 155, 248));
      await tester.pumpWidget(scene(n));
      expect(card(0), findsNothing);
      hover.value = n;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      final moving = tester.getCenter(card(0));
      expect(find.text('My board'), findsNothing);
      expect(find.text('rectangle'), findsNothing);
      final clip = find
          .ancestor(of: card(0), matching: find.byType(ClipRect))
          .first;
      expect(tester.getRect(clip).left, n.bounds.right);
      await tester.pumpAndSettle();
      final end = tester.getRect(card(0));
      expect(end.left, greaterThan(n.bounds.right));
      expect(moving.dx, lessThan(end.center.dx));
      hover.value = null;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      final returning = tester.getCenter(card(0));
      expect(returning.dx, lessThan(end.center.dx));
      hover.value = n;
      await tester.pump();
      expect(tester.getCenter(card(0)), returning);
      await tester.pumpAndSettle();
      hover.value = null;
      await tester.pumpAndSettle();
      expect(card(0), findsNothing);
    },
  );

  testWidgets('near right edge, six cards fit on the left at canvas zoom', (
    tester,
  ) async {
    final n = board(const Rect.fromLTWH(320, 60, 70, 140), count: 7);
    await tester.pumpWidget(scene(n, reduced: true, zoom: 2));
    hover.value = n;
    await tester.pump();
    for (int i = 0; i < 6; i++) {
      final r = tester.getRect(card(i));
      expect(r.right, lessThan(640));
      expect(r.left, greaterThan(0));
      expect(r.top, greaterThan(0));
      expect(r.bottom, lessThan(600));
    }
    expect(card(6), findsNothing);
    await tester.tap(find.textContaining('1/2'));
    await tester.pumpAndSettle();
    expect(card(6), findsOneWidget);
    expect(card(0), findsNothing);
    hover.value = null;
    await tester.pump();
    expect(card(0), findsNothing);
  });

  testWidgets('wide board opens below and a full viewport never gets covered', (
    tester,
  ) async {
    final n = board(const Rect.fromLTWH(24, 30, 752, 165), count: 3);
    hover.value = n;
    await tester.pumpWidget(scene(n));
    await tester.pumpAndSettle();
    for (int i = 0; i < 3; i++) {
      expect(tester.getRect(card(i)).top, greaterThan(n.bounds.bottom));
    }
    await tester.pumpWidget(scene(board(const Rect.fromLTWH(0, 0, 800, 600))));
    await tester.pumpAndSettle();
    expect(card(0), findsNothing);
  });
  testWidgets('hover follows the open slots and gaps on every side', (
    tester,
  ) async {
    const viewport = Size(800, 600);
    for (final rect in const [
      Rect.fromLTWH(20, 70, 80, 100),
      Rect.fromLTWH(300, 70, 80, 100),
      Rect.fromLTWH(10, 10, 380, 90),
      Rect.fromLTWH(10, 195, 380, 90),
    ]) {
      final n = board(rect, count: 4);
      hover.value = n;
      await tester.pumpWidget(scene(n, reduced: true, zoom: 2));
      await tester.pumpAndSettle();
      final peek = tester.widget<MoodboardPeek>(find.byType(MoodboardPeek));
      final centers = List.generate(4, (i) => tester.getCenter(card(i)));
      for (final point in centers) {
        expect(peek.containsPreview(point, viewport), isTrue);
      }
      for (final point in centers.skip(1)) {
        final gap = Offset.lerp(centers.first, point, .5)!;
        expect(peek.containsPreview(gap, viewport), isTrue);
      }
      expect(peek.containsPreview(Offset.zero, viewport), isFalse);
    }
  });

  testWidgets('switching covers moves the origin and ignores hidden items', (
    tester,
  ) async {
    final first = board(const Rect.fromLTWH(40, 60, 155, 248));
    final payload = first.payload as NestedBoardPayload;
    final item = payload.subNodes.single;
    final second = first.copyWith(
      id: 'second',
      x: 600,
      payload: payload.copyWith(
        subNodes: [
          item.copyWith(id: 'item-1', visible: false),
          item.copyWith(id: 'item-2'),
        ],
      ),
    );
    await tester.pumpWidget(
      testApp(
        Stack(
          fit: StackFit.expand,
          children: [
            MoodboardPeek(
              boards: [first, second],
              hover: hover,
              cache: cache,
              toScreen: (point) => point,
            ),
          ],
        ),
      ),
    );
    hover.value = first;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 85));
    expect(card(0), findsOneWidget);
    hover.value = second;
    await tester.pumpAndSettle();
    expect(card(0), findsNothing);
    expect(card(1), findsNothing);
    expect(tester.getRect(card(2)).right, lessThan(second.bounds.left));
  });

  testWidgets('peekState tracks active board, pagination, and resets on exit', (
    tester,
  ) async {
    final peekState = ValueNotifier<MoodboardPeekState>(
      const MoodboardPeekState.idle(),
    );
    addTearDown(peekState.dispose);
    final n = board(const Rect.fromLTWH(40, 60, 155, 248), count: 7);
    await tester.pumpWidget(
      testApp(
        Stack(
          fit: StackFit.expand,
          children: [
            MoodboardPeek(
              boards: [n],
              hover: hover,
              peekState: peekState,
              cache: cache,
              toScreen: (p) => p,
            ),
          ],
        ),
        data: AppTheme.lightTheme,
      ),
    );

    expect(peekState.value.isIdle, isTrue);

    hover.value = n;
    await tester.pump();
    await tester.pumpAndSettle();

    expect(peekState.value.isPeekingBoard(n.id), isTrue);
    expect(peekState.value.progress, 1.0);
    expect(peekState.value.peekingItemIds, {
      'item-0',
      'item-1',
      'item-2',
      'item-3',
      'item-4',
      'item-5',
    });

    await tester.tap(find.textContaining('1/2'));
    await tester.pumpAndSettle();
    expect(peekState.value.peekingItemIds, {'item-6'});

    hover.value = null;
    await tester.pump();
    await tester.pumpAndSettle();
    expect(peekState.value.isIdle, isTrue);
  });
}
