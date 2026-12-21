import 'dart:async';
import 'dart:convert';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/features/browser/data/browser_engine_provider.dart';
import 'package:varian/features/browser/data/browser_ws_client.dart';
import 'browser_live_view_controller.dart';

/// Live interactive real Chromium browser viewport streamed over CDP WebSocket
/// from `tool/chrome_browser_bridge/server.mjs` (or any remote Varian Chrome
/// Engine). Works on BOTH Flutter Web (`varian.pages.dev`) and Desktop with
/// zero iframe restrictions: Google search, Pinterest, Figma, Google login,
/// saved passwords, downloads, and `chrome://settings` all run natively inside
/// real Chrome.
class ChromiumStreamView extends StatefulWidget {
  final String engineHttpUrl;
  final String? engineAuthToken;
  final String url;
  final BrowserLiveController controller;
  final void Function({String? url, String? title})? onMetaChanged;
  final ValueChanged<bool>? onLoadingChanged;
  final VoidCallback? onHistoryChanged;
  final ValueChanged<String>? onError;
  final ValueChanged<String>? onClipboardNotice;

  const ChromiumStreamView({
    super.key,
    required this.engineHttpUrl,
    this.engineAuthToken,
    required this.url,
    required this.controller,
    this.onMetaChanged,
    this.onLoadingChanged,
    this.onHistoryChanged,
    this.onError,
    this.onClipboardNotice,
  });

  @override
  State<ChromiumStreamView> createState() => _ChromiumStreamViewState();
}

class _ChromiumStreamViewState extends State<ChromiumStreamView> {
  BrowserWsClient? _ws;
  StreamSubscription<String>? _msgSub;
  StreamSubscription<void>? _doneSub;
  final ValueNotifier<Uint8List?> _frameNotifier = ValueNotifier<Uint8List?>(
    null,
  );
  bool _connecting = true;
  String? _error;
  Size _viewportSize = const Size(640, 480);
  Timer? _resizeDebounce;
  final FocusNode _focusNode = FocusNode(
    debugLabel: 'varian_chrome_stream_focus',
  );
  Completer<List<String>>? _imagesCompleter;
  Completer<BrowserSnapshotResult?>? _shotCompleter;
  String _lastSentUrl = '';

  @override
  void initState() {
    super.initState();
    _lastSentUrl = widget.url;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_connect());
    });
  }

  @override
  void didUpdateWidget(covariant ChromiumStreamView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.engineHttpUrl != widget.engineHttpUrl) {
      unawaited(_reconnect());
    } else if (oldWidget.url != widget.url && widget.url != _lastSentUrl) {
      _lastSentUrl = widget.url;
      _send({'type': 'navigate', 'url': widget.url});
    }
  }

  Future<void> _reconnect() async {
    await _disconnect();
    await _connect();
  }

  Future<void> _disconnect() async {
    widget.controller.detach();
    await _msgSub?.cancel();
    await _doneSub?.cancel();
    _msgSub = null;
    _doneSub = null;
    await _ws?.close();
    _ws = null;
  }

  Future<void> _connect() async {
    setState(() {
      _connecting = true;
      _error = null;
    });
    widget.onLoadingChanged?.call(true);
    try {
      final wsUrl = buildChromeSessionWsUrl(
        widget.engineHttpUrl,
        url: widget.url,
        authToken: widget.engineAuthToken,
        width: _viewportSize.width.round(),
        height: _viewportSize.height.round(),
      );
      final ws = await connectBrowserWebSocket(wsUrl);
      if (!mounted) {
        await ws.close();
        return;
      }
      _ws = ws;
      _msgSub = ws.messages.listen(_onMessage);
      _doneSub = ws.onDone.listen((_) {
        if (!mounted) return;
        setState(() {
          _connecting = false;
          _error ??= 'Chrome session disconnected.';
        });
      });

      widget.controller.attach(
        back: () async => _send({'type': 'back'}),
        forward: () async => _send({'type': 'forward'}),
        reload: () async => _send({'type': 'reload'}),
        stop: () async => _send({'type': 'stop'}),
        loadUrl: (u) async {
          _lastSentUrl = u;
          _send({'type': 'navigate', 'url': u});
        },
        extractImages: _requestImages,
        captureScreenshot: ({Rect? clip}) async {
          final res = await _requestScreenshot(clip: clip);
          return res?.bytes;
        },
        captureFullPage: _requestFullPageScreenshot,
      );

      if (mounted) setState(() => _connecting = false);
      widget.onLoadingChanged?.call(false);
    } catch (e) {
      if (!mounted) return;
      final msg = 'Could not connect to Chrome Engine: $e';
      setState(() {
        _connecting = false;
        _error = msg;
      });
      widget.onLoadingChanged?.call(false);
      widget.onError?.call(msg);
    }
  }

  void _send(Map<String, dynamic> payload) {
    _ws?.send(jsonEncode(payload));
  }

  void _onMessage(String raw) {
    try {
      final msg = jsonDecode(raw) as Map<String, dynamic>;
      switch (msg['type']) {
        case 'frame':
          final b64 = msg['data'] as String?;
          if (b64 != null && b64.isNotEmpty && mounted) {
            final bytes = base64Decode(b64);
            widget.controller.pushFrame(bytes);
            _frameNotifier.value = bytes;
            if (_connecting || _error != null) {
              setState(() {
                _connecting = false;
                _error = null;
              });
            }
          }
        case 'meta':
          final u = msg['url'] as String?;
          final t = msg['title'] as String?;
          if (u != null && u.isNotEmpty) _lastSentUrl = u;
          widget.controller.canGoBack = msg['canGoBack'] == true;
          widget.controller.canGoForward = msg['canGoForward'] == true;
          widget.onMetaChanged?.call(url: u, title: t);
          widget.onHistoryChanged?.call();
        case 'images':
          final urls = ((msg['urls'] as List?) ?? const [])
              .map((e) => e.toString())
              .toList();
          if (_imagesCompleter != null && !_imagesCompleter!.isCompleted) {
            _imagesCompleter!.complete(urls);
          }
        case 'screenshot':
          final b64 = msg['data'] as String?;
          final bytes = b64 != null ? base64Decode(b64) : null;
          if (_shotCompleter != null && !_shotCompleter!.isCompleted) {
            _shotCompleter!.complete(
              bytes == null
                  ? null
                  : BrowserSnapshotResult(
                      bytes: bytes,
                      width: (msg['width'] as num?)?.toInt() ?? 0,
                      height: (msg['height'] as num?)?.toInt() ?? 0,
                      fullPage: msg['fullPage'] == true,
                    ),
            );
          }
        case 'clipboard':
          final text = (msg['text'] ?? '').toString();
          final isCut = msg['cut'] == true;
          if (text.isNotEmpty) {
            unawaited(Clipboard.setData(ClipboardData(text: text)));
            widget.onClipboardNotice?.call(
              isCut ? 'Cut to PC clipboard.' : 'Copied to PC clipboard.',
            );
          }
        case 'error':
          final err = (msg['message'] ?? 'Chrome error').toString();
          if (mounted) setState(() => _error = err);
          widget.onError?.call(err);
      }
    } catch (_) {}
  }

  Future<List<String>> _requestImages() async {
    _imagesCompleter = Completer<List<String>>();
    _send({'type': 'grabImages'});
    return _imagesCompleter!.future.timeout(
      const Duration(seconds: 6),
      onTimeout: () => const [],
    );
  }

  Future<BrowserSnapshotResult?> _requestScreenshot({Rect? clip}) async {
    _shotCompleter = Completer<BrowserSnapshotResult?>();
    final payload = <String, dynamic>{'type': 'screenshot'};
    if (clip != null) {
      payload['clip'] = {
        'x': clip.left.round(),
        'y': clip.top.round(),
        'width': clip.width.round(),
        'height': clip.height.round(),
      };
    }
    _send(payload);
    return _shotCompleter!.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => null,
    );
  }

  Future<BrowserSnapshotResult?> _requestFullPageScreenshot() async {
    _shotCompleter = Completer<BrowserSnapshotResult?>();
    _send({'type': 'fullScreenshot'});
    return _shotCompleter!.future.timeout(
      const Duration(seconds: 15),
      onTimeout: () => null,
    );
  }

  void _scheduleResize(Size size) {
    final w = size.width.round().clamp(240, 1920);
    final h = size.height.round().clamp(200, 1280);
    if ((w - _viewportSize.width).abs() < 8 &&
        (h - _viewportSize.height).abs() < 8) {
      return;
    }
    _viewportSize = Size(w.toDouble(), h.toDouble());
    _resizeDebounce?.cancel();
    _resizeDebounce = Timer(const Duration(milliseconds: 220), () {
      _send({'type': 'resize', 'width': w, 'height': h});
    });
  }

  void _dispatchMouse(
    String eventType,
    Offset localPos, {
    String button = 'left',
    int buttons = 0,
    int clickCount = 1,
    double deltaX = 0,
    double deltaY = 0,
  }) {
    _send({
      'type': 'mouse',
      'eventType': eventType,
      'x': localPos.dx.round(),
      'y': localPos.dy.round(),
      'button': button,
      'buttons': buttons,
      'clickCount': clickCount,
      if (eventType == 'mouseWheel') 'deltaX': deltaX,
      if (eventType == 'mouseWheel') 'deltaY': deltaY,
    });
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is KeyUpEvent) {
      _send({
        'type': 'key',
        'eventType': 'keyUp',
        'key': event.logicalKey.keyLabel,
        'code': event.physicalKey.debugName ?? '',
      });
      return;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return;

    final logical = event.logicalKey;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final meta = HardwareKeyboard.instance.isMetaPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final modifiers =
        (alt ? 1 : 0) | (ctrl ? 2 : 0) | (meta ? 4 : 0) | (shift ? 8 : 0);

    final specialKey = _specialKeyFor(logical);
    if (specialKey != null) {
      _send({
        'type': 'key',
        'eventType': 'keyDown',
        'key': specialKey.$1,
        'code': specialKey.$1,
        'keyCode': specialKey.$2,
        'modifiers': modifiers,
      });
      return;
    }

    final char = event.character;
    if (char != null && char.isNotEmpty && !ctrl && !meta) {
      _send({'type': 'key', 'eventType': 'insertText', 'text': char});
      return;
    }
    if (ctrl || meta) {
      final label = logical.keyLabel.toLowerCase();
      if (!alt && label == 'c') {
        _send({'type': 'copySelection'});
        return;
      }
      if (!alt && label == 'x') {
        _send({'type': 'copySelection', 'cut': true});
        return;
      }
      if (!alt && label == 'v') {
        unawaited(_pasteFromSystemClipboard());
        return;
      }
      if (!alt && label == 'a') {
        _send({'type': 'selectAll'});
        return;
      }
      if (label.length == 1) {
        _send({
          'type': 'key',
          'eventType': 'keyDown',
          'key': label,
          'keyCode': label.toUpperCase().codeUnitAt(0),
          'modifiers': modifiers,
        });
      }
    }
  }

  Future<void> _pasteFromSystemClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text;
      if (text != null && text.isNotEmpty) {
        _send({'type': 'paste', 'text': text});
      }
    } catch (_) {}
  }

  (String, int)? _specialKeyFor(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      return ('Enter', 13);
    }
    if (key == LogicalKeyboardKey.backspace) return ('Backspace', 8);
    if (key == LogicalKeyboardKey.tab) return ('Tab', 9);
    if (key == LogicalKeyboardKey.escape) return ('Escape', 27);
    if (key == LogicalKeyboardKey.delete) return ('Delete', 46);
    if (key == LogicalKeyboardKey.arrowLeft) return ('ArrowLeft', 37);
    if (key == LogicalKeyboardKey.arrowUp) return ('ArrowUp', 38);
    if (key == LogicalKeyboardKey.arrowRight) return ('ArrowRight', 39);
    if (key == LogicalKeyboardKey.arrowDown) return ('ArrowDown', 40);
    if (key == LogicalKeyboardKey.home) return ('Home', 36);
    if (key == LogicalKeyboardKey.end) return ('End', 35);
    if (key == LogicalKeyboardKey.pageUp) return ('PageUp', 33);
    if (key == LogicalKeyboardKey.pageDown) return ('PageDown', 34);
    return null;
  }

  @override
  void dispose() {
    _resizeDebounce?.cancel();
    _frameNotifier.dispose();
    _focusNode.dispose();
    unawaited(_disconnect());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    if (_error != null && _frameNotifier.value == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.wifiOff, size: 22, color: tokens.textMuted),
              const SizedBox(height: 6),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: tokens.textMuted),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _reconnect,
                child: const Text('Reconnect Chrome'),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 200 && constraints.maxHeight >= 160) {
          _scheduleResize(constraints.biggest);
        }
        return Focus(
          focusNode: _focusNode,
          onKeyEvent: (node, event) {
            _handleKeyEvent(event);
            // Always stop key events from bubbling up to canvas single-key
            // shortcuts (r, t, f, p, Space, Backspace, etc.) while typing
            // inside live Chrome.
            return KeyEventResult.handled;
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (evt) {
              _focusNode.requestFocus();
              final isRight = (evt.buttons & kSecondaryMouseButton) != 0;
              _dispatchMouse(
                'mousePressed',
                evt.localPosition,
                button: isRight ? 'right' : 'left',
                buttons: evt.buttons,
                clickCount: 1,
              );
            },
            onPointerMove: (evt) {
              _dispatchMouse(
                'mouseMoved',
                evt.localPosition,
                buttons: evt.buttons,
              );
            },
            onPointerUp: (evt) {
              _dispatchMouse(
                'mouseReleased',
                evt.localPosition,
                button: 'left',
                buttons: 0,
                clickCount: 1,
              );
            },
            onPointerHover: (evt) {
              _dispatchMouse('mouseMoved', evt.localPosition);
            },
            onPointerSignal: (evt) {
              if (evt is PointerScrollEvent) {
                GestureBinding.instance.pointerSignalResolver.register(
                  evt,
                  (_) {},
                );
                _dispatchMouse(
                  'mouseWheel',
                  evt.localPosition,
                  deltaX: evt.scrollDelta.dx,
                  deltaY: evt.scrollDelta.dy,
                );
              }
            },
            child: RepaintBoundary(
              child: ValueListenableBuilder<Uint8List?>(
                valueListenable: _frameNotifier,
                builder: (context, frameBytes, _) {
                  if (frameBytes != null) {
                    return Image.memory(
                      frameBytes,
                      fit: BoxFit.fill,
                      gaplessPlayback: true,
                      filterQuality: FilterQuality.low,
                    );
                  }
                  return Container(
                    color: Colors.white,
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(strokeWidth: 2),
                        const SizedBox(height: 8),
                        Text(
                          _connecting
                              ? 'Connecting to live Chrome...'
                              : 'Waiting for Chrome frame...',
                          style: TextStyle(
                            fontSize: 11,
                            color: tokens.textMuted,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
