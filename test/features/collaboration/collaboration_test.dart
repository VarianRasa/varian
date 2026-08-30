import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/collaboration.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';

void main() {
  group('Collaboration & Freehand Drawing Tests', () {
    test('DrawingPayload points serialization and bounds', () {
      final drawingNode = CanvasNode(
        id: 'brush_1',
        type: NodeType.drawing,
        x: 10,
        y: 20,
        width: 100,
        height: 80,
        payload: DrawingPayload(
          points: const [Offset(0, 0), Offset(50, 40), Offset(100, 80)],
        ),
      );

      final json = drawingNode.toJson();
      final deserialized = CanvasNode.fromJson(json);

      expect(deserialized.type, NodeType.drawing);
      expect((deserialized.payload as DrawingPayload).points.length, 3);
      expect(
        (deserialized.payload as DrawingPayload).points[1],
        const Offset(50, 40),
      );
    });

    test('CanvasComment model serialization', () {
      final comment = CanvasComment(
        id: 'c1',
        authorId: 'u1',
        authorName: 'Alex',
        text: 'Needs color tweak',
        x: 120,
        y: 240,
        createdAt: DateTime.now(),
      );

      final json = comment.toJson();
      final restored = CanvasComment.fromJson(json);

      expect(restored.authorName, 'Alex');
      expect(restored.text, 'Needs color tweak');
      expect(restored.resolved, false);
    });
  });
}
