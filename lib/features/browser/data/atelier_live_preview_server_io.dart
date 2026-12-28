import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Loopback-only in-process HTTP preview server for Atelier live HTML &
/// multi-page site previews on desktop/mobile IO platforms.
///
/// Security invariants:
/// - Binds exclusively to `InternetAddress.loopbackIPv4` on an ephemeral port.
/// - Requires an unguessable random session token in `/preview/<token>/...`.
/// - Enforces `remoteAddress.isLoopback` on every incoming request.
/// - Sets strict `Content-Security-Policy`, `X-Content-Type-Options: nosniff`,
///   `Referrer-Policy: no-referrer`, and `Cache-Control: no-store` headers.
/// - Serves strictly from the in-memory compiled file map (never reads disk).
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
  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;
  Map<String, Uint8List> _files = const {};
  String? _indexHtml;
  bool _closed = false;

  AtelierLivePreviewServer({String? sessionToken})
    : _sessionToken =
          (sessionToken != null && _tokenPattern.hasMatch(sessionToken.trim()))
          ? sessionToken.trim()
          : _generateToken();

  static String _generateToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(24, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Encodes raw HTML into a UTF-8 `data:` URI for fallback/non-loopback use.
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
    if (lower.endsWith('.ico')) return 'image/x-icon';
    if (lower.endsWith('.woff2')) return 'font/woff2';
    if (lower.endsWith('.woff')) return 'font/woff';
    return 'application/octet-stream';
  }

  bool get isRunning => _server != null && !_closed;

  bool get isLoopbackServer => true;

  bool get isClosed => _closed;

  String get sessionToken => _sessionToken;

  int get fileCount => _files.length;

  Uri? get baseUri {
    final server = _server;
    if (server == null || _closed) return null;
    return Uri(
      scheme: 'http',
      host: InternetAddress.loopbackIPv4.address,
      port: server.port,
      path: '/preview/$_sessionToken/',
    );
  }

  Uri? get indexUri {
    final base = baseUri;
    if (base == null) return null;
    return base.resolve('index.html');
  }

  String? get dataUri =>
      _indexHtml == null ? null : encodeHtmlDataUri(_indexHtml!);

  String? get srcdocHtml => _indexHtml;

  Uri? uriForPath(String relativePath) {
    final base = baseUri;
    if (base == null) return null;
    final cleaned = _sanitizeRelativePath(relativePath);
    if (cleaned == null) return null;
    return base.resolve(cleaned.isEmpty ? 'index.html' : cleaned);
  }

  /// Starts the loopback server (if not already running) and populates the
  /// served site files from [files] and/or [html]. Returns [indexUri].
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

    if (_server == null) {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _server = server;
      _subscription = server.listen(
        _handleRequest,
        onError: (_) {},
        cancelOnError: false,
      );
    }
    return indexUri!;
  }

  /// Updates the root `index.html` document and optional additional site files.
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

  /// Replaces the full in-memory multi-page site bundle.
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
    final sub = _subscription;
    _subscription = null;
    await sub?.cancel();
    final server = _server;
    _server = null;
    await server?.close(force: true);
    _files = const {};
    _indexHtml = null;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    _applySecurityHeaders(response);

    // 1. Strict loopback-only check.
    final remote = request.connectionInfo?.remoteAddress;
    if (remote == null || !remote.isLoopback) {
      response.statusCode = HttpStatus.forbidden;
      response.headers.set(
        HttpHeaders.contentTypeHeader,
        'text/plain; charset=utf-8',
      );
      response.write('Forbidden');
      await response.close();
      return;
    }

    // 2. Allow only read-only GET / HEAD requests.
    if (request.method != 'GET' && request.method != 'HEAD') {
      response.statusCode = HttpStatus.methodNotAllowed;
      response.headers.set(HttpHeaders.allowHeader, 'GET, HEAD');
      response.headers.set(
        HttpHeaders.contentTypeHeader,
        'text/plain; charset=utf-8',
      );
      response.write('Method Not Allowed');
      await response.close();
      return;
    }

    // 3. Reject path traversal or malformed encoded separators in raw path.
    final rawUri = request.uri.toString();
    final lowerRaw = rawUri.toLowerCase();
    if (lowerRaw.contains('..') ||
        lowerRaw.contains('\\') ||
        lowerRaw.contains('%2e') ||
        lowerRaw.contains('%5c') ||
        lowerRaw.contains('%00') ||
        rawUri.contains('\x00')) {
      await _writeNotFound(response, includeCustom404: false);
      return;
    }

    // 4. Require exact `/preview/<sessionToken>/...` prefix.
    final prefix = '/preview/$_sessionToken/';
    final reqPath = request.uri.path;
    if (!reqPath.startsWith(prefix)) {
      await _writeNotFound(response, includeCustom404: false);
      return;
    }

    final rawRelative = reqPath.substring(prefix.length);
    final resolvedKey = _resolveAssetKey(rawRelative);
    if (resolvedKey == null) {
      await _writeNotFound(
        response,
        includeCustom404: request.method != 'HEAD',
      );
      return;
    }

    final bytes = _files[resolvedKey]!;
    response.statusCode = HttpStatus.ok;
    response.headers.set(
      HttpHeaders.contentTypeHeader,
      contentTypeForPath(resolvedKey),
    );
    response.headers.contentLength = bytes.length;
    if (request.method != 'HEAD') {
      response.add(bytes);
    }
    await response.close();
  }

  String? _resolveAssetKey(String rawRelative) {
    final cleaned = _sanitizeRelativePath(rawRelative);
    if (cleaned == null) return null;
    if (cleaned.isEmpty) {
      return _files.containsKey('index.html') ? 'index.html' : null;
    }
    if (_files.containsKey(cleaned)) {
      return cleaned;
    }
    final withoutTrailing = cleaned.endsWith('/')
        ? cleaned.substring(0, cleaned.length - 1)
        : cleaned;
    final dirIndex = withoutTrailing.isEmpty
        ? 'index.html'
        : '$withoutTrailing/index.html';
    if (_files.containsKey(dirIndex)) {
      return dirIndex;
    }
    return null;
  }

  Future<void> _writeNotFound(
    HttpResponse response, {
    required bool includeCustom404,
  }) async {
    response.statusCode = HttpStatus.notFound;
    final custom404 = includeCustom404 ? _files['404.html'] : null;
    if (custom404 != null) {
      response.headers.set(
        HttpHeaders.contentTypeHeader,
        'text/html; charset=utf-8',
      );
      response.headers.contentLength = custom404.length;
      response.add(custom404);
    } else {
      response.headers.set(
        HttpHeaders.contentTypeHeader,
        'text/plain; charset=utf-8',
      );
      response.write('Not Found');
    }
    await response.close();
  }

  void _applySecurityHeaders(HttpResponse response) {
    response.headers.set('Content-Security-Policy', defaultCspHeader);
    response.headers.set('X-Content-Type-Options', 'nosniff');
    response.headers.set('Referrer-Policy', 'no-referrer');
    response.headers.set('Cache-Control', 'no-store');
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
