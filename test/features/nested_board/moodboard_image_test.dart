import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_explorer.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import '../../test_app.dart';

void main() {
  for (final narrow in [false, true]) {
    testWidgets('open photo, change caption, duplicate and remove ($narrow)', (
      tester,
    ) async {
      tester.view.physicalSize = narrow
          ? const Size(350, 740)
          : const Size(1080, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);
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
      cache.cacheImage('source:sample', pic.toImageSync(120, 160));
      pic.dispose();
      final photo = CanvasNode(
        id: 'ref',
        type: NodeType.image,
        x: 0,
        y: 0,
        width: 120,
        height: 160,
        payload: ImagePayload(
          localPath: 'source:sample',
          caption: 'Sunset',
          description: 'Terracotta with warm ivory accents.',
          byteLength: 12800,
        ),
      );
      var board = NestedBoardPayload(
        boardName: 'The Cottage',
        isMoodboard: true,
        subNodes: [
          photo,
          CanvasNode(
            id: 'list',
            type: NodeType.todoList,
            x: 300,
            y: 0,
            width: 168,
            height: 260,
            payload: TodoListPayload(
              title: 'Things I need',
              items: [
                TodoItem(id: 'a', text: 'Oak table'),
                TodoItem(id: 'b', text: 'Reading lamp'),
              ],
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        testApp(
          StatefulBuilder(
            builder: (context, refresh) => MoodboardExplorer(
              root: CanvasNode(
                id: 'board',
                type: NodeType.nestedBoard,
                x: 0,
                y: 0,
                width: 200,
                height: 180,
                payload: board,
              ),
              cache: cache,
              update: (old, next) {
                refresh(() => board = next as NestedBoardPayload);
                return true;
              },
            ),
          ),
          data: narrow ? AppTheme.darkTheme : AppTheme.lightTheme,
        ),
      );
      await tester.pumpAndSettle();
      Future<void> open() async {
        await tester.tapAt(
          tester.getCenter(find.byKey(const ValueKey('moodboard-card-ref'))),
        );
        await tester.pumpAndSettle();
      }

      await open();
      expect(find.text('120 × 160'), findsOneWidget);
      await tester.tap(find.byTooltip('Image details'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Evening');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Evening'), findsOneWidget);
      await tester.tap(find.byTooltip('Duplicate'));
      await tester.pumpAndSettle();
      expect(board.subNodes.length, 3);
      await open();
      await tester.tap(find.byTooltip('Remove'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(board.subNodes.length, 2);
      expect(board.subNodes.any((n) => n.id == photo.id), isFalse);
    });
  }
}
