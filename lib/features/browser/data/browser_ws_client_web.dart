import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'browser_ws_client_interface.dart';

Future<BrowserWsClient> connectBrowserWebSocket(String url) {
  final completer = Completer<BrowserWsClient>();
  final ws = web.WebSocket(url);
  final client = _WebBrowserWsClient(ws);

  ws.onOpen.first.then((_) {
    if (!completer.isCompleted) completer.complete(client);
  });
  ws.onError.first.then((_) {
    if (!completer.isCompleted) {
      completer.completeError(Exception('WebSocket connection failed'));
    }
  });
  return completer.future.timeout(const Duration(seconds: 6));
}

class _WebBrowserWsClient implements BrowserWsClient {
  final web.WebSocket _ws;
  final StreamController<String> _msgCtrl = StreamController.broadcast();
  final StreamController<void> _doneCtrl = StreamController.broadcast();
  bool _closed = false;

  _WebBrowserWsClient(this._ws) {
    _ws.onMessage.listen((evt) {
      if (_closed || _msgCtrl.isClosed) return;
      final raw = evt.data;
      if (raw != null && raw.isA<JSString>()) {
        _msgCtrl.add((raw as JSString).toDart);
      }
    });
    _ws.onClose.listen((_) => _handleDone());
    _ws.onError.listen((_) => _handleDone());
  }

  void _handleDone() {
    if (_closed) return;
    _closed = true;
    if (!_doneCtrl.isClosed) {
      _doneCtrl.add(null);
      unawaited(_doneCtrl.close());
    }
    if (!_msgCtrl.isClosed) {
      unawaited(_msgCtrl.close());
    }
  }

  @override
  Stream<String> get messages => _msgCtrl.stream;

  @override
  Stream<void> get onDone => _doneCtrl.stream;

  @override
  void send(String text) {
    if (_closed) return;
    try {
      _ws.send(text.toJS);
    } catch (_) {
      _handleDone();
    }
  }

  @override
  Future<void> close() async {
    _handleDone();
    try {
      _ws.close();
    } catch (_) {}
  }
}
