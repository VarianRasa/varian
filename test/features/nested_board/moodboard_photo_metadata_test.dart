import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/canvas/domain/moodboard_metadata.dart'
    show moodboardAssetKey, parseMoodboardImageMetadata;
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/presentation/widgets/moodboard_explorer.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import '../../test_app.dart';

// ---------------------------------------------------------------------------
// Minimal TIFF / ICC / JPEG builders (mirrors moodboard_metadata_test.dart,
// duplicated per the task brief so this widget test stays self-contained)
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

/// Little-endian TIFF with a single 0x9003 (DateTimeOriginal) ExifIFD entry.
Uint8List _buildTiff(String dateTimeOriginal) {
  final b = BytesBuilder();
  // TIFF header: 'II', magic 42, IFD0 at offset 8.
  b.add([0x49, 0x49]);
  _putU16LE(b, 42);
  _putU32LE(b, 8);
  // IFD0 at offset 8: one entry (ExifIFD pointer at 26).
  _putU16LE(b, 1);
  _putU16LE(b, 0x8769); // ExifIFD pointer
  _putU16LE(b, 4); // LONG
  _putU32LE(b, 1);
  _putU32LE(b, 26); // ExifIFD offset
  _putU32LE(b, 0); // next IFD offset
  // ExifIFD at offset 26: one 0x9003 ASCII entry, string right after.
  _putU16LE(b, 1);
  _putU16LE(b, 0x9003); // DateTimeOriginal
  _putU16LE(b, 2); // ASCII
  _putU32LE(b, dateTimeOriginal.length + 1);
  _putU32LE(b, 44); // string offset (26 + 2 + 12 + 4)
  _putU32LE(b, 0); // next IFD offset
  b.add(ascii.encode(dateTimeOriginal));
  b.addByte(0);
  return b.toBytes();
}

/// Minimal ICC profile: 128-byte header ('acsp' at 36) + one `desc` tag of
/// type `desc` (ASCII count + string).
Uint8List _buildIccProfile(String description) {
  final descBytes = ascii.encode(description);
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
  // Value starts after: header(128) + count(4) + one 12-byte entry = 144.
  final tagDataOffset = 128 + 4 + tagCount * 12;
  final b = BytesBuilder();
  final header = Uint8List(128);
  header.setAll(36, ascii.encode('acsp'));
  b.add(header);
  _putU32BE(b, tagCount);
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

/// Small valid-looking JPEG carrying EXIF DateTimeOriginal + ICC desc.
Uint8List _buildJpegWithExifAndIcc({
  required String dateTimeOriginal,
  required String iccDescription,
}) {
  final tiff = _buildTiff(dateTimeOriginal);
  final icc = _buildIccProfile(iccDescription);
  final b = BytesBuilder();
  b.add([0xff, 0xd8]); // SOI
  _jpegSegment(b, 0xe1, [...ascii.encode('Exif'), 0, 0, ...tiff]);
  _jpegSegment(b, 0xe2, [...ascii.encode('ICC_PROFILE'), 0, 1, 1, ...icc]);
  _jpegSegment(b, 0xc0, [8, 0, 160, 0, 120, 1, 1, 0x11, 0]); // SOF0 120x160
  b.add([0xff, 0xd9]); // EOI
  return b.toBytes();
}

/// Pads [bytes] with COM (0xfe) segments until it is at least [minLength]
/// bytes, so the SIZE row formats as MB (12 MB) while the header segments
/// stay parseable (COM segments are skipped by the metadata parser).
/// Sits between the SOF0 segment and EOI so segment scanning stays aligned.
Uint8List _padJpegToAtLeast(Uint8List bytes, int minLength) {
  // Locate the EOI marker (last two bytes); insert COM segments before it.
  final sofEnd = bytes.length - 2;
  final b = BytesBuilder()..add(bytes.sublist(0, sofEnd));
  var current = b.length;
  while (current < minLength) {
    // COM segment: marker + 2-byte length (includes length field) + payload.
    final payloadLength = 65533;
    _jpegSegment(b, 0xfe, List<int>.filled(payloadLength, 0));
    current += payloadLength + 4;
  }
  b.add([0xff, 0xd9]); // EOI
  return b.toBytes();
}

/// Polls for [rendered] text to appear in the tree, pumping a real frame
/// every 50 ms of real time (bounded by [timeout]). Must be called inside
/// `tester.runAsync`: the metadata fetch completes on a real isolate whose
/// continuation the fake-async zone cannot settle by pumping alone.
/// Observing the rendered row (fetch → isolate → cache put → setState →
/// render) — rather than the loader having been invoked — is what makes
/// the wait race-free on a loaded CI machine: we stop the moment the rows
/// are actually on screen, and on timeout the caller's `expect` failure
/// shows the rows never appeared.
Future<bool> _pumpUntilText(
  WidgetTester tester,
  String rendered, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (find.text(rendered).evaluate().isEmpty) {
    if (DateTime.now().isAfter(deadline)) return false;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await tester.pump();
  }
  return true;
}

/// Records a 120x160 fake decoded image in [cache] under [key].
void _cacheFakeImage(CanvasImageCache cache, String key) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(const Color(0xffcf4939), BlendMode.src);
  final pic = recorder.endRecording();
  cache.cacheImage(key, pic.toImageSync(120, 160));
  pic.dispose();
}

void main() {
  group('BoardImage photo detail metadata (DATE / COLOR PROFILE / SIZE)', () {
    testWidgets('placeholder state (no decoded image) shows no RESOLUTION', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cache = CanvasImageCache.scoped();
      addTearDown(cache.dispose);

      await tester.pumpWidget(
        testApp(
          BoardImage(
            payload: ImagePayload(localPath: 'source:never-decoded'),
            cache: cache,
            detail: true,
          ),
          data: AppTheme.lightTheme,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('RESOLUTION'), findsNothing);
      expect(find.text('120 × 160'), findsNothing);
      expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
    });

    testWidgets(
      'after decode: KB SIZE from byteLength, no DATE/COLOR PROFILE when '
      'bytes are unavailable',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final cache = CanvasImageCache.scoped();
        addTearDown(cache.dispose);
        _cacheFakeImage(cache, 'source:kb-size');

        await tester.pumpWidget(
          testApp(
            BoardImage(
              payload: ImagePayload(
                localPath: 'source:kb-size',
                // Distinct assetId keeps the static metadata cache keys
                // isolated between tests (moodboardAssetKey falls back to
                // assetId; the image `source` getter ignores it).
                assetId: 'kb-size-asset',
                byteLength: 12800,
              ),
              cache: cache,
              detail: true,
              bytesLoader: (_) async => null,
            ),
            data: AppTheme.lightTheme,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('120 × 160'), findsOneWidget);
        expect(find.text('12.5 KB'), findsOneWidget);
        expect(find.text('DATE'), findsNothing);
        expect(find.text('COLOR PROFILE'), findsNothing);
      },
    );

    testWidgets(
      'bytes-loader JPEG (12 MB, no byteLength field): MB SIZE plus DATE '
      'and COLOR PROFILE rows appear (session cache)',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final cache = CanvasImageCache.scoped();
        addTearDown(cache.dispose);
        _cacheFakeImage(cache, 'source:meta-hit');

        // The padded fixture must parse to the expected values; pin that
        // here so a fixture regression fails loudly instead of as a
        // missing-text expectation below.
        final probe = _padJpegToAtLeast(
          _buildJpegWithExifAndIcc(
            dateTimeOriginal: '2025:08:15 10:30:00',
            iccDescription: 'RGB IEC61966-2.1',
          ),
          12 * 1048576,
        );
        final parsed = parseMoodboardImageMetadata(probe);
        expect(parsed.date, DateTime(2025, 8, 15, 10, 30));
        expect(parsed.colorProfile, 'RGB IEC61966-2.1');
        expect(parsed.byteLength, probe.length);

        final jpeg = probe;

        // First pump: the metadata fetch runs through `compute` (real
        // isolate). Its completion cannot be awaited inside the fake-async
        // test zone, so drive it to completion with `runAsync` + a real
        // await, which lets the isolate result land and populate the
        // session cache.
        var loaderCalls = 0;
        Future<Uint8List?> loader(ImagePayload _) async {
          loaderCalls++;
          return jpeg;
        }

        await tester.pumpWidget(
          testApp(
            BoardImage(
              payload: ImagePayload(
                localPath: 'source:meta-hit',
                assetId: 'meta-hit-asset',
              ),
              cache: cache,
              detail: true,
              bytesLoader: loader,
            ),
            data: AppTheme.lightTheme,
          ),
        );
        await tester.pumpAndSettle();
        expect(loaderCalls, 1);
        // Warm the isolate pool first (a cold spawn measurably delays the
        // widget's own compute), then pump in real time until the DATE row
        // actually renders via the fetch's setState. Observing the rendered
        // outcome (not the loader counter, which is already 1) proves the
        // whole completion chain — fetch → isolate → cache put → setState
        // → render — has landed, regardless of scheduling variance.
        final rowsRendered = await tester.runAsync(() async {
          await compute(parseMoodboardImageMetadata, probe);
          return _pumpUntilText(tester, '15 AUG 2025');
        });
        expect(
          rowsRendered,
          isTrue,
          reason: 'DATE row never rendered (fetch chain broken?)',
        );

        // Second pump: a fresh state hits the session cache synchronously,
        // rendering the DATE/COLOR PROFILE rows (and MB SIZE from the
        // fetched byte length) without refetching.
        await tester.pumpWidget(
          testApp(
            BoardImage(
              payload: ImagePayload(
                localPath: 'source:meta-hit',
                assetId: 'meta-hit-asset',
              ),
              cache: cache,
              detail: true,
              bytesLoader: loader,
            ),
            data: AppTheme.lightTheme,
          ),
        );
        await tester.pumpAndSettle();
        expect(loaderCalls, 1);

        expect(find.text('120 × 160'), findsOneWidget);
        // _formatSize: >=10 MB drops the decimal, so 12583386 bytes shows
        // as '12 MB' (the brief's '12.0 MB' example conflicts with its own
        // >=10*1048576 ? 0 rule; the formula wins).
        expect(find.text('12 MB'), findsOneWidget);
        expect(find.text('DATE'), findsOneWidget);
        expect(find.text('15 AUG 2025'), findsOneWidget);
        expect(find.text('COLOR PROFILE'), findsOneWidget);
        expect(find.text('RGB IEC61966-2.1'), findsOneWidget);
        // Existing COLOR SPACE row stays byte-identical.
        expect(find.text('COLOR SPACE'), findsOneWidget);
      },
    );

    testWidgets(
      'bytes-loader returning garbage: no DATE/COLOR PROFILE text, no '
      'exception, RESOLUTION still shown',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final cache = CanvasImageCache.scoped();
        addTearDown(cache.dispose);
        _cacheFakeImage(cache, 'source:meta-garbage');

        await tester.pumpWidget(
          testApp(
            BoardImage(
              payload: ImagePayload(
                localPath: 'source:meta-garbage',
                assetId: 'meta-garbage-asset',
              ),
              cache: cache,
              detail: true,
              bytesLoader: (_) async => Uint8List.fromList([1, 2, 3, 4, 5]),
            ),
            data: AppTheme.lightTheme,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('120 × 160'), findsOneWidget);
        expect(find.text('DATE'), findsNothing);
        expect(find.text('COLOR PROFILE'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'two localPath-only payloads do not share metadata (distinct keys, '
      'no inherited DATE/COLOR PROFILE)',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final cache = CanvasImageCache.scoped();
        addTearDown(cache.dispose);
        _cacheFakeImage(cache, 'source:iso-a');
        _cacheFakeImage(cache, 'source:iso-b');

        final jpegA = _buildJpegWithExifAndIcc(
          dateTimeOriginal: '2025:08:15 10:30:00',
          iccDescription: 'Profile A',
        );
        final jpegB = _buildJpegWithExifAndIcc(
          dateTimeOriginal: '2024:01:02 03:04:05',
          iccDescription: 'Profile B',
        );

        // Key derivation: localPath-only payloads key distinctly.
        expect(
          moodboardAssetKey(ImagePayload(localPath: 'source:iso-a')),
          'source:iso-a',
        );
        expect(
          moodboardAssetKey(ImagePayload(localPath: 'source:iso-b')),
          'source:iso-b',
        );

        // Named loaders per photo: a fresh closure per pump would make
        // didUpdateWidget see a changed bytesLoader and refetch, masking
        // the cache-hit this test relies on.
        var aLoaderCalls = 0;
        var bLoaderCalls = 0;
        Future<Uint8List?> loaderA(ImagePayload _) async {
          aLoaderCalls++;
          return jpegA;
        }

        Future<Uint8List?> loaderB(ImagePayload _) async {
          bLoaderCalls++;
          return jpegB;
        }

        Future<void> showAndSeed(
          String localPath,
          Future<Uint8List?> Function(ImagePayload) loader,
        ) async {
          await tester.pumpWidget(
            testApp(
              BoardImage(
                payload: ImagePayload(localPath: localPath),
                cache: cache,
                detail: true,
                bytesLoader: loader,
              ),
              data: AppTheme.lightTheme,
            ),
          );
          await tester.pumpAndSettle();
        }

        // Photo A: pump; wait (pump, real time) until A's DATE row renders
        // via the fetch's setState; pump again to confirm the cached rows
        // render without refetching. Polling the rendered text — not the
        // loader counter — proves the isolate result landed in the cache.
        await showAndSeed('source:iso-a', loaderA);
        final aReady = await tester.runAsync(() async {
          await compute(parseMoodboardImageMetadata, jpegA);
          return _pumpUntilText(tester, 'Profile A');
        });
        expect(aReady, isTrue, reason: "photo A's rows never rendered");
        await showAndSeed('source:iso-a', loaderA);
        expect(aLoaderCalls, 1, reason: "photo A refetched (cache miss)");
        expect(find.text('15 AUG 2025'), findsOneWidget);
        expect(find.text('Profile A'), findsOneWidget);

        // Photo B (different localPath only): must NOT inherit A's DATE or
        // COLOR PROFILE. Its own fetch runs once (first pump), and the
        // re-pump renders B's own values and none of A's.
        await showAndSeed('source:iso-b', loaderB);
        final bReady = await tester.runAsync(() async {
          await compute(parseMoodboardImageMetadata, jpegB);
          return _pumpUntilText(tester, 'Profile B');
        });
        expect(bReady, isTrue, reason: "photo B's rows never rendered");
        await showAndSeed('source:iso-b', loaderB);
        expect(bLoaderCalls, 1, reason: "photo B refetched (cache miss)");
        expect(find.text('2 JAN 2024'), findsOneWidget);
        expect(find.text('Profile B'), findsOneWidget);
        expect(find.text('15 AUG 2025'), findsNothing);
        expect(find.text('Profile A'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'unkeyed payload (no identity fields) shows no DATE/COLOR PROFILE '
      'even though the loader would return valid bytes',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final cache = CanvasImageCache.scoped();
        addTearDown(cache.dispose);
        _cacheFakeImage(cache, 'source:unkeyed');

        // No identity fields at all: the asset key degenerates to '' (or
        // '#<byteLength>' when a length is known), so the consumer guard
        // must skip fetch/cache entirely (loader never invoked).
        expect(moodboardAssetKey(ImagePayload()), '');
        expect(moodboardAssetKey(ImagePayload(byteLength: 12800)), '#12800');
        var loaderCalls = 0;
        Future<Uint8List?> loader(ImagePayload _) async {
          loaderCalls++;
          return _buildJpegWithExifAndIcc(
            dateTimeOriginal: '2025:08:15 10:30:00',
            iccDescription: 'RGB IEC61966-2.1',
          );
        }

        await tester.pumpWidget(
          testApp(
            BoardImage(
              payload: ImagePayload(byteLength: 12800),
              cache: cache,
              detail: true,
              bytesLoader: loader,
            ),
            data: AppTheme.lightTheme,
          ),
        );
        await tester.pumpAndSettle();

        // Degenerate key -> fetch skipped entirely; no metadata rows. (No
        // decoded image exists without a source, so the placeholder shows;
        // the guard is what keeps DATE/COLOR PROFILE absent regardless.)
        expect(loaderCalls, 0);
        expect(find.text('DATE'), findsNothing);
        expect(find.text('COLOR PROFILE'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
