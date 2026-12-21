import 'dart:async';
import 'dart:io';
import 'browser_ws_client_interface.dart';

Future<BrowserWsClient> connectBrowserWebSocket(String url) async {
  final ws = await WebSocket.connect(url).timeout(const Duration(seconds: 6));
  return _IoBrowserWsClient(ws);
}

class _IoBrowserWsClient implements BrowserWsClient {
  final WebSocket _ws;
  final StreamController<String> _msgCtrl = StreamController.broadcast();
  final StreamController<void> _doneCtrl = StreamController.broadcast();
  late final StreamSubscription<dynamic> _sub;
  bool _closed = false;

  _IoBrowserWsClient(this._ws) {
    _sub = _ws.listen(
      (data) {
        if (data is String && !_msgCtrl.isClosed) {
          _msgCtrl.add(data);
        }
      },
      onDone: _handleDone,
      onError: (_) => _handleDone(),
    );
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
      _ws.add(text);
    } catch (_) {
      _handleDone();
    }
  }

  @override
  Future<void> close() async {
    _handleDone();
    await _sub.cancel();
    try {
      await _ws.close();
    } catch (_) {}
  }
}
