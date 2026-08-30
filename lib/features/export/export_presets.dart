import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/rendering.dart';

import '../../domain/models/document.dart';
import 'export_service.dart';

enum ExportPresetFormat { json, svg, png, markdown, plainText, pdf }

/// A typed result from one of the document export presets.
///
/// Text formats expose [text], while binary formats expose [bytes]. The
/// [data] getter keeps file-writing integrations format agnostic without
/// changing the existing exporter APIs.
class ExportPresetResult {
  final ExportPreset preset;
  final String? text;
  final Uint8List? bytes;

  const ExportPresetResult.text(this.preset, this.text) : bytes = null;

  const ExportPresetResult.bytes(this.preset, this.bytes) : text = null;

  bool get isBinary => bytes != null;

  Uint8List get data {
    final binary = bytes;
    if (binary != null) return binary;
    return Uint8List.fromList(utf8.encode(text ?? ''));
  }
}

/// A stable, user-facing export option backed by [ExportService].
class ExportPreset {
  final String id;
  final String label;
  final String extension;
  final String mimeType;
  final ExportPresetFormat format;

  const ExportPreset({
    required this.id,
    required this.label,
    required this.extension,
    required this.mimeType,
    required this.format,
  });

  bool get isBinary =>
      format == ExportPresetFormat.png || format == ExportPresetFormat.pdf;

  bool get requiresRenderBoundary => format == ExportPresetFormat.png;

  /// Runs the existing exporter selected by this preset.
  ///
  /// PNG capture retains [ExportService.capturePng]'s nullable failure result.
  /// A render boundary is required only for PNG; all other formats use the
  /// document-only exporters.
  Future<ExportPresetResult?> export(
    CanvasDocument document, {
    RenderRepaintBoundary? boundary,
  }) async {
    switch (format) {
      case ExportPresetFormat.json:
        return ExportPresetResult.text(
          this,
          ExportService.exportNativeJson(document),
        );
      case ExportPresetFormat.svg:
        return ExportPresetResult.text(
          this,
          ExportService.exportVectorSvg(document),
        );
      case ExportPresetFormat.png:
        if (boundary == null) {
          throw ArgumentError.value(
            boundary,
            'boundary',
            'PNG export requires a RenderRepaintBoundary.',
          );
        }
        final bytes = await ExportService.capturePng(boundary);
        return bytes == null ? null : ExportPresetResult.bytes(this, bytes);
      case ExportPresetFormat.markdown:
        return ExportPresetResult.text(
          this,
          ExportService.exportMarkdown(document),
        );
      case ExportPresetFormat.plainText:
        return ExportPresetResult.text(
          this,
          ExportService.exportPlainText(document),
        );
      case ExportPresetFormat.pdf:
        return ExportPresetResult.bytes(
          this,
          ExportService.exportMultiPagePdf(document),
        );
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ExportPreset && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'ExportPreset($id)';
}

/// Canonical export presets used by the canvas and other integrations.
class ExportPresetRegistry {
  ExportPresetRegistry._();

  static const json = ExportPreset(
    id: 'json',
    label: 'Export JSON',
    extension: 'json',
    mimeType: 'application/json',
    format: ExportPresetFormat.json,
  );
  static const svg = ExportPreset(
    id: 'svg',
    label: 'Export SVG Vector',
    extension: 'svg',
    mimeType: 'image/svg+xml',
    format: ExportPresetFormat.svg,
  );
  static const png = ExportPreset(
    id: 'png',
    label: 'Export PNG Image',
    extension: 'png',
    mimeType: 'image/png',
    format: ExportPresetFormat.png,
  );
  static const markdown = ExportPreset(
    id: 'markdown',
    label: 'Export Markdown',
    extension: 'md',
    mimeType: 'text/markdown',
    format: ExportPresetFormat.markdown,
  );
  static const plainText = ExportPreset(
    id: 'text',
    label: 'Export Plain Text',
    extension: 'txt',
    mimeType: 'text/plain',
    format: ExportPresetFormat.plainText,
  );
  static const pdf = ExportPreset(
    id: 'pdf',
    label: 'Export PDF Document',
    extension: 'pdf',
    mimeType: 'application/pdf',
    format: ExportPresetFormat.pdf,
  );

  static const List<ExportPreset> all = [
    svg,
    png,
    markdown,
    plainText,
    json,
    pdf,
  ];

  static ExportPreset? lookup(String id) {
    final normalized = id.trim().toLowerCase();
    for (final preset in all) {
      if (preset.id == normalized) return preset;
    }
    return null;
  }

  static ExportPreset? byFormat(ExportPresetFormat format) {
    for (final preset in all) {
      if (preset.format == format) return preset;
    }
    return null;
  }

  static ExportPreset require(String id) {
    final preset = lookup(id);
    if (preset == null) {
      throw ArgumentError.value(id, 'id', 'Unknown export preset.');
    }
    return preset;
  }
}
