import 'dart:typed_data';

import 'video_media_validation.dart';
import 'video_provider.dart';

const maxVideoArtifactBytes = 100 * 1024 * 1024;

class VideoArtifact {
  final String? path;
  final String? url;
  final String? reference;
  final Uint8List? bytes;
  final String fileName;

  const VideoArtifact({
    this.path,
    this.url,
    this.reference,
    this.bytes,
    required this.fileName,
  });

  bool get isLocal => path != null && path!.isNotEmpty;
  bool get isWeb => url != null && url!.isNotEmpty;
  bool get isPersistent => reference != null && reference!.isNotEmpty;

  VideoArtifact copyWith({String? path, String? url, String? reference}) =>
      VideoArtifact(
        path: path ?? this.path,
        url: url ?? this.url,
        reference: reference ?? this.reference,
        bytes: bytes,
        fileName: fileName,
      );
}

abstract interface class VideoArtifactStore {
  Future<VideoArtifact> save(Uint8List bytes, {String fileName});
  Future<bool> exists(VideoArtifact artifact);
  Future<Uint8List?> read(VideoArtifact artifact);
  Future<void> dispose(VideoArtifact artifact);
}

class MemoryVideoArtifactStore implements VideoArtifactStore {
  final Map<String, Uint8List> _items = {};
  int _nextId = 0;

  @override
  Future<VideoArtifact> save(
    Uint8List bytes, {
    String fileName = 'video.mp4',
  }) async {
    validateVideoArtifactBytes(bytes);
    final safeName = sanitizeVideoFileName(fileName);
    final path = 'memory://${_nextId++}/$safeName';
    _items[path] = Uint8List.fromList(bytes);
    return VideoArtifact(
      path: path,
      reference: path,
      bytes: Uint8List.fromList(bytes),
      fileName: safeName,
    );
  }

  @override
  Future<bool> exists(VideoArtifact artifact) async {
    if (artifact.path == null) return artifact.bytes?.isNotEmpty == true;
    return _items.containsKey(artifact.path);
  }

  @override
  Future<Uint8List?> read(VideoArtifact artifact) async {
    final path = artifact.path;
    if (path != null && _items[path] != null) {
      return Uint8List.fromList(_items[path]!);
    }
    return artifact.bytes == null ? null : Uint8List.fromList(artifact.bytes!);
  }

  @override
  Future<void> dispose(VideoArtifact artifact) async {
    if (artifact.path != null) _items.remove(artifact.path);
  }
}

void validateVideoArtifactBytes(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > maxVideoArtifactBytes) {
    throw const VideoProviderException(
      'VIDEO_DOWNLOAD_ERROR',
      'Video content is empty or too large.',
    );
  }
  if (!isValidMp4Bytes(bytes)) {
    throw const VideoProviderException(
      'VIDEO_DOWNLOAD_ERROR',
      'Video content is not a valid MP4.',
    );
  }
}

String sanitizeVideoFileName(String value) {
  final base = value
      .split(RegExp(r'[\\/]'))
      .last
      .replaceAll(RegExp(r'[<>:"|?*\u0000-\u001F]'), '_')
      .trim();
  final withoutExtension = base.replaceFirst(RegExp(r'\.[^.]+$'), '');
  final safeBase = withoutExtension
      .trim()
      .replaceFirst(RegExp(r'^\.+'), '')
      .trim();
  final name = safeBase.isEmpty ? 'generated-video' : safeBase;
  return '${name.substring(0, name.length > 120 ? 120 : name.length)}.mp4';
}
