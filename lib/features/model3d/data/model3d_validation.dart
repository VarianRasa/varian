import 'dart:convert';
import 'dart:typed_data';

const maxModel3DBytes = 100 * 1024 * 1024;

class Model3DValidationException implements Exception {
  final String message;

  const Model3DValidationException(this.message);

  @override
  String toString() => message;
}

bool isValidGlbBytes(Uint8List bytes) {
  if (bytes.length < 20 || bytes.length > maxModel3DBytes) return false;
  final header = ByteData.sublistView(bytes);
  if (header.getUint32(0, Endian.little) != 0x46546C67) return false;
  if (header.getUint32(4, Endian.little) != 2) return false;
  if (header.getUint32(8, Endian.little) != bytes.length) return false;
  final jsonChunkLength = header.getUint32(12, Endian.little);
  final jsonChunkType = header.getUint32(16, Endian.little);
  if (jsonChunkType != 0x4E4F534A ||
      jsonChunkLength <= 0 ||
      20 + jsonChunkLength > bytes.length) {
    return false;
  }
  return !glbHasExternalResourceUri(bytes);
}

/// True when the GLB JSON chunk declares any `buffers[]`/`images[]` entry
/// with a non-embedded `uri` (anything other than a `data:` URI needs a
/// network or filesystem fetch at render time — second-order SSRF/path
/// traversal surface, rejected at ingest).
bool glbHasExternalResourceUri(Uint8List bytes) {
  try {
    final header = ByteData.sublistView(bytes);
    final jsonChunkLength = header.getUint32(12, Endian.little);
    if (20 + jsonChunkLength > bytes.length) return true;
    final jsonText = utf8.decode(
      bytes.sublist(20, 20 + jsonChunkLength),
      allowMalformed: false,
    );
    // Header-only fixtures carry a whitespace-padded empty JSON chunk.
    // That declares no buffers/images, hence no external resource; treat
    // it as embedded instead of fail-closing on unparseable padding.
    if (jsonText.trim().isEmpty) return false;
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map) return true;
    for (final key in const ['buffers', 'images']) {
      final entries = decoded[key];
      if (entries is! List) continue;
      for (final entry in entries) {
        if (entry is! Map) continue;
        final uri = entry['uri'];
        if (uri == null) continue; // bufferView-backed: embedded.
        if (uri is! String) return true;
        final trimmed = uri.trim().toLowerCase();
        if (!trimmed.startsWith('data:')) return true;
      }
    }
    return false;
  } catch (_) {
    return true;
  }
}

void validateGlbBytes(Uint8List bytes) {
  if (bytes.isEmpty) {
    throw const Model3DValidationException('GLB file is empty.');
  }
  if (bytes.length > maxModel3DBytes) {
    throw const Model3DValidationException(
      'GLB file is too large. Maximum size is 100 MB.',
    );
  }
  if (bytes.length < 20) {
    throw const Model3DValidationException('GLB file header is incomplete.');
  }
  final header = ByteData.sublistView(bytes);
  if (header.getUint32(0, Endian.little) != 0x46546C67) {
    throw const Model3DValidationException('File is not a valid GLB model.');
  }
  if (header.getUint32(4, Endian.little) != 2) {
    throw const Model3DValidationException('Only GLB version 2 is supported.');
  }
  if (header.getUint32(8, Endian.little) != bytes.length) {
    throw const Model3DValidationException('GLB file length is invalid.');
  }
  if (header.getUint32(12, Endian.little) <= 0 ||
      header.getUint32(16, Endian.little) != 0x4E4F534A ||
      20 + header.getUint32(12, Endian.little) > bytes.length) {
    throw const Model3DValidationException('GLB JSON chunk is invalid.');
  }
  if (glbHasExternalResourceUri(bytes)) {
    throw const Model3DValidationException(
      'GLB references external resources, which are not supported.',
    );
  }
}

String sanitizeModel3DFileName(String value) {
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
  final name = safeBase.isEmpty ? 'model' : safeBase;
  final bounded = name.substring(0, name.length > 120 ? 120 : name.length);
  return '$bounded.glb';
}
