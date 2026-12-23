import 'package:flutter/foundation.dart';

import 'presenter_projector_sync.dart';

bool get isProjectorWindowSupported => false;

PresenterProjectorBridge createPresenterProjectorBridge(String sessionId) =>
    _StubPresenterProjectorBridge();

class _StubPresenterProjectorBridge implements PresenterProjectorBridge {
  @override
  bool get isWindowOpen => false;

  @override
  void openProjectorWindow({required VoidCallback onAudienceReady}) {}

  @override
  void sendSlideFrame({
    required Uint8List pngBytes,
    required double width,
    required double height,
    required bool blackout,
    required String title,
  }) {}

  @override
  void sendOverlayState(Map<String, dynamic> overlayPayload) {}

  @override
  void closeProjectorWindow() {}

  @override
  void dispose() {}
}
