import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/inspector_panel.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';

void main() {
  testWidgets('disabled arrow does not paint its stroke or marker', (
    tester,
  ) async {
    Future<int> opacityFor(double width) async {
      final node = CanvasNode(
        id: 'arrow',
        type: NodeType.arrow,
        x: 0,
        y: 0,
        width: 100,
        height: 40,
        payload: ShapePayload(strokeWidth: width),
      );
      final recorder = ui.PictureRecorder();
      NodePainter.paint(Canvas(recorder), node);
      final picture = recorder.endRecording();
      final image = await picture.toImage(120, 60);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final bytes = data!.buffer.asUint8List();
      var opacity = 0;
      for (var index = 3; index < bytes.length; index += 4) {
        opacity += bytes[index];
      }
      image.dispose();
      picture.dispose();
      return opacity;
    }

    final disabled = await tester.runAsync(() => opacityFor(0));
    final enabled = await tester.runAsync(() => opacityFor(3));
    expect(disabled, 0);
    expect(enabled, greaterThan(0));
  });

  testWidgets('stroke toggle preserves width and style after serialization', (
    tester,
  ) async {
    final node = CanvasNode(
      id: 'shape',
      type: NodeType.rectangle,
      x: 0,
      y: 0,
      width: 120,
      height: 100,
      payload: ShapePayload(strokeWidth: 7, strokeStyle: StrokeStyle.dashed),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(documentNodesProvider.notifier).setNodes([node]);
    container.read(selectionProvider.notifier).select(node.id);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: AppThemeScope(
            data: AppTheme.darkTheme,
            child: const InspectorPanel(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final toggle = find.byWidgetPredicate(
      (widget) =>
          widget is UiSwitch && widget.semanticsLabel == 'Border / Stroke',
    );
    await tester.ensureVisible(toggle);
    expect(tester.widget<UiSwitch>(toggle).value, isTrue);
    tester.widget<UiSwitch>(toggle).onChange!(false);
    await tester.pump();
    final disabled =
        container.read(documentNodesProvider).single.payload as ShapePayload;
    expect(disabled.strokeWidth, 0);
    expect(disabled.lastStrokeWidth, 7);
    expect(find.text('Stroke Color'), findsNothing);

    final restored = ShapePayload.fromJson(disabled.toJson());
    container
        .read(documentNodesProvider.notifier)
        .updateNode(node.copyWith(payload: restored));
    await tester.pump();
    tester.widget<UiSwitch>(toggle).onChange!(true);
    await tester.pump();
    final enabled =
        container.read(documentNodesProvider).single.payload as ShapePayload;
    expect(enabled.strokeWidth, 7);
    expect(enabled.strokeStyle, StrokeStyle.dashed);
    expect(find.text('Stroke Color'), findsOneWidget);
  });
}
