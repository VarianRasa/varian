import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_explorer.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import '../../test_app.dart';

void main() {
  testWidgets('promoted helpers are public and thumbnail honors stripHeight', (
    tester,
  ) async {
    final cache = CanvasImageCache.scoped();
    addTearDown(cache.dispose);
    final text = CanvasNode(
      id: 't1',
      type: NodeType.text,
      x: 0,
      y: 0,
      width: 200,
      height: 120,
      payload: TextPayload(text: 'Heading\nBody line'),
    );
    final board = NestedBoardPayload(
      boardName: 'The Cottage',
      isMoodboard: true,
      subNodes: [text],
    );
    expect(moodboardItemTitle(text), 'Heading');
    expect(moodboardVisibleItems(board), [text]);

    await tester.pumpWidget(
      testApp(
        SizedBox(
          height: 132,
          child: MoodboardThumbnail(text, cache, stripHeight: 132),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The FittedBox expands to its (width-unbounded) parent, so assert on
    // its child SizedBox, which carries the stripHeight-derived size.
    final fitted = tester.widget<FittedBox>(find.byType(FittedBox).first);
    expect((fitted.child as SizedBox).height, 132);
    expect((fitted.child as SizedBox).width, closeTo(132 * 200 / 265, 1e-9));
  });
}
