import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'presenter_projector_sync.dart';

bool get isProjectorWindowSupported =>
    Platform.isWindows || Platform.isMacOS || Platform.isLinux;

PresenterProjectorBridge createPresenterProjectorBridge(String sessionId) =>
    IoPresenterProjectorBridge(sessionId);

/// Desktop loopback HTTP + SSE projector bridge serving a live synchronized
/// Audience Projector view on `http://127.0.0.1:<port>/projector/<sessionId>`.
///
/// Works on Windows/macOS/Linux dual-monitor and external projector setups
/// without requiring Web BroadcastChannel or native multi-window plugins.
class IoPresenterProjectorBridge implements LoopbackPresenterProjectorBridge {
  final String _sessionId;
  final bool _autoLaunchBrowser;
  final Future<void> Function(Uri url)? _browserLauncher;

  HttpServer? _server;
  String? _projectorUrl;
  bool _isOpen = false;
  bool _disposed = false;
  int _seq = 0;

  Map<String, dynamic>? _latestSlide;
  Map<String, dynamic> _latestOverlay = const <String, dynamic>{};
  VoidCallback? _onAudienceReady;
  bool _audienceReadyNotified = false;
  Completer<String?>? _readyCompleter;
  final Set<HttpResponse> _sseClients = <HttpResponse>{};

  IoPresenterProjectorBridge(
    String sessionId, {
    bool? autoLaunchBrowser,
    this._browserLauncher,
  }) : _sessionId = _sanitizeSessionId(sessionId),
       _autoLaunchBrowser =
           autoLaunchBrowser ??
           !Platform.environment.containsKey('FLUTTER_TEST');

  static String _sanitizeSessionId(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '-').trim();
    return cleaned.isEmpty ? 'deck-session' : cleaned;
  }

  @override
  bool get isWindowOpen => _isOpen && !_disposed;

  @override
  String? get projectorUrl => _projectorUrl;

  @override
  Future<String?> get ready =>
      _readyCompleter?.future ?? Future<String?>.value(_projectorUrl);

  @override
  void openProjectorWindow({required VoidCallback onAudienceReady}) {
    if (_disposed) return;
    _onAudienceReady = onAudienceReady;
    _audienceReadyNotified = false;
    if (_isOpen && _server != null) {
      if (_projectorUrl != null && _autoLaunchBrowser) {
        unawaited(_launchProjectorUri(Uri.parse(_projectorUrl!)));
      }
      return;
    }
    _isOpen = true;
    final completer = Completer<String?>();
    _readyCompleter = completer;
    unawaited(_startServer(completer));
  }

  Future<void> _startServer(Completer<String?> completer) async {
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      if (_disposed || !_isOpen) {
        await server.close(force: true);
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      _server = server;
      final url = 'http://127.0.0.1:${server.port}/projector/$_sessionId';
      _projectorUrl = url;
      server.listen(_handleRequest, onError: (_) {}, cancelOnError: false);
      if (!completer.isCompleted) {
        completer.complete(url);
      }
      if (_autoLaunchBrowser) {
        unawaited(_launchProjectorUri(Uri.parse(url)));
      }
    } catch (_) {
      _isOpen = false;
      _projectorUrl = null;
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }
  }

  Future<void> _launchProjectorUri(Uri uri) async {
    try {
      final custom = _browserLauncher;
      if (custom != null) {
        await custom(uri);
        return;
      }
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Headless or restricted desktop environment; caller still has projectorUrl.
    }
  }

  void _notifyAudienceReadyOnce() {
    if (_audienceReadyNotified) return;
    _audienceReadyNotified = true;
    final callback = _onAudienceReady;
    if (callback != null) {
      try {
        callback();
      } catch (_) {}
    }
  }

  Map<String, dynamic> _buildStatePayload({bool closed = false}) => {
    'sessionId': _sessionId,
    'seq': _seq,
    'slide': _latestSlide,
    'overlay': _latestOverlay,
    'closed': closed,
  };

  void _handleRequest(HttpRequest request) {
    final path = request.uri.path;
    final basePath = '/projector/$_sessionId';
    request.response.headers.set('X-Content-Type-Options', 'nosniff');
    request.response.headers.set('Cache-Control', 'no-store');

    if (request.method != 'GET') {
      request.response.statusCode = HttpStatus.methodNotAllowed;
      unawaited(request.response.close());
      return;
    }

    if (path == basePath || path == '$basePath/') {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentType = ContentType.html;
      request.response.write(_buildProjectorHtml(_sessionId));
      unawaited(request.response.close());
      return;
    }

    if (path == '$basePath/state') {
      _notifyAudienceReadyOnce();
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(_buildStatePayload()));
      unawaited(request.response.close());
      return;
    }

    if (path == '$basePath/events') {
      _notifyAudienceReadyOnce();
      final response = request.response;
      response.statusCode = HttpStatus.ok;
      response.headers.set(
        HttpHeaders.contentTypeHeader,
        'text/event-stream; charset=utf-8',
      );
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      response.headers.set(HttpHeaders.connectionHeader, 'keep-alive');
      response.bufferOutput = false;
      _sseClients.add(response);
      _writeSseEvent(response, 'state', _buildStatePayload());
      response.done.then(
        (_) {
          _sseClients.remove(response);
        },
        onError: (_) {
          _sseClients.remove(response);
        },
      );
      return;
    }

    request.response.statusCode = HttpStatus.notFound;
    request.response.headers.contentType = ContentType.text;
    request.response.write('Not found');
    unawaited(request.response.close());
  }

  void _writeSseEvent(
    HttpResponse response,
    String eventName,
    Map<String, dynamic> data,
  ) {
    try {
      response.write('event: $eventName\n');
      response.write('data: ${jsonEncode(data)}\n\n');
      unawaited(response.flush().catchError((_) {}));
    } catch (_) {
      _sseClients.remove(response);
    }
  }

  void _broadcastSse(String eventName, Map<String, dynamic> data) {
    if (_sseClients.isEmpty) return;
    for (final client in List<HttpResponse>.from(_sseClients)) {
      _writeSseEvent(client, eventName, data);
    }
  }

  @override
  void sendSlideFrame({
    required Uint8List pngBytes,
    required double width,
    required double height,
    required bool blackout,
    required String title,
  }) {
    if (_disposed) return;
    _seq++;
    final dataUrl = pngBytes.isEmpty
        ? ''
        : 'data:image/png;base64,${base64Encode(pngBytes)}';
    _latestSlide = <String, dynamic>{
      'type': 'slide',
      'imageDataUrl': dataUrl,
      'width': width,
      'height': height,
      'blackout': blackout,
      'title': title,
    };
    _broadcastSse('state', _buildStatePayload());
  }

  @override
  void sendOverlayState(Map<String, dynamic> overlayPayload) {
    if (_disposed) return;
    _seq++;
    _latestOverlay = Map<String, dynamic>.from(overlayPayload);
    _broadcastSse('overlay', _latestOverlay);
  }

  /// Asynchronously shuts down the loopback server and all SSE streams.
  Future<void> closeAsync() async {
    _isOpen = false;
    _projectorUrl = null;
    _broadcastSse('close', _buildStatePayload(closed: true));
    final clients = List<HttpResponse>.from(_sseClients);
    _sseClients.clear();
    for (final client in clients) {
      try {
        await client.close();
      } catch (_) {}
    }
    final server = _server;
    _server = null;
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {}
    }
    final completer = _readyCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(null);
    }
  }

  @override
  void closeProjectorWindow() {
    unawaited(closeAsync());
  }

  @override
  void dispose() {
    _disposed = true;
    _onAudienceReady = null;
    unawaited(closeAsync());
  }

  static String _buildProjectorHtml(String sessionId) {
    final escapedId = const HtmlEscape().convert(sessionId);
    final jsSessionId = jsonEncode(sessionId);
    return '''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1" />
<title>Varian Audience Projector — $escapedId</title>
<style>
  html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #05070B; overflow: hidden; font-family: system-ui, -apple-system, sans-serif; color: #E2E8F0; }
  #stage { position: relative; width: 100vw; height: 100vh; display: flex; align-items: center; justify-content: center; }
  #frameWrap { position: relative; display: inline-flex; align-items: center; justify-content: center; max-width: 100vw; max-height: 100vh; }
  #slideImg { display: block; max-width: 100vw; max-height: 100vh; object-fit: contain; user-select: none; }
  #overlayCanvas { position: absolute; inset: 0; width: 100%; height: 100%; pointer-events: none; }
  #status { position: fixed; inset: 0; display: flex; align-items: center; justify-content: center; font-size: 16px; color: #94A3B8; background: #05070B; }
  #blackout { position: fixed; inset: 0; background: #000000; display: none; }
</style>
</head>
<body>
<div id="stage">
  <div id="frameWrap">
    <img id="slideImg" alt="Projected slide" />
    <canvas id="overlayCanvas"></canvas>
  </div>
</div>
<div id="status">Connecting to Varian Presenter ($escapedId)...</div>
<div id="blackout"></div>
<script>
(() => {
  const sessionId = $jsSessionId;
  const basePath = '/projector/' + encodeURIComponent(sessionId);
  const img = document.getElementById('slideImg');
  const canvas = document.getElementById('overlayCanvas');
  const ctx = canvas.getContext('2d');
  const statusEl = document.getElementById('status');
  const blackoutEl = document.getElementById('blackout');
  let latestOverlay = {};
  let lastSeq = -1;

  function renderOverlay(overlay) {
    latestOverlay = overlay || {};
    const rect = img.getBoundingClientRect();
    const w = Math.max(1, Math.round(rect.width));
    const h = Math.max(1, Math.round(rect.height));
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
    }
    ctx.clearRect(0, 0, w, h);

    if (latestOverlay.spotlight) {
      const sx = latestOverlay.spotlight.x * w;
      const sy = latestOverlay.spotlight.y * h;
      const radius = Math.min(w, h) * 0.18;
      ctx.save();
      ctx.fillStyle = 'rgba(0,0,0,0.72)';
      ctx.beginPath();
      ctx.rect(0, 0, w, h);
      ctx.arc(sx, sy, radius, 0, Math.PI * 2, true);
      ctx.fill('evenodd');
      ctx.restore();
    }

    const strokes = Array.isArray(latestOverlay.strokes) ? latestOverlay.strokes : [];
    for (const s of strokes) {
      const pts = Array.isArray(s.points) ? s.points : [];
      if (!pts.length) continue;
      ctx.save();
      ctx.strokeStyle = s.color || '#EF4444';
      ctx.globalAlpha = s.highlighter ? 0.36 : 1.0;
      ctx.lineWidth = (s.width || 4) * (s.highlighter ? 3.2 : 1.0);
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.beginPath();
      ctx.moveTo(pts[0].x * w, pts[0].y * h);
      for (let i = 1; i < pts.length; i++) {
        ctx.lineTo(pts[i].x * w, pts[i].y * h);
      }
      ctx.stroke();
      ctx.restore();
    }

    if (latestOverlay.laser) {
      const lx = latestOverlay.laser.x * w;
      const ly = latestOverlay.laser.y * h;
      const color = latestOverlay.laserColor || '#EF4444';
      ctx.save();
      ctx.fillStyle = color;
      ctx.shadowColor = color;
      ctx.shadowBlur = 16;
      ctx.beginPath();
      ctx.arc(lx, ly, 7, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }
  }

  function applyState(state) {
    if (!state) return;
    if (state.closed) {
      statusEl.textContent = 'Presentation ended.';
      statusEl.style.display = 'flex';
      return;
    }
    if (typeof state.seq === 'number') {
      lastSeq = state.seq;
    }
    const slide = state.slide;
    if (slide) {
      document.title = slide.title ? (slide.title + ' — Varian Projector') : document.title;
      if (slide.blackout) {
        blackoutEl.style.display = 'block';
        statusEl.style.display = 'none';
      } else {
        blackoutEl.style.display = 'none';
        if (slide.imageDataUrl) {
          img.src = slide.imageDataUrl;
          statusEl.style.display = 'none';
        }
      }
    }
    if (state.overlay) {
      renderOverlay(state.overlay);
    }
  }

  img.addEventListener('load', () => renderOverlay(latestOverlay));
  window.addEventListener('resize', () => renderOverlay(latestOverlay));

  async function pollState() {
    try {
      const res = await fetch(basePath + '/state', { cache: 'no-store' });
      if (res.ok) {
        const data = await res.json();
        if (data.seq !== lastSeq) applyState(data);
      }
    } catch (_) {}
  }

  if (typeof EventSource !== 'undefined') {
    const es = new EventSource(basePath + '/events');
    es.addEventListener('state', (e) => applyState(JSON.parse(e.data)));
    es.addEventListener('overlay', (e) => renderOverlay(JSON.parse(e.data)));
    es.addEventListener('close', (e) => applyState(JSON.parse(e.data)));
    es.onerror = () => { pollState(); };
  }
  pollState();
  setInterval(pollState, 1500);
})();
</script>
</body>
</html>''';
  }
}
