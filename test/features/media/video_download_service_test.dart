import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/ai/data/video_download_service.dart';

Uint8List _minimalMp4() => Uint8List.fromList([
  0,
  0,
  0,
  16,
  102,
  116,
  121,
  112,
  105,
  115,
  111,
  109,
  0,
  0,
  0,
  0,
]);

void main() {
  test('uses a generated name when the video node has no name', () {
    expect(videoDownloadFileName(null), 'generated-video.mp4');
  });

  test('downloads artifact through the injected saver', () async {
    final calls = <String>[];
    final service = VideoDownloadService(
      saveBytes: (fileName, bytes) async {
        calls.add('$fileName:${bytes.length}');
      },
    );

    await service.download(
      VideoDownloadArtifact(fileName: 'generated.mp4', bytes: _minimalMp4()),
    );

    expect(calls, ['generated.mp4:16']);
  });

  test('adds an mp4 extension to unsafe download names', () async {
    String? savedName;
    final service = VideoDownloadService(
      saveBytes: (fileName, _) async => savedName = fileName,
    );

    await service.download(
      VideoDownloadArtifact(fileName: 'clip.txt', bytes: _minimalMp4()),
      suggestedName: '../clip.txt',
    );

    expect(savedName, 'clip.mp4');
  });

  test(
    'uses generated-video when the requested download name is blank',
    () async {
      String? savedName;
      final service = VideoDownloadService(
        saveBytes: (fileName, _) async => savedName = fileName,
      );

      await service.download(
        VideoDownloadArtifact(fileName: 'generated.mp4', bytes: _minimalMp4()),
        suggestedName: '   ',
      );

      expect(savedName, 'generated-video.mp4');
    },
  );
}
