import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:varian/features/media/image_ingest_converter.dart';

void main() {
  group('image ingest sniffing', () {
    test('detects GIF and BMP signatures', () {
      expect(isGifBytes(Uint8List.fromList('GIF89a123456'.codeUnits)), isTrue);
      expect(isGifBytes(Uint8List.fromList('GIF87a123456'.codeUnits)), isTrue);
      expect(isGifBytes(Uint8List.fromList(<int>[1, 2, 3, 4, 5, 6])), isFalse);
      expect(
        isBmpBytes(Uint8List.fromList(<int>[0x42, 0x4D, 1, 2, 3])),
        isTrue,
      );
      expect(isBmpBytes(Uint8List.fromList(<int>[1, 2, 3, 4, 5])), isFalse);
    });

    test('re-encodes BMP bytes to PNG', () {
      final source = img.Image(width: 2, height: 2);
      source.setPixelRgb(0, 0, 255, 0, 0);
      final bmpBytes = img.encodeBmp(source);
      expect(isBmpBytes(bmpBytes), isTrue);
      final png = reencodeBmpToPng(bmpBytes);
      expect(png, isNotNull);
      expect(png!.sublist(0, 8), <int>[137, 80, 78, 71, 13, 10, 26, 10]);
    });

    test('re-encode returns null for non-BMP junk', () {
      expect(
        reencodeBmpToPng(Uint8List.fromList(<int>[9, 9, 9, 9, 9, 9])),
        isNull,
      );
    });
  });
}
