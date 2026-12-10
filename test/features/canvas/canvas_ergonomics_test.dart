import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_precision_dialog.dart';
import 'package:varian/features/canvas/state/canvas_precision_provider.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('CanvasPrecisionDialog toggles update canvasPrecisionProvider', (
    tester,
  ) async {
    const projectId = 'ergonomics-dialog-project';
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(
            body: Center(child: CanvasPrecisionDialog(projectId: projectId)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      container.read(canvasPrecisionProvider(projectId)).showObjectDimensions,
      isTrue,
    );
    expect(
      container.read(canvasPrecisionProvider(projectId)).switchToolByInputType,
      isTrue,
    );
    expect(
      container
          .read(canvasPrecisionProvider(projectId))
          .singleCharacterShortcutsEnabled,
      isTrue,
    );

    final showDimensions = find.text('Show object dimensions');
    await tester.ensureVisible(showDimensions);
    await tester.tap(showDimensions);
    await tester.pumpAndSettle();
    expect(
      container.read(canvasPrecisionProvider(projectId)).showObjectDimensions,
      isFalse,
    );

    final stylusSwitch = find.text('Auto-switch tool by stylus/input');
    await tester.ensureVisible(stylusSwitch);
    await tester.tap(stylusSwitch);
    await tester.pumpAndSettle();
    expect(
      container.read(canvasPrecisionProvider(projectId)).switchToolByInputType,
      isFalse,
    );

    final shortcutsSwitch = find.text('Single-character shortcuts');
    await tester.ensureVisible(shortcutsSwitch);
    await tester.tap(shortcutsSwitch);
    await tester.pumpAndSettle();
    expect(
      container
          .read(canvasPrecisionProvider(projectId))
          .singleCharacterShortcutsEnabled,
      isFalse,
    );
  });

  test('CanvasPainter paints cleanly with showObjectDimensions enabled', () {
    final nodes = [
      CanvasNode(
        id: 'node-1',
        type: NodeType.rectangle,
        x: 40,
        y: 60,
        width: 240,
        height: 120,
        payload: ShapePayload(),
      ),
      CanvasNode(
        id: 'node-2',
        type: NodeType.rectangle,
        x: 320,
        y: 120,
        width: 100,
        height: 80,
        rotation: 0.25,
        payload: ShapePayload(),
      ),
      CanvasNode(
        id: 'node-hidden',
        type: NodeType.rectangle,
        x: 500,
        y: 500,
        width: 50,
        height: 50,
        visible: false,
        payload: ShapePayload(),
      ),
    ];

    final painterWithDims = CanvasPainter(
      nodes: nodes,
      viewport: const Viewport(x: 20, y: 20, zoom: 1.5),
      selectedNodeIds: const {'node-1', 'node-2', 'node-hidden'},
      showObjectDimensions: true,
    );
    final painterWithoutDims = CanvasPainter(
      nodes: nodes,
      viewport: const Viewport(x: 20, y: 20, zoom: 1.5),
      selectedNodeIds: const {'node-1', 'node-2', 'node-hidden'},
      showObjectDimensions: false,
    );

    expect(painterWithDims.shouldRepaint(painterWithoutDims), isTrue);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    expect(
      () => painterWithDims.paint(canvas, const Size(1024, 768)),
      returnsNormally,
    );
    recorder.endRecording().dispose();
  });
}
