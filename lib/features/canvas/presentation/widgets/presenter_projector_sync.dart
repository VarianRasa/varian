import 'package:flutter/foundation.dart';

import 'presenter_projector_sync_stub.dart'
    if (dart.library.js_interop) 'presenter_projector_sync_web.dart'
    as impl;

/// Whether launching a synchronized second Audience Projector window is
/// supported on the current platform.
bool get isProjectorWindowSupported => impl.isProjectorWindowSupported;

/// Platform channel syncing live slide images, laser/ink overlays, spotlight,
/// and blackout state between the Presenter window and an Audience Projector window.
abstract class PresenterProjectorBridge {
  bool get isWindowOpen;

  void openProjectorWindow({required VoidCallback onAudienceReady});

  void sendSlideFrame({
    required Uint8List pngBytes,
    required double width,
    required double height,
    required bool blackout,
    required String title,
  });

  void sendOverlayState(Map<String, dynamic> overlayPayload);

  void closeProjectorWindow();

  void dispose();
}

PresenterProjectorBridge createPresenterProjectorBridge(String sessionId) =>
    impl.createPresenterProjectorBridge(sessionId);
