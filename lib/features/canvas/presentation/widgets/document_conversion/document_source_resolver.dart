import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/document_conversion/document_conversion_models.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/file_preview_type.dart';

const maxDocumentPreviewBytes = 100 * 1024 * 1024;

class ResolvedDocumentSource {
  const ResolvedDocumentSource({required this.bytes, required this.extension});

  final Uint8List bytes;
  final String extension;
}

typedef LocalDocumentReader = Future<Uint8List?> Function(String path);
typedef RemoteDocumentReader = Future<Uint8List?> Function(Uri uri);

Future<ResolvedDocumentSource> resolveDocumentSource(
  FilePayload payload, {
  LocalDocumentReader? readLocal,
  RemoteDocumentReader? readRemote,
  int maxBytes = maxDocumentPreviewBytes,
}) async {
  final extension = normalizedFileExtension(payload);
  if (!const {
    'doc',
    'docx',
    'rtf',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
    'odt',
    'ods',
    'odp',
  }.contains(extension)) {
    throw const DocumentConversionFailure(
      DocumentConversionFailureCode.unsupportedExtension,
      'This document format is not supported.',
    );
  }

  Uint8List? bytes;
  final encoded = payload.base64Data?.trim();
  if (encoded != null && encoded.isNotEmpty) {
    try {
      final data = encoded.contains(',')
          ? encoded.substring(encoded.indexOf(',') + 1)
          : encoded;
      bytes = base64Decode(data);
    } catch (_) {}
  }
  final path = payload.localPath?.trim();
  if (bytes == null && path != null && path.isNotEmpty && readLocal != null) {
    bytes = await readLocal(path);
  }
  final uri = validDocumentRemoteUri(payload.remoteUrl);
  if (bytes == null && uri != null) {
    bytes = await (readRemote ?? _readRemote)(uri);
  }
  if (bytes == null || bytes.isEmpty) {
    throw const DocumentConversionFailure(
      DocumentConversionFailureCode.missingSource,
      'No usable document source was found.',
    );
  }
  if (bytes.length > maxBytes) {
    throw const DocumentConversionFailure(
      DocumentConversionFailureCode.invalidSource,
      'The document is too large to preview.',
    );
  }
  return ResolvedDocumentSource(bytes: bytes, extension: extension);
}

Uri? validDocumentRemoteUri(String? value) {
  final uri = Uri.tryParse(value?.trim() ?? '');
  if (uri == null ||
      !uri.hasAuthority ||
      (uri.scheme != 'http' && uri.scheme != 'https')) {
    return null;
  }
  return uri;
}

Future<Uint8List?> _readRemote(Uri uri) async {
  final response = await http.get(uri);
  if (response.statusCode < 200 || response.statusCode >= 300) return null;
  return response.bodyBytes;
}
