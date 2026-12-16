import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/ai/data/video_media_validation.dart';
import 'package:varian/features/media/data/media_video_proxy_transcoder.dart';
import 'package:varian/features/media/video_ingest_converter.dart';

Uint8List _mp4Bytes() => Uint8List.fromList(<int>[
  0,
  0,
  0,
  24,
  ...('ftyp'.codeUnits),
  ...('isom'.codeUnits),
  0,
  0,
  2,
  0,
  ...('isom'.codeUnits),
  ...('mp41'.codeUnits),
]);

Uint8List _ebmlBytes() => Uint8List.fromList(<int>[
  0x1A,
  0x45,
  0xDF,
  0xA3,
  0x93,
  0x42,
  0x82,
  0x88,
  ...('webm'.codeUnits),
]);

/// Fake transcoder that mimics a successful ffmpeg run: returns MP4 bytes.
class _FakeTranscoder implements MediaVideoProxyTranscoder {
  int calls = 0;
  String? lastOutputFormat;
  String? lastSourceFileName;

  @override
  Future<MediaVideoProxyResult> transcode({
    required String sourceKey,
    required Uint8List sourceBytes,
    required String? sourceMimeType,
    required String? sourceFileName,
    required String? formatHint,
    required String outputFormat,
    required List<dynamic> clips,
  }) async {
    calls++;
    lastOutputFormat = outputFormat;
    lastSourceFileName = sourceFileName;
    return MediaVideoProxyResult(
      status: MediaVideoProxyStatus.supported,
      bytes: _mp4Bytes(),
    );
  }
}

/// Fake transcoder that returns an MP4-header payload larger than the
/// video artifact cap (header + padding past 100 MiB).
class _OversizedTranscoder implements MediaVideoProxyTranscoder {
  final void Function() _onCall;
  _OversizedTranscoder(this._onCall);

  @override
  Future<MediaVideoProxyResult> transcode({
    required String sourceKey,
    required Uint8List sourceBytes,
    required String? sourceMimeType,
    required String? sourceFileName,
    required String? formatHint,
    required String outputFormat,
    required List<dynamic> clips,
  }) async {
    _onCall();
    final big = Uint8List((100 * 1024 * 1024) + 1);
    big.setAll(4, _mp4Bytes());
    return MediaVideoProxyResult(
      status: MediaVideoProxyStatus.supported,
      bytes: big,
    );
  }
}

/// Fake transcoder that reports the platform has no encoder (web stub).
class _UnsupportedTranscoder implements MediaVideoProxyTranscoder {
  @override
  Future<MediaVideoProxyResult> transcode({
    required String sourceKey,
    required Uint8List sourceBytes,
    required String? sourceMimeType,
    required String? sourceFileName,
    required String? formatHint,
    required String outputFormat,
    required List<dynamic> clips,
  }) async => const MediaVideoProxyResult.unsupported(message: 'no encoder');
}

void main() {
  group('isTranscodableVideoBytes', () {
    test('detects EBML and AVI containers, rejects MP4 and junk', () {
      expect(isTranscodableVideoBytes(_ebmlBytes()), isTrue);
      expect(
        isTranscodableVideoBytes(
          Uint8List.fromList(<int>[
            ...('RIFF'.codeUnits),
            36,
            0,
            0,
            0,
            ...('AVI '.codeUnits),
          ]),
        ),
        isTrue,
      );
      expect(isTranscodableVideoBytes(_mp4Bytes()), isFalse);
      expect(
        isTranscodableVideoBytes(Uint8List.fromList(<int>[1, 2, 3, 4])),
        isFalse,
      );
      expect(isTranscodableVideoBytes(Uint8List(0)), isFalse);
    });
  });

  group('convertVideoBytesForIngest', () {
    test('passes valid MP4 bytes through without transcoding', () async {
      final fake = _FakeTranscoder();
      final result = await convertVideoBytesForIngest(
        _mp4Bytes(),
        fileName: 'clip.mp4',
        transcoder: fake,
      );
      expect(result.converted, isFalse);
      expect(result.bytes, _mp4Bytes());
      expect(fake.calls, 0);
    });

    test('transcodes EBML WebM bytes to MP4', () async {
      final fake = _FakeTranscoder();
      final result = await convertVideoBytesForIngest(
        _ebmlBytes(),
        fileName: 'clip.webm',
        transcoder: fake,
      );
      expect(result.converted, isTrue);
      expect(result.bytes, isNotNull);
      expect(isValidMp4Bytes(result.bytes!), isTrue);
      expect(fake.lastOutputFormat, 'mp4');
      expect(fake.lastSourceFileName, 'clip.webm');
      expect(fake.calls, 1);
    });

    test('returns null bytes when no encoder is available', () async {
      final result = await convertVideoBytesForIngest(
        _ebmlBytes(),
        fileName: 'clip.webm',
        transcoder: _UnsupportedTranscoder(),
      );
      expect(result.converted, isFalse);
      expect(result.bytes, isNull);
    });

    test('rejects oversized transcoder output', () async {
      int calls = 0;
      final result = await convertVideoBytesForIngest(
        _ebmlBytes(),
        fileName: 'clip.webm',
        transcoder: _OversizedTranscoder(() => calls++),
      );
      expect(calls, 1);
      expect(result.converted, isFalse);
      expect(result.bytes, isNull);
    });

    test('returns null bytes for corrupt non-MP4 junk', () async {
      final result = await convertVideoBytesForIngest(
        Uint8List.fromList(<int>[9, 9, 9, 9, 9, 9, 9, 9]),
        fileName: 'clip.webm',
        transcoder: _FakeTranscoder(),
      );
      expect(result.bytes, isNull);
    });
  });
}
