import 'dart:typed_data';

import 'package:image/image.dart' as img;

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
/// fails (caller keeps the original bytes as a file card).
Uint8List? reencodeBmpToPng(Uint8List bytes) {
  try {
    final decoded = img.decodeBmp(bytes);
    if (decoded == null) return null;
    return Uint8List.fromList(img.encodePng(decoded));
  } catch (_) {
    return null;
  }
}
