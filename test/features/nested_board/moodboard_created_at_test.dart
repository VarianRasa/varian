import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';

CanvasNode node({int? createdAtMillis}) => CanvasNode(
  id: 'n1',
  type: NodeType.stickyNote,
  x: 0,
  y: 0,
  width: 100,
  height: 80,
  createdAtMillis: createdAtMillis,
  payload: StickyNotePayload(text: 'hello'),
);

void main() {
  test('createdAtMillis round-trips and is omitted when null', () {
    final stamped = node(createdAtMillis: 1785945600000);
    expect(stamped.toJson()['createdAtMillis'], 1785945600000);
    expect(stamped.toPersistenceJson()['createdAtMillis'], 1785945600000);
    expect(
      CanvasNode.fromJson(stamped.toJson()).createdAtMillis,
      1785945600000,
    );

    final legacy = node();
    expect(legacy.toJson().containsKey('createdAtMillis'), isFalse);
    expect(legacy.toPersistenceJson().containsKey('createdAtMillis'), isFalse);
    expect(CanvasNode.fromJson(legacy.toJson()).createdAtMillis, isNull);
  });

  test('copyWith preserves createdAtMillis unless overridden', () {
    final stamped = node(createdAtMillis: 42);
    expect(stamped.copyWith(x: 5).createdAtMillis, 42);
    expect(stamped.copyWith(createdAtMillis: 7).createdAtMillis, 7);
  });
}
