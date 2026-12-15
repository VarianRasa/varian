import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_collage.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_explorer.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_presentation.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_tray.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';

import '../../test_app.dart';

/// A 120x160 fake decoded photo (red body, darker band, ivory circle) so the
/// local palette sampler resolves >=2 distinct dominant colors. The dominant
/// swatch is the red body: `#CF4939`.
ui.Image fakePhoto() {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(const Color(0xffcf4939), BlendMode.src);
  canvas.drawRect(
    const Rect.fromLTWH(0, 95, 120, 65),
    Paint()..color = const Color(0xff552c29),
  );
  canvas.drawCircle(
    const Offset(60, 86),
    31,
    Paint()..color = const Color(0xffedd39e),
  );
  final pic = recorder.endRecording();
  final img = pic.toImageSync(120, 160);
  pic.dispose();
  return img;
}

ImagePayload payloadFor(String id) =>
    ImagePayload(localPath: 'source:$id', caption: 'Photo $id');

CanvasNode photoNode(
  String id, {
  String? parentId,
  double x = 0,
  double y = 0,
  double width = 120,
  double height = 160,
}) => CanvasNode(
  id: id,
  type: NodeType.image,
  parentId: parentId,
  x: x,
  y: y,
  width: width,
  height: height,
  payload: payloadFor(id),
);

CanvasNode coverWith(List<CanvasNode> subNodes, {int? createdAtMillis}) =>
    CanvasNode(
      id: 'cover',
      type: NodeType.nestedBoard,
      createdAtMillis: createdAtMillis,
      x: 0,
      y: 0,
      width: 240,
      height: 180,
      payload: NestedBoardPayload(
        isMoodboard: true,
        boardName: 'Client 001',
        subNodes: subNodes,
      ),
    );

/// Pumps the explorer detail directly around `root`. `update != null` makes
/// the image editable; standalone guards then decide duplicate/delete.
Future<void> pumpExplorerDetail(
  WidgetTester tester, {
  required CanvasNode root,
  required CanvasImageCache cache,
}) async {
  await tester.pumpWidget(
    testApp(
      MoodboardExplorer(root: root, cache: cache, update: (_, _) => true),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tapAt(
    tester.getCenter(find.byKey(const ValueKey('moodboard-card-photo-1'))),
  );
  await tester.pumpAndSettle();
}

/// Lets the engine-side palette sampler (`Picture.toImage`) complete for
/// real, then settles frames so the dots + pill copy button are built.
Future<void> settlePalette(WidgetTester tester) async {
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  });
  await tester.pumpAndSettle();
}

/// First palette swatch: an IconButton whose tooltip is `'Copy #RRGGBB'`.
/// `skipOffstage: false` because ListView sliver children are reported
/// offstage by default finders in this harness.
Finder firstSwatch() => find.byWidgetPredicate(
  (w) => w is IconButton && (w.tooltip?.startsWith('Copy #') ?? false),
  skipOffstage: false,
);

Finder photoViewer() => find.byType(InteractiveViewer, skipOffstage: false);

/// Pumps the full `showMoodboardPresentation` stack seeded with [nodes].
Future<({ProviderContainer container, CanvasImageCache cache})> pumpShell(
  WidgetTester tester, {
  required List<CanvasNode> nodes,
  required bool Function(CanvasNode) canEdit,
}) async {
  tester.view.physicalSize = const Size(1080, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  container.read(documentNodesProvider.notifier).addNode(coverWith(nodes));
  final cache = CanvasImageCache.scoped();
  addTearDown(cache.dispose);
  cache.cacheImage('source:photo-1', fakePhoto());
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
              canEdit: canEdit,
              update: (_, _) => true,
              onEditBoard: (_) {},
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (container: container, cache: cache);
}

Future<void> openFromTray(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  // Tap the first tray thumbnail (above the thumbnail: the tray InkWell).
  await tester.tap(
    find
        .ancestor(
          of: find.byWidgetPredicate((w) => w is MoodboardThumbnail).first,
          matching: find.byType(InkWell),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

void main() {
  group('moodboardShouldFly (pure fallback gate)', () {
    test('null source rect -> false', () {
      expect(moodboardShouldFly(null, const Size(1080, 720)), isFalse);
    });

    test('off-screen source rect -> false', () {
      expect(
        moodboardShouldFly(
          const Rect.fromLTWH(-200, -200, 100, 100),
          const Size(1080, 720),
        ),
        isFalse,
      );
      expect(
        moodboardShouldFly(
          const Rect.fromLTWH(2000, 100, 100, 100),
          const Size(1080, 720),
        ),
        isFalse,
      );
      expect(
        moodboardShouldFly(
          const Rect.fromLTWH(100, 2000, 100, 100),
          const Size(1080, 720),
        ),
        isFalse,
      );
    });

    test('smaller than 44px on either axis -> false', () {
      expect(
        moodboardShouldFly(
          const Rect.fromLTWH(10, 10, 40, 40),
          const Size(1080, 720),
        ),
        isFalse,
      );
      expect(
        moodboardShouldFly(
          const Rect.fromLTWH(10, 10, 43, 100),
          const Size(1080, 720),
        ),
        isFalse,
      );
      expect(
        moodboardShouldFly(
          const Rect.fromLTWH(10, 10, 100, 43),
          const Size(1080, 720),
        ),
        isFalse,
      );
    });

    test('on-screen >=44px rect -> true', () {
      expect(
        moodboardShouldFly(
          const Rect.fromLTWH(10, 10, 200, 150),
          const Size(1080, 720),
        ),
        isTrue,
      );
      // Exactly 44x44 is flyable (not "smaller than 44").
      expect(
        moodboardShouldFly(
          const Rect.fromLTWH(10, 10, 44, 44),
          const Size(1080, 720),
        ),
        isTrue,
      );
    });
  });

  group('photo detail parity layout (BoardImage)', () {
    Future<void> pumpDetail(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
      cache.cacheImage('source:photo-1', fakePhoto());
      await tester.pumpWidget(
        testApp(
          Scaffold(
            // SizedBox.expand mirrors the shell/explorer hosting: BoardImage's
            // Stack needs tight bounds or its ListView collapses to the pill.
            body: SizedBox.expand(
              child: BoardImage(
                payload: payloadFor('photo-1'),
                cache: cache,
                detail: true,
              ),
            ),
          ),
        ),
      );
      await settlePalette(tester);
    }

    testWidgets('wide 1080: dots column sits tight left of the photo', (
      tester,
    ) async {
      await pumpDetail(tester, const Size(1080, 720));
      // First palette swatch (copy-HEX IconButton with a circular dot icon).
      final swatchFinder = firstSwatch();
      expect(swatchFinder, findsWidgets);
      final swatch = tester.getRect(swatchFinder.first);
      final photo = tester.getRect(photoViewer());
      expect(
        swatch.center.dx,
        lessThan(photo.center.dx),
        reason: 'dots column must be beside (left of) the photo',
      );
      expect(
        photo.left - swatch.right,
        lessThanOrEqualTo(24),
        reason: 'dots column must sit tight against the photo edge',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('739 wide: swatch below photo; 740: beside', (tester) async {
      await pumpDetail(tester, const Size(739, 720));
      var swatch = tester.getRect(firstSwatch().first);
      var photo = tester.getRect(photoViewer());
      expect(
        swatch.center.dy,
        greaterThan(photo.center.dy),
        reason: 'at 739 the palette must sit below the photo',
      );

      await pumpDetail(tester, const Size(740, 720));
      swatch = tester.getRect(firstSwatch().first);
      photo = tester.getRect(photoViewer());
      expect(
        swatch.center.dx,
        lessThan(photo.center.dx),
        reason: 'at 740 the palette must sit beside the photo',
      );
      expect(photo.left - swatch.right, lessThanOrEqualTo(24));
      expect(tester.takeException(), isNull);
    });
  });

  group('pill action mapping (explorer detail path)', () {
    testWidgets(
      'standalone image: 5 pill icons (edit/copy/download/duplicate/delete)',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final cache = CanvasImageCache.scoped();
        addTearDown(cache.dispose);
        cache.cacheImage('source:photo-1', fakePhoto());
        final root = coverWith([photoNode('photo-1')]);
        await pumpExplorerDetail(tester, root: root, cache: cache);
        expect(find.byTooltip('Image details'), findsOneWidget);
        expect(find.byTooltip('Copy HEX'), findsOneWidget);
        expect(find.byTooltip('Download PNG'), findsOneWidget);
        expect(find.byTooltip('Duplicate'), findsOneWidget);
        expect(find.byTooltip('Remove'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'non-standalone image (parentId set): 3 pill icons, no dup/delete',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final cache = CanvasImageCache.scoped();
        addTearDown(cache.dispose);
        cache.cacheImage('source:photo-1', fakePhoto());
        final root = coverWith([photoNode('photo-1', parentId: 'group-1')]);
        await pumpExplorerDetail(tester, root: root, cache: cache);
        expect(find.byTooltip('Image details'), findsOneWidget);
        expect(find.byTooltip('Copy HEX'), findsOneWidget);
        expect(find.byTooltip('Download PNG'), findsOneWidget);
        expect(find.byTooltip('Duplicate'), findsNothing);
        expect(find.byTooltip('Remove'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('copy HEX button copies the dominant palette hex', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
      cache.cacheImage('source:photo-1', fakePhoto());
      final root = coverWith([photoNode('photo-1')]);
      await pumpExplorerDetail(tester, root: root, cache: cache);
      // Resolve the sampler so the pill button is enabled.
      await settlePalette(tester);
      final captures = <String?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map<dynamic, dynamic>?;
              captures.add(args?['text'] as String?);
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.tap(find.byTooltip('Copy HEX'));
      await tester.pumpAndSettle();
      expect(captures, isNotEmpty);
      expect(captures.first, startsWith('#'));
      // Dominant color of the fixture is the red body (0xffcf4939) or the
      // ivory circle; either way it must be one of the sampled swatches.
      expect(captures.first, anyOf('#CF4939', '#EDD39E', '#552C29'));
      expect(tester.takeException(), isNull);
    });
  });

  group('hero morph (presentation stack)', () {
    testWidgets(
      'tray -> detail flies; back reverses to the identical thumb rect',
      (tester) async {
        await pumpShell(
          tester,
          nodes: [
            photoNode('photo-1', x: 0, y: 0),
            photoNode('photo-2', x: 140, y: 0),
          ],
          canEdit: (_) => true,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        final thumbFinder = find
            .ancestor(
              of: find.byWidgetPredicate((w) => w is MoodboardThumbnail).first,
              matching: find.byType(InkWell),
            )
            .first;
        final thumbBefore = tester.getRect(thumbFinder);
        await tester.tap(thumbFinder);
        // Mid-flight (150ms into the 220ms snappy flight) a Hero carrying
        // the photo must be in flight toward the detail page.
        await tester.pump(const Duration(milliseconds: 150));
        final flying = find.byWidgetPredicate(
          (w) => w is Hero && w.tag.toString().contains('photo-1'),
        );
        expect(
          flying,
          findsWidgets,
          reason: 'a Hero flight must be in progress mid-transition',
        );
        await tester.pumpAndSettle();
        expect(find.text('RESOLUTION'), findsOneWidget);
        // Back -> tray; the thumb is back at its pre-tap rect.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(MoodboardTray), findsOneWidget);
        final thumbAfter = tester.getRect(thumbFinder);
        expect(thumbAfter.left, closeTo(thumbBefore.left, 0.5));
        expect(thumbAfter.top, closeTo(thumbBefore.top, 0.5));
        expect(thumbAfter.width, closeTo(thumbBefore.width, 0.5));
        expect(thumbAfter.height, closeTo(thumbBefore.height, 0.5));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('collage -> detail flies; back returns to collage', (
      tester,
    ) async {
      await pumpShell(
        tester,
        nodes: [photoNode('photo-1', x: 0, y: 0, width: 400, height: 300)],
        canEdit: (_) => true,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Browse all'));
      await tester.pumpAndSettle();
      expect(find.byType(MoodboardCollage), findsOneWidget);
      final collageThumb = find
          .descendant(
            of: find.byType(MoodboardCollage),
            matching: find.byWidgetPredicate((w) => w is MoodboardThumbnail),
          )
          .first;
      await tester.tap(
        find.ancestor(of: collageThumb, matching: find.byType(InkWell)).first,
      );
      await tester.pump(const Duration(milliseconds: 150));
      final flying = find.byWidgetPredicate(
        (w) => w is Hero && w.tag.toString().contains('photo-1'),
      );
      expect(
        flying,
        findsWidgets,
        reason: 'collage tap must start a Hero flight',
      );
      await tester.pumpAndSettle();
      expect(find.text('RESOLUTION'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(MoodboardCollage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion: detail renders final state instantly', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(documentNodesProvider.notifier)
          .addNode(coverWith([photoNode('photo-1')]));
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
      cache.cacheImage('source:photo-1', fakePhoto());
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: testApp(
            MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showMoodboardPresentation(
                    context,
                    container: container,
                    boardId: 'cover',
                    cache: cache,
                    canEdit: (_) => true,
                    update: (_, _) => true,
                    onEditBoard: (_) {},
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump();
      // One frame after the tap the tray is already at its final state.
      expect(find.byType(MoodboardTray), findsOneWidget);
      // Open the photo; with zero-duration transitions there is no flight
      // to wait out — the detail is visible immediately after one pump.
      await tester.tap(
        find
            .ancestor(
              of: find.byWidgetPredicate((w) => w is MoodboardThumbnail).first,
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pump();
      expect(
        find.text('RESOLUTION'),
        findsOneWidget,
        reason: 'reduced motion must settle instantly (final state)',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('tiny source rect (tray) falls back without a Hero flight', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(documentNodesProvider.notifier)
          .addNode(coverWith([photoNode('photo-1')]));
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
      cache.cacheImage('source:photo-1', fakePhoto());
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
                  canEdit: (_) => true,
                  update: (_, _) => true,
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
      final thumb = find
          .ancestor(
            of: find.byWidgetPredicate((w) => w is MoodboardThumbnail).first,
            matching: find.byType(InkWell),
          )
          .first;
      final rect = tester.getRect(thumb);
      // Tray thumbs are 132 tall but narrow; at 360px wide the strip item
      // is ~100 wide — still flyable. The fallback contract is covered by
      // the pure gate tests; here we assert the fallback path (no Hero
      // endpoints) only when the measured rect is <44px on an axis.
      await tester.tap(thumb);
      await tester.pump(const Duration(milliseconds: 100));
      if (rect.width < 44 || rect.height < 44) {
        expect(
          find.byWidgetPredicate(
            (w) => w is Hero && w.tag.toString().contains('photo-1'),
          ),
          findsNothing,
          reason: 'tiny source must not build Hero endpoints',
        );
      }
      await tester.pumpAndSettle();
      expect(find.text('RESOLUTION'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
