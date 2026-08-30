import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import 'video_artifact_store.dart';
import 'video_artifact_store_types.dart';
import 'video_media_validation.dart';

class VideoDownloadArtifact {
  final String fileName;
  final Uint8List bytes;

  const VideoDownloadArtifact({required this.fileName, required this.bytes});
}

class VideoDownloadService {
  final Future<void> Function(String fileName, Uint8List bytes) _saveBytes;
  final http.Client? _client;

  VideoDownloadService({
    Future<void> Function(String fileName, Uint8List bytes)? saveBytes,
    this._client,
  }) : _saveBytes = saveBytes ?? _saveWithPicker;

  Future<void> downloadSource({
    required String fileName,
    String? path,
    String? url,
    Uint8List? bytes,
    VideoArtifactStore? store,
  }) async {
    final directBytes = bytes;
    if (directBytes != null) {
      await download(
        VideoDownloadArtifact(fileName: fileName, bytes: directBytes),
      );
      return;
    }
    final artifactStore = store;
    if (path != null && artifactStore != null) {
      final stored = await artifactStore.read(
        VideoArtifact(path: path, fileName: fileName),
      );
      if (stored != null) {
        await download(
          VideoDownloadArtifact(fileName: fileName, bytes: stored),
        );
        return;
      }
    }
    if (url != null && store != null) {
      final stored = await store.read(
        VideoArtifact(url: url, fileName: fileName),
      );
      if (stored != null) {
        await download(
          VideoDownloadArtifact(fileName: fileName, bytes: stored),
        );
        return;
      }
    }
    if (url != null && url.startsWith('data:video/')) {
      final comma = url.indexOf(',');
      if (comma >= 0 && url.substring(0, comma).contains(';base64')) {
        final encoded = url.substring(comma + 1);
        await download(
          VideoDownloadArtifact(
            fileName: fileName,
            bytes: Uint8List.fromList(base64Decode(encoded)),
          ),
        );
        return;
      }
    }
    if (url != null) {
      final uri = Uri.tryParse(url);
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
        throw StateError('Video download URL is invalid.');
      }
      final client = _client ?? http.Client();
      try {
        final response = await client
            .get(uri)
            .timeout(const Duration(seconds: 30));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw StateError('Video download failed.');
        }
        validateVideoArtifactBytes(response.bodyBytes);
        await download(
          VideoDownloadArtifact(fileName: fileName, bytes: response.bodyBytes),
        );
        return;
      } finally {
        if (_client == null) client.close();
      }
    }
    throw StateError('Video artifact is no longer available.');
  }

  Future<void> download(
    VideoDownloadArtifact artifact, {
    String? suggestedName,
  }) async {
    final name = sanitizeVideoFileName(suggestedName ?? artifact.fileName);
    if (!isValidMp4Bytes(artifact.bytes)) {
      throw StateError('Video artifact is invalid.');
    }
    await _saveBytes(name, artifact.bytes);
  }

  Future<void> downloadArtifact(
    VideoArtifact artifact, {
    required VideoArtifactStore store,
    String? suggestedName,
  }) async {
    final bytes = artifact.bytes ?? await store.read(artifact);
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Video artifact is no longer available.');
    }
    await download(
      VideoDownloadArtifact(fileName: artifact.fileName, bytes: bytes),
      suggestedName: suggestedName,
    );
  }

  static Future<void> _saveWithPicker(String fileName, Uint8List bytes) async {
    await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: 'video/mp4',
      dialogTitle: 'Save video',
    );
  }
}

String videoDownloadFileName(String? name) =>
    sanitizeVideoFileName(name ?? 'generated-video');
