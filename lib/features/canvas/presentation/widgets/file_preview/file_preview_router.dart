import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:open_file/open_file.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/pdf_annotation.dart';
import 'package:varian/features/canvas/presentation/widgets/document_conversion/document_conversion_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/file_preview_screen.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/file_preview_type.dart';
import 'package:varian/features/canvas/presentation/widgets/pdf_viewer_screen.dart';

typedef ExternalFileOpener =
    Future<bool> Function(String? localPath, Uri? remoteUri);

Future<void> openFilePreview(
  BuildContext context,
  FilePayload payload, {
  ExternalFileOpener? openExternal,
  ValueChanged<PdfAnnotationData>? onAnnotationsChanged,
}) async {
  final previewType = classifyFilePreview(payload);
  if (previewType == FilePreviewType.pdf) {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PdfViewerScreen(
          payload: payload,
          onAnnotationsChanged: onAnnotationsChanged,
        ),
      ),
    );
    return;
  }
  if (previewType == FilePreviewType.document) {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DocumentConversionScreen(
          payload: payload,
          onAnnotationsChanged: onAnnotationsChanged,
        ),
      ),
    );
    return;
  }
  if (previewType != FilePreviewType.external) {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FilePreviewScreen(
          payload: payload,
          previewType: previewType,
          openExternal: openExternal,
        ),
      ),
    );
    return;
  }

  final path = payload.localPath?.trim();
  final remoteUri = _validRemoteUri(payload.remoteUrl);
  final opened = await (openExternal ?? _openExternal)(path, remoteUri);
  if (!opened && context.mounted) {
    showUiToast(
      context,
      'No usable file source was found.',
      variant: UiToastVariant.error,
    );
  }
}

Uri? _validRemoteUri(String? value) {
  final uri = Uri.tryParse(value?.trim() ?? '');
  if (uri == null ||
      !uri.hasAuthority ||
      (uri.scheme != 'http' && uri.scheme != 'https')) {
    return null;
  }
  return uri;
}

Future<bool> _openExternal(String? localPath, Uri? remoteUri) async {
  try {
    if (!kIsWeb && localPath != null && localPath.isNotEmpty) {
      return (await OpenFile.open(localPath)).type == ResultType.done;
    }
    return remoteUri != null &&
        await launchUrl(remoteUri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
