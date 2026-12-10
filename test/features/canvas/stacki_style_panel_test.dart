import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_style_panel.dart';

import '../../test_app.dart';

void main() {
  testWidgets('tanpa seleksi menampilkan empty state, bukan field', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(const StackiStylePanel(selectedNode: null)),
    );
    expect(find.textContaining('Pilih node'), findsOneWidget);
    expect(find.text('Typography'), findsNothing);
  });

  testWidgets('node teks menampilkan section Typography', (tester) async {
    final textNode = CanvasNode(
      id: 'stacki-text-1',
      type: NodeType.text,
      name: 'Headline',
      x: 24,
      y: 32,
      width: 320,
      height: 48,
      payload: TextPayload(text: 'Halo Stacki', fontSize: 18),
    );
    await tester.pumpWidget(testApp(StackiStylePanel(selectedNode: textNode)));
    expect(find.text('Typography'), findsOneWidget);
    expect(find.text('Spacing'), findsNothing);
  });
}
