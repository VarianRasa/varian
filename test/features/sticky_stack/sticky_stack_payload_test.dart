import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';

void main() {
  test('stack items preserve order and round trip through node JSON', () {
    final node = CanvasNode(
      id: 'stack',
      type: NodeType.stickyStack,
      x: 10,
      y: 20,
      width: 180,
      height: 120,
      payload: StickyStackPayload(
        items: const [
          StickyStackItem(id: 'first', text: 'First'),
          StickyStackItem(id: 'second', text: 'Second'),
        ],
      ),
    );

    final restored = CanvasNode.fromJson(node.toJson());
    final payload = restored.payload as StickyStackPayload;
    expect(payload.items.map((item) => item.id), ['first', 'second']);
    expect(payload.items.map((item) => item.text), ['First', 'Second']);
    expect(payload.isEmpty, isFalse);
  });

  test('stack consumes in stable order and does not exceed capacity', () {
    final fullPayload = StickyStackPayload(
      items: List.generate(
        StickyStackPayload.maxItems + 3,
        (index) => StickyStackItem(id: 'item-$index', text: '$index'),
      ),
    );

    expect(fullPayload.items, hasLength(StickyStackPayload.maxItems));
    expect(fullPayload.isFull, isTrue);
    expect(fullPayload.nextItem?.id, 'item-0');

    final afterFirst = fullPayload.consumeNext();
    expect(afterFirst.items, hasLength(StickyStackPayload.maxItems - 1));
    expect(afterFirst.nextItem?.id, 'item-1');
    expect(afterFirst.isFull, isFalse);
    expect(StickyStackPayload().consumeNext().items, isEmpty);
  });

  test('malformed and duplicate items are ignored safely', () {
    final payload = StickyStackPayload.fromJson({
      'items': [
        {'id': 'same', 'text': 'Keep'},
        {'id': 'same', 'text': 'Duplicate'},
        {'id': 42, 'text': false},
        'invalid',
      ],
    });

    expect(payload.items, hasLength(1));
    expect(payload.items.single.id, 'same');
    expect(payload.items.single.text, 'Keep');
  });

  test('payload parsing examines no more than the item limit', () {
    final payload = StickyStackPayload.fromJson({
      'items': [
        for (var index = 0; index < StickyStackPayload.maxItems; index++)
          'invalid',
        {'id': 'late-valid-item', 'text': 'Ignored'},
      ],
    });

    expect(payload.items, isEmpty);
  });
}
