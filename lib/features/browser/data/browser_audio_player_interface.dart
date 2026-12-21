/// Plays live audio streamed from the remote Docker Chrome Engine (`/audio`).
/// On Windows/Android native WebView, browser audio already plays natively.
abstract class BrowserAudioPlayer {
  bool get isPlaying;
  Future<bool> start(String audioUrl);
  void stop();
  void dispose();
}
