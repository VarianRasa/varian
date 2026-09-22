import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import '../../../../data/remote/supabase_service.dart';

class AssetPickerResult {
  final String name;
  final String? path;
  final String? remoteUrl;
  final Uint8List? bytes;
  final int? size;
  final String? extension;

  AssetPickerResult({
    required this.name,
    this.path,
    this.remoteUrl,
    this.bytes,
    this.size,
    this.extension,
  });

  String get formattedSize {
    final bytesCount = size ?? bytes?.lengthInBytes ?? 0;
    if (bytesCount <= 0) return '0 B';
    if (bytesCount < 1024) return '$bytesCount B';
    if (bytesCount < 1024 * 1024) {
      return '${(bytesCount / 1024).toStringAsFixed(1)} KB';
    }
    if (bytesCount < 1024 * 1024 * 1024) {
      return '${(bytesCount / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytesCount / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String get fileExt {
    if (extension != null && extension!.isNotEmpty) {
      return extension!.toUpperCase();
    }
    if (name.contains('.')) {
      return name.split('.').last.toUpperCase();
    }
    return 'FILE';
  }

  String? get previewUrl {
    if (remoteUrl != null && remoteUrl!.isNotEmpty) {
      return remoteUrl;
    }
    if (bytes != null && bytes!.isNotEmpty) {
      final base64Str = base64Encode(bytes!);
      return 'data:image/png;base64,$base64Str';
    }
    return path;
  }
}

const _assetMimeTypes = {
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx':
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'odt': 'application/vnd.oasis.opendocument.text',
  'ods': 'application/vnd.oasis.opendocument.spreadsheet',
  'odp': 'application/vnd.oasis.opendocument.presentation',
  'zip': 'application/zip',
  'rar': 'application/vnd.rar',
  '7z': 'application/x-7z-compressed',
  'tar': 'application/x-tar',
  'gz': 'application/gzip',
  'txt': 'text/plain',
  'md': 'text/markdown',
  'csv': 'text/csv',
  'json': 'application/json',
  'xml': 'application/xml',
  'html': 'text/html',
  'htm': 'text/html',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'webp': 'image/webp',
  'gif': 'image/gif',
  'mp4': 'video/mp4',
  'webm': 'video/webm',
  'mov': 'video/quicktime',
  'mp3': 'audio/mpeg',
  'wav': 'audio/wav',
  'm4a': 'audio/mp4',
  'aac': 'audio/aac',
  'ogg': 'audio/ogg',
  'flac': 'audio/flac',
};

String inferAssetMimeType(
  String fileName, {
  String fallback = 'application/octet-stream',
}) {
  final dot = fileName.lastIndexOf('.');
  if (dot < 0 || dot == fileName.length - 1) return fallback;
  return _assetMimeTypes[fileName.substring(dot + 1).toLowerCase()] ?? fallback;
}

class AssetService {
  final SupabaseSyncService? syncService;

  AssetService([this.syncService]);

  Future<Uint8List?> _extractBytes(PlatformFile file) async {
    try {
      final bytes = await file.readAsBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (err) {
      debugPrint('[AssetService] Failed to read picked file bytes: $err');
      return null;
    }
  }

  String? _extension(PlatformFile file) {
    final dot = file.name.lastIndexOf('.');
    if (dot < 0 || dot == file.name.length - 1) return null;
    return file.name.substring(dot + 1).toLowerCase();
  }

  Future<List<PlatformFile>?> _pickFiles({
    required FileType type,
    List<String>? allowedExtensions,
  }) => FilePicker.pickFiles(type: type, allowedExtensions: allowedExtensions);

  Future<int?> _size(PlatformFile file) async {
    try {
      return await file.length();
    } catch (_) {
      return null;
    }
  }

  String? _path(PlatformFile file) => file.path;

  // FilePicker v12 streams bytes on demand instead of exposing a bytes field.
  // Keep the result contract unchanged for callers.
  Future<AssetPickerResult> _result(
    PlatformFile file, {
    String? remoteUrl,
    Uint8List? bytes,
  }) async => AssetPickerResult(
    name: file.name,
    path: kIsWeb ? (remoteUrl ?? '') : (remoteUrl ?? _path(file)),
    remoteUrl: remoteUrl,
    bytes: bytes,
    size: await _size(file),
    extension: _extension(file),
  );

  Future<AssetPickerResult?> _pickAsset({
    required FileType type,
    List<String>? allowedExtensions,
    required String folder,
    required String fallbackMimeType,
    String? projectId,
  }) async {
    final files = await _pickFiles(
      type: type,
      allowedExtensions: allowedExtensions,
    );
    if (files == null || files.isEmpty) return null;

    final file = files.first;
    final bytes = await _extractBytes(file);
    String? remoteUrl;
    if (syncService != null && syncService!.isConfigured && bytes != null) {
      final path =
          '${projectId ?? 'global'}/$folder/${DateTime.now().millisecondsSinceEpoch}_${file.name}';
      remoteUrl = await syncService!.uploadAsset(
        bucket: 'assets',
        path: path,
        bytes: bytes,
        contentType: inferAssetMimeType(file.name, fallback: fallbackMimeType),
      );
    }
    return _result(file, remoteUrl: remoteUrl, bytes: bytes);
  }

  Future<AssetPickerResult?> pickImage({String? projectId}) => _pickAsset(
    type: FileType.custom,
    allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
    folder: 'images',
    fallbackMimeType: 'image/png',
    projectId: projectId,
  );

  Future<AssetPickerResult?> pickAnyFile({String? projectId}) => _pickAsset(
    type: FileType.any,
    folder: 'files',
    fallbackMimeType: 'application/octet-stream',
    projectId: projectId,
  );

  Future<AssetPickerResult?> pickGlb() async {
    final files = await _pickFiles(
      type: FileType.custom,
      allowedExtensions: ['glb'],
    );
    if (files == null || files.isEmpty) return null;
    final file = files.first;
    return _result(file, bytes: await _extractBytes(file));
  }

  Future<AssetPickerResult?> pickVideo({String? projectId}) => _pickAsset(
    type: FileType.custom,
    allowedExtensions: ['mp4', 'mov', 'avi', 'mkv', 'webm'],
    folder: 'video',
    fallbackMimeType: 'video/mp4',
    projectId: projectId,
  );

  Future<AssetPickerResult?> pickAudio({String? projectId}) => _pickAsset(
    type: FileType.custom,
    allowedExtensions: ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'flac'],
    folder: 'audio',
    fallbackMimeType: 'audio/mpeg',
    projectId: projectId,
  );
}
