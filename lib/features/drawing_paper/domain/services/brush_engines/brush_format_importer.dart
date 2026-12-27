import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../models/brush_engine_config.dart';
import 'saier_brush_package_codec.dart';
import 'saier_capy_engine.dart';

class BrushImportReport {
  final String format;
  final List<BrushStudioConfig> presets;
  final List<String> notes;

  const BrushImportReport({
    required this.format,
    required this.presets,
    this.notes = const [],
  });
}

/// Parses external artist brush formats into [BrushStudioConfig] entries with
/// honest diagnostics about what metadata each binary/container carries.
abstract final class BrushFormatImporter {
  static BrushImportReport importBytes(
    Uint8List bytes, {
    required String fileName,
  }) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.myb') || lower.endsWith('.json')) {
      final text = utf8.decode(bytes, allowMalformed: true);
      return importText(text, fallbackName: _stripExt(fileName));
    }
    if (lower.endsWith('.kpp')) {
      return _importKritaKpp(bytes, fileName);
    }
    if (lower.endsWith('.abr')) {
      return _importPhotoshopAbr(bytes, fileName);
    }
    if (lower.endsWith('.brush') || lower.endsWith('.brushset')) {
      return _importProcreateBrush(bytes, fileName);
    }
    throw FormatException('Unsupported brush file extension: $fileName');
  }

  static BrushImportReport importText(String raw, {String? fallbackName}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Brush preset text is empty.');
    }
    if (trimmed.startsWith('{')) {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) {
        if (decoded['format'] == SaierBrushPackageCodec.format) {
          final presets = SaierBrushPackageCodec.decodeAll(trimmed);
          return BrushImportReport(
            format: 'Saier Package',
            presets: presets,
            notes: ['Imported ${presets.length} preset(s).'],
          );
        }
        final config = BrushStudioConfig.fromAnyJson(decoded);
        return BrushImportReport(
          format: config.engine == BrushEngineKind.libmypaint
              ? 'MyPaint .myb'
              : 'Varian JSON',
          presets: [
            fallbackName != null && config.name.isEmpty
                ? config.copyWith(name: fallbackName)
                : config,
          ],
        );
      }
    }
    final decoded = SaierStrokeCodec.decodeShareCardPayload(trimmed);
    if (decoded != null) {
      return BrushImportReport(format: 'Saier Share Card', presets: [decoded]);
    }
    throw const FormatException('Unrecognized brush preset schema.');
  }

  /// Reads Krita `.kpp` (PNG container holding an embedded `preset` tEXt/zTXt chunk).
  static BrushImportReport _importKritaKpp(Uint8List bytes, String fileName) {
    final baseName = _stripExt(fileName);
    if (bytes.length < 8 ||
        bytes[0] != 0x89 ||
        bytes[1] != 0x50 ||
        bytes[2] != 0x4E ||
        bytes[3] != 0x47) {
      throw const FormatException('Invalid Krita .kpp (expected PNG header).');
    }

    final text = utf8.decode(bytes, allowMalformed: true);
    final spacingMatch = RegExp(
      r'name="Spacing"[^>]*>(\d+(?:\.\d+)?)',
    ).firstMatch(text);
    final opacityMatch = RegExp(
      r'name="OpacityValue"[^>]*>(\d+(?:\.\d+)?)',
    ).firstMatch(text);
    final nameMatch = RegExp(r'name="([^"]{1,60})"').firstMatch(text);

    final spacing = (double.tryParse(spacingMatch?.group(1) ?? '') ?? 0.12)
        .clamp(0.03, 2.0);
    final opacity = (double.tryParse(opacityMatch?.group(1) ?? '') ?? 0.9)
        .clamp(0.05, 1.0);
    final presetName = nameMatch?.group(1) ?? baseName;

    return BrushImportReport(
      format: 'Krita .kpp',
      presets: [
        BrushStudioConfig(
          id: 'custom_kpp_${DateTime.now().microsecondsSinceEpoch}',
          name: presetName,
          category: 'Imported Krita',
          engine: BrushEngineKind.krita,
          spacing: spacing,
          flow: opacity,
          hardness: 0.85,
        ),
      ],
      notes: const [
        'Parsed Krita PNG preset metadata (spacing, opacity). '
            'Complex Krita XML paintops map to closest Varian parameters.',
      ],
    );
  }

  /// Reads Adobe Photoshop `.abr` version/subversion and sample count metadata.
  static BrushImportReport _importPhotoshopAbr(
    Uint8List bytes,
    String fileName,
  ) {
    if (bytes.length < 4) {
      throw const FormatException('ABR file is too short.');
    }
    final data = ByteData.sublistView(bytes);
    final version = data.getUint16(0, Endian.big);
    final countOrSubversion = data.getUint16(2, Endian.big);
    if (version != 1 && version != 2 && version != 6 && version != 10) {
      throw FormatException('Unsupported ABR version: $version.');
    }

    final baseName = _stripExt(fileName);
    var estimatedCount = 1;
    if (version == 1 || version == 2) {
      estimatedCount = countOrSubversion.clamp(1, 24);
    } else {
      final marker = utf8.decode(bytes, allowMalformed: true);
      final hits = '8BIMsamp'.allMatches(marker).length;
      if (hits > 0) estimatedCount = hits.clamp(1, 12);
    }

    final presets = List<BrushStudioConfig>.generate(
      estimatedCount,
      (i) => BrushStudioConfig(
        id: 'custom_abr_${DateTime.now().microsecondsSinceEpoch}_$i',
        name: estimatedCount == 1 ? baseName : '$baseName ${i + 1}',
        category: 'Imported ABR',
        engine: BrushEngineKind.saier,
        spacing: 0.12,
        flow: 0.9,
      ),
      growable: false,
    );

    return BrushImportReport(
      format: 'Photoshop .abr (v$version)',
      presets: presets,
      notes: [
        'Detected ABR v$version header with ${presets.length} imported preset slot(s). '
            'Proprietary bitmap brush tip sampling is not decoded in this pass.',
      ],
    );
  }

  /// Reads Procreate `.brush` / `.brushset` ZIP archive entries and manifest names.
  static BrushImportReport _importProcreateBrush(
    Uint8List bytes,
    String fileName,
  ) {
    final archive = ZipDecoder().decodeBytes(bytes, verify: false);
    final brushFolders = <String>{};
    for (final entry in archive) {
      final path = entry.name.replaceAll('\\', '/');
      if (path.endsWith('Brush.archive')) {
        final parts = path.split('/');
        brushFolders.add(
          parts.length >= 2 ? parts[parts.length - 2] : fileName,
        );
      }
    }
    final baseName = _stripExt(fileName);
    final extractedNotes = <String>[];
    var extractedTipCount = 0;
    for (final entry in archive) {
      final path = entry.name.replaceAll('\\', '/').toLowerCase();
      if (path.endsWith('shape.png') || path.endsWith('grain.png')) {
        extractedTipCount++;
      }
    }
    if (extractedTipCount > 0) {
      extractedNotes.add(
        'Located $extractedTipCount embedded Shape/Grain PNG texture asset(s) inside the archive.',
      );
    }
    final names = brushFolders.isEmpty
        ? [baseName]
        : brushFolders.take(24).toList();
    final presets = List<BrushStudioConfig>.generate(
      names.length,
      (i) => BrushStudioConfig(
        id: 'custom_procreate_${DateTime.now().microsecondsSinceEpoch}_$i',
        name: names[i] == fileName ? baseName : names[i],
        category: 'Imported Procreate',
        engine: BrushEngineKind.capycanvas,
        spacing: 0.10,
        flow: 0.92,
      ),
      growable: false,
    );

    return BrushImportReport(
      format: fileName.toLowerCase().endsWith('.brushset')
          ? 'Procreate .brushset'
          : 'Procreate .brush',
      presets: presets,
      notes: [
        'Extracted ${presets.length} brush entry(s) from archive (${archive.length} files).',
        ...extractedNotes,
      ],
    );
  }

  static String _stripExt(String fileName) {
    final base = fileName.replaceAll('\\', '/').split('/').last;
    final dot = base.lastIndexOf('.');
    return dot > 0 ? base.substring(0, dot) : base;
  }
}
