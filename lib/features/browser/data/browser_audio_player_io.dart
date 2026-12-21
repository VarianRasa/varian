import 'browser_audio_player_interface.dart';

BrowserAudioPlayer createBrowserAudioPlayer() => _NoopBrowserAudioPlayer();

class _NoopBrowserAudioPlayer implements BrowserAudioPlayer {
  bool _playing = false;

  @override
  bool get isPlaying => _playing;

  @override
  Future<bool> start(String audioUrl) async {
    _playing = true;
    return true;
  }

  @override
  void stop() {
    _playing = false;
  }

  @override
  void dispose() {
    _playing = false;
  }
}
