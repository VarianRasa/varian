import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/document_conversion/document_conversion_models.dart';
import 'package:varian/features/canvas/presentation/widgets/document_conversion/document_conversion_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/pdf_viewer_screen.dart';
import '../../test_app.dart';

void main() {
  testWidgets('replaces conversion screen with PDF viewer on success', (
    tester,
  ) async {
    await tester.pumpWidget(
      testForuiApp(
        DocumentConversionScreen(
          payload: FilePayload(
            fileName: 'report.docx',
            fileExtension: 'docx',
            fileSizeText: '1 MB',
          ),
          service: _SuccessService(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(PdfViewerScreen), findsOneWidget);
    final viewer = tester.widget<PdfViewerScreen>(find.byType(PdfViewerScreen));
    expect(viewer.payload.fileName, 'report.pdf');
    expect(viewer.payload.localPath, 'cached.pdf');
    expect(viewer.payload.base64Data, isNull);
  });

  testWidgets('shows retry and external fallback on failure', (tester) async {
    await tester.pumpWidget(
      testForuiApp(
        DocumentConversionScreen(
          payload: FilePayload(fileName: 'report.docx', fileExtension: 'docx'),
          service: _FailureService(),
        ),
      ),
    );

    await tester.pump();

    expect(find.text('Document preview unavailable'), findsOneWidget);
    expect(find.text('RETRY'), findsOneWidget);
    expect(find.text('OPEN EXTERNALLY'), findsOneWidget);
  });
}

class _SuccessService implements DocumentConversionService {
  @override
  Future<DocumentConversionResult> convertToPdf(FilePayload payload) async =>
      const DocumentConversionResult(pdfPath: 'cached.pdf', fromCache: true);
}

class _FailureService implements DocumentConversionService {
  @override
  Future<DocumentConversionResult> convertToPdf(FilePayload payload) {
    throw const DocumentConversionFailure(
      DocumentConversionFailureCode.converterUnavailable,
      'LibreOffice is unavailable.',
    );
  }
}
