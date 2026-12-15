import 'dart:collection';
import 'dart:typed_data';

import 'package:archive/archive.dart'
    show ByteOrder, Inflate, InputMemoryStream, InputStream, OutputMemoryStream;

import '../../../domain/models/node_payload.dart' show ImagePayload;

// ---------------------------------------------------------------------------
// Value type
// ---------------------------------------------------------------------------

/// Metadata extracted from an image's original encoded bytes.
///
/// All fields are nullable: a field is `null` when it could not be obtained
/// from the bytes (unsupported container, missing chunk, malformed data).
/// [byteLength] is always the input length.
class MoodboardImageMetadata {
  /// EXIF capture date (DateTimeOriginal, falling back to CreateDate, then
  /// IFD0 DateTime). Parsed as a local [DateTime].
  final DateTime? date;

  /// ICC profile description (`desc` tag), e.g. `RGB IEC61966-2.1`.
  final String? colorProfile;

  /// Pixel width from SOF (JPEG) or IHDR (PNG), `null` when unavailable or
  /// when the container is WebP/unknown.
  final int? pixelWidth;

  /// Pixel height from SOF (JPEG) or IHDR (PNG).
  final int? pixelHeight;

  /// Length of the parsed byte input.
  final int? byteLength;

  const MoodboardImageMetadata({
    this.date,
    this.colorProfile,
    this.pixelWidth,
    this.pixelHeight,
    this.byteLength,
  });
}

// ---------------------------------------------------------------------------
// Asset key
// ---------------------------------------------------------------------------

/// Stable per-session identity for an image asset, with the byte length as a
/// version discriminator when known.
String moodboardAssetKey(ImagePayload p) {
  final base =
      p.imageArtifactReference ??
      p.storagePath ??
      p.url ??
      p.assetId ??
      p.localPath ??
      '';
  final len = p.byteLength;
  return len == null ? base : '$base#$len';
}

// ---------------------------------------------------------------------------
// LRU cache (in-memory, per session)
// ---------------------------------------------------------------------------

class MoodboardMetadataCache {
  MoodboardMetadataCache({int capacity = 32})
    : _capacity = capacity < 0 ? 0 : capacity;

  final int _capacity;
  final LinkedHashMap<String, MoodboardImageMetadata> _entries =
      LinkedHashMap<String, MoodboardImageMetadata>();

  int get length => _entries.length;

  MoodboardImageMetadata? get(String key) {
    final value = _entries.remove(key);
    if (value == null) return null;
    _entries[key] = value; // move to most-recently-used end
    return value;
  }

  void put(String key, MoodboardImageMetadata value) {
    _entries.remove(key);
    _entries[key] = value;
    while (_entries.length > _capacity) {
      _entries.remove(_entries.keys.first);
    }
  }
}

// ---------------------------------------------------------------------------
// Entry point
// ---------------------------------------------------------------------------

/// Parses EXIF date, ICC profile description and pixel dimensions from an
/// image's original bytes. Pure and never throws: any structural problem
/// (unknown container, truncation, bad offsets) yields `null` for the
/// affected field. Top-level so it can run in `compute`.
MoodboardImageMetadata parseMoodboardImageMetadata(Uint8List bytes) {
  try {
    if (bytes.length >= 2 && bytes[0] == 0xff && bytes[1] == 0xd8) {
      return _parseJpeg(bytes);
    }
    if (_isPng(bytes)) return _parsePng(bytes);
    // WebP (RIFF....WEBP) and everything else: no EXIF/ICC in this scope.
    return MoodboardImageMetadata(byteLength: bytes.length);
  } catch (_) {
    return MoodboardImageMetadata(byteLength: bytes.length);
  }
}

bool _isPng(Uint8List b) =>
    b.length >= 8 &&
    b[0] == 0x89 &&
    b[1] == 0x50 &&
    b[2] == 0x4e &&
    b[3] == 0x47 &&
    b[4] == 0x0d &&
    b[5] == 0x0a &&
    b[6] == 0x1a &&
    b[7] == 0x0a;

// ---------------------------------------------------------------------------
// Bounds-checked readers (operate on a ByteData view; offset in bytes)
// ---------------------------------------------------------------------------

class _Reader {
  _Reader(this._bytes)
    : _data = ByteData.view(_bytes.buffer, _bytes.offsetInBytes, _bytes.length);

  final Uint8List _bytes;
  final ByteData _data;

  int get length => _bytes.length;

  bool inRange(int offset, [int count = 1]) =>
      offset >= 0 && count >= 0 && offset <= _bytes.length - count;

  int u8(int offset) => _data.getUint8(offset);
  int u16(int offset, {required bool le}) =>
      _data.getUint16(offset, le ? Endian.little : Endian.big);
  int u32(int offset, {required bool le}) =>
      _data.getUint32(offset, le ? Endian.little : Endian.big);

  /// Raw bytes at [offset]..[offset+count) — an empty list when out of range.
  Uint8List slice(int offset, int count) {
    if (!inRange(offset, count)) return Uint8List(0);
    return Uint8List.sublistView(_bytes, offset, offset + count);
  }
}

// ---------------------------------------------------------------------------
// JPEG
// ---------------------------------------------------------------------------

/// JPEG marker bytes that appear without a length field.
bool _isNoLengthMarker(int m) =>
    m == 0xd8 || m == 0xd9 || (m >= 0xd0 && m <= 0xd7);

/// Standalone markers inside entropy-coded data we must not scan past: SOS
/// (0xda) ends header scanning.
const int _kSos = 0xda;

/// JPEG APP2 ICC signature: ASCII `ICC_PROFILE` plus a NUL terminator.
const List<int> _iccProfileSignature = [
  0x49,
  0x43,
  0x43,
  0x5f,
  0x50,
  0x52,
  0x4f,
  0x46,
  0x49,
  0x4c,
  0x45,
  0x00,
];

bool _hasIccProfileSignature(_Reader r, int start, int length) {
  if (length < _iccProfileSignature.length ||
      !r.inRange(start, _iccProfileSignature.length)) {
    return false;
  }
  for (var i = 0; i < _iccProfileSignature.length; i++) {
    if (r.u8(start + i) != _iccProfileSignature[i]) return false;
  }
  return true;
}

MoodboardImageMetadata _parseJpeg(Uint8List bytes) {
  final r = _Reader(bytes);
  DateTime? date;
  String? colorProfile;
  int? pixelWidth;
  int? pixelHeight;

  // ICC chunks keyed by sequence number (1-based per the APP2 contract).
  final iccChunks = <int, Uint8List>{};
  int? iccTotal;

  var offset = 2; // skip SOI
  while (offset < bytes.length) {
    // Find marker prefix; tolerate stray padding bytes.
    if (!r.inRange(offset) || r.u8(offset) != 0xff) {
      offset++;
      continue;
    }
    // Skip run of 0xff fill bytes.
    var p = offset + 1;
    while (p < bytes.length && r.u8(p) == 0xff) {
      p++;
    }
    if (!r.inRange(p)) break;
    final marker = r.u8(p);
    final segmentStart = p + 1;
    if (marker == 0x00) {
      // FF 00 is an escaped 0xff in entropy data — not a marker.
      offset = p + 1;
      continue;
    }
    if (_isNoLengthMarker(marker)) {
      if (marker == 0xd9) break; // EOI
      offset = segmentStart;
      continue;
    }
    if (!r.inRange(segmentStart, 2)) break;
    final segmentLength = r.u16(segmentStart, le: false);
    if (segmentLength < 2) break;
    final payloadStart = segmentStart + 2;
    final payloadLength = segmentLength - 2;
    if (!r.inRange(payloadStart, payloadLength)) {
      // Truncated segment: best-effort parse of whatever is present for the
      // header-ish segments, but dimensions/dates that need the full payload
      // stay null. We stop scanning here.
      break;
    }

    if (marker == 0xe1) {
      // APP1 — EXIF lives here when it starts with "Exif\0\0".
      date ??= _exifDateFromJpegApp1(r, payloadStart, payloadLength);
    } else if (marker == 0xe2) {
      // APP2 — ICC_PROFILE chunks.
      _collectIccChunk(r, payloadStart, payloadLength, iccChunks);
      iccTotal ??= _iccChunkTotal(r, payloadStart, payloadLength);
    } else if (marker == 0xc0 || marker == 0xc2) {
      // SOF0 / SOF2: precision(1), height(2 BE), width(2 BE), ...
      if (pixelWidth == null && r.inRange(payloadStart, 5)) {
        pixelHeight = r.u16(payloadStart + 1, le: false);
        pixelWidth = r.u16(payloadStart + 3, le: false);
      }
    } else if (marker == _kSos) {
      break; // compressed data begins; headers are done
    }
    offset = payloadStart + payloadLength;
  }

  if (iccChunks.isNotEmpty) {
    final assembled = _assembleIcc(iccChunks, expectedTotal: iccTotal);
    if (assembled != null) {
      colorProfile = _iccDescription(assembled);
    }
  }

  return MoodboardImageMetadata(
    date: date,
    colorProfile: colorProfile,
    pixelWidth: pixelWidth,
    pixelHeight: pixelHeight,
    byteLength: bytes.length,
  );
}

/// Returns the EXIF date encoded in a JPEG APP1 payload, or null when the
/// payload is not an EXIF segment or carries no parseable date.
DateTime? _exifDateFromJpegApp1(_Reader r, int start, int length) {
  // "Exif\0\0" prefix (6 bytes), then the TIFF block.
  if (length < 6 || !r.inRange(start, 6)) return null;
  const prefix = [0x45, 0x78, 0x69, 0x66, 0x00, 0x00]; // Exif\0\0
  for (var i = 0; i < 6; i++) {
    if (r.u8(start + i) != prefix[i]) return null;
  }
  return _tiffDate(r, start + 6);
}

void _collectIccChunk(
  _Reader r,
  int start,
  int length,
  Map<int, Uint8List> chunks,
) {
  // "ICC_PROFILE\0" (12 bytes) then seq(1) total(1) then data.
  const headerLen = 12 + 2;
  if (length < headerLen || !r.inRange(start, headerLen)) return;
  if (!_hasIccProfileSignature(r, start, length)) return;
  final seq = r.u8(start + 12);
  if (seq == 0) return;
  chunks[seq] = r.slice(start + headerLen, length - headerLen);
}

int? _iccChunkTotal(_Reader r, int start, int length) {
  const headerLen = 12 + 2;
  if (length < headerLen || !r.inRange(start, headerLen)) return null;
  // Gate on the same signature as chunk collection: a non-ICC APP2 segment
  // must not poison the expected chunk count.
  if (!_hasIccProfileSignature(r, start, length)) return null;
  final total = r.u8(start + 13);
  return total == 0 ? null : total;
}

/// Concatenates ICC chunks in sequence order. When [expectedTotal] is known,
/// returns null unless every chunk 1..total is present.
Uint8List? _assembleIcc(Map<int, Uint8List> chunks, {int? expectedTotal}) {
  if (expectedTotal != null) {
    if (expectedTotal < 1) return null;
    final out = BytesBuilder();
    for (var seq = 1; seq <= expectedTotal; seq++) {
      final part = chunks[seq];
      if (part == null) return null;
      out.add(part);
    }
    return out.toBytes();
  }
  final keys = chunks.keys.toList()..sort();
  final out = BytesBuilder();
  for (final k in keys) {
    out.add(chunks[k]!);
  }
  final bytes = out.toBytes();
  return bytes.isEmpty ? null : bytes;
}

// ---------------------------------------------------------------------------
// PNG
// ---------------------------------------------------------------------------

MoodboardImageMetadata _parsePng(Uint8List bytes) {
  final r = _Reader(bytes);
  DateTime? date;
  String? colorProfile;
  int? pixelWidth;
  int? pixelHeight;

  var offset = 8; // skip signature
  outer:
  while (r.inRange(offset, 8)) {
    final chunkLength = r.u32(offset, le: false);
    final typeStart = offset + 4;
    final dataStart = typeStart + 4;
    if (!r.inRange(dataStart, chunkLength)) break;
    final type = _asciiAt(r, typeStart, 4);

    switch (type) {
      case 'IHDR':
        if (chunkLength >= 8 && r.inRange(dataStart, 8)) {
          pixelWidth = r.u32(dataStart, le: false);
          pixelHeight = r.u32(dataStart + 4, le: false);
        }
      case 'eXIf':
        // Raw TIFF block (no "Exif\0\0" prefix in PNG).
        date ??= _tiffDate(r, dataStart);
      case 'iCCP':
        colorProfile ??= _pngIccDescription(r, dataStart, chunkLength);
      case 'IEND':
        offset = bytes.length;
        continue outer;
    }
    // chunk: length(4) type(4) data(n) crc(4)
    final next = dataStart + chunkLength + 4;
    if (next <= offset) break; // overflow / no progress guard
    offset = next;
  }

  return MoodboardImageMetadata(
    date: date,
    colorProfile: colorProfile,
    pixelWidth: pixelWidth,
    pixelHeight: pixelHeight,
    byteLength: bytes.length,
  );
}

/// Upper bound on a PNG iCCP chunk's compressed profile bytes accepted
/// for decompression (legit ICC profiles are far smaller).
const int _maxIccCompressedBytes = 2 * 1024 * 1024;

/// Upper bound on a PNG iCCP profile's decompressed size. The compressed
/// cap above does not bound expansion (a few KB of zlib can decode to
/// gigabytes), so inflate writes through [_CappedIccOutput] which aborts
/// as soon as the cap would be exceeded.
const int _maxIccDecompressedBytes = 2 * 1024 * 1024;

/// [OutputMemoryStream] that throws once total written bytes would exceed
/// [maxBytes], so a decompression bomb aborts instead of materializing
/// unbounded output. Inflate's LZ77 back-references go through
/// `writeBytes`/`subset`, literals through `writeByte`, and stored blocks
/// through `writeStream` — all three are capped here.
class _CappedIccOutput extends OutputMemoryStream {
  _CappedIccOutput(this.maxBytes);

  final int maxBytes;

  void _checkCap(int added) {
    if (length + added > maxBytes) {
      throw StateError('iCCP decompressed size exceeds cap');
    }
  }

  @override
  void writeByte(int value) {
    _checkCap(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _checkCap(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    _checkCap(stream.length);
    super.writeStream(stream);
  }
}

/// Decodes zlib [bytes] (the iCCP deflate payload) with output bounded to
/// [_maxIccDecompressedBytes]; returns null instead of throwing on any
/// structural problem or cap overflow.
///
/// `Inflate` itself expects a raw deflate stream, so the 2-byte zlib
/// header is validated and consumed manually (mirroring archive's web
/// zlib decoder): CM=8, header checksum multiple of 31, no preset
/// dictionary. The trailing Adler-32 and any padding are ignored, as
/// before (the previous `ZLibDecoder` call ran with `verify: false`).
Uint8List? _decodeIccProfileBounded(List<int> bytes) {
  final input = InputMemoryStream(bytes, byteOrder: ByteOrder.bigEndian);
  if (input.length < 2) return null;
  final cmf = input.readByte();
  final flg = input.readByte();
  if ((cmf & 0x0f) != 8) return null; // CM must be deflate (8)
  if (((cmf << 8) | flg) % 31 != 0) return null; // FCHECK
  if (((flg >> 5) & 1) != 0) return null; // FDICT preset dictionary
  final output = _CappedIccOutput(_maxIccDecompressedBytes);
  Inflate.stream(input, output: output);
  return output.getBytes();
}

String? _pngIccDescription(_Reader r, int start, int length) {
  if (!r.inRange(start, length)) return null;
  // Profile name: Latin-1 up to the first NUL.
  var nameEnd = start;
  while (nameEnd < start + length && r.u8(nameEnd) != 0) {
    nameEnd++;
  }
  if (nameEnd >= start + length) return null; // no terminator
  final compressionAt = nameEnd + 1;
  if (!r.inRange(compressionAt) || compressionAt >= start + length) {
    return null;
  }
  if (r.u8(compressionAt) != 0) return null; // only method 0 (deflate) defined
  final compressedStart = compressionAt + 1;
  final compressedLength = start + length - compressedStart;
  // Decompression-bomb guard: legit ICC profiles compress to far less
  // than this; a few MB of collaborator-supplied zlib can otherwise
  // expand to gigabytes and OOM on photo-detail open.
  if (compressedLength <= 0 || compressedLength > _maxIccCompressedBytes) {
    return null;
  }
  try {
    final profile = _decodeIccProfileBounded(
      r.slice(compressedStart, compressedLength),
    );
    if (profile == null) return null;
    return _iccDescription(profile);
  } catch (_) {
    return null;
  }
}

// ---------------------------------------------------------------------------
// TIFF / EXIF
// ---------------------------------------------------------------------------

/// Extracts the capture date from a TIFF block starting at [start] within
/// [r]'s byte buffer. Walks IFD0 → ExifIFD (0x8769); prefers 0x9003
/// (DateTimeOriginal), then 0x9004 (CreateDate), then IFD0 0x0132 (DateTime).
/// Returns null on any structural problem.
DateTime? _tiffDate(_Reader r, int start) {
  if (!r.inRange(start, 8)) return null;
  final bool le;
  final b0 = r.u8(start);
  final b1 = r.u8(start + 1);
  if (b0 == 0x49 && b1 == 0x49) {
    le = true; // 'II'
  } else if (b0 == 0x4d && b1 == 0x4d) {
    le = false; // 'MM'
  } else {
    return null;
  }
  if (r.u16(start + 2, le: le) != 42) return null;
  final ifd0Offset = r.u32(start + 4, le: le);
  if (ifd0Offset == 0) return null;

  final ifd0 = _readIfd(r, start, start + ifd0Offset, le);
  if (ifd0 == null) return null;

  // ExifIFD pointer (tag 0x8769, LONG count 1, value is the offset itself).
  final exifPtrEntry = ifd0[0x8769];
  if (exifPtrEntry != null && r.inRange(exifPtrEntry.$3, 4)) {
    final exifPtr = r.u32(exifPtrEntry.$3, le: le);
    final exifIfd = _readIfd(r, start, start + exifPtr, le);
    if (exifIfd != null) {
      final original = _asciiTagValue(r, start, exifIfd[0x9003], le);
      final parsed = _parseExifDate(original);
      if (parsed != null) return parsed;
      final created = _asciiTagValue(r, start, exifIfd[0x9004], le);
      final parsedCreated = _parseExifDate(created);
      if (parsedCreated != null) return parsedCreated;
    }
  }
  // Some writers repeat DateTimeOriginal in IFD0; still a capture date.
  final ifd0Original = _asciiTagValue(r, start, ifd0[0x9003], le);
  final parsedIfd0 = _parseExifDate(ifd0Original);
  if (parsedIfd0 != null) return parsedIfd0;
  final ifd0DateTime = _asciiTagValue(r, start, ifd0[0x0132], le);
  return _parseExifDate(ifd0DateTime);
}

/// Reads one IFD at absolute byte offset [ifdStart] (which is [tiffStart] +
/// the TIFF-relative offset). Returns tag → raw entry record
/// `(type, count, valueFieldOffset)` where valueFieldOffset is the absolute
/// offset of the 4-byte value/offset field. Null when the IFD header or its
/// entries run past the buffer.
Map<int, (int type, int count, int valueFieldOffset)>? _readIfd(
  _Reader r,
  int tiffStart,
  int ifdStart,
  bool le,
) {
  if (!r.inRange(ifdStart, 2)) return null;
  final count = r.u16(ifdStart, le: le);
  final entriesStart = ifdStart + 2;
  // Sanity cap: a corrupt count must not make us walk the whole buffer.
  if (count > 1024) return null;
  if (!r.inRange(entriesStart, count * 12)) return null;
  final tags = <int, (int, int, int)>{};
  for (var i = 0; i < count; i++) {
    final e = entriesStart + i * 12;
    final tag = r.u16(e, le: le);
    final type = r.u16(e + 2, le: le);
    final valueCount = r.u32(e + 4, le: le);
    tags[tag] = (type, valueCount, e + 8);
  }
  return tags;
}

/// Resolves an ASCII tag's string (NUL-terminated, trimmed) or null.
/// Values of ≤4 bytes live inline in the value field; longer values are at
/// the TIFF-relative offset stored there.
String? _asciiTagValue(
  _Reader r,
  int tiffStart,
  (int type, int count, int valueFieldOffset)? entry,
  bool le,
) {
  if (entry == null) return null;
  final (type, count, valueFieldOffset) = entry;
  if (type != 2) return null; // ASCII only
  final total = count; // 1 byte per ASCII component
  if (total <= 0) return null;
  final int dataStart;
  if (total <= 4) {
    dataStart = valueFieldOffset;
  } else {
    if (!r.inRange(valueFieldOffset, 4)) return null;
    final rel = r.u32(valueFieldOffset, le: le);
    dataStart = tiffStart + rel;
  }
  if (!r.inRange(dataStart, total)) return null;
  final bytes = r.slice(dataStart, total);
  var end = bytes.length;
  while (end > 0 && (bytes[end - 1] == 0 || bytes[end - 1] == 0x20)) {
    end--;
  }
  if (end == 0) return null;
  // ASCII decode; non-ASCII bytes are tolerated via replacement chars by
  // Latin-1 decoding, but the date parser will reject anything unexpected.
  final buffer = StringBuffer();
  for (var i = 0; i < end; i++) {
    buffer.writeCharCode(bytes[i]);
  }
  final text = buffer.toString().trim();
  return text.isEmpty ? null : text;
}

/// Parses `YYYY:MM:DD HH:MM:SS` into a local [DateTime]; null when invalid
/// or syntactically off-format.
DateTime? _parseExifDate(String? text) {
  if (text == null) return null;
  final t = text.trim();
  // Fixed 19-char format: YYYY:MM:DD HH:MM:SS
  if (t.length != 19) return null;
  if (t[4] != ':' ||
      t[7] != ':' ||
      t[10] != ' ' ||
      t[13] != ':' ||
      t[16] != ':') {
    return null;
  }
  int? n(int from, int len) {
    var v = 0;
    for (var i = from; i < from + len; i++) {
      final c = t.codeUnitAt(i);
      if (c < 0x30 || c > 0x39) return null;
      v = v * 10 + (c - 0x30);
    }
    return v;
  }

  final year = n(0, 4);
  final month = n(5, 2);
  final day = n(8, 2);
  final hour = n(11, 2);
  final minute = n(14, 2);
  final second = n(17, 2);
  if (year == null ||
      month == null ||
      day == null ||
      hour == null ||
      minute == null ||
      second == null) {
    return null;
  }
  if (year <= 0 ||
      month < 1 ||
      month > 12 ||
      day < 1 ||
      day > 31 ||
      hour > 23 ||
      minute > 59 ||
      second > 59) {
    return null;
  }
  final dt = DateTime(year, month, day, hour, minute, second);
  // Reject overflow-normalized values (e.g. Feb 30 → Mar 2).
  if (dt.year != year ||
      dt.month != month ||
      dt.day != day ||
      dt.hour != hour ||
      dt.minute != minute ||
      dt.second != second) {
    return null;
  }
  return dt;
}

// ---------------------------------------------------------------------------
// ICC profile
// ---------------------------------------------------------------------------

/// Extracts the profile description from ICC bytes: `desc` tag of type
/// `desc` (ASCII count + string), falling back to the first `mluc` record.
/// Returns null when the profile is malformed or has no usable description.
String? _iccDescription(Uint8List profile) {
  final r = _Reader(profile);
  // Header: size(0..3) ... signature at 36..39 must be 'acsp'.
  if (!r.inRange(36, 4)) return null;
  if (_asciiAt(r, 36, 4) != 'acsp') return null;
  if (!r.inRange(128, 4)) return null;
  final tagCount = r.u32(128, le: false);
  if (tagCount > 1024) return null;
  if (!r.inRange(132, tagCount * 12)) return null;

  int? descOffset;
  int? descSize;
  for (var i = 0; i < tagCount; i++) {
    final e = 132 + i * 12;
    if (_asciiAt(r, e, 4) == 'desc') {
      descOffset = r.u32(e + 4, le: false);
      descSize = r.u32(e + 8, le: false);
      break;
    }
  }
  if (descOffset == null || descSize == null) return null;
  if (!r.inRange(descOffset, descSize)) return null;

  final typeSig = _asciiAt(r, descOffset, 4);
  final String? result;
  if (typeSig == 'desc') {
    result = _iccDescAscii(r, descOffset, descSize);
  } else if (typeSig == 'mluc') {
    result = _iccMlucFirst(r, descOffset, descSize);
  } else {
    result = null;
  }
  if (result == null) return null;
  final trimmed = result.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// `desc` tag value: signature(4) reserved(4) asciiCount(4) ascii...
/// The count includes a trailing NUL; some writers also append a
/// Unicode code/count/scriptcode block afterwards, which we ignore.
String? _iccDescAscii(_Reader r, int offset, int size) {
  // Need at least sig(4) + reserved(4) + count(4).
  if (size < 12 || !r.inRange(offset, 12)) return null;
  final count = r.u32(offset + 8, le: false);
  if (count == 0) return null;
  final available = size - 12;
  final len = count < available ? count : available;
  if (len <= 0) return null;
  final bytes = r.slice(offset + 12, len);
  var end = bytes.length;
  while (end > 0 && bytes[end - 1] == 0) {
    end--;
  }
  if (end == 0) return null;
  final buf = StringBuffer();
  for (var i = 0; i < end; i++) {
    buf.writeCharCode(bytes[i]);
  }
  return buf.toString();
}

/// `mluc` tag value: signature(4) reserved(4) recordCount(4) recordSize(4)
/// then records of (languageCode(2) countryCode(2) length(4) offset(4)),
/// offsets relative to the tag start; strings are UTF-16BE. Returns the
/// first record's string, UTF-16BE-decoded.
String? _iccMlucFirst(_Reader r, int offset, int size) {
  if (size < 16 || !r.inRange(offset, 16)) return null;
  final recordCount = r.u32(offset + 8, le: false);
  final recordSize = r.u32(offset + 12, le: false);
  if (recordCount < 1 || recordSize < 12) return null;
  // Bound every read to the tag's own span ([offset, offset + size)) rather
  // than the whole buffer: a record or string pointing outside the tag is
  // treated as absent.
  final tagEnd = offset + size;
  final recStart = offset + 16;
  if (recStart > tagEnd - recordSize || !r.inRange(recStart, recordSize)) {
    return null;
  }
  final strLen = r.u32(recStart + 4, le: false);
  final strOffset = r.u32(recStart + 8, le: false);
  if (strLen == 0 || strLen > 65536) return null;
  final abs = offset + strOffset;
  // strLen and strOffset must stay inside the tag span. strOffset == 0 would
  // point back at the 'mluc' signature, so reject it as well.
  if (strOffset < 16 || abs < offset || abs > tagEnd - strLen) return null;
  final buf = StringBuffer();
  for (var i = 0; i + 1 < strLen; i += 2) {
    final unit = (r.u8(abs + i) << 8) | r.u8(abs + i + 1);
    buf.writeCharCode(unit);
  }
  // Odd trailing byte (if any) is ignored.
  return buf.toString();
}

String _asciiAt(_Reader r, int offset, int length) {
  final buf = StringBuffer();
  for (var i = 0; i < length; i++) {
    buf.writeCharCode(r.inRange(offset + i) ? r.u8(offset + i) : 0);
  }
  return buf.toString();
}
