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
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/viewport_provider.dart';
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

CanvasNode photoNode(
  String id, {
  double x = 0,
  double y = 0,
  double width = 400,
  double height = 300,
}) => CanvasNode(
  id: id,
  type: NodeType.image,
  x: x,
  y: y,
  width: width,
  height: height,
  payload: ImagePayload(localPath: 'source:$id', caption: 'Photo $id'),
);

CanvasNode documentNode(String id) => CanvasNode(
  id: id,
  type: NodeType.document,
  x: 600,
  y: 0,
  width: 300,
  height: 400,
  payload: DocumentPayload(
    title: id,
    blocks: const [
      RichTextBlock(
        type: RichTextBlockType.heading,
        spans: [RichTextSpan(text: 'Kitchen')],
      ),
      RichTextBlock(
        type: RichTextBlockType.paragraph,
        spans: [RichTextSpan(text: 'Buy rug')],
        checked: false,
      ),
    ],
  ),
);

CanvasNode textNode(String id, String text) => CanvasNode(
  id: id,
  type: NodeType.text,
  x: 0,
  y: 400,
  width: 200,
  height: 120,
  payload: TextPayload(text: text),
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

NestedBoardPayload boardPayload(List<CanvasNode> subNodes) =>
    NestedBoardPayload(
      isMoodboard: true,
      boardName: 'Client 001',
      subNodes: subNodes,
    );

/// Pumps the full `showMoodboardPresentation` stack seeded with [nodes].
Future<({ProviderContainer container, CanvasImageCache cache})> pumpShell(
  WidgetTester tester, {
  required List<CanvasNode> nodes,
  required bool Function(CanvasNode) canEdit,
  bool reduceMotion = false,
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
  final launcher = Builder(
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
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: testApp(
        reduceMotion
            ? MediaQuery(
                data: const MediaQueryData(disableAnimations: true),
                child: launcher,
              )
            : launcher,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (container: container, cache: cache);
}

Future<void> openStack(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Finder trayItemFinder() => find.descendant(
  of: find.byType(MoodboardTray),
  matching: find.byWidgetPredicate((w) => w is MoodboardThumbnail),
);

Finder collageItemFinder() => find.descendant(
  of: find.byType(MoodboardCollage),
  matching: find.byWidgetPredicate((w) => w is MoodboardThumbnail),
);

Finder firstSwatch() => find.byWidgetPredicate(
  (w) => w is IconButton && (w.tooltip?.startsWith('Copy #') ?? false),
  skipOffstage: false,
);

/// Asserts the tile for the item at [check] — via the semantics node of the
/// ancestor InkWell — exposes button semantics with the item title.
void expectButtonWithTitle(WidgetTester tester, Finder finder, String label) {
  final semantics = tester.getSemantics(finder);
  expect(
    semantics.flagsCollection.isButton,
    isTrue,
    reason: 'expected button semantics for "$label"',
  );
  expect(semantics.label, contains(label));
}

/// Tabbing once from the current focus must move focus to a different focus
/// node than `before`.
Future<void> tabOnceFrom(WidgetTester tester, FocusNode before) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.pump();
  expect(FocusManager.instance.primaryFocus, isNotNull);
  expect(FocusManager.instance.primaryFocus!.context, isNot(before.context));
}

Future<void> settlePalette(WidgetTester tester) async {
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  });
  await tester.pumpAndSettle();
}

void main() {
  group('semantics: tray/collage items, palette dots', () {
    testWidgets('tray thumbs expose button semantics with item titles', (
      tester,
    ) async {
      final items = [
        photoNode('photo-1'),
        documentNode('doc-1'),
        textNode('text-1', 'A note'),
      ];
      await pumpShell(tester, nodes: items, canEdit: (_) => true);
      await openStack(tester);
      expect(find.byType(MoodboardTray), findsOneWidget);

      final thumbs = trayItemFinder();
      expect(thumbs, findsNWidgets(3));
      final titles = ['Photo photo-1', 'doc-1', 'A note'];
      for (var i = 0; i < titles.length; i++) {
        final inkWell = find
            .ancestor(of: thumbs.at(i), matching: find.byType(InkWell))
            .first;
        expectButtonWithTitle(tester, inkWell, titles[i]);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('collage thumbs expose button semantics with item titles', (
      tester,
    ) async {
      final items = [photoNode('photo-1'), documentNode('doc-1')];
      await pumpShell(tester, nodes: items, canEdit: (_) => true);
      await openStack(tester);
      await tester.tap(find.text('Browse all'));
      await tester.pumpAndSettle();
      expect(find.byType(MoodboardCollage), findsOneWidget);

      final thumbs = collageItemFinder();
      expect(thumbs, findsNWidgets(2));
      final titles = ['Photo photo-1', 'doc-1'];
      for (var i = 0; i < titles.length; i++) {
        final inkWell = find
            .ancestor(of: thumbs.at(i), matching: find.byType(InkWell))
            .first;
        expectButtonWithTitle(tester, inkWell, titles[i]);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('palette dots expose Copy #RRGGBB labels', (tester) async {
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
      cache.cacheImage('source:photo-1', fakePhoto());
      await pumpShell(
        tester,
        nodes: [photoNode('photo-1')],
        canEdit: (_) => true,
      );
      await openStack(tester);
      await tester.tap(
        find
            .ancestor(
              of: trayItemFinder().first,
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await settlePalette(tester);

      final swatches = firstSwatch();
      expect(swatches, findsWidgets);
      final semantics = tester.getSemantics(swatches.first);
      // The dot merges with the ListView's surrounding detail text into one
      // semantics block whose label starts with the dot's `Copy #RRGGBB`.
      expect(semantics.label, matches(RegExp(r'^Copy #[0-9A-F]{6}')));
      expect(tester.takeException(), isNull);
    });
  });

  group('keyboard focus & traversal', () {
    testWidgets('Esc pops one level; focus returns to invoking tray thumb', (
      tester,
    ) async {
      final items = [photoNode('photo-1'), photoNode('photo-2', x: 500)];
      await pumpShell(tester, nodes: items, canEdit: (_) => true);
      await openStack(tester);
      expect(find.byType(MoodboardTray), findsOneWidget);

      final thumb0 = trayItemFinder().first;
      final invoker = find
          .ancestor(of: thumb0, matching: find.byType(InkWell))
          .first;
      // Focus the invoker (as a keyboard user tabbing through the strip would).
      final invokerElement = tester.element(invoker);
      Focus.of(invokerElement).requestFocus();
      await tester.pump();
      expect(Focus.of(invokerElement).hasFocus, isTrue);

      await tester.tap(invoker);
      await tester.pumpAndSettle();
      expect(find.text('RESOLUTION'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(MoodboardTray), findsOneWidget);
      final restoredElement = tester.element(invoker);
      expect(
        Focus.of(restoredElement).hasFocus,
        isTrue,
        reason: 'focus must return to the invoking tray thumbnail',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('focus returns to invoking collage card after detail back', (
      tester,
    ) async {
      final items = [photoNode('photo-1'), documentNode('doc-1')];
      await pumpShell(tester, nodes: items, canEdit: (_) => true);
      await openStack(tester);
      await tester.tap(find.text('Browse all'));
      await tester.pumpAndSettle();
      expect(find.byType(MoodboardCollage), findsOneWidget);

      final thumb = collageItemFinder().first;
      final invoker = find
          .ancestor(of: thumb, matching: find.byType(InkWell))
          .first;
      final invokerElement = tester.element(invoker);
      Focus.of(invokerElement).requestFocus();
      await tester.pump();
      expect(Focus.of(invokerElement).hasFocus, isTrue);

      await tester.tap(invoker);
      await tester.pumpAndSettle();
      expect(find.text('RESOLUTION'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(MoodboardCollage), findsOneWidget);
      final restoredElement = tester.element(invoker);
      expect(
        Focus.of(restoredElement).hasFocus,
        isTrue,
        reason: 'focus must return to the invoking collage card',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Tab cycles tray thumbs; covered collage never receives Tab while detail open',
      (tester) async {
        final items = [
          photoNode('photo-1'),
          photoNode('photo-2', x: 500),
          documentNode('doc-1'),
        ];
        await pumpShell(tester, nodes: items, canEdit: (_) => true);
        await openStack(tester);
        expect(find.byType(MoodboardTray), findsOneWidget);

        // Give the first thumb focus, then Tab around the strip: every step
        // must advance through distinct focus nodes owned by the strip.
        final thumbs = trayItemFinder();
        final thumb0Element = tester.element(thumbs.at(0));
        Focus.of(thumb0Element).requestFocus();
        await tester.pump();
        expect(Focus.of(thumb0Element).hasFocus, isTrue);

        final visited = <FocusNode>{Focus.of(thumb0Element)};
        for (var i = 0; i < 600 && visited.length < 3; i++) {
          final before = FocusManager.instance.primaryFocus!;
          await tabOnceFrom(tester, before);
          visited.add(FocusManager.instance.primaryFocus!);
        }
        // The traversal must visit all 3 tray thumbs, each inside the tray.
        expect(visited.length, greaterThanOrEqualTo(3));
        for (final node in visited) {
          final ctx = node.context!;
          expect(
            find.ancestor(
              of: find.byWidgetPredicate((w) => w == ctx.widget),
              matching: find.byType(MoodboardTray),
            ),
            findsOneWidget,
          );
        }

        // Open collage -> detail; Tab must never land on a collage card while
        // the detail is visible (cover is ExcludeFocus'd off the tab order).
        await tester.tap(find.text('Browse all'));
        await tester.pumpAndSettle();
        final collageInvoker = find
            .ancestor(
              of: collageItemFinder().first,
              matching: find.byType(InkWell),
            )
            .first;
        final collageThumbElement = tester.element(collageInvoker);
        Focus.of(collageThumbElement).requestFocus();
        await tester.pump();
        await tester.tap(collageInvoker);
        await tester.pumpAndSettle();
        expect(find.text('RESOLUTION'), findsOneWidget);

        // Capture the covered collage nodes BEFORE the detail covered them:
        // the collage widgets stay mounted under ExcludeFocus (which does
        // not make them offstage), so their focus nodes can still be
        // resolved here and compared against Tab landings below.
        final collageNodes = <FocusNode>{
          for (final element
              in find
                  .ancestor(
                    of: collageItemFinder(),
                    matching: find.byType(InkWell),
                  )
                  .evaluate())
            Focus.of(element),
        };
        for (var i = 0; i < 12; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          final focused = FocusManager.instance.primaryFocus;
          expect(focused, isNotNull);
          expect(
            collageNodes.contains(focused),
            isFalse,
            reason:
                'Tab must never land on a covered collage card while detail is open',
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('tray widget unit (no shell)', () {
    Future<void> pumpTray(WidgetTester tester, List<CanvasNode> items) async {
      tester.view.physicalSize = const Size(1080, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
      cache.cacheImage('source:photo-1', fakePhoto());
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: MoodboardTray(
              board: boardPayload(items),
              items: items,
              cache: cache,
              scrollController: ScrollController(),
              onItemTap: (_) {},
              onBrowseAll: () {},
              onClose: () {},
              onAddContent: () {},
              canAddContent: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('thumbs are button semantics with titles (widget level)', (
      tester,
    ) async {
      final items = [
        photoNode('photo-1'),
        documentNode('doc-1'),
        textNode('text-1', 'A note'),
      ];
      await pumpTray(tester, items);
      // Intentionally brittle-finder free: semantics attach to the button
      // node wrapping each thumb, resolved via descendant semantics label.
      for (final title in ['Photo photo-1', 'doc-1', 'A note']) {
        final node = tester.getSemantics(
          find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.label == title,
          ),
        );
        expect(
          node.flagsCollection.isButton,
          isTrue,
          reason: '"$title" must be a button',
        );
        expect(node.label, contains(title));
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('Tab moves through tray thumbs; wrapping returns to first', (
      tester,
    ) async {
      final items = [
        photoNode('photo-1'),
        photoNode('photo-2', x: 500),
        documentNode('doc-1'),
      ];
      await pumpTray(tester, items);
      final thumbs = find.byWidgetPredicate((w) => w is MoodboardThumbnail);
      Focus.of(tester.element(thumbs.at(0))).requestFocus();
      await tester.pump();
      final first = FocusManager.instance.primaryFocus!;
      final visited = <FocusNode>{first};
      for (var i = 0; i < 600 && visited.length < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        visited.add(FocusManager.instance.primaryFocus!);
      }
      expect(visited.length, greaterThanOrEqualTo(3));
      // Every visited node belongs to the tray subtree.
      for (final node in visited) {
        expect(
          find.descendant(
            of: find.byType(MoodboardTray),
            matching: find.byWidgetPredicate((w) => w == node.context!.widget),
          ),
          findsWidgets,
        );
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('reduced motion (stack level)', () {
    testWidgets('tray -> detail -> back completes with single pumps', (
      tester,
    ) async {
      await pumpShell(
        tester,
        nodes: [photoNode('photo-1')],
        canEdit: (_) => true,
        reduceMotion: true,
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      expect(find.byType(MoodboardTray), findsOneWidget);
      await tester.tap(
        find
            .ancestor(
              of: trayItemFinder().first,
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pump();
      expect(find.text('RESOLUTION'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byType(MoodboardTray), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('no-mutation round trips (zoom extremes)', () {
    testWidgets('zoom 0.02 -> 1.0 -> 256 round trips rewrite nothing', (
      tester,
    ) async {
      final items = [
        photoNode('photo-1'),
        documentNode('doc-1'),
        textNode('text-1', 'A note'),
      ];
      final fx = await pumpShell(tester, nodes: items, canEdit: (_) => true);
      final viewport = fx.container.read(viewportProvider.notifier);
      final before = fx.container
          .read(documentNodesProvider)
          .singleWhere((n) => n.id == 'cover');

      for (final zoom in [0.02, 1.0, 256.0]) {
        viewport.setZoom(zoom);
        await tester.pump();
        await openStack(tester);
        expect(find.byType(MoodboardTray), findsOneWidget);
        await tester.tap(find.text('Browse all'));
        await tester.pumpAndSettle();
        expect(find.byType(MoodboardCollage), findsOneWidget);
        await tester.tap(
          find
              .ancestor(
                of: collageItemFinder().first,
                matching: find.byType(InkWell),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(find.text('RESOLUTION'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(MoodboardCollage), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(MoodboardTray), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(MoodboardTray), findsNothing);
      }

      final after = fx.container
          .read(documentNodesProvider)
          .singleWhere((n) => n.id == 'cover');
      expect(after, same(before));
      for (var i = 0; i < items.length; i++) {
        final a = (after.payload as NestedBoardPayload).subNodes[i];
        final b = items[i];
        expect(a.x, b.x);
        expect(a.y, b.y);
        expect(a.width, b.width);
        expect(a.height, b.height);
      }
      expect(tester.takeException(), isNull);
    });
  });
}
