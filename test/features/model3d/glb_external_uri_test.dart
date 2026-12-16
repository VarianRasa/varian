import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/model3d/data/model3d_validation.dart';

Uint8List _glbWithChunks(List<Uint8List> chunks) {
  var total = 12;
  for (final chunk in chunks) {
    total += chunk.length;
  }
  final bytes = Uint8List(total);
  final view = ByteData.sublistView(bytes);
  view.setUint32(0, 0x46546C67, Endian.little);
  view.setUint32(4, 2, Endian.little);
  view.setUint32(8, total, Endian.little);
  var offset = 12;
  for (final chunk in chunks) {
    bytes.setRange(offset, offset + chunk.length, chunk);
    offset += chunk.length;
  }
  return bytes;
}

Uint8List _chunk(String type, List<int> payload, {int? declaredLength}) {
  final paddedLen = (payload.length + 3) & ~3;
  final out = Uint8List(8 + paddedLen);
  final view = ByteData.sublistView(out);
  view.setUint32(0, declaredLength ?? paddedLen, Endian.little);
  view.setUint32(
    4,
    type.codeUnits.reduce((a, b) => a | (b << 8)),
    Endian.little,
  );
  out.setRange(8, 8 + payload.length, payload);
  for (var i = 8 + payload.length; i < out.length; i++) {
    out[i] = 0x20;
  }
  return out;
}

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

    test('fails closed on blank JSON chunk', () {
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
      expect(glbHasExternalResourceUri(bytes), isTrue);
      expect(isValidGlbBytes(bytes), isFalse);
      expect(
        () => validateGlbBytes(bytes),
        throwsA(isA<Model3DValidationException>()),
      );
    });

    test('rejects a second JSON chunk carrying external uris', () {
      final first = utf8.encode('{"asset":{"version":"2.0"}}');
      final second = utf8.encode(
        '{"buffers":[{"byteLength":4,"uri":"https://evil.example.com/b.bin"}]}',
      );
      int padded(int len) => (len + 3) & ~3;
      Uint8List chunk(String type, List<int> payload) {
        final out = Uint8List(8 + padded(payload.length));
        final view = ByteData.sublistView(out);
        view.setUint32(0, padded(payload.length), Endian.little);
        view.setUint32(
          4,
          type.codeUnits.reduce((a, b) => a | (b << 8)),
          Endian.little,
        );
        out.setRange(8, 8 + payload.length, payload);
        for (var i = 8 + payload.length; i < out.length; i++) {
          out[i] = 0x20;
        }
        return out;
      }

      final json1 = chunk('JSON', first);
      final json2 = chunk('JSON', second);
      final total = 12 + json1.length + json2.length;
      final bytes = Uint8List(total);
      final view = ByteData.sublistView(bytes);
      view.setUint32(0, 0x46546C67, Endian.little);
      view.setUint32(4, 2, Endian.little);
      view.setUint32(8, total, Endian.little);
      bytes.setRange(12, 12 + json1.length, json1);
      bytes.setRange(12 + json1.length, total, json2);
      expect(glbHasExternalResourceUri(bytes), isTrue);
      expect(isValidGlbBytes(bytes), isFalse);
    });

    test('fails closed on malformed buffers/images structures', () {
      final cases = <String>[
        '{"asset":{"version":"2.0"},"buffers":{"byteLength":4}}',
        '{"asset":{"version":"2.0"},"buffers":["nope"]}',
        '{"asset":{"version":"2.0"},"buffers":[{"byteLength":4,"uri":null}]}',
        '{"asset":{"version":"2.0"},"images":[{"uri":123}]}',
      ];
      for (final json in cases) {
        expect(
          glbHasExternalResourceUri(_glbWithJson(json)),
          isTrue,
          reason: json,
        );
      }
    });

    test('fails closed on unaligned chunk length', () {
      final json = utf8.encode('{"asset":{"version":"2.0"}}');
      final bytes = _glbWithChunks(<Uint8List>[
        _chunk('JSON', json, declaredLength: json.length + 1),
      ]);
      expect(glbHasExternalResourceUri(bytes), isTrue);
      expect(isValidGlbBytes(bytes), isFalse);
    });

    test('rejects data uri with leading whitespace or uppercase scheme', () {
      final spaced = _glbWithJson(
        '{"asset":{"version":"2.0"},'
        '"buffers":[{"byteLength":4,"uri":" data:application/octet-stream;base64,AAAA"}]}',
      );
      expect(glbHasExternalResourceUri(spaced), isTrue);
      final upper = _glbWithJson(
        '{"asset":{"version":"2.0"},'
        '"buffers":[{"byteLength":4,"uri":"DATA:application/octet-stream;base64,AAAA"}]}',
      );
      expect(glbHasExternalResourceUri(upper), isTrue);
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
