import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/canvas_screen.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';

import '../../test_app.dart';

void _expectZeroBorder(InputDecoration? decoration, {required String label}) {
  expect(decoration, isNotNull, reason: '$label missing InputDecoration');
  expect(decoration!.border, InputBorder.none, reason: '$label border');
  expect(
    decoration.enabledBorder,
    InputBorder.none,
    reason: '$label enabledBorder',
  );
  expect(
    decoration.focusedBorder,
    InputBorder.none,
    reason: '$label focusedBorder',
  );
  expect(
    decoration.disabledBorder,
    InputBorder.none,
    reason: '$label disabledBorder',
  );
  expect(
    decoration.errorBorder,
    InputBorder.none,
    reason: '$label errorBorder',
  );
  expect(
    decoration.focusedErrorBorder,
    InputBorder.none,
    reason: '$label focusedErrorBorder',
  );
  expect(decoration.filled, isFalse, reason: '$label filled');
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpDoc(
    WidgetTester tester,
    CanvasDocument doc, {
    required String projectName,
  }) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: testApp(
          CanvasScreen(
            projectId: doc.projectId,
            projectName: projectName,
            initialDocument: doc,
          ),
          materialTheme: AppTheme.themeForPalette(
            AppColorTheme.slate,
            brightness: Brightness.light,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'sticky note, text, and shape inline editors have zero borders and preserve alignment',
    (tester) async {
      final doc = CanvasDocument(
        projectId: 'seamless-edit-test',
        updatedAt: DateTime(2026),
        nodes: [
          CanvasNode(
            id: 'sticky-1',
            type: NodeType.stickyNote,
            x: 100,
            y: 100,
            width: 160,
            height: 160,
            payload: StickyNotePayload(
              text: 'Hello Note',
              textAlign: TextAlign.center,
            ),
          ),
          CanvasNode(
            id: 'text-1',
            type: NodeType.text,
            x: 340,
            y: 120,
            width: 180,
            height: 48,
            payload: TextPayload(
              text: 'Stand Alone',
              textAlign: TextAlign.left,
            ),
          ),
          CanvasNode(
            id: 'shape-left',
            type: NodeType.rectangle,
            x: 600,
            y: 100,
            width: 180,
            height: 100,
            payload: ShapePayload(
              label: 'Left Label',
              labelTextAlign: TextAlign.left,
            ),
          ),
        ],
      );

      await pumpDoc(tester, doc, projectName: 'Seamless Edit Test');

      Future<TextField> doubleTapNodeAt(Offset worldPos, String nodeId) async {
        // Double-tap triggers inline edit on the node center.
        await tester.tapAt(worldPos);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tapAt(worldPos);
        await tester.pumpAndSettle();
        final finder = find.byKey(ValueKey('inline-text-field-$nodeId'));
        expect(finder, findsOneWidget, reason: 'Expected inline field $nodeId');
        return tester.widget<TextField>(finder);
      }

      final stickyField = await doubleTapNodeAt(
        const Offset(180, 180),
        'sticky-1',
      );
      _expectZeroBorder(stickyField.decoration, label: 'sticky-1');
      expect(stickyField.textAlign, TextAlign.center);

      // Commit by tapping empty canvas before opening next editor.
      await tester.tapAt(const Offset(1050, 700));
      await tester.pumpAndSettle();

      final textField = await doubleTapNodeAt(const Offset(430, 144), 'text-1');
      _expectZeroBorder(textField.decoration, label: 'text-1');
      expect(textField.textAlign, TextAlign.left);

      await tester.tapAt(const Offset(1050, 700));
      await tester.pumpAndSettle();

      final shapeField = await doubleTapNodeAt(
        const Offset(690, 150),
        'shape-left',
      );
      _expectZeroBorder(shapeField.decoration, label: 'shape-left');
      expect(shapeField.textAlign, TextAlign.left);
    },
  );

  test('sticky note honors center alignment when painted at rest', () async {
    Future<int> leftHalfInkCount(TextAlign align) async {
      final recorder = ui.PictureRecorder();
      NodePainter.paint(
        Canvas(recorder),
        CanvasNode(
          id: 's-${align.name}',
          type: NodeType.stickyNote,
          x: 0,
          y: 0,
          width: 200,
          height: 120,
          payload: StickyNotePayload(
            text: 'Hi',
            backgroundColor: const Color(0xFFFFFFFF),
            textColor: const Color(0xFF000000),
            textAlign: align,
            fontSize: 18,
          ),
        ),
        renderTokens: CanvasRenderTokens.light,
      );
      final img = await recorder.endRecording().toImage(200, 120);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      var darkPixelsLeft = 0;
      for (var y = 6; y < 40; y++) {
        for (var x = 8; x < 60; x++) {
          final idx = (y * 200 + x) * 4;
          final r = bytes!.getUint8(idx);
          final g = bytes.getUint8(idx + 1);
          final b = bytes.getUint8(idx + 2);
          if (r < 80 && g < 80 && b < 80) darkPixelsLeft++;
        }
      }
      img.dispose();
      return darkPixelsLeft;
    }

    final leftInk = await leftHalfInkCount(TextAlign.left);
    final centerInk = await leftHalfInkCount(TextAlign.center);
    expect(leftInk, greaterThan(0));
    expect(centerInk, 0);
  });
}
