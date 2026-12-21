import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'browser_audio_player_interface.dart';

BrowserAudioPlayer createBrowserAudioPlayer() => _WebBrowserAudioPlayer();

class _WebBrowserAudioPlayer implements BrowserAudioPlayer {
  web.HTMLAudioElement? _audio;
  bool _playing = false;

  @override
  bool get isPlaying => _playing;

  @override
  Future<bool> start(String audioUrl) async {
    stop();
    try {
      final audio = web.HTMLAudioElement()
        ..src = audioUrl
        ..preload = 'none'
        ..autoplay = true;
      _audio = audio;
      await audio.play().toDart;
      _playing = true;
      return true;
    } catch (_) {
      stop();
      return false;
    }
  }

  @override
  void stop() {
    final audio = _audio;
    _audio = null;
    _playing = false;
    if (audio != null) {
      try {
        audio.pause();
        audio.removeAttribute('src');
        audio.load();
      } catch (_) {}
    }
  }

  @override
  void dispose() => stop();
}
