import 'dart:js_interop';

import 'package:web/web.dart' as web;

bool get isBrowserFullscreenSupported {
  try {
    return web.document.fullscreenEnabled;
  } catch (_) {
    return false;
  }
}

bool get isBrowserFullscreenActive {
  try {
    return web.document.fullscreenElement != null;
  } catch (_) {
    return false;
  }
}

Future<bool> toggleBrowserFullscreen() async {
  try {
    if (web.document.fullscreenElement != null) {
      await web.document.exitFullscreen().toDart;
      return false;
    }
    final root = web.document.documentElement;
    if (root == null) return false;
    await root.requestFullscreen().toDart;
    return web.document.fullscreenElement != null;
  } catch (_) {
    return isBrowserFullscreenActive;
  }
}

Future<void> exitBrowserFullscreen() async {
  try {
    if (web.document.fullscreenElement != null) {
      await web.document.exitFullscreen().toDart;
    }
  } catch (_) {}
}
