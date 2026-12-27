import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:uuid/uuid.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';

/// Spec-compliant Adobe Photoshop `.psd` binary parser (8BPS v1, 8-bit RGB/RGBA).
///
/// Decodes document dimensions, ResolutionInfo (ID 1005) DPI metadata,
/// individual layers (bounds, Raw + PackBits RLE channel decompression,
/// blend modes, opacity, visibility, clipping, alpha-lock, Pascal names),
/// and falls back cleanly to the composite merged image if a PSD file contains
/// no layer section.
class PsdImportService {
  static const _uuid = Uuid();

  /// Imports a `.psd` binary payload into a ready-to-edit [DrawingPaperPayload].
  /// Returns `null` if the bytes are not a valid 8-bit RGB/RGBA PSD v1 file.
  static DrawingPaperPayload? importFromPsdBinary(
    Uint8List bytes, {
    String? documentName,
  }) {
    if (bytes.length < 26) return null;
    final reader = _PsdReader(bytes);

    // 1. Header Section (26 bytes)
    final signature = reader.readAscii(4);
    if (signature != '8BPS') return null;
    final version = reader.readU16();
    if (version != 1) return null; // PSD v1 (not PSB)
    reader.skip(6); // Reserved
    final docChannels = reader.readU16();
    final docHeight = reader.readU32();
    final docWidth = reader.readU32();
    final depth = reader.readU16();
    final colorMode = reader.readU16();

    if (docWidth <= 0 ||
        docHeight <= 0 ||
        docWidth > 16384 ||
        docHeight > 16384 ||
        depth != 8 ||
        (colorMode != 3 && colorMode != 1)) {
      return null;
    }

    // 2. Color Mode Data Section
    final colorModeLen = reader.readU32();
    if (!reader.canRead(colorModeLen)) return null;
    reader.skip(colorModeLen);

    // 3. Image Resources Section (extract DPI from resource ID 1005 if present)
    var dpi = 300.0;
    final resourcesLen = reader.readU32();
    if (!reader.canRead(resourcesLen)) return null;
    final resourcesEnd = reader.offset + resourcesLen;
    while (reader.offset + 12 <= resourcesEnd) {
      final resSig = reader.readAscii(4);
      if (resSig != '8BIM') {
        reader.offset = resourcesEnd;
        break;
      }
      final resId = reader.readU16();
      final nameLen = reader.readU8();
      // Pascal string padded to even total size (including length byte)
      final paddedNameLen = (nameLen + 1).isOdd ? nameLen + 1 : nameLen;
      reader.skip(paddedNameLen);
      if (reader.offset + 4 > resourcesEnd) break;
      final dataLen = reader.readU32();
      final dataStart = reader.offset;
      if (resId == 1005 && dataLen >= 16 && dataStart + 4 <= resourcesEnd) {
        final fixedHRes = reader.readU32();
        final parsedDpi = fixedHRes / 65536.0;
        if (parsedDpi >= 36.0 && parsedDpi <= 2400.0) {
          dpi = parsedDpi;
        }
      }
      reader.offset = dataStart + dataLen + (dataLen.isOdd ? 1 : 0);
    }
    reader.offset = resourcesEnd;

    // 4. Layer and Mask Information Section
    final importedLayers = <DrawingLayer>[];
    if (reader.canRead(4)) {
      final layerAndMaskLen = reader.readU32();
      final layerAndMaskEnd = math.min(
        bytes.length,
        reader.offset + layerAndMaskLen,
      );
      if (layerAndMaskLen >= 6 && reader.canRead(4)) {
        final layerInfoLen = reader.readU32();
        final layerInfoEnd = math.min(
          layerAndMaskEnd,
          reader.offset + layerInfoLen,
        );
        if (layerInfoLen >= 2 && reader.offset + 2 <= layerInfoEnd) {
          final rawLayerCount = reader.readI16();
          final layerCount = rawLayerCount.abs();
          final records = <_PsdLayerRecord>[];

          for (int i = 0; i < layerCount && reader.offset < layerInfoEnd; i++) {
            final record = _readLayerRecord(reader, layerInfoEnd);
            if (record == null) break;
            records.add(record);
          }

          // Channel image data follows all layer records in bottom-to-top order.
          final bottomToTop = <DrawingLayer>[];
          for (final record in records) {
            final decoded = _decodeLayerRecord(
              reader,
              record,
              layerInfoEnd,
              docWidth,
              docHeight,
              isGrayscale: colorMode == 1,
            );
            if (decoded != null) {
              bottomToTop.add(decoded);
            }
          }

          // Reverse to Varian top-to-bottom UI stacking order.
          for (int i = bottomToTop.length - 1; i >= 0; i--) {
            importedLayers.add(bottomToTop[i]);
          }
        }
      }
      reader.offset = layerAndMaskEnd;
    }

    // 5. Fallback to Composite Merged Image Data if no layers were decoded
    if (importedLayers.isEmpty && reader.canRead(2)) {
      final compositeLayer = _decodeCompositeFallback(
        reader,
        docWidth,
        docHeight,
        docChannels,
        isGrayscale: colorMode == 1,
      );
      if (compositeLayer != null) {
        importedLayers.add(compositeLayer);
      }
    }

    if (importedLayers.isEmpty) return null;

    return DrawingPaperPayload(
      presetName: documentName ?? 'Imported PSD',
      dpi: dpi,
      pixelWidth: docWidth.toDouble(),
      pixelHeight: docHeight.toDouble(),
      paperColor: Colors.white,
      layers: importedLayers,
      activeLayerIndex: 0,
    );
  }

  static _PsdLayerRecord? _readLayerRecord(_PsdReader reader, int limit) {
    if (reader.offset + 18 > limit) return null;
    final top = reader.readI32();
    final left = reader.readI32();
    final bottom = reader.readI32();
    final right = reader.readI32();
    final channelCount = reader.readU16();

    final channels = <({int id, int byteLength})>[];
    for (int c = 0; c < channelCount; c++) {
      if (reader.offset + 6 > limit) return null;
      final chId = reader.readI16();
      final chLen = reader.readU32();
      channels.add((id: chId, byteLength: chLen));
    }

    if (reader.offset + 16 > limit) return null;
    final blendSig = reader.readAscii(4);
    if (blendSig != '8BIM') return null;
    final blendKey = reader.readAscii(4);
    final opacityByte = reader.readU8();
    final clipping = reader.readU8();
    final flags = reader.readU8();
    reader.skip(1); // Filler

    final extraLen = reader.readU32();
    final extraEnd = math.min(limit, reader.offset + extraLen);

    var name = 'Layer';
    if (reader.offset + 4 <= extraEnd) {
      final maskLen = reader.readU32();
      reader.offset = math.min(extraEnd, reader.offset + maskLen);
    }
    if (reader.offset + 4 <= extraEnd) {
      final blendRangesLen = reader.readU32();
      reader.offset = math.min(extraEnd, reader.offset + blendRangesLen);
    }
    if (reader.offset < extraEnd) {
      final nameLen = reader.readU8();
      if (reader.offset + nameLen <= extraEnd) {
        name = utf8
            .decode(reader.readBytes(nameLen), allowMalformed: true)
            .trim();
        if (name.isEmpty) name = 'Layer';
      }
    }
    reader.offset = extraEnd;

    return _PsdLayerRecord(
      top: top,
      left: left,
      bottom: bottom,
      right: right,
      channels: channels,
      blendMode: _flutterBlendMode(blendKey),
      opacity: opacityByte / 255.0,
      clipToBelow: clipping != 0,
      alphaLocked: (flags & 0x01) != 0,
      visible: (flags & 0x02) == 0,
      name: name,
    );
  }

  static DrawingLayer? _decodeLayerRecord(
    _PsdReader reader,
    _PsdLayerRecord record,
    int limit,
    int docWidth,
    int docHeight, {
    required bool isGrayscale,
  }) {
    final width = math.max(0, record.right - record.left);
    final height = math.max(0, record.bottom - record.top);

    final channelPlanes = <int, Uint8List>{};
    for (final ch in record.channels) {
      final start = reader.offset;
      final end = math.min(limit, start + ch.byteLength);
      if (ch.byteLength >= 2 && width > 0 && height > 0 && start + 2 <= end) {
        final compression = reader.readU16();
        final plane = _decodeChannelPlane(
          reader,
          compression: compression,
          width: width,
          height: height,
          limit: end,
        );
        if (plane != null) {
          channelPlanes[ch.id] = plane;
        }
      }
      reader.offset = end;
    }

    if (width == 0 || height == 0) {
      return DrawingLayer(
        id: 'psd_${_uuid.v4()}',
        name: record.name,
        visible: record.visible,
        alphaLocked: record.alphaLocked,
        clipToBelow: record.clipToBelow,
        opacity: record.opacity.clamp(0.0, 1.0),
        blendMode: record.blendMode,
      );
    }

    final pixelCount = width * height;
    final rPlane = channelPlanes[0];
    final gPlane = isGrayscale ? rPlane : channelPlanes[1];
    final bPlane = isGrayscale ? rPlane : channelPlanes[2];
    final aPlane = channelPlanes[-1];

    final rgba = Uint8List(pixelCount * 4);
    for (int p = 0; p < pixelCount; p++) {
      final o = p * 4;
      rgba[o] = rPlane != null ? rPlane[p] : 0;
      rgba[o + 1] = gPlane != null ? gPlane[p] : rgba[o];
      rgba[o + 2] = bPlane != null ? bPlane[p] : rgba[o];
      rgba[o + 3] = aPlane != null ? aPlane[p] : 255;
    }

    final decodedImg = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgba.buffer,
      numChannels: 4,
    );
    final pngBytes = img.encodePng(decodedImg);

    return DrawingLayer(
      id: 'psd_${_uuid.v4()}',
      name: record.name,
      visible: record.visible,
      alphaLocked: record.alphaLocked,
      clipToBelow: record.clipToBelow,
      opacity: record.opacity.clamp(0.0, 1.0),
      blendMode: record.blendMode,
      imageDataBase64: base64Encode(pngBytes),
      imageBounds: Rect.fromLTWH(
        record.left.toDouble(),
        record.top.toDouble(),
        width.toDouble(),
        height.toDouble(),
      ),
    );
  }

  static DrawingLayer? _decodeCompositeFallback(
    _PsdReader reader,
    int width,
    int height,
    int channels, {
    required bool isGrayscale,
  }) {
    if (channels < 1 || !reader.canRead(2)) return null;
    final compression = reader.readU16();
    final planeCount = math.min(channels, 4);
    final planes = <Uint8List>[];

    if (compression == 0) {
      final planeLen = width * height;
      for (int c = 0; c < planeCount; c++) {
        if (!reader.canRead(planeLen)) return null;
        planes.add(reader.readBytes(planeLen));
      }
    } else if (compression == 1) {
      // PackBits RLE: scanline byte counts for all channels * height come first
      final totalRows = channels * height;
      if (!reader.canRead(totalRows * 2)) return null;
      final rowCounts = List<int>.generate(totalRows, (_) => reader.readU16());
      for (int c = 0; c < planeCount; c++) {
        final plane = Uint8List(width * height);
        for (int y = 0; y < height; y++) {
          final count = rowCounts[c * height + y];
          final rowEnd = math.min(reader.length, reader.offset + count);
          _decodePackBitsRow(reader, plane, y * width, width, rowEnd);
          reader.offset = rowEnd;
        }
        planes.add(plane);
      }
    } else {
      return null;
    }

    if (planes.isEmpty) return null;
    final pixelCount = width * height;
    final rgba = Uint8List(pixelCount * 4);
    final r = planes[0];
    final g = isGrayscale || planes.length < 2 ? r : planes[1];
    final b = isGrayscale || planes.length < 3 ? r : planes[2];
    final a = !isGrayscale && planes.length >= 4 ? planes[3] : null;
    for (int p = 0; p < pixelCount; p++) {
      final o = p * 4;
      rgba[o] = r[p];
      rgba[o + 1] = g[p];
      rgba[o + 2] = b[p];
      rgba[o + 3] = a != null ? a[p] : 255;
    }
    final compositeImg = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgba.buffer,
      numChannels: 4,
    );
    return DrawingLayer(
      id: 'psd_composite_${_uuid.v4()}',
      name: 'Composite Layer',
      imageDataBase64: base64Encode(img.encodePng(compositeImg)),
      imageBounds: Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );
  }

  static Uint8List? _decodeChannelPlane(
    _PsdReader reader, {
    required int compression,
    required int width,
    required int height,
    required int limit,
  }) {
    final planeLen = width * height;
    if (compression == 0) {
      if (reader.offset + planeLen > limit) return null;
      return reader.readBytes(planeLen);
    }
    if (compression == 1) {
      if (reader.offset + height * 2 > limit) return null;
      final rowCounts = List<int>.generate(height, (_) => reader.readU16());
      final out = Uint8List(planeLen);
      for (int y = 0; y < height; y++) {
        final rowEnd = math.min(limit, reader.offset + rowCounts[y]);
        _decodePackBitsRow(reader, out, y * width, width, rowEnd);
        reader.offset = rowEnd;
      }
      return out;
    }
    return null;
  }

  /// Decodes a single Adobe PackBits RLE scanline into [dest] starting at [destOffset].
  static void _decodePackBitsRow(
    _PsdReader reader,
    Uint8List dest,
    int destOffset,
    int rowWidth,
    int limit,
  ) {
    var written = 0;
    while (written < rowWidth && reader.offset < limit) {
      final header = reader.readI8();
      if (header >= 0) {
        final count = header + 1;
        for (int i = 0; i < count && reader.offset < limit; i++) {
          final byte = reader.readU8();
          if (written < rowWidth) {
            dest[destOffset + written] = byte;
            written++;
          }
        }
      } else if (header != -128) {
        if (reader.offset >= limit) break;
        final count = 1 - header;
        final value = reader.readU8();
        for (int i = 0; i < count && written < rowWidth; i++) {
          dest[destOffset + written] = value;
          written++;
        }
      }
    }
  }

  static BlendMode _flutterBlendMode(String key) => switch (key) {
    'mul ' => BlendMode.multiply,
    'dark' => BlendMode.darken,
    'idiv' => BlendMode.colorBurn,
    'scrn' => BlendMode.screen,
    'lite' => BlendMode.lighten,
    'div ' => BlendMode.colorDodge,
    'lddg' => BlendMode.plus,
    'over' => BlendMode.overlay,
    'sLit' => BlendMode.softLight,
    'hLit' => BlendMode.hardLight,
    'diff' => BlendMode.difference,
    'smud' => BlendMode.exclusion,
    'hue ' => BlendMode.hue,
    'sat ' => BlendMode.saturation,
    'colr' => BlendMode.color,
    'lum ' => BlendMode.luminosity,
    _ => BlendMode.srcOver,
  };
}

class _PsdLayerRecord {
  final int top;
  final int left;
  final int bottom;
  final int right;
  final List<({int id, int byteLength})> channels;
  final BlendMode blendMode;
  final double opacity;
  final bool clipToBelow;
  final bool alphaLocked;
  final bool visible;
  final String name;

  const _PsdLayerRecord({
    required this.top,
    required this.left,
    required this.bottom,
    required this.right,
    required this.channels,
    required this.blendMode,
    required this.opacity,
    required this.clipToBelow,
    required this.alphaLocked,
    required this.visible,
    required this.name,
  });
}

class _PsdReader {
  final Uint8List bytes;
  final ByteData _data;
  int offset = 0;

  _PsdReader(this.bytes) : _data = ByteData.sublistView(bytes);

  int get length => bytes.length;

  bool canRead(int count) => offset + count <= bytes.length;

  void skip(int count) {
    offset = math.min(bytes.length, offset + count);
  }

  int readU8() => bytes[offset++];

  int readI8() => _data.getInt8(offset++);

  int readU16() {
    final v = _data.getUint16(offset, Endian.big);
    offset += 2;
    return v;
  }

  int readI16() {
    final v = _data.getInt16(offset, Endian.big);
    offset += 2;
    return v;
  }

  int readU32() {
    final v = _data.getUint32(offset, Endian.big);
    offset += 4;
    return v;
  }

  int readI32() {
    final v = _data.getInt32(offset, Endian.big);
    offset += 4;
    return v;
  }

  Uint8List readBytes(int count) {
    final slice = Uint8List.sublistView(bytes, offset, offset + count);
    offset += count;
    return slice;
  }

  String readAscii(int count) {
    final slice = readBytes(count);
    return ascii.decode(slice, allowInvalid: true);
  }
}
