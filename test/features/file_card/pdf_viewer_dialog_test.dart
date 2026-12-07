import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/transient_file_source_resolver.dart';
import 'package:varian/features/canvas/presentation/widgets/pdf_viewer_dialog.dart';

void main() {
  Future<void> mountDialog(
    WidgetTester tester,
    Size viewport, {
    String fileName = 'local-fixture.pdf',
    String fileSizeText = '12 KB',
  }) async {
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => PdfViewerDialog(
                  payload: FilePayload(
                    fileName: fileName,
                    fileExtension: 'PDF',
                    fileSizeText: fileSizeText,
                  ),
                ),
              ),
              child: const Text('Open local PDF fixture'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open local PDF fixture'));
    await tester.pumpAndSettle();
  }

  testWidgets('compact PDF dialog wraps actions below file details', (
    tester,
  ) async {
    await mountDialog(tester, const Size(360, 640));

    expect(find.text('local-fixture.pdf'), findsOneWidget);
    expect(find.text('No PDF source data found.'), findsOneWidget);
    final fileName = tester.getRect(find.text('local-fixture.pdf'));
    final closeAction = tester.getRect(find.byTooltip('Close'));
    expect(closeAction.top, greaterThan(fileName.bottom));
    expect(closeAction.right, lessThanOrEqualTo(360));
    expect(find.byTooltip('Switch to Continuous Scroll'), findsOneWidget);
    expect(find.byTooltip('Open in External Application'), findsOneWidget);
    expect(find.byTooltip('Switch to Light Theme'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide PDF dialog keeps header actions beside file details', (
    tester,
  ) async {
    await mountDialog(tester, const Size(1100, 800));

    expect(find.text('local-fixture.pdf'), findsOneWidget);
    expect(find.text('No PDF source data found.'), findsOneWidget);
    final fileName = tester.getRect(find.text('local-fixture.pdf'));
    final closeAction = tester.getRect(find.byTooltip('Close'));
    expect(closeAction.left, greaterThan(fileName.right));
    expect(closeAction.right, lessThanOrEqualTo(1100));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Switch to Light Theme'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Switch to Dark Theme'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(PdfViewerDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PDF dialog keeps full long file details available', (
    tester,
  ) async {
    const fileName =
        'Quarterly_Research_Findings_With_Detailed_Review_Notes_And_Citations.pdf';
    const fileSize = '12.8 MB, imported from a shared workspace';
    await mountDialog(
      tester,
      const Size(360, 640),
      fileName: fileName,
      fileSizeText: fileSize,
    );

    expect(find.byTooltip(fileName), findsOneWidget);
    expect(find.byTooltip('$fileSize • PDF Viewer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PDF dialog exposes full long load errors', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const failure =
        'The local workspace file source failed while reading the complete document artifact and requires a fresh local file reference.';
    const fullError = 'Failed to load PDF bytes: Bad state: $failure';

    await tester.pumpWidget(
      MaterialApp(
        home: PdfViewerDialog(
          payload: FilePayload(
            fileName: 'local-fixture.pdf',
            fileExtension: 'PDF',
            storagePath: 'workspace/document.pdf',
          ),
          sourceResolver: TransientFileSourceResolver(
            projectId: 'local-project',
            storageReader:
                ({
                  required projectId,
                  required storagePath,
                  required source,
                  required expectedUserId,
                  required maxBytes,
                }) async {
                  throw StateError(failure);
                },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip(fullError), findsOneWidget);
    expect(find.text(fullError), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
