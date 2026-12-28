import 'presentation_fullscreen_stub.dart'
    if (dart.library.js_interop) 'presentation_fullscreen_web.dart'
    if (dart.library.io) 'presentation_fullscreen_io.dart'
    as impl;

/// Whether browser-level fullscreen toggling is supported on this platform.
bool get isBrowserFullscreenSupported => impl.isBrowserFullscreenSupported;

/// Whether the document is currently in browser-level fullscreen mode.
bool get isBrowserFullscreenActive => impl.isBrowserFullscreenActive;

/// Toggles browser-level fullscreen mode and returns the resulting active state.
Future<bool> toggleBrowserFullscreen() => impl.toggleBrowserFullscreen();

/// Exits browser-level fullscreen mode if currently active.
Future<void> exitBrowserFullscreen() => impl.exitBrowserFullscreen();
