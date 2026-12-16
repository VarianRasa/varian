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

    test('rejects BMP headers declaring absurd dimensions', () {
      // BITMAPFILEHEADER(14) + BITMAPINFOHEADER(40): width/height at
      // offsets 18/22 set to 100k x 100k = 10 Gpx, over the 50 MP budget.
      final header = Uint8List(54);
      header.setAll(0, 'BM'.codeUnits);
      final data = ByteData.sublistView(header);
      data.setUint32(2, 54, Endian.little);
      data.setUint32(10, 54, Endian.little);
      data.setUint32(14, 40, Endian.little);
      data.setInt32(18, 100000, Endian.little);
      data.setInt32(22, 100000, Endian.little);
      data.setUint16(26, 1, Endian.little);
      data.setUint16(28, 24, Endian.little);
      expect(reencodeBmpToPng(header), isNull);
    });

    test('sniffs SVG content and rejects scripts/external refs', () {
      const ok =
          '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10">'
          '<rect width="10" height="10"/></svg>';
      expect(isSafeSvgBytes(Uint8List.fromList(ok.codeUnits)), isTrue);
      const withScript =
          '<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>';
      expect(isSafeSvgBytes(Uint8List.fromList(withScript.codeUnits)), isFalse);
      const withEntity =
          '<?xml version="1.0"?><!DOCTYPE svg [<!ENTITY x "y">]><svg></svg>';
      expect(isSafeSvgBytes(Uint8List.fromList(withEntity.codeUnits)), isFalse);
      const withHref =
          '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"><image xlink:href="https://evil.example.com/x.png"/></svg>';
      expect(isSafeSvgBytes(Uint8List.fromList(withHref.codeUnits)), isFalse);
      expect(
        isSafeSvgBytes(Uint8List.fromList('<div>not svg</div>'.codeUnits)),
        isFalse,
      );
      expect(isSafeSvgBytes(Uint8List(0)), isFalse);
    });

    test('sniffs SVG with whitespace around attribute equals signs', () {
      const spaced =
          '<svg xmlns="http://www.w3.org/2000/svg"><image href = "https://evil.example.com/x.png"/></svg>';
      expect(isSafeSvgBytes(Uint8List.fromList(spaced.codeUnits)), isFalse);
      const fragmentOnly =
          '<svg xmlns="http://www.w3.org/2000/svg"><use href="#icon"/></svg>';
      expect(
        isSafeSvgBytes(Uint8List.fromList(fragmentOnly.codeUnits)),
        isTrue,
      );
      const styleImport =
          '<svg xmlns="http://www.w3.org/2000/svg"><style>@import "https://evil.example.com/x.css";</style></svg>';
      expect(
        isSafeSvgBytes(Uint8List.fromList(styleImport.codeUnits)),
        isFalse,
      );
      const foreign =
          '<svg xmlns="http://www.w3.org/2000/svg"><foreignObject><div>hi</div></foreignObject></svg>';
      expect(isSafeSvgBytes(Uint8List.fromList(foreign.codeUnits)), isFalse);
    });

    test('re-encode returns null for non-BMP junk', () {
      expect(
        reencodeBmpToPng(Uint8List.fromList(<int>[9, 9, 9, 9, 9, 9])),
        isNull,
      );
    });
  });
}
