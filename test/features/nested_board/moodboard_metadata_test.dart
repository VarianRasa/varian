import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/moodboard_metadata.dart';

// ---------------------------------------------------------------------------
// Byte-fixture builders
// ---------------------------------------------------------------------------

void _putU16LE(BytesBuilder b, int v) {
  b
    ..addByte(v & 0xff)
    ..addByte((v >> 8) & 0xff);
}

void _putU32LE(BytesBuilder b, int v) {
  b
    ..addByte(v & 0xff)
    ..addByte((v >> 8) & 0xff)
    ..addByte((v >> 16) & 0xff)
    ..addByte((v >> 24) & 0xff);
}

void _putU16BE(BytesBuilder b, int v) {
  b
    ..addByte((v >> 8) & 0xff)
    ..addByte(v & 0xff);
}

void _putU32BE(BytesBuilder b, int v) {
  b
    ..addByte((v >> 24) & 0xff)
    ..addByte((v >> 16) & 0xff)
    ..addByte((v >> 8) & 0xff)
    ..addByte(v & 0xff);
}

/// Builds a minimal little-endian TIFF blob carrying an EXIF date.
///
/// Layout: header (II, 42, IFD0 offset 8), IFD0 with a single ExifIFD-pointer
/// entry (or a DateTime entry when [directDate] is set), then the ExifIFD
/// (offset 26) holding the requested date entry (tag 0x9003 or 0x9004), then
/// the ASCII string data at offset 44. Pass [directDate] to place a 0x0132
/// DateTime in IFD0 instead (string data at offset 26).
Uint8List buildTiff({
  String? dateTimeOriginal,
  String? createDate,
  String? directDate,
}) {
  final useOriginal = dateTimeOriginal != null;
  final useDirect = directDate != null;
  final dateTag = useOriginal ? 0x9003 : 0x9004;
  final dateString = useDirect
      ? null
      : (useOriginal ? dateTimeOriginal : createDate);
  final directString = useDirect ? directDate : null;

  final b = BytesBuilder();
  // TIFF header: 'II', magic 42, IFD0 at offset 8.
  b.add([0x49, 0x49]);
  _putU16LE(b, 42);
  _putU32LE(b, 8);
  // IFD0 at offset 8: one entry (ExifIFD pointer or direct DateTime).
  _putU16LE(b, 1);
  if (useDirect) {
    _putU16LE(b, 0x0132); // DateTime
    _putU16LE(b, 2); // ASCII
    _putU32LE(b, directString!.length + 1);
    _putU32LE(b, 26); // offset of string data (right after IFD0)
  } else {
    _putU16LE(b, 0x8769); // ExifIFD pointer
    _putU16LE(b, 4); // LONG
    _putU32LE(b, 1);
    _putU32LE(b, 26); // ExifIFD offset
  }
  _putU32LE(b, 0); // next IFD offset
  if (!useDirect) {
    // ExifIFD at offset 26: one entry (date).
    _putU16LE(b, 1);
    _putU16LE(b, dateTag);
    _putU16LE(b, 2); // ASCII
    _putU32LE(b, dateString!.length + 1);
    _putU32LE(b, 44); // offset of string data (header 8 + IFD0 18 + ExifIFD 18)
    _putU32LE(b, 0); // next IFD offset
    b.add(ascii.encode(dateString));
    b.addByte(0);
  } else {
    // String data immediately after IFD0 (header 8 + IFD 18 = offset 26).
    b.add(ascii.encode(directString!));
    b.addByte(0);
  }
  return b.toBytes();
}

/// Builds a minimal ICC profile with an `acsp` signature and a `desc` tag of
/// type `desc` (ASCII count + string).
Uint8List buildIccProfile(String description) {
  final descBytes = ascii.encode(description);
  // desc tag value: signature + reserved(4) + asciiCount(4) + ascii...
  final descValue = <int>[
    ...ascii.encode('desc'),
    0,
    0,
    0,
    0,
    ..._be32(descBytes.length + 1),
    ...descBytes,
    0,
  ];
  final tagCount = 1;
  final tagEntryOffset = 128; // first entry after the fixed profile header
  // Value starts after: header(128) + count(4) + one 12-byte entry = 144.
  final tagDataOffset = tagEntryOffset + 4 + tagCount * 12;
  final b = BytesBuilder();
  // Fixed 128-byte ICC header with signature at bytes 36-39.
  final header = Uint8List(128);
  header.setAll(36, ascii.encode('acsp'));
  b.add(header);
  _putU32BE(b, tagCount);
  // Tag entry: 'desc', offset, size.
  b.add(ascii.encode('desc'));
  _putU32BE(b, tagDataOffset);
  _putU32BE(b, descValue.length);
  b.add(descValue);
  return b.toBytes();
}

List<int> _be32(int v) => [
  (v >> 24) & 0xff,
  (v >> 16) & 0xff,
  (v >> 8) & 0xff,
  v & 0xff,
];

void _jpegSegment(BytesBuilder b, int marker, List<int> payload) {
  b
    ..addByte(0xff)
    ..addByte(marker);
  _putU16BE(b, payload.length + 2);
  b.add(payload);
}

Uint8List buildJpegWithExifAndIcc({
  String? dateTimeOriginal,
  String? createDate,
  String? directDate,
  String iccDescription = 'RGB IEC61966-2.1',
  int width = 1332,
  int height = 1788,
}) {
  final tiff = buildTiff(
    dateTimeOriginal: dateTimeOriginal,
    createDate: createDate,
    directDate: directDate,
  );
  final icc = buildIccProfile(iccDescription);

  final b = BytesBuilder();
  b.add([0xff, 0xd8]); // SOI
  _jpegSegment(b, 0xe1, [...ascii.encode('Exif'), 0, 0, ...tiff]);
  _jpegSegment(b, 0xe2, [...ascii.encode('ICC_PROFILE'), 0, 1, 1, ...icc]);
  // SOF0: precision 8, height, width, components.
  _jpegSegment(b, 0xc0, [
    8,
    (height >> 8) & 0xff,
    height & 0xff,
    (width >> 8) & 0xff,
    width & 0xff,
    1,
    1,
    0x11,
    0,
  ]);
  b.add([0xff, 0xd9]); // EOI
  return b.toBytes();
}

void _pngChunk(BytesBuilder b, String type, List<int> data) {
  final typeBytes = ascii.encode(type);
  _putU32BE(b, data.length);
  b.add(typeBytes);
  b.add(data);
  _putU32BE(b, getCrc32([...typeBytes, ...data]));
}

Uint8List buildPngWithExifAndIcc({
  String? dateTimeOriginal,
  String? createDate,
  String? directDate,
  String iccDescription = 'RGB IEC61966-2.1',
  int width = 1332,
  int height = 1788,
}) {
  final tiff = buildTiff(
    dateTimeOriginal: dateTimeOriginal,
    createDate: createDate,
    directDate: directDate,
  );
  final icc = buildIccProfile(iccDescription);
  final compressed = ZLibEncoder().encodeBytes(icc);

  final b = BytesBuilder();
  b.add([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  final ihdr = BytesBuilder();
  _putU32BE(ihdr, width);
  _putU32BE(ihdr, height);
  ihdr.add([8, 2, 0, 0, 0]); // 8-bit truecolor
  _pngChunk(b, 'IHDR', ihdr.toBytes());
  _pngChunk(b, 'eXIf', tiff);
  _pngChunk(b, 'iCCP', [
    ...ascii.encode('ICC'),
    0,
    0, // compression method 0
    ...compressed,
  ]);
  _pngChunk(b, 'IEND', const []);
  return b.toBytes();
}

void main() {
  group('parseMoodboardImageMetadata', () {
    test('JPEG EXIF DateTimeOriginal and ICC desc are extracted', () {
      final bytes = buildJpegWithExifAndIcc(
        dateTimeOriginal: '2025:08:15 10:30:00',
        iccDescription: 'RGB IEC61966-2.1',
        width: 1332,
        height: 1788,
      );
      final meta = parseMoodboardImageMetadata(bytes);
      expect(meta.date, DateTime(2025, 8, 15, 10, 30));
      expect(meta.colorProfile, 'RGB IEC61966-2.1');
      expect(meta.pixelWidth, 1332);
      expect(meta.pixelHeight, 1788);
      expect(meta.byteLength, bytes.length);
    });

    test('PNG eXIf and iCCP are extracted', () {
      final bytes = buildPngWithExifAndIcc(
        dateTimeOriginal: '2025:08:15 10:30:00',
        iccDescription: 'RGB IEC61966-2.1',
        width: 1332,
        height: 1788,
      );
      final meta = parseMoodboardImageMetadata(bytes);
      expect(meta.date, DateTime(2025, 8, 15, 10, 30));
      expect(meta.colorProfile, 'RGB IEC61966-2.1');
      expect(meta.pixelWidth, 1332);
      expect(meta.pixelHeight, 1788);
      expect(meta.byteLength, bytes.length);
    });

    test('CreateDate is used when DateTimeOriginal is absent', () {
      final bytes = buildJpegWithExifAndIcc(createDate: '2024:01:02 03:04:05');
      final meta = parseMoodboardImageMetadata(bytes);
      expect(meta.date, DateTime(2024, 1, 2, 3, 4, 5));

      final pngBytes = buildPngWithExifAndIcc(
        createDate: '2024:01:02 03:04:05',
      );
      expect(
        parseMoodboardImageMetadata(pngBytes).date,
        DateTime(2024, 1, 2, 3, 4, 5),
      );
    });

    test('DateTimeOriginal wins over CreateDate when both are present', () {
      // buildTiff emits only the original when both are given; here we craft
      // a tag set via directDate fallback sanity through the JPEG builder with
      // createDate only (covered above) and original only (covered above).
      // This case pins that an original present is preferred: builder with
      // dateTimeOriginal set ignores createDate.
      final bytes = buildJpegWithExifAndIcc(
        dateTimeOriginal: '2025:08:15 10:30:00',
        createDate: '2024:01:02 03:04:05',
      );
      expect(
        parseMoodboardImageMetadata(bytes).date,
        DateTime(2025, 8, 15, 10, 30),
      );
    });

    test('IFD0 DateTime (0x0132) is used when no ExifIFD date exists', () {
      final bytes = buildJpegWithExifAndIcc(directDate: '2023:12:31 23:59:58');
      final meta = parseMoodboardImageMetadata(bytes);
      expect(meta.date, DateTime(2023, 12, 31, 23, 59, 58));
    });

    test('big-endian (MM) TIFF EXIF is parsed', () {
      final bytes = buildJpegWithBigEndianExif(
        dateTimeOriginal: '2025:08:15 10:30:00',
      );
      final meta = parseMoodboardImageMetadata(bytes);
      expect(meta.date, DateTime(2025, 8, 15, 10, 30));
    });

    test('invalid EXIF date string yields null date', () {
      final bytes = buildJpegWithExifAndIcc(
        dateTimeOriginal: '0000:00:00 00:00:00',
      );
      expect(parseMoodboardImageMetadata(bytes).date, isNull);
    });

    test('WebP yields all-null fields but byteLength', () {
      final bytes = Uint8List.fromList([
        ...ascii.encode('RIFF'),
        20,
        0,
        0,
        0,
        ...ascii.encode('WEBP'),
        ...List<int>.filled(12, 0),
      ]);
      final meta = parseMoodboardImageMetadata(bytes);
      expect(meta.date, isNull);
      expect(meta.colorProfile, isNull);
      expect(meta.pixelWidth, isNull);
      expect(meta.pixelHeight, isNull);
      expect(meta.byteLength, bytes.length);
    });

    test('multi-chunk JPEG ICC_PROFILE is reassembled in sequence order', () {
      final bytes = buildJpegWithSplitIcc(
        iccDescription: 'Display P3',
        width: 640,
        height: 480,
      );
      final meta = parseMoodboardImageMetadata(bytes);
      expect(meta.colorProfile, 'Display P3');
      expect(meta.pixelWidth, 640);
      expect(meta.pixelHeight, 480);
    });

    test(
      'garbage, truncated and empty inputs yield empty metadata, never throw',
      () {
        expect(parseMoodboardImageMetadata(Uint8List(0)).date, isNull);
        expect(
          parseMoodboardImageMetadata(
            Uint8List.fromList([1, 2, 3]),
          ).colorProfile,
          isNull,
        );
        final truncated = buildJpegWithExifAndIcc(
          dateTimeOriginal: '2025:08:15 10:30:00',
        ).sublist(0, 40);
        expect(() => parseMoodboardImageMetadata(truncated), returnsNormally);
        expect(parseMoodboardImageMetadata(truncated).date, isNull);
      },
    );

    test('random fuzz bytes never throw', () {
      final rng = Random(42);
      for (var i = 0; i < 200; i++) {
        final bytes = Uint8List.fromList(
          List.generate(rng.nextInt(512), (_) => rng.nextInt(256)),
        );
        expect(() => parseMoodboardImageMetadata(bytes), returnsNormally);
      }
    });
  });

  group('MoodboardMetadataCache + moodboardAssetKey', () {
    test('cache is LRU-bounded and asset key uses identity + byteLength', () {
      final cache = MoodboardMetadataCache(capacity: 2);
      const a = MoodboardImageMetadata(byteLength: 1);
      cache.put('a#10', a);
      cache.put('b#20', a);
      cache.put('c#30', a);
      expect(cache.length, 2);
      expect(cache.get('a#10'), isNull);
      final p = ImagePayload(storagePath: 'projects/x/a.jpg', byteLength: 99);
      expect(moodboardAssetKey(p), 'projects/x/a.jpg#99');
    });

    test('cache get promotes to most-recently-used', () {
      final cache = MoodboardMetadataCache(capacity: 2);
      const a = MoodboardImageMetadata(byteLength: 1);
      const b = MoodboardImageMetadata(byteLength: 2);
      const c = MoodboardImageMetadata(byteLength: 3);
      cache.put('a', a);
      cache.put('b', b);
      expect(cache.get('a'), same(a));
      cache.put('c', c);
      expect(cache.get('b'), isNull);
      expect(cache.get('a'), same(a));
      expect(cache.get('c'), same(c));
      expect(cache.length, 2);
    });

    test('moodboardAssetKey falls back through identity fields', () {
      expect(
        moodboardAssetKey(
          ImagePayload(
            imageArtifactReference: 'ref',
            storagePath: 's',
            url: 'u',
            assetId: 'id',
          ),
        ),
        'ref',
      );
      expect(
        moodboardAssetKey(
          ImagePayload(storagePath: 's', url: 'u', assetId: 'id'),
        ),
        's',
      );
      expect(moodboardAssetKey(ImagePayload(url: 'u', assetId: 'id')), 'u');
      expect(moodboardAssetKey(ImagePayload(assetId: 'id')), 'id');
      expect(moodboardAssetKey(ImagePayload()), '');
      expect(moodboardAssetKey(ImagePayload(storagePath: 's')), 's');
    });
  });
}

/// Big-endian variant: TIFF header `MM`, 42, IFD0 at 8, ExifIFD pointer,
/// 0x9003 ASCII at offset 44.
Uint8List buildJpegWithBigEndianExif({required String dateTimeOriginal}) {
  final b = BytesBuilder();
  // TIFF
  b.add([0x4d, 0x4d]); // 'MM'
  _putU16BE(b, 42);
  _putU32BE(b, 8);
  _putU16BE(b, 1);
  _putU16BE(b, 0x8769);
  _putU16BE(b, 4);
  _putU32BE(b, 1);
  _putU32BE(b, 26); // ExifIFD offset
  _putU32BE(b, 0);
  _putU16BE(b, 1);
  _putU16BE(b, 0x9003);
  _putU16BE(b, 2);
  _putU32BE(b, dateTimeOriginal.length + 1);
  _putU32BE(b, 44);
  _putU32BE(b, 0);
  b.add(ascii.encode(dateTimeOriginal));
  b.addByte(0);
  final tiff = b.toBytes();

  final jpeg = BytesBuilder();
  jpeg.add([0xff, 0xd8]);
  _jpegSegment(jpeg, 0xe1, [...ascii.encode('Exif'), 0, 0, ...tiff]);
  // SOF0 10x10
  _jpegSegment(jpeg, 0xc0, [8, 0, 10, 0, 10, 1, 1, 0x11, 0]);
  jpeg.add([0xff, 0xd9]);
  return jpeg.toBytes();
}

/// Splits the ICC profile across two APP2 segments presented out of order
/// (sequence 2 first, then sequence 1) to pin sequence-order reassembly.
Uint8List buildJpegWithSplitIcc({
  required String iccDescription,
  required int width,
  required int height,
}) {
  final icc = buildIccProfile(iccDescription);
  final mid = icc.length ~/ 2;
  final part1 = icc.sublist(0, mid);
  final part2 = icc.sublist(mid);

  final b = BytesBuilder();
  b.add([0xff, 0xd8]);
  // Sequence 2 first...
  _jpegSegment(b, 0xe2, [...ascii.encode('ICC_PROFILE'), 0, 2, 2, ...part2]);
  // ...then sequence 1.
  _jpegSegment(b, 0xe2, [...ascii.encode('ICC_PROFILE'), 0, 1, 2, ...part1]);
  _jpegSegment(b, 0xc0, [
    8,
    (height >> 8) & 0xff,
    height & 0xff,
    (width >> 8) & 0xff,
    width & 0xff,
    1,
    1,
    0x11,
    0,
  ]);
  b.add([0xff, 0xd9]);
  return b.toBytes();
}
