import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/document_conversion/document_conversion_models.dart';

DocumentConversionService createDocumentConversionService() =>
    _UnsupportedDocumentConversionService();

class _UnsupportedDocumentConversionService
    implements DocumentConversionService {
  @override
  Future<DocumentConversionResult> convertToPdf(FilePayload payload) {
    throw const DocumentConversionFailure(
      DocumentConversionFailureCode.unsupportedPlatform,
      'Document conversion is unavailable on this platform.',
    );
  }
}
