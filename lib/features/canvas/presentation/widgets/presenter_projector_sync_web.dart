import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'presenter_projector_sync.dart';

bool get isProjectorWindowSupported => true;

PresenterProjectorBridge createPresenterProjectorBridge(String sessionId) =>
    _WebPresenterProjectorBridge(sessionId);

class _WebPresenterProjectorBridge implements PresenterProjectorBridge {
  final String _sessionId;
  web.BroadcastChannel? _channel;
  web.Window? _popup;
  void Function()? _onAudienceReady;

  _WebPresenterProjectorBridge(this._sessionId);

  @override
  bool get isWindowOpen {
    final popup = _popup;
    if (popup == null) return false;
    try {
      return !popup.closed;
    } catch (_) {
      return false;
    }
  }

  @override
  void openProjectorWindow({required void Function() onAudienceReady}) {
    _onAudienceReady = onAudienceReady;
    _ensureChannel();
    final encoded = Uri.encodeQueryComponent(_sessionId);
    final url = '/projector.html?session=$encoded';
    _popup = web.window.open(
      url,
      'varian_projector_$_sessionId',
      'popup=yes,width=1280,height=720',
    );
  }

  void _ensureChannel() {
    if (_channel != null) return;
    final channel = web.BroadcastChannel('varian-projector-$_sessionId');
    channel.addEventListener(
      'message',
      ((web.MessageEvent event) {
        final raw = event.data.dartify();
        if (raw is Map && raw['type'] == 'ready') {
          _onAudienceReady?.call();
        }
      }).toJS,
    );
    _channel = channel;
  }

  @override
  void sendSlideFrame({
    required Uint8List pngBytes,
    required double width,
    required double height,
    required bool blackout,
    required String title,
  }) {
    final channel = _channel;
    if (channel == null) return;
    final dataUrl = 'data:image/png;base64,${base64Encode(pngBytes)}';
    channel.postMessage(
      <String, Object?>{
        'type': 'slide',
        'imageDataUrl': dataUrl,
        'width': width,
        'height': height,
        'blackout': blackout,
        'title': title,
      }.jsify(),
    );
  }

  @override
  void sendOverlayState(Map<String, dynamic> overlayPayload) {
    final channel = _channel;
    if (channel == null) return;
    channel.postMessage(
      <String, Object?>{'type': 'overlay', ...overlayPayload}.jsify(),
    );
  }

  @override
  void closeProjectorWindow() {
    try {
      _channel?.postMessage(<String, Object?>{'type': 'close'}.jsify());
    } catch (_) {}
    try {
      if (_popup != null && !_popup!.closed) {
        _popup!.close();
      }
    } catch (_) {}
    _popup = null;
  }

  @override
  void dispose() {
    closeProjectorWindow();
    try {
      _channel?.close();
    } catch (_) {}
    _channel = null;
    _onAudienceReady = null;
  }
}
