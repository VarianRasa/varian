import 'package:varian/domain/models/node_payload.dart';

enum DocumentConversionFailureCode {
  missingSource,
  invalidSource,
  unsupportedExtension,
  converterUnavailable,
  timeout,
  processFailure,
  invalidPdf,
  unsupportedPlatform,
}

class DocumentConversionFailure implements Exception {
  const DocumentConversionFailure(this.code, this.message);

  final DocumentConversionFailureCode code;
  final String message;

  @override
  String toString() => message;
}

abstract interface class DocumentConversionService {
  Future<DocumentConversionResult> convertToPdf(FilePayload payload);
}

class DocumentConversionResult {
  const DocumentConversionResult({
    required this.pdfPath,
    this.fromCache = false,
  });

  final String pdfPath;
  final bool fromCache;
}
