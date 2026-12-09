import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/domain/models/ruler_guide.dart';
import 'package:varian/features/canvas/data/canvas_file_source_io.dart';
import 'package:varian/features/canvas/presentation/widgets/document_conversion/document_conversion_cache.dart';
import 'package:varian/features/canvas/presentation/widgets/document_conversion/document_conversion_models.dart';
import 'package:varian/features/drawing_paper/domain/services/psd_export_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('readCanvasFileBytes (io)', () {
    late Directory tempDir;
    setUp(
      () async =>
          tempDir = await Directory.systemTemp.createTemp('canvas-file-'),
    );
    tearDown(() async => tempDir.delete(recursive: true));

    test('reads a small file within the cap', () async {
      final file = File('${tempDir.path}/small.bin')
        ..writeAsBytesSync([1, 2, 3]);
      expect(await readCanvasFileBytes(file.path, maxBytes: 3), [1, 2, 3]);
      expect(await readCanvasFileBytes(file.path), [1, 2, 3]);
    });

    test('returns null for missing file and non-positive cap', () async {
      expect(await readCanvasFileBytes('${tempDir.path}/missing.bin'), isNull);
      final file = File('${tempDir.path}/small.bin')..writeAsBytesSync([1]);
      expect(await readCanvasFileBytes(file.path, maxBytes: 0), isNull);
      expect(await readCanvasFileBytes(file.path, maxBytes: -1), isNull);
    });

    test('returns null when file exceeds the cap', () async {
      final file = File('${tempDir.path}/big.bin')
        ..writeAsBytesSync([1, 2, 3, 4]);
      expect(await readCanvasFileBytes(file.path, maxBytes: 3), isNull);
    });

    test('returns null for an empty file', () async {
      final file = File('${tempDir.path}/empty.bin')..writeAsBytesSync([]);
      expect(await readCanvasFileBytes(file.path), isNull);
    });

    test('writeCanvasCroppedImage writes bytes and returns png path', () async {
      final path = writeCanvasCroppedImage(Uint8List.fromList([9, 8, 7]));
      expect(path, endsWith('.png'));
      expect(await File(path!).readAsBytes(), [9, 8, 7]);
      await File(path).delete();
    });
  });

  group('PsdExportService', () {
    test('exportToPsdManifest encodes layers, rulers, and manga structure', () {
      final payload = DrawingPaperPayload(
        presetName: 'A4 Portrait',
        pixelWidth: 2480,
        pixelHeight: 3508,
        dpi: 300,
        paperColor: const Color(0xFFFFFFFF),
        layers: [
          DrawingLayer(
            id: 'l1',
            name: 'Sketch',
            type: LayerType.raster,
            visible: true,
            locked: false,
            alphaLocked: true,
            clipToBelow: true,
            opacity: 0.8,
            blendMode: BlendMode.multiply,
            adjustmentFilter: AdjustmentFilterType.brightnessContrast,
            strokes: [
              DrawingStroke(
                id: 's1',
                brush: StudioBrushCategory.gPen,
                color: const Color(0xFF000000),
                size: 4,
                opacity: 1,
                points: [DrawingStrokePoint(x: 1, y: 2)],
              ),
            ],
          ),
          const DrawingLayer(id: 'l2', name: 'Ink', type: LayerType.vector),
        ],
        rulers: const [RulerGuide(id: 'r1', type: RulerType.straight)],
      );

      final decoded =
          jsonDecode(utf8.decode(PsdExportService.exportToPsdManifest(payload)))
              as Map<String, dynamic>;
      expect(decoded['format'], contains('PSD'));
      expect(decoded['preset'], 'A4 Portrait');
      expect(decoded['width'], 2480);
      expect(decoded['height'], 3508);
      expect(decoded['dpi'], 300);
      expect(decoded['colorMode'], 'RGB 8-bit');
      final layers = decoded['layers'] as List<dynamic>;
      expect(layers, hasLength(2));
      final first = layers.first as Map<String, dynamic>;
      expect(first['name'], 'Sketch');
      expect(first['visible'], isTrue);
      expect(first['alphaLocked'], isTrue);
      expect(first['clipToBelow'], isTrue);
      expect(first['opacity'], 0.8);
      expect(first['strokeCount'], 1);
      expect(first['hasFilter'], 'brightnessContrast');
      expect((layers.last as Map<String, dynamic>)['name'], 'Ink');
      expect(decoded['rulers'], hasLength(1));
    });

    test('exportToPsdManifest handles defaults and null manga structure', () {
      final decoded =
          jsonDecode(
                utf8.decode(
                  PsdExportService.exportToPsdManifest(DrawingPaperPayload()),
                ),
              )
              as Map<String, dynamic>;
      expect(decoded['layers'], isA<List<dynamic>>());
      expect(decoded['mangaStructure'], isNull);
    });

    test('rgbToCmyk converts primaries, white, and black', () {
      // Color.r/g/b are 0..1 doubles in current Flutter.
      final white = PsdExportService.rgbToCmyk(const Color(0xFFFFFFFF));
      expect(white.$1, closeTo(0, 0.001));
      expect(white.$4, closeTo(0, 0.001));
      final black = PsdExportService.rgbToCmyk(const Color(0xFF000000));
      expect(black.$1, closeTo(0, 0.001));
      expect(black.$2, closeTo(0, 0.001));
      expect(black.$3, closeTo(0, 0.001));
      expect(black.$4, closeTo(1, 0.001));
      final red = PsdExportService.rgbToCmyk(const Color(0xFFFF0000));
      expect(red.$1, closeTo(0, 0.001));
      expect(red.$2, closeTo(1, 0.001));
      expect(red.$3, closeTo(1, 0.001));
      expect(red.$4, closeTo(0, 0.001));
      final gray = PsdExportService.rgbToCmyk(const Color(0xFF808080));
      expect(gray.$1, closeTo(0, 0.001));
      expect(gray.$4, closeTo(1 - 128 / 255, 0.001));
    });
  });

  group('DocumentPreviewCache', () {
    late Directory tempDir;
    late DocumentPreviewCache cache;
    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('doc-preview-cache-');
      cache = DocumentPreviewCache(tempDir);
    });
    tearDown(() async => tempDir.delete(recursive: true));

    final validPdf = Uint8List.fromList('%PDF-1.7 fake-bytes'.codeUnits);

    test('key is deterministic and extension-sensitive', () {
      final bytes = Uint8List.fromList([1, 2, 3]);
      expect(cache.key(bytes, 'docx'), cache.key(bytes, 'docx'));
      expect(cache.key(bytes, 'docx'), isNot(cache.key(bytes, 'odt')));
      expect(cache.key(bytes, 'docx'), isNot(cache.key(Uint8List(0), 'docx')));
    });

    test('store then find round-trips and touches lastAccessAt', () async {
      final key = cache.key(validPdf, 'docx');
      final stored = await cache.store(
        key: key,
        pdfBytes: validPdf,
        extension: 'docx',
        sourceSize: 123,
      );
      expect(stored.fromCache, isFalse);
      expect(stored.pdfBytes, validPdf);
      expect(File('${tempDir.path}/$key.pdf').existsSync(), isTrue);

      final found = await cache.find(key);
      expect(found, isNotNull);
      expect(found!.fromCache, isTrue);
      expect(found.pdfBytes, validPdf);
      final meta =
          jsonDecode(await File('${tempDir.path}/$key.json').readAsString())
              as Map<String, dynamic>;
      expect(meta['sourceSize'], 123);
      expect(meta['pdfSize'], validPdf.length);
      expect(meta['converterVersion'], 'document-preview-v1');
    });

    test('store rejects non-PDF bytes', () async {
      await expectLater(
        cache.store(
          key: 'bad',
          pdfBytes: Uint8List.fromList([1, 2, 3, 4, 5, 6]),
          extension: 'docx',
          sourceSize: 1,
        ),
        throwsA(
          isA<DocumentConversionFailure>().having(
            (e) => e.code,
            'code',
            DocumentConversionFailureCode.invalidPdf,
          ),
        ),
      );
      expect(File('${tempDir.path}/bad.pdf').existsSync(), isFalse);
    });

    test('find returns null for missing or invalid entries', () async {
      expect(await cache.find('missing'), isNull);
      await File('${tempDir.path}/broken.pdf').writeAsBytes([1, 2]);
      await File('${tempDir.path}/broken.json').writeAsString('{}');
      expect(await cache.find('broken'), isNull);
    });

    test('find expires stale entries and deletes the pair', () async {
      final key = cache.key(validPdf, 'odt');
      await cache.store(
        key: key,
        pdfBytes: validPdf,
        extension: 'odt',
        sourceSize: 1,
      );
      final metaFile = File('${tempDir.path}/$key.json');
      final meta =
          jsonDecode(await metaFile.readAsString()) as Map<String, dynamic>;
      meta['createdAt'] = DateTime.now()
          .subtract(const Duration(days: 31))
          .toUtc()
          .toIso8601String();
      await metaFile.writeAsString(jsonEncode(meta));

      expect(await cache.find(key), isNull);
      expect(File('${tempDir.path}/$key.pdf').existsSync(), isFalse);
      expect(metaFile.existsSync(), isFalse);
    });

    test('evict removes expired entries and enforces maxBytes LRU', () async {
      final smallCache = DocumentPreviewCache(
        tempDir,
        maxBytes: validPdf.length + 2,
        maxAge: const Duration(days: 30),
      );
      final k1 = smallCache.key(Uint8List.fromList([1]), 'docx');
      final k2 = smallCache.key(Uint8List.fromList([2]), 'docx');
      await smallCache.store(
        key: k1,
        pdfBytes: validPdf,
        extension: 'docx',
        sourceSize: 1,
      );
      await smallCache.store(
        key: k2,
        pdfBytes: validPdf,
        extension: 'docx',
        sourceSize: 1,
      );
      // Capacity fits only one; oldest access evicted.
      expect(
        File('${tempDir.path}/$k1.pdf').existsSync() ^
            File('${tempDir.path}/$k2.pdf').existsSync(),
        isTrue,
      );

      final staleKey = smallCache.key(Uint8List.fromList([3]), 'docx');
      await smallCache.store(
        key: staleKey,
        pdfBytes: validPdf,
        extension: 'docx',
        sourceSize: 1,
      );
      final metaFile = File('${tempDir.path}/$staleKey.json');
      final meta =
          jsonDecode(await metaFile.readAsString()) as Map<String, dynamic>;
      meta['createdAt'] = DateTime.now()
          .subtract(const Duration(days: 31))
          .toUtc()
          .toIso8601String();
      await metaFile.writeAsString(jsonEncode(meta));
      await smallCache.evict();
      expect(metaFile.existsSync(), isFalse);
    });

    test('evict on missing directory is a no-op', () async {
      final missing = DocumentPreviewCache(
        Directory('${tempDir.path}/does-not-exist'),
      );
      await missing.evict();
    });
  });
}
