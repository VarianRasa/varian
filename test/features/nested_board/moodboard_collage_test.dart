import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_collage.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_explorer.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_presentation.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_tray.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

import '../../test_app.dart';

CanvasNode photo(
  String id,
  double x,
  double y,
  double w,
  double h, {
  int zIndex = 0,
}) => CanvasNode(
  id: id,
  type: NodeType.image,
  x: x,
  y: y,
  width: w,
  height: h,
  zIndex: zIndex,
  payload: ImagePayload(localPath: 'source:$id', caption: id),
);

CanvasNode document(
  String id,
  double x,
  double y,
  double w,
  double h, {
  int zIndex = 0,
}) => CanvasNode(
  id: id,
  type: NodeType.document,
  x: x,
  y: y,
  width: w,
  height: h,
  zIndex: zIndex,
  payload: DocumentPayload(
    title: id,
    blocks: const [
      RichTextBlock(
        type: RichTextBlockType.paragraph,
        spans: [RichTextSpan(text: 'Body')],
      ),
    ],
  ),
);

void main() {
  group('computeCollageLayout (wide)', () {
    test('photos stay left of 60%, paper right; paint order by zIndex', () {
      const viewport = Size(1080, 720);
      final items = [
        photo('photo-a', 0, 0, 400, 300),
        // photo-b paints above photo-a despite being later in source.
        photo('photo-b', 100, 350, 300, 200, zIndex: 1),
        document('doc-1', 600, 0, 300, 400),
      ];
      final layout = computeCollageLayout(
        items: items,
        viewport: viewport,
        narrow: false,
      );
      final split = viewport.width * 0.6;
      for (final id in ['photo-a', 'photo-b']) {
        final rect = layout.rects[id]!;
        expect(
          rect.right,
          lessThanOrEqualTo(split + 0.001),
          reason: '$id must stay in the photos-left region',
        );
      }
      expect(layout.rects['doc-1']!.left, greaterThanOrEqualTo(split - 0.001));
      // zIndex asc, then source index asc.
      expect(layout.paintOrder, ['photo-a', 'doc-1', 'photo-b']);
    });

    test('rotation leaves the layout rect axis-aligned (source face)', () {
      final rotated = photo('rot', 0, 0, 200, 100).copyWith(rotation: 0.5);
      final layout = computeCollageLayout(
        items: [rotated],
        viewport: const Size(1080, 720),
        narrow: false,
      );
      final rect = layout.rects['rot']!;
      // Uniform contains-scale preserves aspect: 2:1 stays 2:1.
      expect(rect.width / rect.height, closeTo(2, 0.001));
      // The rect is the axis-aligned layout face; the widget rotates it.
      expect(rotated.rotation, 0.5, reason: 'source node must be untouched');
    });
  });

  group('computeCollageLayout (narrow)', () {
    test('single column: x=16, width 318, y strictly increasing', () {
      final items = [
        photo('n1', 0, 0, 400, 300),
        photo('n2', 0, 0, 200, 200),
        // Aspect ratio clamps to min 96 height.
        photo('n3', 0, 0, 4000, 10),
        document('n4', 0, 0, 300, 400),
      ];
      final layout = computeCollageLayout(
        items: items,
        viewport: const Size(350, 740),
        narrow: true,
      );
      var previousBottom = -1.0;
      for (final item in items) {
        final rect = layout.rects[item.id]!;
        expect(rect.left, 16);
        expect(rect.width, 318); // 350 - 32
        expect(
          rect.top,
          greaterThan(previousBottom),
          reason: 'y must stack strictly in source order',
        );
        previousBottom = rect.bottom;
      }
      // Height = width * (h/w) clamped to [96, 0.6*viewport.height].
      expect(layout.rects['n1']!.height, closeTo(318 * 0.75, 0.001));
      expect(layout.rects['n3']!.height, closeTo(96, 0.001));
      expect(layout.paintOrder, ['n1', 'n2', 'n3', 'n4']);
    });
  });

  group('computeCollageLayout (degenerate)', () {
    test('identical bounds -> identical rects, paint order = source order', () {
      final items = [
        photo('s1', 50, 50, 200, 150),
        photo('s2', 50, 50, 200, 150),
        document('s3', 50, 50, 200, 150),
      ];
      final layout = computeCollageLayout(
        items: items,
        viewport: const Size(1080, 720),
        narrow: false,
      );
      // Same bounds normalize onto the same region rect.
      expect(layout.rects['s1'], layout.rects['s2']);
      expect(layout.paintOrder, ['s1', 's2', 's3']);
    });

    test('empty items -> empty layout', () {
      final layout = computeCollageLayout(
        items: const [],
        viewport: const Size(1080, 720),
        narrow: false,
      );
      expect(layout.rects, isEmpty);
      expect(layout.paintOrder, isEmpty);
    });

    test('non-finite / non-positive bounds are dropped, never thrown', () {
      final infinite = photo('inf', 0, 0, double.infinity, 100);
      final zero = photo('zero', 0, 0, 0, 100);
      final negative = document('neg', 0, 0, -50, 100);
      final nan = photo('nan', 0, 0, double.nan, 100);
      final good = photo('good', 0, 0, 400, 300);
      for (final narrow in [true, false]) {
        final layout = computeCollageLayout(
          items: [infinite, zero, negative, nan, good],
          viewport: const Size(1080, 720),
          narrow: narrow,
        );
        expect(layout.rects.keys, ['good'], reason: 'narrow=$narrow');
        final rect = layout.rects['good']!;
        expect(
          rect.left.isFinite &&
              rect.top.isFinite &&
              rect.width.isFinite &&
              rect.height.isFinite,
          isTrue,
        );
        expect(layout.paintOrder, ['good']);
      }
    });

    test('finite-overflow item in wide layout is pruned from paintOrder', () {
      final overflow = photo('overflow', 1e308, 1e308, 1e308, 1e308);
      final good = photo('good', 0, 0, 400, 300);
      final layout = computeCollageLayout(
        items: [overflow, good],
        viewport: const Size(1080, 720),
        narrow: false,
      );
      for (final id in layout.paintOrder) {
        expect(
          layout.rects.containsKey(id),
          isTrue,
          reason: 'paintOrder id $id must have a placed rect',
        );
      }
      for (final rect in layout.rects.values) {
        expect(
          rect.left.isFinite &&
              rect.top.isFinite &&
              rect.width.isFinite &&
              rect.height.isFinite,
          isTrue,
        );
      }
    });

    test('all-invalid items -> empty layout, no throw', () {
      final items = [
        photo('inf', 0, 0, double.infinity, 100),
        photo('zero', 0, 0, 0, 0),
        document('neg', 5, 5, -10, -10),
      ];
      for (final narrow in [true, false]) {
        final layout = computeCollageLayout(
          items: items,
          viewport: const Size(1080, 720),
          narrow: narrow,
        );
        expect(layout.rects, isEmpty, reason: 'narrow=$narrow');
        expect(layout.paintOrder, isEmpty, reason: 'narrow=$narrow');
      }
    });
  });

  Future<void> pumpCollage(
    WidgetTester tester, {
    required CanvasNode boardNode,
    required List<CanvasNode> items,
    required ValueChanged<CanvasNode> onItemTap,
  }) async {
    tester.view.physicalSize = const Size(1080, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cache = CanvasImageCache.scoped();
    addTearDown(cache.dispose);
    await tester.pumpWidget(
      testApp(
        MoodboardCollage(
          boardNode: boardNode,
          items: items,
          cache: cache,
          onItemTap: onItemTap,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  CanvasNode collageBoard({int? createdAtMillis}) => CanvasNode(
    id: 'cover',
    type: NodeType.nestedBoard,
    x: 0,
    y: 0,
    width: 240,
    height: 180,
    createdAtMillis: createdAtMillis,
    payload: NestedBoardPayload(
      isMoodboard: true,
      boardName: 'Client 001',
      subNodes: const [],
    ),
  );

  group('MoodboardCollage widget', () {
    testWidgets('footer shows uppercased name and CREATED ON; tap routes', (
      tester,
    ) async {
      final tapped = <CanvasNode>[];
      final created = DateTime(2026, 8, 17).millisecondsSinceEpoch;
      await pumpCollage(
        tester,
        boardNode: collageBoard(createdAtMillis: created),
        items: [
          photo('photo-1', 0, 0, 400, 300),
          document('doc-1', 600, 0, 300, 400),
        ],
        onItemTap: tapped.add,
      );
      expect(find.byType(MoodboardCollage), findsOneWidget);
      expect(find.text('CLIENT 001'), findsOneWidget);
      expect(find.text('CREATED ON AUGUST 17'), findsOneWidget);
      // Tap the document item (labeled card) -> shell routing callback.
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is MoodboardThumbnail && w.node.id == 'doc-1',
        ),
      );
      await tester.pumpAndSettle();
      expect(tapped.map((n) => n.id), ['doc-1']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('duplicate subNode ids deduped by moodboardVisibleItems', (
      tester,
    ) async {
      final first = photo('dup', 0, 0, 400, 300);
      final second = photo('dup', 500, 0, 400, 300);
      final payload = NestedBoardPayload(
        isMoodboard: true,
        boardName: 'Client 001',
        subNodes: [first, second],
      );
      final visible = moodboardVisibleItems(payload);
      expect(visible, hasLength(1));
      expect(visible.single, same(first), reason: 'first occurrence wins');
      expect(tester.takeException(), isNull);
    });

    testWidgets('finite-overflow item pumps without throwing', (tester) async {
      final overflow = photo('overflow', 1e308, 1e308, 1e308, 1e308);
      final good = photo('photo-1', 0, 0, 400, 300);
      await pumpCollage(
        tester,
        boardNode: collageBoard(),
        items: [overflow, good],
        onItemTap: (_) {},
      );
      expect(find.byType(MoodboardCollage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('footer omits CREATED ON when createdAtMillis is null', (
      tester,
    ) async {
      await pumpCollage(
        tester,
        boardNode: collageBoard(),
        items: [photo('photo-1', 0, 0, 400, 300)],
        onItemTap: (_) {},
      );
      expect(find.text('CLIENT 001'), findsOneWidget);
      expect(find.textContaining('CREATED ON'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('presentation shell integration', () {
    Future<ProviderContainer> pumpShell(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(documentNodesProvider.notifier)
          .addNode(
            collageBoard(
              createdAtMillis: DateTime(2026, 8, 17).millisecondsSinceEpoch,
            ).copyWith(
              payload: NestedBoardPayload(
                isMoodboard: true,
                boardName: 'Client 001',
                subNodes: [
                  photo('photo-1', 0, 0, 400, 300),
                  document('doc-1', 600, 0, 300, 400),
                ],
              ),
            ),
          );
      return container;
    }

    testWidgets('collage opens from tray; tap photo opens detail; back tiers', (
      tester,
    ) async {
      final container = await pumpShell(tester);
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            Builder(
              builder: (context) => TextButton(
                onPressed: () => showMoodboardPresentation(
                  context,
                  container: container,
                  boardId: 'cover',
                  cache: cache,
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
      await tester.tap(find.text('Browse all'));
      await tester.pumpAndSettle();
      // Collage level replaced the placeholder.
      expect(find.byType(MoodboardCollage), findsOneWidget);
      expect(find.text('CREATED ON AUGUST 17'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('tap collage photo -> photo detail; back returns to collage; '
        'browsing mutates nothing', (tester) async {
      final container = await pumpShell(tester);
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(const Color(0xffcf4939), BlendMode.src);
      final pic = recorder.endRecording();
      final img = pic.toImageSync(400, 300);
      pic.dispose();
      cache.cacheImage('source:photo-1', img);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            Builder(
              builder: (context) => TextButton(
                onPressed: () => showMoodboardPresentation(
                  context,
                  container: container,
                  boardId: 'cover',
                  cache: cache,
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
      final before = container
          .read(documentNodesProvider)
          .singleWhere((n) => n.id == 'cover')
          .toJson()
          .toString();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Browse all'));
      await tester.pumpAndSettle();
      expect(find.byType(MoodboardCollage), findsOneWidget);
      // Tap the photo piece (above the thumbnail: the collage InkWell).
      final photoTap = find
          .ancestor(
            of: find.byWidgetPredicate((w) => w is MoodboardThumbnail).first,
            matching: find.byType(InkWell),
          )
          .first;
      await tester.tap(photoTap);
      await tester.pumpAndSettle();
      // Image -> photo detail (RESOLUTION metadata row).
      expect(find.text('RESOLUTION'), findsWidgets);
      // Back -> collage again.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(MoodboardCollage), findsOneWidget);
      // Back -> tray; back again -> canvas.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(MoodboardTray), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(MoodboardCollage), findsNothing);
      final after = container
          .read(documentNodesProvider)
          .singleWhere((n) => n.id == 'cover')
          .toJson()
          .toString();
      expect(after, before, reason: 'browsing must not mutate subNodes');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'tap nested board item -> recursive presentation; back returns',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final child = CanvasNode(
          id: 'child-cover',
          type: NodeType.nestedBoard,
          x: 0,
          y: 520,
          width: 240,
          height: 180,
          payload: NestedBoardPayload(
            isMoodboard: true,
            boardName: 'Child Board',
            subNodes: [document('child-doc', 0, 0, 300, 400)],
          ),
        );
        container
            .read(documentNodesProvider.notifier)
            .addNode(
              collageBoard(
                createdAtMillis: DateTime.utc(
                  2026,
                  8,
                  17,
                ).millisecondsSinceEpoch,
              ).copyWith(
                payload: NestedBoardPayload(
                  isMoodboard: true,
                  boardName: 'Client 001',
                  subNodes: [photo('photo-1', 0, 0, 400, 300), child],
                ),
              ),
            );
        // The recursive lookup resolves the child inside the parent payload.
        final cache = CanvasImageCache.scoped();
        addTearDown(cache.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Builder(
                builder: (context) => TextButton(
                  onPressed: () => showMoodboardPresentation(
                    context,
                    container: container,
                    boardId: 'cover',
                    cache: cache,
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
        await tester.tap(find.text('Browse all'));
        await tester.pumpAndSettle();
        expect(find.byType(MoodboardCollage), findsOneWidget);
        // Tap the child board's collage piece (scoped under the collage so
        // the covered tray thumbnail with the same label is not hit).
        final collageThumb = find.descendant(
          of: find.byType(MoodboardCollage),
          matching: find.byWidgetPredicate((w) => w is MoodboardThumbnail),
        );
        await tester.tap(
          find
              .ancestor(of: collageThumb.last, matching: find.byType(InkWell))
              .first,
        );
        await tester.pumpAndSettle();
        // Recursive stack: the child board's tray appears.
        expect(find.text('CHILD BOARD'), findsOneWidget);
        expect(find.byType(MoodboardTray), findsWidgets);
        // Back pops the child stack, returning to the parent collage.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(MoodboardCollage), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
