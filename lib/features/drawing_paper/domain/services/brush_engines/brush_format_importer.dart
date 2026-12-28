import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:xml/xml.dart';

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
/// decoded tip/grain bitmap assets and honest diagnostics.
abstract final class BrushFormatImporter {
  static const int _maxAssetDimension = 512;
  static const int _maxAbrDimension = 4096;
  static const int _maxImportedPresets = 32;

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

  /// Reads Krita `.kpp` (PNG container holding an embedded `preset` tEXt/zTXt
  /// chunk plus the embedded brush tip/thumbnail PNG bitmap).
  static BrushImportReport _importKritaKpp(Uint8List bytes, String fileName) {
    final baseName = _stripExt(fileName);
    if (!_hasPngSignature(bytes)) {
      throw const FormatException('Invalid Krita .kpp (expected PNG header).');
    }

    final chunks = _parsePngTextChunks(bytes);
    final presetXml =
        chunks['preset'] ??
        chunks.values.firstWhere(
          (value) => value.contains('<Preset') || value.contains('Spacing'),
          orElse: () => utf8.decode(bytes, allowMalformed: true),
        );

    final parsedMeta = _parseKritaPresetXml(presetXml, fallbackName: baseName);
    final tipAsset = _decodeImageAsBitmapAsset(
      bytes,
      id: 'tip_kpp_${_stableTag(parsedMeta.name)}',
      name: '${parsedMeta.name} Tip',
      kind: 'tip',
    );

    final saier = tipAsset == null
        ? const SaierBrushConfig()
        : SaierBrushConfig(
            customTipBase64: tipAsset.data,
            customTipAssetId: tipAsset.id,
            tipAssets: [tipAsset],
          );

    final notes = <String>[
      'Parsed Krita PNG preset metadata (spacing=${parsedMeta.spacing.toStringAsFixed(2)}, '
          'opacity=${parsedMeta.opacity.toStringAsFixed(2)}'
          '${parsedMeta.size != null ? ', size=${parsedMeta.size!.toStringAsFixed(1)}px' : ''}).',
      if (tipAsset != null)
        'Decoded embedded Krita tip bitmap (${tipAsset.width}x${tipAsset.height} PNG).'
      else
        'No decodable PNG tip image was found in the .kpp container.',
    ];

    return BrushImportReport(
      format: 'Krita .kpp',
      presets: [
        BrushStudioConfig(
          id: 'custom_kpp_${DateTime.now().microsecondsSinceEpoch}',
          name: parsedMeta.name,
          category: 'Imported Krita',
          engine: BrushEngineKind.krita,
          spacing: parsedMeta.spacing,
          flow: parsedMeta.opacity,
          hardness: parsedMeta.hardness,
          roundness: parsedMeta.roundness,
          saier: saier,
        ),
      ],
      notes: notes,
    );
  }

  /// Reads Adobe Photoshop `.abr` (v1/v2 sampled & computed brushes, and v6/v10
  /// `8BIMsamp` sampled brush bitmaps with raw and PackBits RLE decoding).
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
    final parsed = (version == 1 || version == 2)
        ? _parseAbrV1V2(bytes, version: version, count: countOrSubversion)
        : _parseAbrV6V10(bytes, subversion: countOrSubversion);

    if (parsed.isNotEmpty) {
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final presets = <BrushStudioConfig>[];
      var decodedTipCount = 0;
      for (int i = 0; i < parsed.length && i < _maxImportedPresets; i++) {
        final sample = parsed[i];
        final brushName = sample.name.trim().isNotEmpty
            ? sample.name.trim()
            : (parsed.length == 1 ? baseName : '$baseName ${i + 1}');
        SaierBrushBitmapAsset? tipAsset;
        if (sample.grayscalePixels != null &&
            sample.width > 0 &&
            sample.height > 0) {
          tipAsset = _encodeGrayscaleAsTipAsset(
            sample.grayscalePixels!,
            width: sample.width,
            height: sample.height,
            id: 'tip_abr_${stamp}_$i',
            name: '$brushName Tip',
          );
          if (tipAsset != null) decodedTipCount++;
        }
        presets.add(
          BrushStudioConfig(
            id: 'custom_abr_${stamp}_$i',
            name: brushName,
            category: 'Imported ABR',
            engine: BrushEngineKind.saier,
            spacing: sample.spacing.clamp(0.03, 2.0),
            flow: 0.92,
            hardness: sample.hardness.clamp(0.05, 1.0),
            roundness: sample.roundness.clamp(0.1, 1.0),
            angle: sample.angle,
            saier: tipAsset == null
                ? SaierBrushConfig(
                    roundness: sample.roundness.clamp(0.1, 1.0),
                    angle: sample.angle,
                  )
                : SaierBrushConfig(
                    roundness: sample.roundness.clamp(0.1, 1.0),
                    angle: sample.angle,
                    customTipBase64: tipAsset.data,
                    customTipAssetId: tipAsset.id,
                    tipAssets: [tipAsset],
                  ),
          ),
        );
      }

      return BrushImportReport(
        format: 'Photoshop .abr (v$version)',
        presets: presets,
        notes: [
          'Decoded ${presets.length} ABR v$version brush preset(s) '
              '($decodedTipCount sampled bitmap tip(s)).',
        ],
      );
    }

    // Graceful header-only fallback for stub/truncated ABR payloads.
    var estimatedCount = 1;
    if (version == 1 || version == 2) {
      estimatedCount = countOrSubversion.clamp(1, 24);
    } else {
      final marker = utf8.decode(bytes, allowMalformed: true);
      final hits = '8BIMsamp'.allMatches(marker).length;
      if (hits > 0) estimatedCount = hits.clamp(1, 12);
    }
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final presets = List<BrushStudioConfig>.generate(
      estimatedCount,
      (i) => BrushStudioConfig(
        id: 'custom_abr_${stamp}_$i',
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
        'Detected ABR v$version header with ${presets.length} preset slot(s), '
            'but no full bitmap brush sample records were present.',
      ],
    );
  }

  static const int _maxZipEntries = 512;
  static const int _maxZipEntryBytes = 16 * 1024 * 1024;
  static const int _maxZipTotalBytes = 64 * 1024 * 1024;
  static const int _maxPngTextChunkBytes = 2 * 1024 * 1024;
  static const int _maxDecodeImageDimension = 4096;

  /// Reads Procreate `.brush` / `.brushset` ZIP archives, extracting real
  /// `Shape.png` & `Grain.png` bitmaps and `Brush.archive` (XML or `bplist00`)
  /// brush parameters.
  static BrushImportReport _importProcreateBrush(
    Uint8List bytes,
    String fileName,
  ) {
    if (bytes.length > _maxZipTotalBytes) {
      return BrushImportReport(
        format: 'Procreate .brushset',
        presets: const [],
        notes: const ['Brush archive exceeds maximum supported size (64 MiB).'],
      );
    }
    final archive = ZipDecoder().decodeBytes(bytes, verify: false);
    final baseName = _stripExt(fileName);
    final entriesByFolder = <String, Map<String, ArchiveFile>>{};
    ArchiveFile? brushsetPlist;
    var scannedEntries = 0;
    var cumulativeBytes = 0;

    for (final entry in archive) {
      if (!entry.isFile) continue;
      if (++scannedEntries > _maxZipEntries) break;
      if (entry.size < 0 || entry.size > _maxZipEntryBytes) continue;
      cumulativeBytes += entry.size;
      if (cumulativeBytes > _maxZipTotalBytes) break;
      final normalized = entry.name.replaceAll('\\', '/');
      if (normalized.startsWith('__MACOSX/')) continue;
      final slash = normalized.lastIndexOf('/');
      final folder = slash >= 0 ? normalized.substring(0, slash) : '';
      final leaf = (slash >= 0 ? normalized.substring(slash + 1) : normalized)
          .toLowerCase();
      if (folder.isEmpty && leaf == 'brushset.plist') {
        brushsetPlist = entry;
        continue;
      }
      if (leaf == 'brush.archive' ||
          leaf == 'shape.png' ||
          leaf == 'grain.png') {
        entriesByFolder.putIfAbsent(folder, () => {})[leaf] = entry;
      }
    }

    // Order brush folders according to brushset.plist when available.
    final orderedFolders = <String>[];
    if (brushsetPlist != null) {
      final plistBytes = _archiveBytes(brushsetPlist);
      final parsedRoot = _parsePlistMap(plistBytes);
      final listed = parsedRoot['brushes'];
      if (listed is List) {
        for (final item in listed) {
          final folderName = item?.toString();
          if (folderName != null &&
              entriesByFolder.containsKey(folderName) &&
              !orderedFolders.contains(folderName)) {
            orderedFolders.add(folderName);
          }
        }
      }
    }
    for (final folder in entriesByFolder.keys) {
      if (!orderedFolders.contains(folder)) {
        orderedFolders.add(folder);
      }
    }

    if (orderedFolders.isEmpty) {
      orderedFolders.add('');
    }

    final stamp = DateTime.now().microsecondsSinceEpoch;
    final presets = <BrushStudioConfig>[];
    var tipCount = 0;
    var grainCount = 0;
    var parsedArchiveCount = 0;

    for (int i = 0; i < orderedFolders.length && i < _maxImportedPresets; i++) {
      final folder = orderedFolders[i];
      final files = entriesByFolder[folder] ?? const <String, ArchiveFile>{};
      final fallbackFolderName = folder.isEmpty
          ? baseName
          : folder.split('/').last;

      Map<String, dynamic> archiveProps = const {};
      final archiveEntry = files['brush.archive'];
      if (archiveEntry != null) {
        archiveProps = _parsePlistMap(_archiveBytes(archiveEntry));
        if (archiveProps.isNotEmpty) parsedArchiveCount++;
      }

      final parsedName = _readStringProp(archiveProps, const [
        'name',
        'brushName',
        'title',
      ]);
      final brushName =
          (parsedName != null &&
              parsedName.trim().isNotEmpty &&
              parsedName.trim() != r'$null')
          ? parsedName.trim()
          : fallbackFolderName;

      final spacing =
          (_readDoubleProp(archiveProps, const [
                    'plotSpacing',
                    'spacing',
                    'Spacing',
                  ]) ??
                  0.10)
              .clamp(0.03, 2.0);
      final opacity =
          (_readDoubleProp(archiveProps, const [
                    'paintOpacity',
                    'maxOpacity',
                    'opacity',
                  ]) ??
                  0.92)
              .clamp(0.05, 1.0);
      final scatter =
          (_readDoubleProp(archiveProps, const [
                    'scatter',
                    'plotJitter',
                    'shapeScatter',
                    'jitter',
                  ]) ??
                  0.0)
              .clamp(0.0, 2.0);
      final taperStart =
          (_readDoubleProp(archiveProps, const [
                    'taperStartLength',
                    'taperSize',
                    'taper',
                  ]) ??
                  0.0)
              .clamp(0.0, 0.45);
      final taperEnd =
          (_readDoubleProp(archiveProps, const [
                    'taperEndLength',
                    'taperSize',
                    'taper',
                  ]) ??
                  taperStart)
              .clamp(0.0, 0.45);
      final grainDepth =
          (_readDoubleProp(archiveProps, const [
                    'textureDepth',
                    'grainDepth',
                    'texturizedGrainDepth',
                  ]) ??
                  0.45)
              .clamp(0.0, 1.0);
      final grainScale =
          (_readDoubleProp(archiveProps, const [
                    'textureScale',
                    'grainScale',
                    'textureZoom',
                  ]) ??
                  1.0)
              .clamp(0.1, 4.0);

      SaierBrushBitmapAsset? shapeAsset;
      final shapeEntry = files['shape.png'];
      if (shapeEntry != null) {
        shapeAsset = _decodeImageAsBitmapAsset(
          _archiveBytes(shapeEntry),
          id: 'tip_procreate_${stamp}_$i',
          name: '$brushName Shape',
          kind: 'tip',
        );
        if (shapeAsset != null) tipCount++;
      }

      SaierBrushBitmapAsset? grainAsset;
      final grainEntry = files['grain.png'];
      if (grainEntry != null) {
        grainAsset = _decodeImageAsBitmapAsset(
          _archiveBytes(grainEntry),
          id: 'grain_procreate_${stamp}_$i',
          name: '$brushName Grain',
          kind: 'paper',
        );
        if (grainAsset != null) grainCount++;
      }

      presets.add(
        BrushStudioConfig(
          id: 'custom_procreate_${stamp}_$i',
          name: brushName == fileName ? baseName : brushName,
          category: 'Imported Procreate',
          engine: BrushEngineKind.capycanvas,
          spacing: spacing,
          flow: opacity,
          scatter: scatter,
          saier: SaierBrushConfig(
            scatter: scatter,
            startTaper: taperStart,
            endTaper: taperEnd,
            customTipBase64: shapeAsset?.data,
            customTipAssetId: shapeAsset?.id,
            tipAssets: shapeAsset == null ? const [] : [shapeAsset],
            paperTextureAssetId: grainAsset?.id,
            paperTextureStrength: grainAsset != null ? grainDepth : 0.0,
            textureAssets: grainAsset == null ? const [] : [grainAsset],
          ),
          capy: CapyCanvasBrushConfig(
            textureAsset: grainAsset,
            textureScale: grainScale,
            textureDepth: grainAsset != null ? grainDepth : 0.0,
            taperStartLength: taperStart,
            taperEndLength: taperEnd,
            contactSpacing: spacing,
          ),
        ),
      );
    }

    return BrushImportReport(
      format: fileName.toLowerCase().endsWith('.brushset')
          ? 'Procreate .brushset'
          : 'Procreate .brush',
      presets: presets,
      notes: [
        'Extracted ${presets.length} brush entry(s) from archive (${archive.length} files).',
        if (parsedArchiveCount > 0)
          'Parsed $parsedArchiveCount Brush.archive parameter manifest(s).',
        if (tipCount > 0 || grainCount > 0)
          'Decoded $tipCount Shape tip(s) and $grainCount Grain texture asset(s).',
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Photoshop .abr binary decoders (v1/v2 & v6/v10 8BIMsamp)
  // ---------------------------------------------------------------------------

  static List<_AbrParsedBrush> _parseAbrV1V2(
    Uint8List bytes, {
    required int version,
    required int count,
  }) {
    if (bytes.length <= 4) return const [];
    final data = ByteData.sublistView(bytes);
    final results = <_AbrParsedBrush>[];
    var offset = 4;
    final limit = count.clamp(0, _maxImportedPresets);

    for (int i = 0; i < limit; i++) {
      if (offset + 6 > bytes.length) break;
      final brushType = data.getUint16(offset, Endian.big);
      final brushSize = data.getUint32(offset + 2, Endian.big);
      offset += 6;
      if (brushSize == 0 || offset + brushSize > bytes.length) break;

      final recordEnd = offset + brushSize;
      var cursor = offset;

      if (brushType == 1) {
        // Computed brush
        if (cursor + 6 <= recordEnd) {
          cursor += 4; // misc
          final spacingPct = data.getUint16(cursor, Endian.big);
          cursor += 2;
          var name = '';
          if (version == 2 && cursor + 4 <= recordEnd) {
            final nameRes = _readUtf16BeString(bytes, data, cursor, recordEnd);
            name = nameRes.value;
            cursor = nameRes.nextOffset;
          }
          var roundness = 1.0;
          var angle = 0.0;
          var hardness = 0.85;
          if (cursor + 8 <= recordEnd) {
            cursor += 2; // diameter
            roundness = (data.getUint16(cursor, Endian.big) / 100.0).clamp(
              0.1,
              1.0,
            );
            angle = data.getInt16(cursor + 2, Endian.big).toDouble();
            hardness = (data.getUint16(cursor + 4, Endian.big) / 100.0).clamp(
              0.05,
              1.0,
            );
          }
          results.add(
            _AbrParsedBrush(
              name: name,
              spacing: spacingPct > 0 ? (spacingPct / 100.0) : 0.12,
              roundness: roundness,
              angle: angle,
              hardness: hardness,
            ),
          );
        }
      } else if (brushType == 2) {
        // Sampled bitmap brush
        if (cursor + 6 <= recordEnd) {
          cursor += 4; // misc
          final spacingPct = data.getUint16(cursor, Endian.big);
          cursor += 2;
          var name = '';
          if (version == 2 && cursor + 4 <= recordEnd) {
            final nameRes = _readUtf16BeString(bytes, data, cursor, recordEnd);
            name = nameRes.value;
            cursor = nameRes.nextOffset;
          }
          if (cursor + 1 + 8 + 16 + 2 + 1 <= recordEnd) {
            cursor += 1; // antialias byte
            final top16 = data.getInt16(cursor, Endian.big);
            final left16 = data.getInt16(cursor + 2, Endian.big);
            final bottom16 = data.getInt16(cursor + 4, Endian.big);
            final right16 = data.getInt16(cursor + 6, Endian.big);
            cursor += 8;

            final top32 = data.getInt32(cursor, Endian.big);
            final left32 = data.getInt32(cursor + 4, Endian.big);
            final bottom32 = data.getInt32(cursor + 8, Endian.big);
            final right32 = data.getInt32(cursor + 12, Endian.big);
            cursor += 16;

            final depth = data.getUint16(cursor, Endian.big);
            final compression = bytes[cursor + 2];
            cursor += 3;

            var width = right32 - left32;
            var height = bottom32 - top32;
            if (width <= 0 ||
                height <= 0 ||
                width > _maxAbrDimension ||
                height > _maxAbrDimension) {
              width = right16 - left16;
              height = bottom16 - top16;
            }

            final pixels = _decodeAbrSamplePixels(
              bytes,
              data,
              pixelStart: cursor,
              pixelEnd: recordEnd,
              width: width,
              height: height,
              depth: depth,
              compression: compression,
            );
            if (pixels != null) {
              results.add(
                _AbrParsedBrush(
                  name: name,
                  spacing: spacingPct > 0 ? (spacingPct / 100.0) : 0.12,
                  width: width,
                  height: height,
                  grayscalePixels: pixels,
                ),
              );
            }
          }
        }
      }

      offset = recordEnd;
    }

    return results;
  }

  static List<_AbrParsedBrush> _parseAbrV6V10(
    Uint8List bytes, {
    required int subversion,
  }) {
    if (bytes.length < 16) return const [];
    final data = ByteData.sublistView(bytes);
    final results = <_AbrParsedBrush>[];
    final descNames = <String>[];
    final descSpacings = <double>[];

    var offset = 4;
    while (offset + 12 <= bytes.length) {
      final sig = ascii.decode(
        bytes.sublist(offset, offset + 4),
        allowInvalid: true,
      );
      if (sig != '8BIM') {
        offset++;
        continue;
      }
      final tag = ascii.decode(
        bytes.sublist(offset + 4, offset + 8),
        allowInvalid: true,
      );
      final sectionLen = data.getUint32(offset + 8, Endian.big);
      final sectionStart = offset + 12;
      final sectionEnd = math.min(bytes.length, sectionStart + sectionLen);

      if (tag == 'desc') {
        _extractAbrDescMetadata(
          bytes,
          data,
          sectionStart,
          sectionEnd,
          descNames,
          descSpacings,
        );
      } else if (tag == 'samp') {
        _parseAbrSampSection(
          bytes,
          data,
          sectionStart: sectionStart,
          sectionEnd: sectionEnd,
          subversion: subversion,
          results: results,
        );
      }

      final paddedLen = (sectionLen + 3) & ~3;
      offset = sectionStart + paddedLen;
    }

    // Apply parsed descriptor names & spacings in order if samples lack names.
    for (int i = 0; i < results.length; i++) {
      final current = results[i];
      final betterName = i < descNames.length && descNames[i].isNotEmpty
          ? descNames[i]
          : current.name;
      final betterSpacing = i < descSpacings.length
          ? descSpacings[i]
          : current.spacing;
      if (betterName != current.name || betterSpacing != current.spacing) {
        results[i] = _AbrParsedBrush(
          name: betterName,
          spacing: betterSpacing,
          width: current.width,
          height: current.height,
          grayscalePixels: current.grayscalePixels,
          roundness: current.roundness,
          angle: current.angle,
          hardness: current.hardness,
        );
      }
    }

    return results;
  }

  static void _parseAbrSampSection(
    Uint8List bytes,
    ByteData data, {
    required int sectionStart,
    required int sectionEnd,
    required int subversion,
    required List<_AbrParsedBrush> results,
  }) {
    var cursor = sectionStart;
    while (cursor + 4 <= sectionEnd && results.length < _maxImportedPresets) {
      final sampleLen = data.getUint32(cursor, Endian.big);
      cursor += 4;
      if (sampleLen == 0 || cursor + sampleLen > sectionEnd) break;
      final entryStart = cursor;
      final entryEnd = cursor + sampleLen;
      final paddedLen = (sampleLen + 3) & ~3;
      cursor = entryStart + paddedLen;

      if (entryStart >= entryEnd) continue;
      final idLen = bytes[entryStart];
      final afterId = entryStart + 1 + idLen;
      if (afterId > entryEnd) continue;
      final sampleId = utf8
          .decode(bytes.sublist(entryStart + 1, afterId), allowMalformed: true)
          .trim();

      // Candidate header offsets for ABR v6.1, v6.2, and v10 samples.
      final candidateOffsets = <int>[
        if (subversion == 2) afterId + 264,
        afterId,
        afterId + 10,
        if (subversion != 2) afterId + 264,
      ];

      _AbrParsedBrush? decodedSample;
      for (final hdr in candidateOffsets) {
        decodedSample = _tryDecodeAbrV6SampleAt(
          bytes,
          data,
          headerOffset: hdr,
          entryEnd: entryEnd,
          sampleName: _friendlySampleIdName(sampleId),
        );
        if (decodedSample != null) break;
      }

      if (decodedSample != null) {
        results.add(decodedSample);
      }
    }
  }

  static _AbrParsedBrush? _tryDecodeAbrV6SampleAt(
    Uint8List bytes,
    ByteData data, {
    required int headerOffset,
    required int entryEnd,
    required String sampleName,
  }) {
    if (headerOffset < 0 || headerOffset + 19 > entryEnd) return null;
    final top = data.getInt32(headerOffset, Endian.big);
    final left = data.getInt32(headerOffset + 4, Endian.big);
    final bottom = data.getInt32(headerOffset + 8, Endian.big);
    final right = data.getInt32(headerOffset + 12, Endian.big);
    final depth = data.getUint16(headerOffset + 16, Endian.big);
    final compression = bytes[headerOffset + 18];

    final width = right - left;
    final height = bottom - top;
    if (width < 1 ||
        height < 1 ||
        width > _maxAbrDimension ||
        height > _maxAbrDimension) {
      return null;
    }
    if (depth != 8 && depth != 16) return null;
    if (compression != 0 && compression != 1) return null;

    final pixels = _decodeAbrSamplePixels(
      bytes,
      data,
      pixelStart: headerOffset + 19,
      pixelEnd: entryEnd,
      width: width,
      height: height,
      depth: depth,
      compression: compression,
    );
    if (pixels == null) return null;

    return _AbrParsedBrush(
      name: sampleName,
      spacing: 0.12,
      width: width,
      height: height,
      grayscalePixels: pixels,
    );
  }

  static Uint8List? _decodeAbrSamplePixels(
    Uint8List bytes,
    ByteData data, {
    required int pixelStart,
    required int pixelEnd,
    required int width,
    required int height,
    required int depth,
    required int compression,
  }) {
    if (width < 1 ||
        height < 1 ||
        width > _maxAbrDimension ||
        height > _maxAbrDimension) {
      return null;
    }
    if (depth != 8 && depth != 16) return null;
    final bytesPerSample = depth ~/ 8;
    final expectedRowBytes = width * bytesPerSample;
    final totalPixels = width * height;

    if (compression == 0) {
      final needed = totalPixels * bytesPerSample;
      if (pixelStart + needed > pixelEnd) return null;
      if (bytesPerSample == 1) {
        return Uint8List.sublistView(bytes, pixelStart, pixelStart + needed);
      }
      final out = Uint8List(totalPixels);
      for (int i = 0; i < totalPixels; i++) {
        out[i] = bytes[pixelStart + i * 2];
      }
      return out;
    }

    if (compression == 1) {
      // PackBits RLE: `height` big-endian uint16 row byte lengths followed by
      // PackBits-compressed scanlines.
      final tableBytes = height * 2;
      if (pixelStart + tableBytes > pixelEnd) return null;
      final rowLengths = List<int>.generate(
        height,
        (y) => data.getUint16(pixelStart + y * 2, Endian.big),
        growable: false,
      );
      var rowCursor = pixelStart + tableBytes;
      final out = Uint8List(totalPixels);
      for (int y = 0; y < height; y++) {
        final compLen = rowLengths[y];
        if (rowCursor + compLen > pixelEnd) return null;
        final decodedRow = _decodePackBitsRow(
          bytes,
          rowCursor,
          rowCursor + compLen,
          expectedRowBytes,
        );
        rowCursor += compLen;
        final dstOffset = y * width;
        if (bytesPerSample == 1) {
          final copyLen = math.min(width, decodedRow.length);
          for (int x = 0; x < copyLen; x++) {
            out[dstOffset + x] = decodedRow[x];
          }
        } else {
          final copyPixels = math.min(width, decodedRow.length ~/ 2);
          for (int x = 0; x < copyPixels; x++) {
            out[dstOffset + x] = decodedRow[x * 2];
          }
        }
      }
      return out;
    }

    return null;
  }

  static Uint8List _decodePackBitsRow(
    Uint8List bytes,
    int start,
    int end,
    int expectedLength,
  ) {
    final out = Uint8List(expectedLength);
    var src = start;
    var dst = 0;
    while (src < end && dst < expectedLength) {
      final raw = bytes[src++];
      final n = raw > 127 ? raw - 256 : raw;
      if (n >= 0) {
        final count = n + 1;
        for (int k = 0; k < count && src < end && dst < expectedLength; k++) {
          out[dst++] = bytes[src++];
        }
      } else if (n != -128) {
        if (src >= end) break;
        final value = bytes[src++];
        final count = 1 - n;
        for (int k = 0; k < count && dst < expectedLength; k++) {
          out[dst++] = value;
        }
      }
    }
    return out;
  }

  static void _extractAbrDescMetadata(
    Uint8List bytes,
    ByteData data,
    int start,
    int end,
    List<String> names,
    List<double> spacings,
  ) {
    // Scan for Photoshop descriptor keys: `Nm  TEXT` (brush name) and
    // `SpcnUntF#Prc` (spacing percentage float64 BE).
    for (int i = start; i + 12 <= end; i++) {
      if (bytes[i] == 0x4E && // N
          bytes[i + 1] == 0x6D && // m
          bytes[i + 2] == 0x20 &&
          bytes[i + 3] == 0x20 &&
          bytes[i + 4] == 0x54 && // T
          bytes[i + 5] == 0x45 && // E
          bytes[i + 6] == 0x58 && // X
          bytes[i + 7] == 0x54) {
        final str = _readUtf16BeString(bytes, data, i + 8, end);
        if (str.value.trim().isNotEmpty) {
          names.add(str.value.trim());
        }
      } else if (i + 20 <= end &&
          bytes[i] == 0x53 && // S
          bytes[i + 1] == 0x70 && // p
          bytes[i + 2] == 0x63 && // c
          bytes[i + 3] == 0x6E && // n
          bytes[i + 4] == 0x55 && // U
          bytes[i + 5] == 0x6E && // n
          bytes[i + 6] == 0x74 && // t
          bytes[i + 7] == 0x46) {
        final pct = data.getFloat64(i + 12, Endian.big);
        if (pct.isFinite && pct > 0 && pct <= 1000) {
          spacings.add((pct / 100.0).clamp(0.03, 2.0));
        }
      }
    }
  }

  static ({String value, int nextOffset}) _readUtf16BeString(
    Uint8List bytes,
    ByteData data,
    int offset,
    int limit,
  ) {
    if (offset + 4 > limit) return (value: '', nextOffset: offset);
    final charCount = data.getUint32(offset, Endian.big);
    final start = offset + 4;
    final byteLen = charCount * 2;
    if (charCount > 4096 || start + byteLen > limit) {
      return (value: '', nextOffset: offset);
    }
    final units = <int>[];
    for (int i = 0; i < charCount; i++) {
      final code = data.getUint16(start + i * 2, Endian.big);
      if (code != 0) units.add(code);
    }
    return (value: String.fromCharCodes(units), nextOffset: start + byteLen);
  }

  static String _friendlySampleIdName(String raw) {
    if (raw.isEmpty) return '';
    // Standard Photoshop sample IDs are 36-char UUIDs; treat non-UUID labels
    // as human-readable sample names.
    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(raw);
    return isUuid ? '' : raw;
  }

  // ---------------------------------------------------------------------------
  // Krita .kpp PNG chunk & XML preset helpers
  // ---------------------------------------------------------------------------

  static bool _hasPngSignature(Uint8List bytes) =>
      bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A;

  static Map<String, String> _parsePngTextChunks(Uint8List bytes) {
    final result = <String, String>{};
    if (bytes.length < 16) return result;
    final data = ByteData.sublistView(bytes);
    var offset = 8;

    while (offset + 12 <= bytes.length) {
      final chunkLen = data.getUint32(offset, Endian.big);
      final type = ascii.decode(
        bytes.sublist(offset + 4, offset + 8),
        allowInvalid: true,
      );
      final payloadStart = offset + 8;
      final payloadEnd = payloadStart + chunkLen;
      if (payloadEnd + 4 > bytes.length) break;

      if (type == 'tEXt') {
        final nul = bytes.indexOf(0, payloadStart);
        if (nul > payloadStart && nul < payloadEnd) {
          final key = latin1.decode(bytes.sublist(payloadStart, nul));
          final val = utf8.decode(
            bytes.sublist(nul + 1, payloadEnd),
            allowMalformed: true,
          );
          result[key] = val;
        }
      } else if (type == 'zTXt') {
        final nul = bytes.indexOf(0, payloadStart);
        if (nul > payloadStart &&
            nul + 2 <= payloadEnd &&
            payloadEnd - (nul + 2) <= _maxPngTextChunkBytes) {
          final key = latin1.decode(bytes.sublist(payloadStart, nul));
          final method = bytes[nul + 1];
          if (method == 0) {
            try {
              final inflated = ZLibDecoder().decodeBytes(
                bytes.sublist(nul + 2, payloadEnd),
              );
              if (inflated.length <= _maxPngTextChunkBytes * 2) {
                result[key] = utf8.decode(inflated, allowMalformed: true);
              }
            } catch (_) {
              // Ignore malformed compressed text chunks.
            }
          }
        }
      } else if (type == 'iTXt') {
        final nul1 = bytes.indexOf(0, payloadStart);
        if (nul1 > payloadStart && nul1 + 3 <= payloadEnd) {
          final key = latin1.decode(bytes.sublist(payloadStart, nul1));
          final compFlag = bytes[nul1 + 1];
          final compMethod = bytes[nul1 + 2];
          final nul2 = bytes.indexOf(0, nul1 + 3);
          final nul3 = nul2 >= 0 ? bytes.indexOf(0, nul2 + 1) : -1;
          if (nul3 >= 0 &&
              nul3 < payloadEnd &&
              payloadEnd - (nul3 + 1) <= _maxPngTextChunkBytes) {
            final textBytes = bytes.sublist(nul3 + 1, payloadEnd);
            if (compFlag == 1 && compMethod == 0) {
              try {
                final inflated = ZLibDecoder().decodeBytes(textBytes);
                if (inflated.length <= _maxPngTextChunkBytes * 2) {
                  result[key] = utf8.decode(inflated, allowMalformed: true);
                }
              } catch (_) {}
            } else {
              result[key] = utf8.decode(textBytes, allowMalformed: true);
            }
          }
        }
      } else if (type == 'IEND') {
        break;
      }

      offset = payloadEnd + 4;
    }

    return result;
  }

  static _KritaPresetMeta _parseKritaPresetXml(
    String rawText, {
    required String fallbackName,
  }) {
    String? name;
    double? spacing;
    double? opacity;
    double? size;
    double? hardness;
    double? roundness;

    final xmlStart = rawText.indexOf('<Preset');
    final xmlEnd = rawText.lastIndexOf('</Preset>');
    if (xmlStart >= 0 && xmlEnd > xmlStart) {
      try {
        final doc = XmlDocument.parse(
          rawText.substring(xmlStart, xmlEnd + '</Preset>'.length),
        );
        final root = doc.rootElement;
        final rootName = root.getAttribute('name')?.trim();
        if (rootName != null && rootName.isNotEmpty) {
          name = rootName;
        }
        for (final param in doc.findAllElements('param')) {
          final key = param.getAttribute('name');
          final text = param.innerText.trim();
          if (key == 'Spacing') {
            spacing ??= double.tryParse(text);
          } else if (key == 'OpacityValue' || key == 'Opacity') {
            opacity ??= double.tryParse(text);
          } else if (key == 'BrushTipSize' || key == 'Size') {
            size ??= double.tryParse(text);
          } else if (key == 'brush_definition' && text.contains('<Brush')) {
            try {
              final brushDoc = XmlDocument.parse(text);
              final brushEl = brushDoc.rootElement;
              spacing ??= double.tryParse(
                brushEl.getAttribute('spacing') ?? '',
              );
              final mask = brushEl.findElements('MaskGenerator').firstOrNull;
              if (mask != null) {
                size ??= double.tryParse(mask.getAttribute('diameter') ?? '');
                roundness ??= double.tryParse(mask.getAttribute('ratio') ?? '');
                final fade = double.tryParse(mask.getAttribute('hfade') ?? '');
                if (fade != null) hardness ??= fade;
              }
            } catch (_) {}
          }
        }
      } catch (_) {
        // Fall through to regex extraction below.
      }
    }

    name ??= RegExp(
      r'<Preset[^>]*\bname="([^"]{1,80})"',
    ).firstMatch(rawText)?.group(1);
    spacing ??= double.tryParse(
      RegExp(
            r'name="Spacing"[^>]*>(\d+(?:\.\d+)?)',
          ).firstMatch(rawText)?.group(1) ??
          RegExp(
            r'\bspacing="(\d+(?:\.\d+)?)"',
          ).firstMatch(rawText)?.group(1) ??
          '',
    );
    opacity ??= double.tryParse(
      RegExp(
            r'name="OpacityValue"[^>]*>(\d+(?:\.\d+)?)',
          ).firstMatch(rawText)?.group(1) ??
          '',
    );
    size ??= double.tryParse(
      RegExp(
            r'(?:name="BrushTipSize"[^>]*>|diameter=")(\d+(?:\.\d+)?)',
          ).firstMatch(rawText)?.group(1) ??
          '',
    );

    return _KritaPresetMeta(
      name: (name != null && name.trim().isNotEmpty)
          ? name.trim()
          : fallbackName,
      spacing: (spacing ?? 0.12).clamp(0.03, 2.0),
      opacity: (opacity ?? 0.9).clamp(0.05, 1.0),
      size: size,
      hardness: (hardness ?? 0.85).clamp(0.05, 1.0),
      roundness: (roundness ?? 1.0).clamp(0.1, 1.0),
    );
  }

  // ---------------------------------------------------------------------------
  // Procreate plist (XML & bplist00) helpers
  // ---------------------------------------------------------------------------

  static Map<String, dynamic> _parsePlistMap(Uint8List bytes) {
    if (bytes.length >= 8 &&
        ascii.decode(bytes.sublist(0, 8), allowInvalid: true) == 'bplist00') {
      final decoded = _BinaryPlistReader(bytes).decode();
      if (decoded is Map<String, dynamic>) {
        return _flattenNsKeyedArchive(decoded);
      }
      return const {};
    }

    final text = utf8.decode(bytes, allowMalformed: true).trim();
    if (!text.contains('<dict')) return const {};
    try {
      final doc = XmlDocument.parse(text);
      final rootDict = doc.findAllElements('dict').firstOrNull;
      if (rootDict == null) return const {};
      final parsed = _parseXmlPlistDict(rootDict);
      return _flattenNsKeyedArchive(parsed);
    } catch (_) {
      return const {};
    }
  }

  static Map<String, dynamic> _flattenNsKeyedArchive(
    Map<String, dynamic> root,
  ) {
    final objects = root[r'$objects'];
    if (objects is! List || objects.isEmpty) return root;

    Object? resolve(Object? value, [int depth = 0]) {
      if (depth > 8) return value;
      if (value is Map && value.length == 1 && value.containsKey(r'CF$UID')) {
        final uid = (value[r'CF$UID'] as num?)?.toInt();
        if (uid != null && uid >= 0 && uid < objects.length) {
          return resolve(objects[uid], depth + 1);
        }
      }
      return value;
    }

    final merged = <String, dynamic>{};
    for (final obj in objects) {
      if (obj is Map) {
        for (final entry in obj.entries) {
          final key = entry.key.toString();
          if (key.startsWith(r'$')) continue;
          final resolved = resolve(entry.value);
          if (resolved != null && !merged.containsKey(key)) {
            merged[key] = resolved;
          }
        }
      }
    }
    return merged.isEmpty ? root : merged;
  }

  static Map<String, dynamic> _parseXmlPlistDict(XmlElement dict) {
    final map = <String, dynamic>{};
    final children = dict.children.whereType<XmlElement>().toList();
    for (int i = 0; i + 1 < children.length; i++) {
      if (children[i].name.local == 'key') {
        final key = children[i].innerText;
        map[key] = _parseXmlPlistValue(children[i + 1]);
        i++;
      }
    }
    return map;
  }

  static Object? _parseXmlPlistValue(XmlElement el) => switch (el.name.local) {
    'string' => el.innerText,
    'real' => double.tryParse(el.innerText.trim()),
    'integer' => int.tryParse(el.innerText.trim()),
    'true' => true,
    'false' => false,
    'dict' => _parseXmlPlistDict(el),
    'array' =>
      el.children
          .whereType<XmlElement>()
          .map(_parseXmlPlistValue)
          .toList(growable: false),
    _ => el.innerText,
  };

  static String? _readStringProp(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value is String && value.trim().isNotEmpty) return value;
    }
    return null;
  }

  static double? _readDoubleProp(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value is num && value.isFinite) return value.toDouble();
      if (value is String) {
        final parsed = double.tryParse(value.trim());
        if (parsed != null && parsed.isFinite) return parsed;
      }
    }
    return null;
  }

  static Uint8List _archiveBytes(ArchiveFile entry) {
    if (entry.size < 0 || entry.size > _maxZipEntryBytes) {
      return Uint8List(0);
    }
    return entry.content;
  }

  static bool _hasSafePngHeaderDimensions(Uint8List rawBytes) {
    // PNG signature (8) + IHDR length (4) + "IHDR" (4) + width (4) + height (4) = 24 bytes
    if (rawBytes.length >= 24 &&
        rawBytes[0] == 0x89 &&
        rawBytes[1] == 0x50 &&
        rawBytes[2] == 0x4E &&
        rawBytes[3] == 0x47 &&
        rawBytes[12] == 0x49 &&
        rawBytes[13] == 0x48 &&
        rawBytes[14] == 0x44 &&
        rawBytes[15] == 0x52) {
      final bd = ByteData.sublistView(rawBytes);
      final w = bd.getUint32(16, Endian.big);
      final h = bd.getUint32(20, Endian.big);
      if (w < 1 ||
          h < 1 ||
          w > _maxDecodeImageDimension ||
          h > _maxDecodeImageDimension) {
        return false;
      }
    }
    return true;
  }

  // ---------------------------------------------------------------------------
  // Bitmap asset helpers
  // ---------------------------------------------------------------------------

  static SaierBrushBitmapAsset? _encodeGrayscaleAsTipAsset(
    Uint8List grayPixels, {
    required int width,
    required int height,
    required String id,
    required String name,
  }) {
    if (width < 1 || height < 1 || grayPixels.length < width * height) {
      return null;
    }
    var image = img.Image(width: width, height: height, numChannels: 4);
    for (int y = 0; y < height; y++) {
      final rowOff = y * width;
      for (int x = 0; x < width; x++) {
        final alpha = grayPixels[rowOff + x];
        image.setPixelRgba(x, y, 255, 255, 255, alpha);
      }
    }
    image = _clampAssetImage(image);
    final pngBytes = Uint8List.fromList(img.encodePng(image));
    return SaierBrushBitmapAsset(
      id: id,
      name: name,
      kind: 'tip',
      width: image.width,
      height: image.height,
      sha256: sha256.convert(pngBytes).toString(),
      encoding: 'png-base64',
      data: base64Encode(pngBytes),
    );
  }

  static SaierBrushBitmapAsset? _decodeImageAsBitmapAsset(
    Uint8List rawBytes, {
    required String id,
    required String name,
    required String kind,
  }) {
    if (rawBytes.isEmpty ||
        rawBytes.length > _maxZipEntryBytes ||
        !_hasSafePngHeaderDimensions(rawBytes)) {
      return null;
    }
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null || decoded.width < 1 || decoded.height < 1) {
      return null;
    }
    final normalized = _clampAssetImage(decoded);
    final pngBytes = Uint8List.fromList(img.encodePng(normalized));
    return SaierBrushBitmapAsset(
      id: id,
      name: name,
      kind: kind,
      width: normalized.width,
      height: normalized.height,
      sha256: sha256.convert(pngBytes).toString(),
      encoding: 'png-base64',
      data: base64Encode(pngBytes),
    );
  }

  static img.Image _clampAssetImage(img.Image source) {
    if (source.width <= _maxAssetDimension &&
        source.height <= _maxAssetDimension) {
      return source;
    }
    final scale =
        _maxAssetDimension / math.max(source.width, source.height).toDouble();
    final targetW = math.max(1, (source.width * scale).round());
    final targetH = math.max(1, (source.height * scale).round());
    return img.copyResize(
      source,
      width: targetW,
      height: targetH,
      interpolation: img.Interpolation.linear,
    );
  }

  static String _stableTag(String value) {
    final sanitized = value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return sanitized.isEmpty ? 'brush' : sanitized;
  }

  static String _stripExt(String fileName) {
    final base = fileName.replaceAll('\\', '/').split('/').last;
    final dot = base.lastIndexOf('.');
    return dot > 0 ? base.substring(0, dot) : base;
  }
}

class _AbrParsedBrush {
  final String name;
  final double spacing;
  final int width;
  final int height;
  final Uint8List? grayscalePixels;
  final double roundness;
  final double angle;
  final double hardness;

  const _AbrParsedBrush({
    this.name = '',
    this.spacing = 0.12,
    this.width = 0,
    this.height = 0,
    this.grayscalePixels,
    this.roundness = 1.0,
    this.angle = 0.0,
    this.hardness = 0.85,
  });
}

class _KritaPresetMeta {
  final String name;
  final double spacing;
  final double opacity;
  final double? size;
  final double hardness;
  final double roundness;

  const _KritaPresetMeta({
    required this.name,
    required this.spacing,
    required this.opacity,
    this.size,
    required this.hardness,
    required this.roundness,
  });
}

/// Minimal Apple `bplist00` binary property list decoder supporting primitives,
/// ASCII/UTF-16 strings, UIDs (`CF$UID`), arrays, and dictionaries.
class _BinaryPlistReader {
  static const int _maxVisits = 65536;
  static const int _maxCollectionEntries = 65536;

  final Uint8List bytes;
  final ByteData data;
  late final int _offsetIntSize;
  late final int _objectRefSize;
  late final int _numObjects;
  late final int _topObject;
  late final int _offsetTableOffset;
  late final List<int> _offsets;
  final Map<int, Object?> _memo = <int, Object?>{};
  final Set<int> _visiting = <int>{};
  int _visits = 0;

  _BinaryPlistReader(this.bytes) : data = ByteData.sublistView(bytes);

  Object? decode() {
    if (bytes.length < 40) return null;
    final trailerStart = bytes.length - 32;
    _offsetIntSize = bytes[trailerStart + 6];
    _objectRefSize = bytes[trailerStart + 7];
    final numObjects = _readSafeNonNegativeInt(trailerStart + 8, 8);
    final topObject = _readSafeNonNegativeInt(trailerStart + 16, 8);
    final offsetTableOffset = _readSafeNonNegativeInt(trailerStart + 24, 8);
    if (numObjects == null || topObject == null || offsetTableOffset == null) {
      return null;
    }
    _numObjects = numObjects;
    _topObject = topObject;
    _offsetTableOffset = offsetTableOffset;

    if (_offsetIntSize < 1 ||
        _offsetIntSize > 8 ||
        _objectRefSize < 1 ||
        _objectRefSize > 8 ||
        _numObjects <= 0 ||
        _numObjects > 65536 ||
        _topObject < 0 ||
        _topObject >= _numObjects) {
      return null;
    }
    if (_offsetTableOffset < 8 || _offsetTableOffset > trailerStart) {
      return null;
    }
    if (_numObjects > (trailerStart - _offsetTableOffset) ~/ _offsetIntSize) {
      return null;
    }

    final parsedOffsets = <int>[];
    for (int i = 0; i < _numObjects; i++) {
      final entryOffset = _readSafeNonNegativeInt(
        _offsetTableOffset + i * _offsetIntSize,
        _offsetIntSize,
      );
      if (entryOffset == null) return null;
      parsedOffsets.add(entryOffset);
    }
    _offsets = List<int>.unmodifiable(parsedOffsets);

    return _readObject(_topObject, 0);
  }

  Object? _readObject(int refIndex, int depth) {
    if (depth > 32 ||
        refIndex < 0 ||
        refIndex >= _offsets.length ||
        ++_visits > _maxVisits) {
      return null;
    }
    if (_memo.containsKey(refIndex)) return _memo[refIndex];
    if (!_visiting.add(refIndex)) return null;
    try {
      final value = _decodeObjectAt(refIndex, depth);
      _memo[refIndex] = value;
      return value;
    } finally {
      _visiting.remove(refIndex);
    }
  }

  Object? _decodeObjectAt(int refIndex, int depth) {
    final offset = _offsets[refIndex];
    if (offset < 8 || offset >= _offsetTableOffset) return null;

    final marker = bytes[offset];
    final high = marker & 0xF0;
    final low = marker & 0x0F;

    switch (high) {
      case 0x00:
        if (marker == 0x08) return false;
        if (marker == 0x09) return true;
        return null;
      case 0x10:
        if (low > 3) return null;
        final byteCount = 1 << low;
        if (byteCount > _offsetTableOffset - (offset + 1)) return null;
        return _readSafeNonNegativeInt(offset + 1, byteCount);
      case 0x20:
        if (low > 3) return null;
        final byteCount = 1 << low;
        if (byteCount > _offsetTableOffset - (offset + 1)) return null;
        if (byteCount == 4) return data.getFloat32(offset + 1, Endian.big);
        if (byteCount == 8) return data.getFloat64(offset + 1, Endian.big);
        return null;
      case 0x40:
        final parsed = _readLength(offset, low);
        if (parsed == null) return null;
        final (:length, :dataOffset) = parsed;
        if (length > _offsetTableOffset - dataOffset) return null;
        return Uint8List.sublistView(bytes, dataOffset, dataOffset + length);
      case 0x50:
        final parsed = _readLength(offset, low);
        if (parsed == null) return null;
        final (:length, :dataOffset) = parsed;
        if (length > _offsetTableOffset - dataOffset) return null;
        return ascii.decode(
          bytes.sublist(dataOffset, dataOffset + length),
          allowInvalid: true,
        );
      case 0x60:
        final parsed = _readLength(offset, low);
        if (parsed == null) return null;
        final (:length, :dataOffset) = parsed;
        if (length > (_offsetTableOffset - dataOffset) ~/ 2) return null;
        final units = List<int>.generate(
          length,
          (i) => data.getUint16(dataOffset + i * 2, Endian.big),
          growable: false,
        );
        return String.fromCharCodes(units);
      case 0x80:
        final byteCount = low + 1;
        if (byteCount > 8 || byteCount > _offsetTableOffset - (offset + 1)) {
          return null;
        }
        final uid = _readSafeNonNegativeInt(offset + 1, byteCount);
        if (uid == null) return null;
        return <String, dynamic>{r'CF$UID': uid};
      case 0xA0:
        final parsed = _readLength(offset, low);
        if (parsed == null) return null;
        final (:length, :dataOffset) = parsed;
        if (length > _maxCollectionEntries ||
            length > (_offsetTableOffset - dataOffset) ~/ _objectRefSize) {
          return null;
        }
        return List<Object?>.generate(length, (i) {
          final childRef = _readSafeNonNegativeInt(
            dataOffset + i * _objectRefSize,
            _objectRefSize,
          );
          if (childRef == null) return null;
          return _readObject(childRef, depth + 1);
        }, growable: false);
      case 0xD0:
        final parsed = _readLength(offset, low);
        if (parsed == null) return null;
        final (:length, :dataOffset) = parsed;
        if (length > _maxCollectionEntries ||
            length >
                (_offsetTableOffset - dataOffset) ~/ (_objectRefSize * 2)) {
          return null;
        }
        final keyTableBytes = length * _objectRefSize;
        final map = <String, dynamic>{};
        for (int i = 0; i < length; i++) {
          final keyRef = _readSafeNonNegativeInt(
            dataOffset + i * _objectRefSize,
            _objectRefSize,
          );
          final valRef = _readSafeNonNegativeInt(
            dataOffset + keyTableBytes + i * _objectRefSize,
            _objectRefSize,
          );
          if (keyRef == null || valRef == null) continue;
          final keyObj = _readObject(keyRef, depth + 1);
          if (keyObj != null) {
            map[keyObj.toString()] = _readObject(valRef, depth + 1);
          }
        }
        return map;
      default:
        return null;
    }
  }

  ({int length, int dataOffset})? _readLength(int offset, int low) {
    if (low != 0x0F) return (length: low, dataOffset: offset + 1);
    if (offset + 2 > _offsetTableOffset) return null;
    final intMarker = bytes[offset + 1];
    if ((intMarker & 0xF0) != 0x10) return null;
    final sizeExponent = intMarker & 0x0F;
    if (sizeExponent > 3) return null; // cap at 8 bytes (uint64)
    final sizeBytes = 1 << sizeExponent;
    if (sizeBytes > _offsetTableOffset - (offset + 2)) return null;
    final length = _readSafeNonNegativeInt(offset + 2, sizeBytes);
    if (length == null) return null;
    return (length: length, dataOffset: offset + 2 + sizeBytes);
  }

  /// Reads up to 8 big-endian bytes as a non-negative integer, returning null
  /// if the value would overflow signed 64-bit integer range (or exceeds
  /// 53-bit safe JS/Dart bounds for lengths/offsets).
  int? _readSafeNonNegativeInt(int offset, int byteCount) {
    if (byteCount < 1 || byteCount > 8 || offset + byteCount > bytes.length) {
      return null;
    }
    if (byteCount == 8 && (bytes[offset] & 0x80) != 0) {
      return null;
    }
    var value = 0;
    for (int i = 0; i < byteCount; i++) {
      value = (value << 8) | bytes[offset + i];
    }
    if (value < 0) return null;
    return value;
  }
}
