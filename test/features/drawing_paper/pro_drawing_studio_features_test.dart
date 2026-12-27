import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/data/community_artwork_service.dart';
import 'package:varian/features/drawing_paper/domain/models/brush_engine_config.dart';
import 'package:varian/features/drawing_paper/domain/models/ruler_guide.dart';
import 'package:varian/features/drawing_paper/domain/services/adjustment_filter_service.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/brush_format_importer.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/capy_preset_catalog.dart';
import 'package:varian/features/drawing_paper/domain/services/brush_engines/native_bridge/native_engine_types.dart';
import 'package:varian/features/drawing_paper/domain/services/color_harmony_service.dart';
import 'package:varian/features/drawing_paper/domain/services/flood_fill_service.dart';
import 'package:varian/features/drawing_paper/domain/services/palette_codec.dart';
import 'package:varian/features/drawing_paper/domain/services/raster_canvas_engine.dart';
import 'package:varian/features/drawing_paper/domain/services/ruler_assist_service.dart';
import 'package:varian/features/drawing_paper/domain/services/studio_filter_service.dart';
import 'package:varian/features/drawing_paper/domain/services/tiled_raster_surface.dart';

void main() {
  group('ColorHarmonyService & PaletteCodec', () {
    test('generates all harmony modes and tonal ramp', () {
      const seed = Color(0xFF3B82F6);
      expect(
        ColorHarmonyService.generate(seed, ColorHarmonyMode.complementary),
        hasLength(2),
      );
      expect(
        ColorHarmonyService.generate(seed, ColorHarmonyMode.analogous),
        hasLength(5),
      );
      expect(
        ColorHarmonyService.generate(seed, ColorHarmonyMode.triadic),
        hasLength(3),
      );
      expect(
        ColorHarmonyService.generate(seed, ColorHarmonyMode.splitComplementary),
        hasLength(3),
      );
      expect(
        ColorHarmonyService.generate(seed, ColorHarmonyMode.tetradic),
        hasLength(4),
      );
      expect(ColorHarmonyService.tonalRamp(seed, steps: 6), hasLength(6));
      expect(ColorHarmonyService.tryParseHex('#3b82f6'), seed);
      expect(ColorHarmonyService.toHex(seed), '#3B82F6');
      final proofed = ColorHarmonyService.softProofCmyk(
        const Color(0xFF00FF00),
      );
      expect(proofed.g, lessThan(1.0));
    });

    test('round-trips GIMP GPL and Adobe ACO v1 palettes', () {
      const palette = ArtistPalette(
        id: 'test_p',
        name: 'Warm Trio',
        colors: [Color(0xFFEF4444), Color(0xFFF59E0B), Color(0xFF10B981)],
      );
      final gpl = PaletteCodec.encodeGpl(palette);
      final decodedGpl = PaletteCodec.decodeGpl(gpl);
      expect(decodedGpl.name, 'Warm Trio');
      expect(decodedGpl.colors, hasLength(3));
      expect(decodedGpl.colors.first.toARGB32(), 0xFFEF4444);

      final acoBytes = PaletteCodec.encodeAco(palette);
      final decodedAco = PaletteCodec.decodeAco(acoBytes, name: 'Test ACO');
      expect(decodedAco.name, 'Test ACO');
      expect(decodedAco.colors, hasLength(3));
      expect(decodedAco.colors[2].toARGB32(), 0xFF10B981);
    });
  });

  group('AdjustmentFilterService', () {
    test('invert and grayscale matrices mutate RGBA bytes accurately', () {
      final bytes = Uint8List.fromList([200, 100, 50, 255]);
      final invertMat = AdjustmentFilterService.matrixFor(
        AdjustmentFilterType.invert,
        const {},
      );
      AdjustmentFilterService.applyMatrixToRgbaBytes(bytes, invertMat);
      expect(bytes, [55, 155, 205, 255]);

      final grayMat = AdjustmentFilterService.matrixFor(
        AdjustmentFilterType.grayscale,
        const {'amount': 1.0},
      );
      AdjustmentFilterService.applyMatrixToRgbaBytes(bytes, grayMat);
      expect(bytes[0], equals(bytes[1]));
      expect(bytes[1], equals(bytes[2]));
    });
  });

  group('RulerAssistService', () {
    test('symmetryMirror emits mirrored and mandala strokes', () {
      final stroke = DrawingStroke(
        id: 's1',
        brush: StudioBrushCategory.gPen,
        color: Colors.black,
        size: 4,
        opacity: 1,
        points: const [
          DrawingStrokePoint(x: 150, y: 100),
          DrawingStrokePoint(x: 180, y: 120),
        ],
      );
      final mirror = const RulerGuide(
        id: 'r1',
        type: RulerType.symmetryMirror,
        origin: Offset(100, 100),
        target: Offset(100, 200),
        symmetrySlices: 2,
      );
      final mirrored = RulerAssistService.expandSymmetryStrokes(stroke, [
        mirror,
      ]);
      expect(mirrored, hasLength(2));
      expect(mirrored[1].points.first.x, closeTo(50.0, 0.5));

      final mandala = mirror.copyWith(symmetrySlices: 6);
      final radial = RulerAssistService.expandSymmetryStrokes(stroke, [
        mandala,
      ]);
      expect(radial, hasLength(6));
    });

    test('perspective 1-point snaps stroke along VP ray', () {
      final vp = const Offset(0, 0);
      final ruler = RulerGuide(
        id: 'p1',
        type: RulerType.perspective1Point,
        origin: vp,
        target: const Offset(100, 100),
        vanishingPoints: [vp],
      );
      final stroke = const DrawingStroke(
        id: 's2',
        brush: StudioBrushCategory.gPen,
        color: Colors.black,
        size: 2,
        opacity: 1,
        points: [
          DrawingStrokePoint(x: 50, y: 50),
          DrawingStrokePoint(x: 100, y: 108),
        ],
      );
      final snapped = RulerAssistService.snapStroke(stroke, [ruler]);
      expect(snapped.points.last.x, closeTo(snapped.points.last.y, 1.0));
    });
  });

  group('TiledRasterSurface', () {
    test(
      'stays sparse, tracks dirty tiles, and supports tile undo snapshots',
      () {
        final tiled = TiledRasterSurface(width: 512, height: 512);
        expect(tiled.allocatedTileCount, 0);

        tiled.blendColor(10, 10, const Color(0xFFFF0000));
        expect(tiled.allocatedTileCount, 1);
        final snap = tiled.snapshotTiles(tiled.dirtyTiles);
        tiled.consumeDirtyTiles();

        tiled.blendColor(200, 200, const Color(0xFF0000FF));
        expect(tiled.allocatedTileCount, 2);
        expect(tiled.dirtyTiles, hasLength(1));

        final target = RasterSurface(width: 512, height: 512);
        final dirtyBounds = tiled.flushDirtyTo(target);
        expect(dirtyBounds, isNotNull);
        expect(target.colorAt(200, 200).toARGB32(), 0xFF0000FF);

        tiled.restoreTiles(snap);
        expect(tiled.colorAt(10, 10).toARGB32(), 0xFFFF0000);
      },
    );
  });

  group('StudioFilterService & Magic Wand', () {
    test('applies pixel filters and magic wand selects contiguous area', () {
      final surface = RasterSurface.solid(40, 40, Colors.white);
      for (int y = 10; y < 30; y++) {
        for (int x = 10; x < 30; x++) {
          surface.setColor(x, y, const Color(0xFF0000FF));
        }
      }
      final inverted = StudioFilterService.apply(
        surface,
        StudioRasterFilterKind.invert,
        strength: 1.0,
      );
      expect(inverted.colorAt(20, 20).toARGB32(), 0xFFFFFF00);

      final liquified = StudioFilterService.liquifyPush(
        surface,
        center: const Offset(20, 20),
        delta: const Offset(8, 0),
        brushRadius: 12,
      );
      expect(liquified.width, 40);

      final wand = FloodFillService.magicWandSelect(
        surface: surface,
        seedPoint: const Offset(20, 20),
        surfaceScale: 1.0,
        tolerance: 10.0,
      );
      expect(wand.isNotEmpty, isTrue);
      expect(wand.boundingBox!.width, greaterThanOrEqualTo(18));
      expect(wand.boundingBox!.width, lessThanOrEqualTo(22));
    });
  });

  group('CapyPresetCatalog (141), DualBrushConfig & BrushFormatImporter', () {
    test('exposes all 141 CapyCanvas presets with valid native IDs', () {
      expect(CapyPresetCatalog.all, hasLength(141));
      for (final entry in CapyPresetCatalog.all) {
        expect(CapyNativePresetIds.resolve(entry.id), entry.discriminant);
      }
    });

    test('DualBrushConfig round-trips through BrushStudioConfig JSON', () {
      const cfg = BrushStudioConfig(
        id: 'dual_test',
        name: 'Dual Ink',
        dualBrush: DualBrushConfig(
          enabled: true,
          secondaryPresetId: 'cc-charcoal',
          combineMode: DualBrushCombineMode.mask,
          sizeScale: 0.75,
          opacity: 0.55,
          spacingScale: 1.2,
        ),
      );
      final parsed = BrushStudioConfig.fromJson(cfg.toJson());
      expect(parsed.dualBrush.enabled, isTrue);
      expect(parsed.dualBrush.secondaryPresetId, 'cc-charcoal');
      expect(parsed.dualBrush.combineMode, DualBrushCombineMode.mask);
      expect(parsed.dualBrush.sizeScale, closeTo(0.75, 0.001));
    });

    test('BrushFormatImporter parses .abr v2 and .brushset zip archives', () {
      final abr = ByteData(4)
        ..setUint16(0, 2, Endian.big)
        ..setUint16(2, 3, Endian.big);
      final abrReport = BrushFormatImporter.importBytes(
        abr.buffer.asUint8List(),
        fileName: 'ink_set.abr',
      );
      expect(abrReport.presets, hasLength(3));

      final archive = Archive()
        ..addFile(
          ArchiveFile(
            'MyInker/Brush.archive',
            utf8.encode('plist').length,
            utf8.encode('plist'),
          ),
        );
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));
      final procreateReport = BrushFormatImporter.importBytes(
        zipBytes,
        fileName: 'studio.brushset',
      );
      expect(procreateReport.presets.first.name, 'MyInker');
    });
  });

  group('CommunityArtworkItem', () {
    test('formats free, USD, EUR, and IDR pricing accurately', () {
      final free = CommunityArtworkItem(
        id: 'a1',
        ownerUserId: 'u1',
        title: 'Study',
        category: ArtworkCategory.sketch,
        createdAt: DateTime(2026),
      );
      expect(free.formattedPrice, 'Free');

      final usd = CommunityArtworkItem(
        id: 'a2',
        ownerUserId: 'u1',
        title: 'Hero',
        category: ArtworkCategory.illustration,
        priceCents: 2550,
        currency: ArtworkCurrency.usd,
        createdAt: DateTime(2026),
      );
      expect(usd.formattedPrice, '\$25.50');

      final idr = CommunityArtworkItem(
        id: 'a3',
        ownerUserId: 'u1',
        title: 'Pemandangan',
        category: ArtworkCategory.painting,
        priceCents: 150000,
        currency: ArtworkCurrency.idr,
        createdAt: DateTime(2026),
      );
      expect(idr.formattedPrice, 'Rp 150.000');

      final roundTrip = CommunityArtworkItem.fromJson(idr.toLocalJson());
      expect(roundTrip.formattedPrice, 'Rp 150.000');
      expect(roundTrip.category, ArtworkCategory.painting);
    });
  });
}
