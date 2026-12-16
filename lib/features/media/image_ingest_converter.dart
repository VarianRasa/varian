import 'dart:typed_data';

import 'dart:convert';

import 'package:image/image.dart' as img;

/// Pixel budget for BMP decode (50 MP). Headers declaring more are
/// rejected before allocation so a crafted BMP cannot decompression-bomb.
const _maxBmpPixels = 50 * 1024 * 1024;

/// Raw-size cap for SVG sniffing/rendering (matches the inline sample cap).
const _maxSvgBytes = 8 * 1024 * 1024;

/// True for GIF87a/GIF89a headers.
bool isGifBytes(Uint8List bytes) =>
    bytes.length >= 6 &&
    bytes[0] == 0x47 && // G
    bytes[1] == 0x49 && // I
    bytes[2] == 0x46 && // F
    bytes[3] == 0x38 && // 8
    (bytes[4] == 0x37 || bytes[4] == 0x39) && // 7 | 9
    bytes[5] == 0x61; // a

/// True for BMP (`BM`) headers.
bool isBmpBytes(Uint8List bytes) =>
    bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D;

/// Decodes BMP [bytes] and re-encodes them as PNG so they can live in the
/// PNG/JPEG/WebP-only image artifact store. Returns null when decoding
/// fails or the declared dimensions exceed [_maxBmpPixels] (caller keeps
/// the original bytes as a file card).
Uint8List? reencodeBmpToPng(Uint8List bytes) {
  if (!_bmpWithinPixelBudget(bytes)) return null;
  try {
    final decoded = img.decodeBmp(bytes);
    if (decoded == null) return null;
    if (decoded.width * decoded.height > _maxBmpPixels) return null;
    return Uint8List.fromList(img.encodePng(decoded));
  } catch (_) {
    return null;
  }
}

/// Reads the BMP BITMAPINFOHEADER width/height (offsets 18/22) and
/// verifies |width * height| stays within budget before any decode.
/// Returns false for truncated/unsupported headers.
bool _bmpWithinPixelBudget(Uint8List bytes) {
  if (bytes.length < 26) return false;
  final view = ByteData.sublistView(bytes);
  final dibSize = view.getUint32(14, Endian.little);
  if (dibSize < 40) return false; // BITMAPINFOHEADER or later only.
  final width = view.getInt32(18, Endian.little);
  final height = view.getInt32(22, Endian.little);
  if (width <= 0 || height == 0) return false;
  final pixels = width.toDouble() * height.abs().toDouble();
  return pixels <= _maxBmpPixels;
}

/// Content sniff for SVG rendering: requires an `<svg` root near the start
/// (after optional BOM/whitespace/XML prolog/comments/DOCTYPE without
/// ENTITY) and rejects `<script>`, external `href`/`src` references, and
/// `<!ENTITY` declarations. flutter_svg never executes scripts, but this
/// keeps collaborator-controlled SVG from smuggling active content or
/// remote fetches into passive canvas rendering.
bool isSafeSvgBytes(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > _maxSvgBytes) return false;
  final text = utf8.decode(bytes, allowMalformed: true);
  final lower = text.toLowerCase();
  // Normalize attribute whitespace (`href = "..."`) and CSS url() spacing
  // before denylist matching so formatting cannot smuggle references.
  final compact = lower.replaceAll(RegExp(r'\s*=\s*'), '=');
  if (compact.contains('<!entity') ||
      compact.contains('<script') ||
      compact.contains('<foreignobject') ||
      compact.contains('@import') ||
      compact.contains('url(http') ||
      compact.contains('url(https') ||
      compact.contains('url(//') ||
      RegExp(
        r"""\b(?:xlink:href|href|src)=["'](?:https?:)?//""",
      ).hasMatch(compact) ||
      RegExp(
        r"""\b(?:xlink:href|href|src)=["']data:text/html""",
      ).hasMatch(compact)) {
    return false;
  }
  var rest = lower.trimLeft();
  if (rest.startsWith('﻿')) rest = rest.substring(1).trimLeft();
  // Skip XML prolog, comments, and DOCTYPE (ENTITY already rejected).
  while (true) {
    if (rest.startsWith('<?xml')) {
      final end = rest.indexOf('?>');
      if (end < 0) return false;
      rest = rest.substring(end + 2).trimLeft();
    } else if (rest.startsWith('<!--')) {
      final end = rest.indexOf('-->');
      if (end < 0) return false;
      rest = rest.substring(end + 3).trimLeft();
    } else if (rest.startsWith('<!doctype')) {
      final end = rest.indexOf('>');
      if (end < 0) return false;
      rest = rest.substring(end + 1).trimLeft();
    } else {
      break;
    }
  }
  return rest.startsWith('<svg');
}
