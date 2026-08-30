import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/pdf/pdf_annotation_layer.dart';
import 'package:varian/features/canvas/presentation/widgets/pdf/pdf_search_bar.dart';
import 'package:varian/features/canvas/presentation/widgets/pdf/pdf_sidebar.dart';
import 'package:varian/features/canvas/presentation/widgets/pdf_viewer_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PDF Acrobat Suite Tests', () {
    test('PdfAnnotation models creation and copyWith', () {
      final note = PdfStickyNote(
        id: 'note-1',
        pageNumber: 2,
        relativePosition: const Offset(0.4, 0.6),
        text: 'Review this paragraph',
        color: Colors.amber,
        createdAt: DateTime.now(),
      );

      expect(note.id, equals('note-1'));
      expect(note.pageNumber, equals(2));
      expect(note.text, equals('Review this paragraph'));

      final updated = note.copyWith(text: 'Updated comment');
      expect(updated.text, equals('Updated comment'));
      expect(updated.pageNumber, equals(2));

      const stroke = PdfStroke(
        id: 'stroke-1',
        pageNumber: 2,
        relativePoints: [Offset(0.1, 0.1), Offset(0.2, 0.2)],
        color: Colors.red,
        strokeWidth: 2.0,
        isHighlighter: false,
      );
      expect(stroke.relativePoints.length, equals(2));
      expect(stroke.isHighlighter, isFalse);
    });

    testWidgets(
      'PdfAnnotationPainter paints strokes and current stroke without throwing',
      (tester) async {
        final painter = PdfAnnotationPainter(
          strokes: const [
            PdfStroke(
              id: 'stroke-1',
              pageNumber: 1,
              relativePoints: [Offset(0.1, 0.1), Offset(0.2, 0.2)],
              color: Colors.blue,
              strokeWidth: 3.0,
            ),
            PdfStroke(
              id: 'stroke-2',
              pageNumber: 1,
              relativePoints: [Offset(0.3, 0.3), Offset(0.4, 0.4)],
              color: Colors.yellow,
              strokeWidth: 14.0,
              isHighlighter: true,
            ),
          ],
          pageSize: const Size(200, 200),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CustomPaint(size: const Size(200, 200), painter: painter),
            ),
          ),
        );

        expect(find.byType(CustomPaint), findsWidgets);
      },
    );

    testWidgets(
      'PdfSearchBar renders and triggers search interaction correctly',
      (tester) async {
        final controller = PdfViewerController();
        final textSearcher = PdfTextSearcher(controller);
        bool closed = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PdfSearchBar(
                textSearcher: textSearcher,
                onClose: () => closed = true,
                isDarkTheme: true,
              ),
            ),
          ),
        );

        expect(find.byIcon(Icons.search), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'evaluation');
        await tester.pump();

        await tester.tap(find.byTooltip('Close Search (Esc)'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(closed, isTrue);

        textSearcher.dispose();
      },
    );

    testWidgets('PdfSidebar renders tabs and handles tab switching', (
      tester,
    ) async {
      final controller = PdfViewerController();
      PdfSidebarTab activeTab = PdfSidebarTab.thumbnails;

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: SizedBox(
                  width: 300,
                  height: 900,
                  child: PdfSidebar(
                    pdfController: controller,
                    activeTab: activeTab,
                    onTabChanged: (tab) => setState(() => activeTab = tab),
                    outlineNodes: null,
                    stickyNotes: [
                      PdfStickyNote(
                        id: 'note-1',
                        pageNumber: 1,
                        relativePosition: const Offset(0.5, 0.5),
                        text: 'Test note content',
                        color: Colors.orange,
                        createdAt: DateTime.now(),
                      ),
                    ],
                    currentPage: 1,
                    pageCount: 3,
                    isDarkTheme: true,
                    onClose: () {},
                    onPageSelected: (_) {},
                    onDestSelected: (_) {},
                    onNoteSelected: (_) {},
                    onNoteDeleted: (_) {},
                  ),
                ),
              );
            },
          ),
        ),
      );

      expect(find.text('Pages'), findsOneWidget);
      expect(find.text('Bookmarks'), findsOneWidget);
      expect(find.text('Notes'), findsOneWidget);

      // Thumbnails tab shows page items
      expect(find.text('PAGE 1'), findsOneWidget);

      // Switch to Notes tab
      await tester.tap(find.text('Notes'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Test note content'), findsOneWidget);

      // Switch to Bookmarks tab
      await tester.tap(find.text('Bookmarks'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('No Bookmarks / Outline'), findsOneWidget);
    });

    testWidgets('PdfViewerScreen renders complete Acrobat UI suite', (
      tester,
    ) async {
      final payload = FilePayload(
        fileName: 'Skripsi_Heuristic_Evaluation.pdf',
        fileExtension: 'PDF',
        fileSizeText: '1.3 MB',
      );

      await tester.pumpWidget(
        MaterialApp(home: PdfViewerScreen(payload: payload)),
      );

      await tester.pump();

      // Check header details
      expect(find.text('Skripsi_Heuristic_Evaluation.pdf'), findsOneWidget);
      expect(find.text('PDF'), findsOneWidget);

      // Check Acrobat toolbar tool buttons
      expect(find.byTooltip('Hand Tool (Pan / Scroll)'), findsOneWidget);
      expect(find.byTooltip('Text Selection Tool (Copy Text)'), findsOneWidget);
      expect(find.byTooltip('Pen Draw Tool'), findsOneWidget);
      expect(find.byTooltip('Highlighter Tool'), findsOneWidget);
      expect(
        find.byTooltip('Sticky Note Tool (Click on page to place note)'),
        findsOneWidget,
      );
      expect(find.byTooltip('Rotate 90° Clockwise'), findsOneWidget);

      // Toggle search
      await tester.tap(find.byTooltip('Search Document (Ctrl + F)'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(PdfSearchBar), findsOneWidget);

      // Toggle sidebar
      await tester.tap(
        find.byTooltip('Show Navigation Panel (Thumbnails & Outline)'),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(PdfSidebar), findsOneWidget);
    });
  });
}
