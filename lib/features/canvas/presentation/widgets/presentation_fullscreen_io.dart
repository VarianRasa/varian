import 'dart:io';

import 'package:window_manager/window_manager.dart';

bool _fullscreenActive = false;

/// Desktop platforms (`windows`, `macos`, `linux`) support native window
/// fullscreen via [window_manager].
bool get isBrowserFullscreenSupported =>
    Platform.isWindows || Platform.isMacOS || Platform.isLinux;

/// Cached fullscreen state on Desktop, kept in sync by
/// [toggleBrowserFullscreen] and [exitBrowserFullscreen].
bool get isBrowserFullscreenActive => _fullscreenActive;

/// Toggles Desktop native fullscreen mode and returns the resulting state.
///
/// Safely catches platform-channel errors when running headless or in tests.
Future<bool> toggleBrowserFullscreen() async {
  if (!isBrowserFullscreenSupported) return false;
  try {
    final current = await windowManager.isFullScreen();
    final next = !current;
    await windowManager.setFullScreen(next);
    _fullscreenActive = next;
    return next;
  } catch (_) {
    return _fullscreenActive;
  }
}

/// Exits Desktop native fullscreen mode if currently active.
Future<void> exitBrowserFullscreen() async {
  if (!isBrowserFullscreenSupported) {
    _fullscreenActive = false;
    return;
  }
  try {
    final current = await windowManager.isFullScreen();
    if (current) {
      await windowManager.setFullScreen(false);
    }
  } catch (_) {
    // Ignore MissingPluginException in headless / widget-test environments.
  } finally {
    _fullscreenActive = false;
  }
}
