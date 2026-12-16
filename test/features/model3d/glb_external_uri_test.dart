import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/model3d/data/model3d_validation.dart';

Uint8List _glbWithJson(String json) {
  final jsonBytes = utf8.encode(json);
  final paddedLen = (jsonBytes.length + 3) & ~3;
  final totalLen = 20 + paddedLen;
  final bytes = Uint8List(totalLen);
  final data = ByteData.sublistView(bytes);
  data.setUint32(0, 0x46546C67, Endian.little);
  data.setUint32(4, 2, Endian.little);
  data.setUint32(8, totalLen, Endian.little);
  data.setUint32(12, paddedLen, Endian.little);
  data.setUint32(16, 0x4E4F534A, Endian.little);
  for (var i = 0; i < jsonBytes.length; i++) {
    bytes[20 + i] = jsonBytes[i];
  }
  for (var i = jsonBytes.length; i < paddedLen; i++) {
    bytes[20 + i] = 0x20;
  }
  return bytes;
}

void main() {
  group('GLB external resource rejection', () {
    test('accepts bufferView-backed buffers/images', () {
      final bytes = _glbWithJson(
        '{"asset":{"version":"2.0"},"buffers":[{"byteLength":4}],'
        '"images":[{"bufferView":0,"mimeType":"image/png"}],"scenes":[]}',
      );
      expect(glbHasExternalResourceUri(bytes), isFalse);
      expect(isValidGlbBytes(bytes), isTrue);
    });

    test('rejects http buffer uri', () {
      final bytes = _glbWithJson(
        '{"asset":{"version":"2.0"},'
        '"buffers":[{"byteLength":4,"uri":"https://evil.example.com/b.bin"}],"scenes":[]}',
      );
      expect(glbHasExternalResourceUri(bytes), isTrue);
      expect(isValidGlbBytes(bytes), isFalse);
    });

    test('rejects relative image uri and file uri', () {
      final rel = _glbWithJson(
        '{"asset":{"version":"2.0"},"images":[{"uri":"texture.png"}],"scenes":[]}',
      );
      expect(isValidGlbBytes(rel), isFalse);
      final file = _glbWithJson(
        '{"asset":{"version":"2.0"},"images":[{"uri":"file:///etc/passwd"}],"scenes":[]}',
      );
      expect(isValidGlbBytes(file), isFalse);
    });

    test('treats the legacy header-only fixture (blank JSON) as embedded', () {
      // Existing store fixtures use a 24-byte GLB whose JSON chunk is four
      // spaces (no buffers/images at all). That declares no external
      // resource, so ingest must accept it like a bufferView-backed model.
      final bytes = Uint8List.fromList(<int>[
        0x67,
        0x6c,
        0x54,
        0x46,
        2,
        0,
        0,
        0,
        24,
        0,
        0,
        0,
        4,
        0,
        0,
        0,
        0x4a,
        0x53,
        0x4f,
        0x4e,
        32,
        32,
        32,
        32,
      ]);
      expect(glbHasExternalResourceUri(bytes), isFalse);
      expect(isValidGlbBytes(bytes), isTrue);
      expect(() => validateGlbBytes(bytes), returnsNormally);
    });

    test('allows embedded data: uri', () {
      final bytes = _glbWithJson(
        '{"asset":{"version":"2.0"},'
        '"buffers":[{"byteLength":4,"uri":"data:application/octet-stream;base64,AAAA"}],"scenes":[]}',
      );
      expect(glbHasExternalResourceUri(bytes), isFalse);
    });
  });
}
