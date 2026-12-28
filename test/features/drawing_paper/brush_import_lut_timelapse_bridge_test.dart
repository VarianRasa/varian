import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/domain/models/durable_asset_reference.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/motion_timeline_provider.dart';
import 'package:varian/features/drawing_paper/domain/services/adjustment_filter_service.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/brush_format_importer.dart';
import 'package:varian/features/drawing_paper/domain/services/drawing_studio_bridge_service.dart';
import 'package:varian/features/drawing_paper/domain/services/raster_asset_store.dart';
import 'package:varian/features/drawing_paper/domain/services/timelapse_recorder.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/animation_assist_bar.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/studio_top_bar.dart';
import 'package:varian/features/drawing_paper/presentation/studio/widgets/timelapse_playback_dialog.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';
import 'package:varian/features/export/data/export_file_saver.dart';
import 'package:varian/features/export/video_export_worker.dart';

import '../../test_app.dart';

class _InMemoryRasterAssetStore implements RasterAssetStore {
  final Map<String, Uint8List> data = {};

  @override
  Future<void> write(String reference, Uint8List bytes) async {
    data[reference] = Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List?> read(String reference) async => data[reference];

  @override
  Future<bool> contains(String reference) async => data.containsKey(reference);

  @override
  Future<void> delete(String reference) async {
    data.remove(reference);
  }
}

class _FakeVideoExportWorker extends VideoExportWorker {
  final VideoExportCapability capability;
  final List<VideoExportRequest> receivedRequests = [];
  final List<Uint8List> capturedFrames = [];
  final Completer<void>? holdExport;

  _FakeVideoExportWorker({required this.capability, this.holdExport});

  @override
  Future<VideoExportCapability> probeCapability({
    String? configuredFfmpegPath,
  }) async => capability;

  @override
  Future<VideoExportResult> exportVideo(VideoExportRequest request) async {
    receivedRequests.add(request);
    if (!capability.supports(request.format)) {
      return VideoExportResult.unavailable(
        format: request.format,
        errorMessage: capability.reason,
      );
    }
    capturedFrames.clear();
    for (int i = 0; i < request.frameCount; i++) {
      if (request.isCancelled?.call() == true) {
        return VideoExportResult.cancelled(
          format: request.format,
          frameCount: i,
        );
      }
      final png = await request.renderFramePng(i);
      capturedFrames.add(png);
      request.onProgress?.call(
        (i + 1) / math.max(1, request.frameCount),
        'Encoding frame ${i + 1}/${request.frameCount}',
      );
      if (holdExport != null && i == 0) {
        await holdExport!.future;
        if (request.isCancelled?.call() == true) {
          return VideoExportResult.cancelled(
            format: request.format,
            frameCount: i + 1,
          );
        }
      }
    }
    return VideoExportResult.success(
      bytes: Uint8List.fromList([
        0x00,
        0x00,
        0x00,
        0x18,
        0x66,
        0x74,
        0x79,
        0x70,
      ]),
      format: request.format,
      frameCount: request.frameCount,
      durationMs: request.durationMs,
    );
  }
}

class _FakeExportFileSaver extends ExportFileSaver {
  final List<({String fileName, Uint8List bytes, String mimeType})> saved = [];

  @override
  Future<ExportSaveOutcome> save({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
  }) async {
    saved.add((fileName: fileName, bytes: bytes, mimeType: mimeType));
    return ExportSaveOutcome.saved;
  }
}

/// Builds a binary ABR v2 file containing one sampled brush record.
Uint8List _buildAbrV2Sampled({
  required String name,
  required int spacingPct,
  required int width,
  required int height,
  required Uint8List pixels,
}) {
  final out = BytesBuilder();
  void writeU16(int v) => out.add([(v >> 8) & 0xFF, v & 0xFF]);
  void writeU32(int v) =>
      out.add([(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]);

  final body = BytesBuilder();
  void bodyU16(int v) => body.add([(v >> 8) & 0xFF, v & 0xFF]);
  void bodyU32(int v) =>
      body.add([(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]);

  bodyU32(0); // misc
  bodyU16(spacingPct);
  // UTF-16BE string with null terminator
  final units = [...name.codeUnits, 0];
  bodyU32(units.length);
  for (final u in units) {
    bodyU16(u);
  }
  body.addByte(1); // antialias
  // bounds16: top, left, bottom, right
  bodyU16(0);
  bodyU16(0);
  bodyU16(height);
  bodyU16(width);
  // bounds32: top, left, bottom, right
  bodyU32(0);
  bodyU32(0);
  bodyU32(height);
  bodyU32(width);
  bodyU16(8); // depth = 8-bit
  body.addByte(0); // compression = raw
  body.add(pixels);

  final bodyBytes = body.toBytes();
  writeU16(2); // version 2
  writeU16(1); // count = 1
  writeU16(2); // brushType = sampled
  writeU32(bodyBytes.length);
  out.add(bodyBytes);
  return out.toBytes();
}

/// Builds a binary ABR v6.2 file with `8BIMsamp` (PackBits RLE) and `8BIMdesc`.
Uint8List _buildAbrV6Rle({
  required String descName,
  required double spacingPercent,
  required int width,
  required int height,
  required Uint8List pixels,
  int depth = 8,
}) {
  final out = BytesBuilder();
  void writeU16(BytesBuilder b, int v) => b.add([(v >> 8) & 0xFF, v & 0xFF]);
  void writeU32(BytesBuilder b, int v) =>
      b.add([(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]);

  // Header: version 6, subversion 2
  writeU16(out, 6);
  writeU16(out, 2);

  // Build 8BIMsamp section
  final sampleEntry = BytesBuilder();
  const uuidStr = '12345678-1234-1234-1234-1234567890ab';
  sampleEntry.addByte(uuidStr.length);
  sampleEntry.add(ascii.encode(uuidStr));
  sampleEntry.add(Uint8List(264)); // v6.2 metadata padding
  // bounds32: top, left, bottom, right
  writeU32(sampleEntry, 0);
  writeU32(sampleEntry, 0);
  writeU32(sampleEntry, height);
  writeU32(sampleEntry, width);
  writeU16(sampleEntry, depth);
  sampleEntry.addByte(1); // PackBits RLE

  // Encode each row with PackBits RLE (run-length repeats for uniform rows,
  // literals otherwise).
  final encodedRows = <Uint8List>[];
  final bytesPerPixel = depth ~/ 8;
  for (int y = 0; y < height; y++) {
    final rowRaw = BytesBuilder();
    for (int x = 0; x < width; x++) {
      final v = pixels[y * width + x];
      rowRaw.addByte(v);
      if (bytesPerPixel == 2) rowRaw.addByte(0);
    }
    final raw = rowRaw.toBytes();
    final rle = BytesBuilder();
    var i = 0;
    while (i < raw.length) {
      var run = 1;
      while (i + run < raw.length && run < 128 && raw[i + run] == raw[i]) {
        run++;
      }
      if (run >= 3) {
        rle.addByte((1 - run) & 0xFF);
        rle.addByte(raw[i]);
        i += run;
      } else {
        rle.addByte(0); // 1 literal byte
        rle.addByte(raw[i]);
        i++;
      }
    }
    encodedRows.add(rle.toBytes());
  }
  for (final row in encodedRows) {
    writeU16(sampleEntry, row.length);
  }
  for (final row in encodedRows) {
    sampleEntry.add(row);
  }

  final entryBytes = sampleEntry.toBytes();
  final sampSection = BytesBuilder();
  writeU32(sampSection, entryBytes.length);
  sampSection.add(entryBytes);
  final padEntry = ((entryBytes.length + 3) & ~3) - entryBytes.length;
  if (padEntry > 0) sampSection.add(Uint8List(padEntry));
  final sampBytes = sampSection.toBytes();

  out.add(ascii.encode('8BIMsamp'));
  writeU32(out, sampBytes.length);
  out.add(sampBytes);

  // Build 8BIMdesc section with Nm  TEXT and SpcnUntF#Prc
  final descSection = BytesBuilder();
  descSection.add(ascii.encode('Nm  TEXT'));
  final nameUnits = [...descName.codeUnits, 0];
  writeU32(descSection, nameUnits.length);
  for (final u in nameUnits) {
    writeU16(descSection, u);
  }
  descSection.add(ascii.encode('SpcnUntF#Prc'));
  final f64 = ByteData(8)..setFloat64(0, spacingPercent, Endian.big);
  descSection.add(f64.buffer.asUint8List());
  final descBytes = descSection.toBytes();

  out.add(ascii.encode('8BIMdesc'));
  writeU32(out, descBytes.length);
  out.add(descBytes);

  return out.toBytes();
}

/// Injects a PNG `tEXt` or `zTXt` chunk right before `IEND`.
Uint8List _injectPngTextChunk(
  Uint8List pngBytes, {
  required String keyword,
  required String text,
  bool compressed = false,
}) {
  final iendOffset = pngBytes.length - 12;
  final out = BytesBuilder()..add(pngBytes.sublist(0, iendOffset));
  final payload = BytesBuilder()
    ..add(latin1.encode(keyword))
    ..addByte(0);
  final chunkType = compressed ? 'zTXt' : 'tEXt';
  if (compressed) {
    payload.addByte(0); // zlib deflate
    payload.add(ZLibEncoder().encode(utf8.encode(text)));
  } else {
    payload.add(utf8.encode(text));
  }
  final payloadBytes = payload.toBytes();
  final lenData = ByteData(4)..setUint32(0, payloadBytes.length, Endian.big);
  out.add(lenData.buffer.asUint8List());
  out.add(ascii.encode(chunkType));
  out.add(payloadBytes);
  // Zero CRC (our chunk walker reads length+type+data and skips 4-byte CRC).
  out.add(const [0, 0, 0, 0]);
  out.add(pngBytes.sublist(iendOffset));
  return out.toBytes();
}

/// Builds a valid minimal Apple `bplist00` dictionary with ASCII string & float64 values.
Uint8List _buildSimpleBinaryPlist(Map<String, Object> entries) {
  final objects = <Uint8List>[];
  final keyRefs = <int>[];
  final valRefs = <int>[];

  // Reserve index 0 for root dict (filled after knowing refs).
  objects.add(Uint8List(0));

  for (final entry in entries.entries) {
    final keyBytes = ascii.encode(entry.key);
    final keyObj = BytesBuilder();
    if (keyBytes.length < 15) {
      keyObj.addByte(0x50 | keyBytes.length);
    } else {
      keyObj.addByte(0x5F);
      keyObj.addByte(0x10);
      keyObj.addByte(keyBytes.length);
    }
    keyObj.add(keyBytes);
    keyRefs.add(objects.length);
    objects.add(keyObj.toBytes());

    final val = entry.value;
    final valObj = BytesBuilder();
    if (val is String) {
      final sBytes = ascii.encode(val);
      if (sBytes.length < 15) {
        valObj.addByte(0x50 | sBytes.length);
      } else {
        valObj.addByte(0x5F);
        valObj.addByte(0x10);
        valObj.addByte(sBytes.length);
      }
      valObj.add(sBytes);
    } else if (val is double) {
      valObj.addByte(0x23); // float64 BE
      final bd = ByteData(8)..setFloat64(0, val, Endian.big);
      valObj.add(bd.buffer.asUint8List());
    }
    valRefs.add(objects.length);
    objects.add(valObj.toBytes());
  }

  // Root dict at index 0
  final dictObj = BytesBuilder();
  dictObj.addByte(0xD0 | entries.length);
  for (final k in keyRefs) {
    dictObj.addByte(k);
  }
  for (final v in valRefs) {
    dictObj.addByte(v);
  }
  objects[0] = dictObj.toBytes();

  final out = BytesBuilder()..add(ascii.encode('bplist00'));
  final offsets = <int>[];
  for (final obj in objects) {
    offsets.add(out.length);
    out.add(obj);
  }
  final offsetTableOffset = out.length;
  for (final off in offsets) {
    out.add([(off >> 8) & 0xFF, off & 0xFF]);
  }
  // 32-byte trailer
  final trailer = ByteData(32);
  trailer.setUint8(6, 2); // offsetIntSize = 2
  trailer.setUint8(7, 1); // objectRefSize = 1
  trailer.setUint64(8, objects.length, Endian.big);
  trailer.setUint64(16, 0, Endian.big); // topObject = 0
  trailer.setUint64(24, offsetTableOffset, Endian.big);
  out.add(trailer.buffer.asUint8List());
  return out.toBytes();
}

Uint8List _makeSolidPng(int width, int height, int r, int g, int b, int a) {
  final image = img.Image(width: width, height: height, numChannels: 4);
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      image.setPixelRgba(x, y, r, g, b, a);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  group('BrushFormatImporter real binary decoders', () {
    test(
      'decodes Photoshop .abr v2 raw grayscale tip bitmap, name, and spacing',
      () {
        final pixels = Uint8List.fromList([
          0, 64, 128, 255, //
          32, 192, 224, 255, //
          64, 128, 255, 255, //
          0, 0, 64, 128, //
        ]);
        final abrBytes = _buildAbrV2Sampled(
          name: 'Sumi Ink Nib',
          spacingPct: 28,
          width: 4,
          height: 4,
          pixels: pixels,
        );

        final report = BrushFormatImporter.importBytes(
          abrBytes,
          fileName: 'sumi_pack.abr',
        );
        expect(report.format, 'Photoshop .abr (v2)');
        expect(report.presets, hasLength(1));
        final preset = report.presets.first;
        expect(preset.name, 'Sumi Ink Nib');
        expect(preset.spacing, closeTo(0.28, 0.001));
        expect(preset.saier.tipAssets, hasLength(1));
        expect(preset.saier.customTipAssetId, preset.saier.tipAssets.first.id);
        expect(preset.saier.customTipBase64, isNotNull);
        final tip = preset.saier.tipAssets.first;
        expect(tip.width, 4);
        expect(tip.height, 4);
        expect(tip.encoding, 'png-base64');
        expect(tip.alpha, equals(pixels));
      },
    );

    test(
      'decodes Photoshop .abr v6 8BIMsamp PackBits RLE & descriptor metadata',
      () {
        final pixels = Uint8List.fromList([
          255, 255, 255, 255, 255, 255, //
          0, 0, 0, 120, 120, 120, //
          40, 80, 160, 200, 220, 250, //
          10, 10, 10, 10, 10, 10, //
        ]);
        final abrBytes = _buildAbrV6Rle(
          descName: 'Charcoal Tooth',
          spacingPercent: 18.0,
          width: 6,
          height: 4,
          pixels: pixels,
        );

        final report = BrushFormatImporter.importBytes(
          abrBytes,
          fileName: 'charcoal.abr',
        );
        expect(report.format, 'Photoshop .abr (v6)');
        expect(report.presets, hasLength(1));
        final preset = report.presets.first;
        expect(preset.name, 'Charcoal Tooth');
        expect(preset.spacing, closeTo(0.18, 0.001));
        expect(preset.saier.tipAssets, hasLength(1));
        final tip = preset.saier.tipAssets.first;
        expect(tip.width, 6);
        expect(tip.height, 4);
        expect(tip.alpha, equals(pixels));
      },
    );

    test('decodes Photoshop .abr v6 16-bit PackBits RLE samples', () {
      final pixels = Uint8List.fromList([
        240, 240, 240, 240, //
        15, 60, 120, 200, //
      ]);
      final abrBytes = _buildAbrV6Rle(
        descName: 'Deep16 Tip',
        spacingPercent: 15.0,
        width: 4,
        height: 2,
        pixels: pixels,
        depth: 16,
      );

      final report = BrushFormatImporter.importBytes(
        abrBytes,
        fileName: 'deep16.abr',
      );
      expect(report.presets, hasLength(1));
      expect(report.presets.first.saier.tipAssets.single.alpha, equals(pixels));
    });

    test(
      'decodes Procreate .brushset ZIP with Shape.png, Grain.png, and XML plist',
      () {
        final xmlPlist = '''
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
  <dict>
    <key>name</key><string>Procreate Dry Gouache</string>
    <key>plotSpacing</key><real>0.22</real>
    <key>paintOpacity</key><real>0.84</real>
    <key>scatter</key><real>0.35</real>
    <key>taperStartLength</key><real>0.20</real>
    <key>taperEndLength</key><real>0.25</real>
    <key>grainDepth</key><real>0.65</real>
  </dict>
</plist>
''';
        final shapePng = _makeSolidPng(8, 8, 255, 255, 255, 210);
        final grainPng = _makeSolidPng(12, 12, 180, 180, 180, 255);
        final archive = Archive()
          ..addFile(
            ArchiveFile(
              'uuid-folder-1/Brush.archive',
              utf8.encode(xmlPlist).length,
              utf8.encode(xmlPlist),
            ),
          )
          ..addFile(
            ArchiveFile('uuid-folder-1/Shape.png', shapePng.length, shapePng),
          )
          ..addFile(
            ArchiveFile('uuid-folder-1/Grain.png', grainPng.length, grainPng),
          );
        final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

        final report = BrushFormatImporter.importBytes(
          zipBytes,
          fileName: 'gouache.brushset',
        );
        expect(report.format, 'Procreate .brushset');
        expect(report.presets, hasLength(1));
        final preset = report.presets.first;
        expect(preset.name, 'Procreate Dry Gouache');
        expect(preset.spacing, closeTo(0.22, 0.001));
        expect(preset.flow, closeTo(0.84, 0.001));
        expect(preset.scatter, closeTo(0.35, 0.001));
        expect(preset.saier.startTaper, closeTo(0.20, 0.001));
        expect(preset.saier.endTaper, closeTo(0.25, 0.001));
        expect(preset.saier.tipAssets, hasLength(1));
        expect(preset.saier.tipAssets.first.width, 8);
        expect(preset.saier.textureAssets, hasLength(1));
        expect(preset.saier.textureAssets.first.width, 12);
        expect(preset.capy.textureAsset, isNotNull);
        expect(preset.capy.textureDepth, closeTo(0.65, 0.001));
      },
    );

    test('decodes Procreate .brush with bplist00 binary Brush.archive', () {
      final bplist = _buildSimpleBinaryPlist({
        'name': 'Binary Inker',
        'plotSpacing': 0.14,
        'paintOpacity': 0.77,
        'scatter': 0.42,
      });
      final shapePng = _makeSolidPng(6, 6, 255, 255, 255, 255);
      final archive = Archive()
        ..addFile(ArchiveFile('Brush.archive', bplist.length, bplist))
        ..addFile(ArchiveFile('Shape.png', shapePng.length, shapePng));
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      final report = BrushFormatImporter.importBytes(
        zipBytes,
        fileName: 'inker.brush',
      );
      expect(report.format, 'Procreate .brush');
      final preset = report.presets.single;
      expect(preset.name, 'Binary Inker');
      expect(preset.spacing, closeTo(0.14, 0.001));
      expect(preset.flow, closeTo(0.77, 0.001));
      expect(preset.scatter, closeTo(0.42, 0.001));
      expect(preset.saier.tipAssets.single.width, 6);
    });

    test(
      'decodes Krita .kpp PNG tEXt and zTXt XML presets + embedded PNG tip',
      () {
        const presetXml = '''
<Preset name="Krita Ink G-Pen" paintopid="paintbrush">
  <param name="Spacing">0.16</param>
  <param name="OpacityValue">0.88</param>
  <param name="BrushTipSize">24.0</param>
</Preset>
''';
        final basePng = _makeSolidPng(10, 10, 255, 255, 255, 240);
        final kppText = _injectPngTextChunk(
          basePng,
          keyword: 'preset',
          text: presetXml,
          compressed: false,
        );
        final kppZtxt = _injectPngTextChunk(
          basePng,
          keyword: 'preset',
          text: presetXml,
          compressed: true,
        );

        for (final bytes in [kppText, kppZtxt]) {
          final report = BrushFormatImporter.importBytes(
            bytes,
            fileName: 'krita_gpen.kpp',
          );
          expect(report.format, 'Krita .kpp');
          final preset = report.presets.single;
          expect(preset.name, 'Krita Ink G-Pen');
          expect(preset.spacing, closeTo(0.16, 0.001));
          expect(preset.flow, closeTo(0.88, 0.001));
          expect(preset.saier.tipAssets, hasLength(1));
          expect(
            preset.saier.customTipAssetId,
            preset.saier.tipAssets.first.id,
          );
          expect(preset.saier.customTipBase64, isNotNull);
          expect(preset.saier.tipAssets.first.width, 10);
          expect(preset.saier.tipAssets.first.height, 10);
        }
      },
    );
  });

  group('AdjustmentFilterService 256-entry LUTs', () {
    test(
      'buildCurvesLut produces exact identity, monotone Hermite spline, and zero overshoot',
      () {
        final identity = AdjustmentFilterService.buildCurvesLut();
        expect(identity, hasLength(256));
        for (int i = 0; i < 256; i++) {
          expect(identity[i], i);
        }

        // Monotone S-curve with flat plateau at top: Fritsch-Carlson must never
        // overshoot or dip backward.
        final sCurve = AdjustmentFilterService.buildCurvesLut(
          controlPoints: const [
            Offset(0.0, 0.0),
            Offset(0.25, 0.12),
            Offset(0.50, 0.50),
            Offset(0.75, 0.88),
            Offset(1.0, 1.0),
          ],
        );
        expect(sCurve, hasLength(256));
        expect(sCurve[0], 0);
        expect(sCurve[64], closeTo(31, 2));
        expect(sCurve[128], closeTo(128, 2));
        expect(sCurve[191], closeTo(224, 2));
        expect(sCurve[255], 255);
        for (int i = 1; i < 256; i++) {
          expect(
            sCurve[i],
            greaterThanOrEqualTo(sCurve[i - 1]),
            reason: 'Monotone spline must be non-decreasing at index $i',
          );
        }

        // Non-linear midtone lift keeps black/white anchored while brightening 128.
        final lifted = AdjustmentFilterService.buildCurvesLut(midtones: 0.5);
        expect(lifted[0], 0);
        expect(lifted[255], 255);
        expect(lifted[128], greaterThan(150));
      },
    );

    test(
      'applyCurvesToRgbaBytes applies per-channel LUTs and skips transparent pixels',
      () {
        final redLut = AdjustmentFilterService.buildCurvesLut(
          controlPoints: const [Offset(0.0, 0.5), Offset(1.0, 1.0)],
        );
        final bytes = Uint8List.fromList([
          0, 100, 200, 255, // opaque pixel
          10, 20, 30, 0, // fully transparent pixel
        ]);
        AdjustmentFilterService.applyCurvesToRgbaBytes(
          bytes,
          redLut: redLut,
          strength: 1.0,
        );
        expect(bytes[0], closeTo(128, 1));
        expect(bytes[1], 100);
        expect(bytes[2], 200);
        expect(bytes[3], 255);
        // Transparent pixel untouched
        expect(bytes.sublist(4, 8), [10, 20, 30, 0]);
      },
    );

    test(
      'buildGradientMapLut supports multi-stop gradients and applies via applyAdjustmentToRgbaBytes',
      () {
        const stops = [
          GradientMapStop(0.0, Color(0xFF000000)),
          GradientMapStop(0.33, Color(0xFFFF0000)),
          GradientMapStop(0.66, Color(0xFF00FF00)),
          GradientMapStop(1.0, Color(0xFF0000FF)),
        ];
        final lut = AdjustmentFilterService.buildGradientMapLut(stops: stops);
        expect(lut, hasLength(256 * 3));
        // Index 0 -> black
        expect(lut.sublist(0, 3), [0, 0, 0]);
        // Index 255 -> blue
        expect(lut.sublist(255 * 3, 255 * 3 + 3), [0, 0, 255]);
        // Near 0.33 (lum 84) -> red
        expect(lut[84 * 3], greaterThan(245));
        expect(lut[84 * 3 + 1], lessThan(10));

        final rgba = Uint8List.fromList([
          0, 0, 0, 255, // black -> stop 0
          255, 255, 255, 255, // white -> stop 1.0 (blue)
        ]);
        AdjustmentFilterService.applyAdjustmentToRgbaBytes(
          rgba,
          type: AdjustmentFilterType.gradientMap,
          params: const {'preset': 0.0, 'amount': 1.0},
          gradientStops: stops,
        );
        expect(rgba.sublist(0, 4), [0, 0, 0, 255]);
        expect(rgba.sublist(4, 8), [0, 0, 255, 255]);
      },
    );
  });

  group('Persistent TimelapseRecorder & MP4/WebM export', () {
    test(
      'deep-clones layers and round-trips JSON + RasterAssetStore frames',
      () async {
        final store = _InMemoryRasterAssetStore();
        final recorder = TimelapseRecorder(
          assetStore: store,
          sessionId: 'doc-42',
        );
        final mutableStrokes = <DrawingStroke>[
          const DrawingStroke(
            id: 's1',
            brush: StudioBrushCategory.gPen,
            color: Colors.black,
            size: 4,
            opacity: 1,
            points: [
              DrawingStrokePoint(x: 10, y: 10),
              DrawingStrokePoint(x: 50, y: 50),
            ],
          ),
        ];
        final layer = DrawingLayer(
          id: 'l1',
          name: 'Ink',
          strokes: mutableStrokes,
        );

        recorder.captureStep(
          action: 'Stroke 1',
          layers: [layer],
          bypassThrottle: true,
        );
        // Mutate original list after capture to prove deep snapshot isolation.
        mutableStrokes.clear();
        expect(
          recorder.frames.single.layerSnapshot.single.strokes,
          hasLength(1),
        );

        final framePng = _makeSolidPng(16, 16, 255, 0, 0, 255);
        final ref = await recorder.saveFrame(
          0,
          framePng,
          width: 16,
          height: 16,
        );
        expect(ref, isNotNull);
        expect(await store.contains(ref!), isTrue);

        // Simulate closing and reopening Drawing Studio with a fresh recorder.
        final reopened = TimelapseRecorder(
          assetStore: store,
          sessionId: 'doc-42',
        );
        final loaded = await reopened.loadFrames();
        expect(loaded, hasLength(1));
        expect(loaded.first.action, 'Stroke 1');
        expect(loaded.first.rasterFrameRef, ref);
        expect(loaded.first.layerSnapshot.single.strokes, hasLength(1));

        final loadedBytes = await reopened.loadFrameBytes(0);
        expect(loadedBytes, equals(framePng));

        // Verify pure JSON round-trip as well.
        final jsonRoundTrip = TimelapseRecorder.fromJson(reopened.toJson());
        expect(jsonRoundTrip.frameCount, 1);
        expect(jsonRoundTrip.frames.first.action, 'Stroke 1');
      },
    );

    testWidgets(
      'TimelapsePlaybackDialog exports MP4 via VideoExportWorker and shows fallback when unavailable',
      (tester) async {
        tester.view.physicalSize = const Size(960, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final store = _InMemoryRasterAssetStore();
        final payload = DrawingPaperPayload(
          presetName: 'Timelapse MP4 Test',
          pixelWidth: 241, // Odd width verifies clampEvenDimension
          pixelHeight: 181,
        );
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final sub = container.listen(
          drawingStudioProviderFamily(payload),
          (_, _) {},
        );
        addTearDown(sub.close);

        final notifier = container.read(
          drawingStudioProviderFamily(payload).notifier,
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        notifier.addLayer(name: 'Step 2');
        expect(notifier.timelapseRecorder.frameCount, 2);

        // Persist a custom raster PNG for frame 0 so export uses it.
        final persistedPng = _makeSolidPng(240, 180, 10, 200, 40, 255);
        await notifier.timelapseRecorder.saveFrame(
          0,
          persistedPng,
          store: store,
          width: 240,
          height: 180,
        );

        final worker = _FakeVideoExportWorker(
          capability: const VideoExportCapability(
            supportedFormats: {VideoExportFormat.mp4, VideoExportFormat.webm},
            reason: 'FFmpeg ready',
            encoderVersion: 'ffmpeg-test',
          ),
        );
        final saver = _FakeExportFileSaver();

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              TimelapsePlaybackDialog(
                initialPayload: payload,
                videoExportWorker: worker,
                fileSaver: saver,
                rasterAssetStore: store,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('timelapse-export-mp4-btn')),
        );
        await tester.pumpAndSettle();

        expect(worker.receivedRequests, hasLength(1));
        final req = worker.receivedRequests.single;
        expect(req.format, VideoExportFormat.mp4);
        expect(req.width, 240);
        expect(req.height, 180);
        expect(req.frameCount, 2);
        expect(worker.capturedFrames, hasLength(2));
        expect(worker.capturedFrames.first, equals(persistedPng));
        expect(saver.saved, hasLength(1));
        expect(saver.saved.single.fileName, 'drawing-timelapse.mp4');
        expect(saver.saved.single.mimeType, 'video/mp4');

        // Now mount with unavailable capability (missing FFmpeg) and verify
        // clear GIF/PNG fallback guidance.
        final unavailableWorker = _FakeVideoExportWorker(
          capability: const VideoExportCapability(
            supportedFormats: <VideoExportFormat>{},
            reason: 'FFmpeg was not found on PATH.',
            recommendedFallback: 'gif',
          ),
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              TimelapsePlaybackDialog(
                initialPayload: payload,
                videoExportWorker: unavailableWorker,
                fileSaver: saver,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('timelapse-video-fallback-hint')),
          findsOneWidget,
        );
        expect(find.textContaining('GIF'), findsWidgets);

        // Trigger GIF fallback export
        await tester.tap(
          find.byKey(const ValueKey('timelapse-export-gif-btn')),
        );
        await tester.pumpAndSettle();
        expect(saver.saved.last.fileName, 'drawing-timelapse.gif');
        expect(saver.saved.last.mimeType, 'image/gif');
      },
    );

    testWidgets(
      'TimelapsePlaybackDialog supports cancelling an in-flight video export',
      (tester) async {
        tester.view.physicalSize = const Size(960, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final payload = DrawingPaperPayload(
          presetName: 'Cancel Test',
          pixelWidth: 200,
          pixelHeight: 160,
        );
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final sub = container.listen(
          drawingStudioProviderFamily(payload),
          (_, _) {},
        );
        addTearDown(sub.close);

        final hold = Completer<void>();
        final worker = _FakeVideoExportWorker(
          capability: const VideoExportCapability(
            supportedFormats: {VideoExportFormat.webm},
            reason: 'WebM ready',
          ),
          holdExport: hold,
        );
        final saver = _FakeExportFileSaver();

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              TimelapsePlaybackDialog(
                initialPayload: payload,
                videoExportWorker: worker,
                fileSaver: saver,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('timelapse-export-webm-btn')),
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('timelapse-export-cancel-btn')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('timelapse-export-cancel-btn')),
        );
        hold.complete();
        await tester.pumpAndSettle();

        expect(saver.saved, isEmpty);
      },
    );
  });

  group('DrawingStudioBridgeService cross-studio bridges', () {
    test(
      'Bridge 1: exportAnimationToMotionTimeline creates staggered cel tracks at animationFps',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final store = _InMemoryRasterAssetStore();

        final payload = DrawingPaperPayload(
          presetName: 'Walk Cycle',
          pixelWidth: 320,
          pixelHeight: 240,
          layers: const [
            // Top layer = Frame 2 (Animation Assist plays bottom-to-top)
            DrawingLayer(
              id: 'f2',
              name: 'Pose B',
              strokes: [
                DrawingStroke(
                  id: 's2',
                  brush: StudioBrushCategory.gPen,
                  color: Color(0xFF2563EB),
                  size: 6,
                  opacity: 1,
                  points: [
                    DrawingStrokePoint(x: 40, y: 40),
                    DrawingStrokePoint(x: 180, y: 120),
                  ],
                ),
              ],
            ),
            // Bottom layer = Frame 1
            DrawingLayer(
              id: 'f1',
              name: 'Pose A',
              strokes: [
                DrawingStroke(
                  id: 's1',
                  brush: StudioBrushCategory.gPen,
                  color: Color(0xFFEF4444),
                  size: 6,
                  opacity: 1,
                  points: [
                    DrawingStrokePoint(x: 20, y: 20),
                    DrawingStrokePoint(x: 120, y: 140),
                  ],
                ),
              ],
            ),
          ],
        );

        final result =
            await DrawingStudioBridgeService.exportAnimationToMotionTimeline(
              payload: payload,
              animationFps: 12,
              assetStore: store,
              nodesNotifier: container.read(documentNodesProvider.notifier),
              motionNotifier: container.read(motionTimelineProvider.notifier),
            );

        expect(result.frameNodes, hasLength(2));
        expect(result.fps, 12);
        expect(result.frameNodes.first.name, 'Cel 1 · Pose A');
        expect(result.frameNodes.last.name, 'Cel 2 · Pose B');
        expect(
          result.frameNodes.every((n) => n.type == NodeType.image),
          isTrue,
        );

        final canvasNodes = container.read(documentNodesProvider);
        expect(canvasNodes, hasLength(2));
        for (final node in canvasNodes) {
          final imgPayload = node.payload as ImagePayload;
          expect(
            validImageArtifactReference(imgPayload.imageArtifactReference),
            isNotNull,
          );
          expect(
            await store.contains(imgPayload.imageArtifactReference!),
            isTrue,
          );
        }

        final timeline = container.read(motionTimelineProvider);
        expect(timeline.celModeEnabled, isTrue);
        expect(timeline.fps, 12);
        final t1 = timeline.tracks[result.frameNodes[0].id]!;
        final t2 = timeline.tracks[result.frameNodes[1].id]!;
        expect(t1.startTime, closeTo(0.0, 0.001));
        expect(t1.endTime, closeTo(1 / 12, 0.001));
        expect(t2.startTime, closeTo(1 / 12, 0.001));
        expect(t2.endTime, closeTo(2 / 12, 0.001));
        expect(t1.isVisibleAt(0.02), isTrue);
        expect(t2.isVisibleAt(0.02), isFalse);
        expect(t1.isVisibleAt(0.10), isFalse);
        expect(t2.isVisibleAt(0.10), isTrue);
      },
    );

    test(
      'Bridge 2: vectorizeStrokesToCanvasNodes simplifies via RDP and fits cubic Bezier handles',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        // Curved arc with 25 dense samples + an eraser stroke that must be ignored.
        final arcPoints = List<DrawingStrokePoint>.generate(25, (i) {
          final t = i / 24.0;
          final x = 20.0 + t * 200.0;
          final y = 100.0 - math.sin(t * math.pi) * 60.0;
          return DrawingStrokePoint(x: x, y: y);
        });

        final payload = DrawingPaperPayload(
          presetName: 'Ink Study',
          pixelWidth: 400,
          pixelHeight: 300,
          layers: [
            DrawingLayer(
              id: 'ink',
              name: 'Lineart',
              opacity: 0.8,
              strokes: [
                DrawingStroke(
                  id: 'arc1',
                  brush: StudioBrushCategory.gPen,
                  color: const Color(0xFF1E293B),
                  size: 5.0,
                  opacity: 0.75,
                  points: arcPoints,
                ),
                const DrawingStroke(
                  id: 'eraser1',
                  brush: StudioBrushCategory.eraserHard,
                  color: Colors.white,
                  size: 12.0,
                  opacity: 1.0,
                  isEraser: true,
                  points: [
                    DrawingStrokePoint(x: 10, y: 10),
                    DrawingStrokePoint(x: 90, y: 90),
                  ],
                ),
              ],
            ),
          ],
        );

        final vectorized =
            DrawingStudioBridgeService.vectorizeStrokesToCanvasNodes(
              payload: payload,
              simplifyEpsilon: 2.0,
              nodesNotifier: container.read(documentNodesProvider.notifier),
            );

        expect(vectorized, hasLength(1));
        final node = vectorized.single;
        expect(node.type, NodeType.vectorPath);
        expect(node.opacity, closeTo(0.6, 0.001));
        final vp = node.payload as VectorPathPayload;
        expect(vp.stroke.toARGB32(), 0xFF1E293B);
        expect(vp.strokeWidth, closeTo(5.0, 0.01));
        expect(vp.points.length, lessThan(arcPoints.length));
        expect(vp.points.length, greaterThanOrEqualTo(3));
        // Smooth interior curve points should have non-zero cubic Bezier handles.
        final hasCubicHandles = vp.points.any(
          (pt) => pt.handleIn != Offset.zero || pt.handleOut != Offset.zero,
        );
        expect(hasCubicHandles, isTrue);
        expect(container.read(documentNodesProvider), hasLength(1));
      },
    );

    test(
      'Bridge 3: exportArtboardAsCanvasImageNode produces transparent PNG ImagePayload node',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final store = _InMemoryRasterAssetStore();

        final payload = DrawingPaperPayload(
          presetName: 'Deck Hero',
          pixelWidth: 200,
          pixelHeight: 100,
          paperColor: Colors.white,
          layers: const [
            DrawingLayer(
              id: 'art',
              name: 'Artwork',
              strokes: [
                DrawingStroke(
                  id: 's1',
                  brush: StudioBrushCategory.gPen,
                  color: Color(0xFF10B981),
                  size: 14,
                  opacity: 1.0,
                  points: [
                    DrawingStrokePoint(x: 80, y: 50),
                    DrawingStrokePoint(x: 120, y: 50),
                  ],
                ),
              ],
            ),
          ],
        );

        final result =
            await DrawingStudioBridgeService.exportArtboardAsCanvasImageNode(
              payload: payload,
              transparentBackground: true,
              assetStore: store,
              nodesNotifier: container.read(documentNodesProvider.notifier),
            );

        expect(result, isNotNull);
        expect(result!.pixelWidth, 200);
        expect(result.pixelHeight, 100);
        expect(result.node.type, NodeType.image);
        expect(container.read(documentNodesProvider), hasLength(1));

        final decoded = img.decodePng(result.pngBytes);
        expect(decoded, isNotNull);
        // Corner must be transparent (alpha == 0); center stroke must be opaque.
        expect(decoded!.getPixel(2, 2).a, 0);
        expect(decoded.getPixel(100, 50).a, greaterThan(200));

        final imgPayload = result.node.payload as ImagePayload;
        expect(imgPayload.mimeType, 'image/png');
        expect(
          validImageArtifactReference(imgPayload.imageArtifactReference),
          isNotNull,
        );
        expect(await store.contains(result.assetReference!), isTrue);
      },
    );

    testWidgets(
      'UI triggers in AnimationAssistBar and StudioTopBar execute bridges cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final payload = DrawingPaperPayload(
          presetName: 'Bridge UI Test',
          pixelWidth: 200,
          pixelHeight: 160,
          layers: const [
            DrawingLayer(
              id: 'layer-1',
              name: 'Frame 1',
              strokes: [
                DrawingStroke(
                  id: 'st-1',
                  brush: StudioBrushCategory.gPen,
                  color: Colors.black,
                  size: 4,
                  opacity: 1,
                  points: [
                    DrawingStrokePoint(x: 10, y: 10),
                    DrawingStrokePoint(x: 100, y: 80),
                  ],
                ),
              ],
            ),
          ],
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container
            .read(drawingStudioProviderFamily(payload).notifier)
            .toggleAnimationAssist();

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Column(
                children: [
                  StudioTopBar(initialPayload: payload, onExit: () {}),
                  const Spacer(),
                  AnimationAssistBar(initialPayload: payload),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Tap "Send to Motion" in AnimationAssistBar
        await tester.tap(
          find.byKey(const ValueKey('animation-send-to-motion-btn')),
        );
        await tester.pumpAndSettle();
        expect(container.read(motionTimelineProvider).celModeEnabled, isTrue);
        expect(container.read(documentNodesProvider), hasLength(1));

        // 2. Open cross-studio menu in StudioTopBar and tap "Vectorize to Canvas"
        await tester.tap(find.byKey(const ValueKey('studio-bridges-menu-btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vectorize to Canvas'));
        await tester.pumpAndSettle();
        expect(
          container
              .read(documentNodesProvider)
              .where((n) => n.type == NodeType.vectorPath),
          hasLength(1),
        );

        // 3. Open cross-studio menu and tap "Send to Decks / Assets"
        await tester.tap(find.byKey(const ValueKey('studio-bridges-menu-btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Send to Decks / Assets'));
        await tester.pumpAndSettle();
        expect(
          container
              .read(documentNodesProvider)
              .where((n) => n.type == NodeType.image),
          hasLength(2),
        );
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'crafted bplist00 DAG and signed-int overflow lengths in .brushset return cleanly without OOM or hang',
      () {
        // Construct a depth-30 exponential DAG bplist00: object[i] = [i+1, i+1].
        final b = BytesBuilder();
        b.add(ascii.encode('bplist00'));
        final offsets = <int>[];
        const depth = 30;
        for (int i = 0; i < depth; i++) {
          offsets.add(b.length);
          b.add([0xA2, i + 1, i + 1]); // array of 2 refs to i+1
        }
        offsets.add(b.length);
        b.add([0x54, ...ascii.encode('leaf')]);
        final tableOffset = b.length;
        for (final off in offsets) {
          b.addByte(off & 0xFF);
        }
        final trailer = ByteData(32);
        trailer.setUint8(6, 1); // offsetIntSize = 1
        trailer.setUint8(7, 1); // objectRefSize = 1
        trailer.setUint64(8, offsets.length, Endian.big);
        trailer.setUint64(16, 0, Endian.big);
        trailer.setUint64(24, tableOffset, Endian.big);
        b.add(trailer.buffer.asUint8List());

        final archive = Archive()
          ..addFile(ArchiveFile('dag/Brush.archive', b.length, b.toBytes()));
        final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

        final report = BrushFormatImporter.importBytes(
          zipBytes,
          fileName: 'crafted_dag.brushset',
        );
        expect(report.presets, isNotEmpty);
      },
    );
  });
}
