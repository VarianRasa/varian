import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_document_reader.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_explorer.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/document/utils/quill_document_adapter.dart';

import '../../test_app.dart';

void main() {
  test(
    'toggleDocumentBlock flips checked and rebuilds deltaJson consistently',
    () {
      final doc = DocumentPayload(
        title: 'Things I need',
        blocks: [
          RichTextBlock(
            type: RichTextBlockType.heading,
            headingLevel: 2,
            spans: [RichTextSpan(text: 'Kitchen')],
          ),
          RichTextBlock(
            type: RichTextBlockType.bullet,
            checked: false,
            spans: [RichTextSpan(text: 'Oak table')],
          ),
        ],
      );
      final toggled = toggleDocumentBlock(doc, 1);
      expect(toggled.blocks[1].checked, isTrue);
      final reparsed = QuillDocumentAdapter.fromQuillDocument(
        title: toggled.title,
        document: QuillDocumentAdapter.toQuillDocument(toggled),
      );
      expect(reparsed.blocks[1].checked, isTrue);
      final noop = toggleDocumentBlock(doc, 0);
      expect(noop.blocks[0].checked, isNull);
    },
  );

  test(
    'toggleDocumentBlock with a saved deltaJson encodes the flip in the delta',
    () {
      final savedDelta = jsonEncode([
        {
          'insert': 'Kitchen\n',
          'attributes': {'header': 2},
        },
        {
          'insert': 'Oak table\n',
          'attributes': {'list': 'unchecked'},
        },
      ]);
      final doc = DocumentPayload(
        title: 'Things I need',
        deltaJson: savedDelta,
        blocks: [
          RichTextBlock(
            type: RichTextBlockType.heading,
            headingLevel: 2,
            spans: [RichTextSpan(text: 'Kitchen')],
          ),
          RichTextBlock(
            type: RichTextBlockType.bullet,
            checked: false,
            spans: [RichTextSpan(text: 'Oak table')],
          ),
        ],
      );
      final toggled = toggleDocumentBlock(doc, 1);
      expect(toggled.blocks[1].checked, isTrue);
      expect(toggled.deltaJson, isNotNull);
      expect(toggled.deltaJson, contains('"list":"checked"'));
      expect(toggled.deltaJson, isNot(contains('"list":"unchecked"')));
      final reparsed = QuillDocumentAdapter.fromQuillDocument(
        title: toggled.title,
        document: QuillDocumentAdapter.toQuillDocument(toggled),
      );
      expect(reparsed.blocks[1].checked, isTrue);
      expect(reparsed.blocks[1].plainText, 'Oak table');
    },
  );

  test(
    'toggleDocumentBlock keeps image/video embeds in the saved delta intact',
    () {
      final embedOp = <String, dynamic>{
        'insert': {'image': 'https://example.test/photo.png'},
      };
      final videoOp = <String, dynamic>{
        'insert': {'video': 'https://example.test/clip.mp4'},
      };
      final savedDelta = jsonEncode([
        embedOp,
        {'insert': '\n'},
        videoOp,
        {'insert': '\n'},
        {
          'insert': 'Oak table\n',
          'attributes': {'list': 'unchecked'},
        },
      ]);
      // Blocks carry embeds only as [Image]/[Video] label spans; the saved
      // delta is the faithful copy that must survive a checklist toggle.
      final doc = DocumentPayload(
        title: 'Things I need',
        deltaJson: savedDelta,
        blocks: [
          const RichTextBlock(spans: [RichTextSpan(text: '[Image]')]),
          const RichTextBlock(spans: [RichTextSpan(text: '[Video]')]),
          RichTextBlock(
            type: RichTextBlockType.bullet,
            checked: false,
            spans: const [RichTextSpan(text: 'Oak table')],
          ),
        ],
      );
      final toggled = toggleDocumentBlock(doc, 2);
      expect(toggled.blocks[2].checked, isTrue);
      expect(
        toggled.deltaJson,
        contains('"image":"https://example.test/photo.png"'),
      );
      expect(
        toggled.deltaJson,
        contains('"video":"https://example.test/clip.mp4"'),
      );
      expect(toggled.deltaJson, contains('"list":"checked"'));
      expect(toggled.deltaJson, isNot(contains('"list":"unchecked"')));
      final ops = jsonDecode(toggled.deltaJson!) as List<dynamic>;
      expect(ops[0], embedOp, reason: 'image embed op must survive verbatim');
      expect(ops[2], videoOp, reason: 'video embed op must survive verbatim');
      final reparsed = QuillDocumentAdapter.fromQuillDocument(
        title: toggled.title,
        document: QuillDocumentAdapter.toQuillDocument(toggled),
      );
      expect(reparsed.blocks[2].checked, isTrue);
      expect(reparsed.blocks[2].plainText, 'Oak table');
    },
  );

  test('toggleDocumentBlock out-of-range index returns payload unchanged', () {
    final doc = DocumentPayload(
      title: 'Things I need',
      blocks: [
        RichTextBlock(
          type: RichTextBlockType.bullet,
          checked: false,
          spans: const [RichTextSpan(text: 'Oak table')],
        ),
      ],
    );
    expect(toggleDocumentBlock(doc, -1), same(doc));
    expect(toggleDocumentBlock(doc, 1), same(doc));
    expect(toggleDocumentBlock(doc, 99), same(doc));
  });

  test('toggleDocumentBlock fails closed on a multi-newline target op', () {
    // One op carries two newlines (two blocks in the blocks[] view), so the
    // target newline cannot be located unambiguously: the payload must
    // come back untouched instead of patching the shared op.
    final savedDelta = jsonEncode([
      {
        'insert': 'a\nb\n',
        'attributes': {'list': 'unchecked'},
      },
    ]);
    final doc = DocumentPayload(
      title: 'Things I need',
      deltaJson: savedDelta,
      blocks: [
        RichTextBlock(
          type: RichTextBlockType.bullet,
          checked: false,
          spans: const [RichTextSpan(text: 'a')],
        ),
        RichTextBlock(
          type: RichTextBlockType.bullet,
          checked: false,
          spans: const [RichTextSpan(text: 'b')],
        ),
      ],
    );
    final toggled = toggleDocumentBlock(doc, 0);
    expect(toggled, same(doc));
    expect(toggled.deltaJson, savedDelta);
  });

  test(
    'toggleDocumentBlock fails closed when the saved list attribute desyncs',
    () {
      // blocks[] says checked=true, so the delta should say 'checked'; it
      // says 'unchecked' — a pre-desynced payload must not be "repaired"
      // onto the wrong op.
      final savedDelta = jsonEncode([
        {
          'insert': 'Oak table\n',
          'attributes': {'list': 'unchecked'},
        },
      ]);
      final doc = DocumentPayload(
        title: 'Things I need',
        deltaJson: savedDelta,
        blocks: [
          RichTextBlock(
            type: RichTextBlockType.bullet,
            checked: true,
            spans: const [RichTextSpan(text: 'Oak table')],
          ),
        ],
      );
      final toggled = toggleDocumentBlock(doc, 0);
      expect(toggled, same(doc));
      expect(toggled.deltaJson, savedDelta);
    },
  );

  test('toggleDocumentBlock fails closed on a non-finite numeric literal', () {
    // 1e999 decodes to Infinity; re-encoding the patched delta would throw
    // JsonUnsupportedObjectError. The toggle must fail closed instead.
    const savedDelta =
        '[{"insert":"Oak table\\n","attributes":{"list":"unchecked"}},'
        '{"insert":"x","attributes":{"n":1e999}}]';
    final doc = DocumentPayload(
      title: 'Things I need',
      deltaJson: savedDelta,
      blocks: [
        RichTextBlock(
          type: RichTextBlockType.bullet,
          checked: false,
          spans: const [RichTextSpan(text: 'Oak table')],
        ),
      ],
    );
    late DocumentPayload toggled;
    expect(() => toggled = toggleDocumentBlock(doc, 0), returnsNormally);
    expect(toggled, same(doc));
    expect(toggled.deltaJson, savedDelta);
  });

  test('toggleDocumentBlock fails closed when the delta cannot be mapped', () {
    // Delta has fewer blocks than blocks[]: rebuilding from blocks would
    // destroy the embed, so the payload must come back untouched.
    final savedDelta = jsonEncode([
      {
        'insert': {'image': 'https://example.test/photo.png'},
      },
      {'insert': '\n'},
    ]);
    final doc = DocumentPayload(
      title: 'Things I need',
      deltaJson: savedDelta,
      blocks: [
        const RichTextBlock(spans: [RichTextSpan(text: '[Image]')]),
        RichTextBlock(
          type: RichTextBlockType.bullet,
          checked: false,
          spans: const [RichTextSpan(text: 'Oak table')],
        ),
      ],
    );
    expect(toggleDocumentBlock(doc, 1), same(doc));
  });

  CanvasNode documentChild() => CanvasNode(
    id: 'doc',
    type: NodeType.document,
    x: 11,
    y: 23,
    width: 200,
    height: 250,
    payload: DocumentPayload(
      title: 'Things I need',
      blocks: [
        RichTextBlock(
          type: RichTextBlockType.heading,
          headingLevel: 2,
          spans: [RichTextSpan(text: 'Kitchen')],
        ),
        RichTextBlock(
          type: RichTextBlockType.bullet,
          checked: false,
          spans: [RichTextSpan(text: 'Oak table')],
        ),
        RichTextBlock(
          type: RichTextBlockType.bullet,
          checked: true,
          spans: [RichTextSpan(text: 'Reading lamp')],
        ),
      ],
    ),
  );

  CanvasNode boardRoot(CanvasNode child) => CanvasNode(
    id: 'board',
    type: NodeType.nestedBoard,
    x: 0,
    y: 0,
    width: 240,
    height: 180,
    payload: NestedBoardPayload(
      isMoodboard: true,
      boardName: 'The Cottage',
      subNodes: [child],
    ),
  );

  testWidgets('document toggle persists blocks and deltaJson', (tester) async {
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cache = CanvasImageCache.scoped();
    addTearDown(cache.dispose);
    final child = documentChild();
    NestedBoardPayload? changed;
    await tester.pumpWidget(
      testApp(
        MoodboardExplorer(
          root: boardRoot(child),
          cache: cache,
          update: (original, next) {
            changed = next as NestedBoardPayload;
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('moodboard-card-doc'))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oak table'));
    await tester.pumpAndSettle();
    final payload = changed!.subNodes.single.payload as DocumentPayload;
    expect(payload.blocks[1].checked, isTrue);
    expect(payload.deltaJson, isNotNull);
    expect(payload.deltaJson, contains('"checked"'));
    expect(changed!.subNodes.single.bounds, child.bounds);
  });

  testWidgets('document checkbox is disabled when not editable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cache = CanvasImageCache.scoped();
    addTearDown(cache.dispose);
    await tester.pumpWidget(
      testApp(
        MoodboardExplorer(
          root: boardRoot(documentChild()),
          cache: cache,
          update: null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('moodboard-card-doc'))),
    );
    await tester.pumpAndSettle();
    final tile = tester.widget<CheckboxListTile>(
      find.byType(CheckboxListTile).first,
    );
    expect(tile.onChanged, isNull);
    await tester.tap(find.text('Oak table'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CheckboxListTile>(find.byType(CheckboxListTile).first)
          .value,
      isFalse,
    );
  });

  testWidgets('todo toggle reports through the reader callback', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final todo = CanvasNode(
      id: 'list',
      type: NodeType.todoList,
      x: 5,
      y: 7,
      width: 200,
      height: 250,
      payload: TodoListPayload(
        title: 'Things I need',
        items: [TodoItem(id: 'a', text: 'Sofa')],
      ),
    );
    final cache = CanvasImageCache.scoped();
    addTearDown(cache.dispose);
    NestedBoardPayload? changed;
    await tester.pumpWidget(
      testApp(
        MoodboardExplorer(
          root: boardRoot(todo),
          cache: cache,
          update: (original, next) {
            changed = next as NestedBoardPayload;
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('moodboard-card-list'))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sofa'));
    await tester.pumpAndSettle();
    expect(
      (changed!.subNodes.single.payload as TodoListPayload).items.single.isDone,
      isTrue,
    );
    expect(changed!.subNodes.single.bounds, todo.bounds);
  });

  testWidgets('standalone document root renders its title', (tester) async {
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cache = CanvasImageCache.scoped();
    addTearDown(cache.dispose);
    await tester.pumpWidget(
      testApp(
        MoodboardExplorer(root: documentChild(), cache: cache, update: null),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Things I need'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(MoodboardDocumentReader),
        matching: find.byType(MoodboardDocumentReader),
      ),
      findsNothing,
    );
  });
}
