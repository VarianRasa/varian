import 'package:web/web.dart' as web;

/// Reads `navigator.connection.saveData`. Engines without the Network
/// Information API (Safari/Firefox) throw on access and report false;
/// the landing autoplay gates still bound consumption there.
bool landingSaveDataEnabledPlatform() {
  try {
    return web.window.navigator.connection.saveData;
  } catch (_) {
    return false;
  }
}
