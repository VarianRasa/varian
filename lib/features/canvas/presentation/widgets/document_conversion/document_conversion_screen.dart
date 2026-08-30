import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:open_file/open_file.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/pdf_annotation.dart';
import 'package:varian/features/canvas/presentation/widgets/document_conversion/document_conversion_models.dart';
import 'package:varian/features/canvas/presentation/widgets/document_conversion/document_conversion_service.dart';
import 'package:varian/features/canvas/presentation/widgets/document_conversion/document_source_resolver.dart';
import 'package:varian/features/canvas/presentation/widgets/pdf_viewer_screen.dart';

class DocumentConversionScreen extends StatefulWidget {
  const DocumentConversionScreen({
    super.key,
    required this.payload,
    this.service,
    this.onAnnotationsChanged,
  });

  final FilePayload payload;
  final DocumentConversionService? service;
  final ValueChanged<PdfAnnotationData>? onAnnotationsChanged;

  @override
  State<DocumentConversionScreen> createState() =>
      _DocumentConversionScreenState();
}

class _DocumentConversionScreenState extends State<DocumentConversionScreen> {
  String _status = 'Preparing document preview…';
  DocumentConversionFailure? _failure;

  @override
  void initState() {
    super.initState();
    _convert();
  }

  Future<void> _convert() async {
    setState(() {
      _failure = null;
      _status = 'Converting document with LibreOffice…';
    });
    try {
      final result = await (widget.service ?? createDocumentConversionService())
          .convertToPdf(widget.payload);
      if (!mounted) return;
      final name = widget.payload.fileName;
      final dot = name.lastIndexOf('.');
      final pdfName = '${dot > 0 ? name.substring(0, dot) : name}.pdf';
      await Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(
          builder: (_) => PdfViewerScreen(
            payload: FilePayload(
              fileName: pdfName,
              fileExtension: 'pdf',
              fileSizeText: widget.payload.fileSizeText,
              localPath: result.pdfPath,
              pdfAnnotations: widget.payload.pdfAnnotations,
            ),
            onAnnotationsChanged: widget.onAnnotationsChanged,
          ),
        ),
      );
    } on DocumentConversionFailure catch (failure) {
      if (mounted) setState(() => _failure = failure);
    } catch (_) {
      if (mounted) {
        setState(
          () => _failure = const DocumentConversionFailure(
            DocumentConversionFailureCode.processFailure,
            'The document could not be converted.',
          ),
        );
      }
    }
  }

  Future<void> _openExternal() async {
    final path = widget.payload.localPath?.trim();
    if (path != null && path.isNotEmpty) {
      await OpenFile.open(path);
      return;
    }
    final uri = validDocumentRemoteUri(widget.payload.remoteUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return UiPageScaffold(
      title: Text(widget.payload.fileName),
      leading: UiIconButton(
        icon: Icons.arrow_back,
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: _failure == null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const FCircularProgress(
                      semanticsLabel: 'Converting document',
                    ),
                    const SizedBox(height: 20),
                    Text(_status),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 64,
                      color: tokens.textMuted,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Document preview unavailable',
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(_failure!.message, textAlign: TextAlign.center),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        UiButton(
                          onPressed: _convert,
                          prefix: const Icon(Icons.refresh),
                          child: const Text('RETRY'),
                        ),
                        UiButton(
                          onPressed: _openExternal,
                          variant: FButtonVariant.outline,
                          prefix: const Icon(Icons.open_in_new),
                          child: const Text('OPEN EXTERNALLY'),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
