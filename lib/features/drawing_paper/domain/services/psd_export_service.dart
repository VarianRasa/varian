import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

import 'drawing_paper_renderer.dart';
import 'layer_compositor_service.dart';
import 'raster_canvas_engine.dart';

class PsdExportService {
  /// Writes a spec-compliant Adobe Photoshop `.psd` binary (8BPS v1, 8-bit RGB/RGBA)
  /// preserving individual layers, layer names, opacity, blend modes, visibility,
  /// clipping mask flags, DPI resolution metadata, and a merged composite preview.
  static Uint8List exportToPsdBinary(
    DrawingPaperPayload payload, {
    double maxDimension = 2048.0,
  }) {
    final largest = math.max(payload.pixelWidth, payload.pixelHeight);
    final scale = largest > maxDimension && maxDimension > 0
        ? maxDimension / largest
        : 1.0;
    final width = math.max(1, (payload.pixelWidth * scale).round());
    final height = math.max(1, (payload.pixelHeight * scale).round());
    final pixelCount = width * height;

    // Collect non-folder, non-adjustment layers bottom-to-top (PSD layer order).
    final exportLayers = <({DrawingLayer layer, RasterSurface surface})>[];
    for (int i = payload.layers.length - 1; i >= 0; i--) {
      final layer = payload.layers[i];
      if (layer.type == LayerType.folder ||
          layer.type == LayerType.adjustment) {
        continue;
      }
      final rendered = LayerCompositorService.renderLayerToSurface(
        layer,
        width: width,
        height: height,
        scale: scale,
      );
      exportLayers.add((layer: layer, surface: rendered));
    }

    // Also include a Background layer so Photoshop/Krita shows the paper color.
    final backgroundSurface = RasterSurface.solid(
      width,
      height,
      payload.paperColor,
    );
    exportLayers.insert(0, (
      layer: const DrawingLayer(id: 'bg', name: 'Paper Background'),
      surface: backgroundSurface,
    ));

    final out = BytesBuilder(copy: false);

    // 1. File Header Section (26 bytes)
    out.add(ascii.encode('8BPS')); // Signature
    out.add(_u16(1)); // Version 1 (PSD)
    out.add(Uint8List(6)); // Reserved zeros
    out.add(_u16(4)); // Channels: R, G, B, A
    out.add(_u32(height)); // Height
    out.add(_u32(width)); // Width
    out.add(_u16(8)); // Bits per channel
    out.add(_u16(3)); // Color mode: 3 = RGB

    // 2. Color Mode Data Section (empty for RGB)
    out.add(_u32(0));

    // 3. Image Resources Section (ResolutionInfo ID 1005 for DPI)
    final resources = _buildResolutionResource(payload.dpi);
    out.add(_u32(resources.length));
    out.add(resources);

    // 4. Layer and Mask Information Section
    final layerInfo = _buildLayerInfoSection(exportLayers, width, height);
    final layerAndMask = BytesBuilder(copy: false);
    layerAndMask.add(_u32(layerInfo.length));
    layerAndMask.add(layerInfo);
    layerAndMask.add(_u32(0)); // Global layer mask info length
    final lmBytes = layerAndMask.toBytes();
    out.add(_u32(lmBytes.length));
    out.add(lmBytes);

    // 5. Composite Merged Image Data Section (Raw planar R, G, B, A)
    final merged = DrawingPaperRenderer.buildRasterPreview(
      payload,
      scale: scale,
    ).surface;
    out.add(_u16(0)); // Compression = 0 (Raw data)
    for (int channel = 0; channel < 4; channel++) {
      final plane = Uint8List(pixelCount);
      for (int p = 0; p < pixelCount; p++) {
        plane[p] = merged.pixels[p * 4 + channel];
      }
      out.add(plane);
    }

    return out.toBytes();
  }

  static Uint8List _buildResolutionResource(double dpi) {
    final resData = BytesBuilder(copy: false);
    final fixedDpi = (dpi.clamp(1.0, 2400.0) * 65536.0).round();
    resData.add(_u32(fixedDpi)); // hRes (fixed 16.16)
    resData.add(_u16(1)); // hResUnit: pixels per inch
    resData.add(_u16(2)); // widthUnit: cm
    resData.add(_u32(fixedDpi)); // vRes (fixed 16.16)
    resData.add(_u16(1)); // vResUnit: pixels per inch
    resData.add(_u16(2)); // heightUnit: cm
    final dataBytes = resData.toBytes();

    final block = BytesBuilder(copy: false);
    block.add(ascii.encode('8BIM'));
    block.add(_u16(1005)); // ResolutionInfo resource ID
    block.add(_u16(0)); // Empty Pascal string padded to even (2 bytes)
    block.add(_u32(dataBytes.length));
    block.add(dataBytes);
    return block.toBytes();
  }

  static Uint8List _buildLayerInfoSection(
    List<({DrawingLayer layer, RasterSurface surface})> layers,
    int width,
    int height,
  ) {
    final body = BytesBuilder(copy: false);
    body.add(_i16(layers.length));

    final channelByteLength = 2 + width * height; // 2 bytes compression + raw

    // Layer records
    for (final entry in layers) {
      final layer = entry.layer;
      body.add(_u32(0)); // top
      body.add(_u32(0)); // left
      body.add(_u32(height)); // bottom
      body.add(_u32(width)); // right
      body.add(_u16(4)); // 4 channels: Alpha (-1), R (0), G (1), B (2)

      for (final chId in const [-1, 0, 1, 2]) {
        body.add(_i16(chId));
        body.add(_u32(channelByteLength));
      }

      body.add(ascii.encode('8BIM'));
      body.add(ascii.encode(_psdBlendKey(layer.blendMode)));
      body.addByte((layer.opacity.clamp(0.0, 1.0) * 255).round());
      body.addByte(layer.clipToBelow ? 1 : 0); // Clipping: 0 base, 1 non-base
      final flags =
          (layer.alphaLocked ? 0x01 : 0) | (!layer.visible ? 0x02 : 0);
      body.addByte(flags);
      body.addByte(0); // Filler

      // Extra data field: layer mask (0), blending ranges (0), Pascal name (pad 4)
      final safeName = layer.name.replaceAll(RegExp(r'[^\x20-\x7E]'), '_');
      final trimmedName = safeName.length > 250
          ? safeName.substring(0, 250)
          : safeName;
      final nameBytes = ascii.encode(trimmedName);
      final nameBlockLen = ((1 + nameBytes.length + 3) ~/ 4) * 4;
      final extra = BytesBuilder(copy: false);
      extra.add(_u32(0)); // Layer mask data length
      extra.add(_u32(0)); // Layer blending ranges length
      extra.addByte(nameBytes.length);
      extra.add(nameBytes);
      final pad = nameBlockLen - (1 + nameBytes.length);
      if (pad > 0) extra.add(Uint8List(pad));
      final extraBytes = extra.toBytes();
      body.add(_u32(extraBytes.length));
      body.add(extraBytes);
    }

    // Channel image data (planar per layer: A, R, G, B)
    final pixelCount = width * height;
    for (final entry in layers) {
      final pixels = entry.surface.pixels;
      for (final rgbaOffset in const [3, 0, 1, 2]) {
        body.add(_u16(0)); // Raw compression
        final plane = Uint8List(pixelCount);
        for (int p = 0; p < pixelCount; p++) {
          plane[p] = pixels[p * 4 + rgbaOffset];
        }
        body.add(plane);
      }
    }

    final raw = body.toBytes();
    if (raw.length.isOdd) {
      return Uint8List.fromList([...raw, 0]);
    }
    return raw;
  }

  static String _psdBlendKey(BlendMode mode) => switch (mode) {
    BlendMode.multiply => 'mul ',
    BlendMode.darken => 'dark',
    BlendMode.colorBurn => 'idiv',
    BlendMode.screen => 'scrn',
    BlendMode.lighten => 'lite',
    BlendMode.colorDodge => 'div ',
    BlendMode.plus => 'lddg',
    BlendMode.overlay => 'over',
    BlendMode.softLight => 'sLit',
    BlendMode.hardLight => 'hLit',
    BlendMode.difference => 'diff',
    BlendMode.exclusion => 'smud',
    BlendMode.hue => 'hue ',
    BlendMode.saturation => 'sat ',
    BlendMode.color => 'colr',
    BlendMode.luminosity => 'lum ',
    _ => 'norm',
  };

  static Uint8List _u16(int v) =>
      (ByteData(2)..setUint16(0, v & 0xFFFF, Endian.big)).buffer.asUint8List();

  static Uint8List _i16(int v) =>
      (ByteData(2)..setInt16(0, v, Endian.big)).buffer.asUint8List();

  static Uint8List _u32(int v) =>
      (ByteData(4)..setUint32(0, v, Endian.big)).buffer.asUint8List();

  /// Structured JSON manifest describing all Drawing Paper layers and guides.
  static Uint8List exportToPsdManifest(DrawingPaperPayload payload) {
    final manifest = {
      'format': 'Adobe Photoshop Layered Document (PSD Compatible)',
      'version': '1.0',
      'preset': payload.presetName,
      'width': payload.pixelWidth,
      'height': payload.pixelHeight,
      'dpi': payload.dpi,
      'colorMode': 'RGB 8-bit',
      'paperColor': payload.paperColor.toARGB32(),
      'layers': payload.layers.map((l) {
        return {
          'name': l.name,
          'type': l.type.name,
          'visible': l.visible,
          'locked': l.locked,
          'alphaLocked': l.alphaLocked,
          'clipToBelow': l.clipToBelow,
          'isReference': l.isReference,
          'hasMask': l.hasMask,
          'opacity': l.opacity,
          'blendMode': l.blendMode.name,
          'strokeCount': l.strokes.length,
          'hasFilter': l.adjustmentFilter?.name,
        };
      }).toList(),
      'rulers': payload.rulers.map((r) => r.toJson()).toList(),
      'mangaStructure': payload.mangaStructure?.toJson(),
    };

    final jsonStr = const JsonEncoder.withIndent('  ').convert(manifest);
    return Uint8List.fromList(utf8.encode(jsonStr));
  }

  /// Computes approximate CMYK channels from an sRGB [Color].
  static (double c, double m, double y, double k) rgbToCmyk(Color color) {
    final r = color.r;
    final g = color.g;
    final b = color.b;

    final k = 1.0 - [r, g, b].reduce((curr, next) => curr > next ? curr : next);
    if (k >= 1.0) {
      return (0.0, 0.0, 0.0, 1.0);
    }

    final c = (1.0 - r - k) / (1.0 - k);
    final m = (1.0 - g - k) / (1.0 - k);
    final y = (1.0 - b - k) / (1.0 - k);

    return (
      c.clamp(0.0, 1.0),
      m.clamp(0.0, 1.0),
      y.clamp(0.0, 1.0),
      k.clamp(0.0, 1.0),
    );
  }
}
