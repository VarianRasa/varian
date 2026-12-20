import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/krita_brush_catalog.dart';
import 'package:varian/features/drawing_paper/domain/services/krita_brush_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/raster_canvas_engine.dart';
import 'package:varian/features/drawing_paper/presentation/widgets/krita_brush_picker.dart';

void main() {
  group('KritaBrushCatalog & KritaBrushEngine', () {
    test('catalog covers every StudioBrushCategory and BrushType', () {
      for (final studioBrush in StudioBrushCategory.values) {
        final meta = KritaBrushCatalog.forStudioBrush(studioBrush);
        expect(meta, isNotNull, reason: 'Missing metadata for $studioBrush');
        expect(meta!.label, isNotEmpty);
        expect(meta.kritaEngineTag, isNotEmpty);
      }
      for (final canvasBrush in BrushType.values) {
        final meta = KritaBrushCatalog.forCanvasBrush(canvasBrush);
        expect(meta, isNotNull, reason: 'Missing metadata for $canvasBrush');
        expect(canvasBrush.displayLabel, isNotEmpty);
      }
    });

    test(
      'KritaBrushEngine renders strokes, dots, and previews for all brushes',
      () {
        final strokePath = Path()
          ..moveTo(4, 18)
          ..cubicTo(24, 4, 48, 28, 72, 10);

        for (final brush in StudioBrushCategory.values) {
          final recorder = PictureRecorder();
          final canvas = Canvas(recorder);
          KritaBrushEngine.paintPath(
            canvas,
            strokePath,
            brush: brush,
            color: Colors.indigo,
            strokeWidth: 6.0,
            isEraser: KritaBrushCatalog.isStudioEraser(brush),
          );
          KritaBrushEngine.paintDot(
            canvas,
            center: const Offset(24, 24),
            brush: brush,
            color: Colors.indigo,
            size: 6.0,
            isEraser: KritaBrushCatalog.isStudioEraser(brush),
          );
          KritaBrushEngine.paintPreviewCurve(
            canvas,
            const Size(96, 22),
            brush: brush,
            color: Colors.black,
          );
          final picture = recorder.endRecording();
          picture.dispose();
        }
      },
    );

    test(
      'RasterCanvasEngine supports all Krita brushes and pixel blenders',
      () {
        final surface = RasterSurface.solid(64, 64, Colors.white);
        final engine = RasterCanvasEngine(surface);

        final paintChanged = engine.drawStroke(
          points: const [Offset(8, 32), Offset(32, 32)],
          color: Colors.red,
          size: 10,
          brush: StudioBrushCategory.rgbaImpasto,
        );
        expect(paintChanged, greaterThan(0));

        final rakeChanged = engine.drawStroke(
          points: const [Offset(20, 20), Offset(44, 44)],
          color: Colors.red,
          size: 12,
          brush: StudioBrushCategory.blenderRake,
        );
        expect(rakeChanged, greaterThan(0));

        final ditherChanged = engine.drawStroke(
          points: const [Offset(10, 10), Offset(28, 12)],
          color: Colors.black,
          size: 6,
          brush: StudioBrushCategory.pixelDither,
        );
        expect(ditherChanged, greaterThan(0));
      },
    );
  });

  testWidgets(
    'KritaBrushPicker filters by search query and family and triggers selection',
    (tester) async {
      KritaBrushPreset? picked;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: SizedBox(
              width: 300,
              child: KritaBrushPicker(
                presets: KritaBrushCatalog.presets,
                families: KritaBrushCatalog.studioFamilies,
                activeBrush: StudioBrushCategory.gPen,
                inkColor: Colors.black,
                surfaceColor: Colors.white,
                onSelected: (preset) => picked = preset,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final familyChip = find.text('Paint & Bristles');
      await tester.ensureVisible(familyChip);
      await tester.pumpAndSettle();
      await tester.tap(familyChip);
      await tester.pumpAndSettle();
      expect(find.text('Bristles-2 Flat Rough'), findsOneWidget);

      // Search input uses the design-system UiTextField (never a nested
      // Material TextField inside a second bordered box).
      expect(find.byType(TextField), findsNothing);
      final searchField = find.byKey(
        const ValueKey('krita-brush-search-field'),
      );
      expect(searchField, findsOneWidget);
      final editableFinder = find.descendant(
        of: searchField,
        matching: find.byType(EditableText),
      );
      final searchIconFinder = find.descendant(
        of: searchField,
        matching: find.byIcon(LucideIcons.search),
      );
      expect(editableFinder, findsOneWidget);
      expect(searchIconFinder, findsOneWidget);
      expect(
        (tester.getCenter(editableFinder).dy -
                tester.getCenter(searchIconFinder).dy)
            .abs(),
        lessThanOrEqualTo(2.0),
      );

      await tester.enterText(editableFinder, 'Dry Roller');
      await tester.pumpAndSettle();
      final dryRollerButton = find.byKey(
        const ValueKey('krita-brush-dryRoller'),
      );
      expect(dryRollerButton, findsOneWidget);

      await tester.tap(dryRollerButton);
      await tester.pumpAndSettle();
      expect(picked?.studioBrush, StudioBrushCategory.dryRoller);

      // Clear button appears while searching and restores the filtered family.
      final clearButton = find.descendant(
        of: searchField,
        matching: find.byIcon(LucideIcons.x),
      );
      expect(clearButton, findsOneWidget);
      await tester.tap(clearButton);
      await tester.pumpAndSettle();
      expect(find.text('Bristles-2 Flat Rough'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'KritaBrushPicker search field renders cleanly at narrow panel width in dark mode',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SizedBox(
              width: 240,
              child: KritaBrushPicker(
                presets: KritaBrushCatalog.presets,
                families: KritaBrushCatalog.studioFamilies,
                activeBrush: StudioBrushCategory.gPen,
                inkColor: Colors.white,
                surfaceColor: const Color(0xFF1E293B),
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final searchField = find.byKey(
        const ValueKey('krita-brush-search-field'),
      );
      final editableFinder = find.descendant(
        of: searchField,
        matching: find.byType(EditableText),
      );
      await tester.tap(editableFinder);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
