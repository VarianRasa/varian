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
      jsonChunkLength % 4 != 0 ||
      20 + jsonChunkLength > bytes.length) {
    return false;
  }
  return !glbHasExternalResourceUri(bytes);
}

const _glbJsonChunkType = 0x4E4F534A; // 'JSON'

/// True when any GLB JSON chunk declares a `buffers[]`/`images[]` entry
/// with a non-embedded `uri` (anything other than a `data:` URI needs a
/// network or filesystem fetch at render time — second-order SSRF/path
/// traversal surface, rejected at ingest).
///
/// Fail-closed: unparseable, blank, truncated, or duplicated JSON chunks
/// all report `true`. Every chunk in the file is inspected so a second
/// JSON chunk cannot smuggle external references past a loader that
/// happens to select it.
bool glbHasExternalResourceUri(Uint8List bytes) {
  try {
    if (bytes.length < 20) return true;
    final view = ByteData.sublistView(bytes);
    var offset = 12;
    var jsonChunks = 0;
    var sawAnyChunk = false;
    while (offset + 8 <= bytes.length) {
      final chunkLength = view.getUint32(offset, Endian.little);
      final chunkType = view.getUint32(offset + 4, Endian.little);
      // GLB chunk lengths are 4-byte aligned; anything else desyncs the
      // validator from loaders that walk by declared lengths.
      if (chunkLength % 4 != 0) return true;
      final payloadStart = offset + 8;
      final payloadEnd = payloadStart + chunkLength;
      if (payloadEnd > bytes.length) return true;
      sawAnyChunk = true;
      if (chunkType == _glbJsonChunkType) {
        jsonChunks++;
        final jsonText = utf8.decode(
          bytes.sublist(payloadStart, payloadEnd),
          allowMalformed: false,
        );
        if (jsonText.trim().isEmpty) return true;
        final decoded = jsonDecode(jsonText);
        if (decoded is! Map) return true;
        if (_jsonDeclaresExternalUri(decoded)) return true;
      }
      offset = payloadEnd;
    }
    // Exactly one JSON chunk, and no trailing partial chunk header.
    if (!sawAnyChunk || jsonChunks != 1) return true;
    return offset != bytes.length;
  } catch (_) {
    return true;
  }
}

bool _jsonDeclaresExternalUri(Map decoded) {
  for (final key in const ['buffers', 'images']) {
    if (!decoded.containsKey(key)) continue;
    final entries = decoded[key];
    if (entries is! List) return true;
    for (final entry in entries) {
      if (entry is! Map) return true;
      // Absent uri = bufferView-backed (embedded). An explicit null or
      // non-string uri is malformed and fails closed.
      if (!entry.containsKey('uri')) continue;
      final uri = entry['uri'];
      if (uri is! String) return true;
      // Strict raw check: no trimming/casing normalization that a loader
      // might not recognize as embedded data.
      if (!uri.startsWith('data:')) return true;
    }
  }
  return false;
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
      header.getUint32(12, Endian.little) % 4 != 0 ||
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
