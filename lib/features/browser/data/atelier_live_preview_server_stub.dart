import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Web/non-IO implementation of [AtelierLivePreviewServer].
///
/// Produces safe UTF-8 `data:text/html;charset=utf-8,...` URIs and `srcdoc`
/// HTML payloads without requiring `dart:io` sockets.
class AtelierLivePreviewServer {
  static const String defaultCspHeader =
      "default-src 'self' data: blob:; "
      "script-src 'self' 'unsafe-inline'; "
      "style-src 'self' 'unsafe-inline' https:; "
      "img-src 'self' data: blob: https:; "
      "font-src 'self' data: https:; "
      "connect-src 'self' https:; "
      "form-action 'self' https:; "
      "frame-ancestors 'self'; "
      "base-uri 'self'";

  static final RegExp _tokenPattern = RegExp(r'^[A-Za-z0-9_-]{8,128}$');

  final String _sessionToken;
  Map<String, Uint8List> _files = const {};
  String? _indexHtml;
  bool _running = false;
  bool _closed = false;

  AtelierLivePreviewServer({String? sessionToken})
    : _sessionToken =
          (sessionToken != null && _tokenPattern.hasMatch(sessionToken.trim()))
          ? sessionToken.trim()
          : _generateToken();

  static String _generateToken() {
    Random rng;
    try {
      rng = Random.secure();
    } catch (_) {
      rng = Random();
    }
    final bytes = List<int>.generate(24, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Encodes raw HTML into a UTF-8 `data:` URI cleanly without throwing.
  static String encodeHtmlDataUri(String html) =>
      'data:text/html;charset=utf-8,${Uri.encodeComponent(html)}';

  static String contentTypeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.html') || lower.endsWith('.htm')) {
      return 'text/html; charset=utf-8';
    }
    if (lower.endsWith('.css')) return 'text/css; charset=utf-8';
    if (lower.endsWith('.js') || lower.endsWith('.mjs')) {
      return 'application/javascript; charset=utf-8';
    }
    if (lower.endsWith('.json')) return 'application/json; charset=utf-8';
    if (lower.endsWith('.xml')) return 'application/xml; charset=utf-8';
    if (lower.endsWith('.txt')) return 'text/plain; charset=utf-8';
    if (lower.endsWith('.svg')) return 'image/svg+xml';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'application/octet-stream';
  }

  bool get isRunning => _running && !_closed;

  bool get isLoopbackServer => false;

  bool get isClosed => _closed;

  String get sessionToken => _sessionToken;

  int get fileCount => _files.length;

  String? get dataUri =>
      _indexHtml == null ? null : encodeHtmlDataUri(_indexHtml!);

  String? get srcdocHtml => _indexHtml;

  Uri? get baseUri {
    final uri = dataUri;
    if (!isRunning || uri == null) return null;
    return Uri.tryParse(uri);
  }

  Uri? get indexUri => baseUri;

  Uri? uriForPath(String relativePath) {
    if (!isRunning) return null;
    final cleaned = _sanitizeRelativePath(relativePath);
    if (cleaned == null) return null;
    final targetKey = cleaned.isEmpty
        ? 'index.html'
        : (_files.containsKey(cleaned)
              ? cleaned
              : (_files.containsKey('$cleaned/index.html')
                    ? '$cleaned/index.html'
                    : null));
    if (targetKey == null) return null;
    final bytes = _files[targetKey];
    if (bytes == null) return null;
    final mime = contentTypeForPath(targetKey);
    if (mime.startsWith('text/html')) {
      final decoded = utf8.decode(bytes, allowMalformed: true);
      return Uri.tryParse(encodeHtmlDataUri(decoded));
    }
    return Uri.tryParse('data:$mime;base64,${base64Encode(bytes)}');
  }

  Future<Uri> start({Map<String, Uint8List>? files, String? html}) async {
    if (_closed) {
      throw StateError('AtelierLivePreviewServer has already been closed.');
    }
    if (files != null && files.isNotEmpty) {
      updateFiles(files);
      if (html != null) {
        updateHtml(html, additionalFiles: _files);
      }
    } else if (html != null) {
      updateHtml(html);
    } else if (_files.isEmpty) {
      updateHtml('<!DOCTYPE html><html><body></body></html>');
    }
    _running = true;
    return indexUri ?? Uri.parse(encodeHtmlDataUri(_indexHtml ?? ''));
  }

  void updateHtml(String html, {Map<String, Uint8List>? additionalFiles}) {
    final next = <String, Uint8List>{};
    if (additionalFiles != null) {
      for (final entry in additionalFiles.entries) {
        final key = _sanitizeRelativePath(entry.key);
        if (key != null && key.isNotEmpty) {
          next[key] = entry.value;
        }
      }
    }
    next['index.html'] = Uint8List.fromList(utf8.encode(html));
    _files = Map<String, Uint8List>.unmodifiable(next);
    _indexHtml = html;
  }

  void updateFiles(Map<String, Uint8List> files) {
    final next = <String, Uint8List>{};
    for (final entry in files.entries) {
      final key = _sanitizeRelativePath(entry.key);
      if (key != null && key.isNotEmpty) {
        next[key] = entry.value;
      }
    }
    _files = Map<String, Uint8List>.unmodifiable(next);
    final idxBytes = _files['index.html'];
    _indexHtml = idxBytes != null
        ? utf8.decode(idxBytes, allowMalformed: true)
        : null;
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _running = false;
    _files = const {};
    _indexHtml = null;
  }

  static String? _sanitizeRelativePath(String raw) {
    var path = raw.replaceAll('\\', '/').trim();
    if (path.contains('\x00') || path.contains('..')) return null;
    while (path.startsWith('/')) {
      path = path.substring(1);
    }
    if (path.isEmpty) return '';
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    for (final seg in segments) {
      if (seg == '.' || seg == '..') return null;
    }
    return segments.join('/');
  }
}
