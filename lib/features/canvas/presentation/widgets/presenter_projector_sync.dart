import 'package:flutter/foundation.dart';

import 'presenter_projector_sync_stub.dart'
    if (dart.library.js_interop) 'presenter_projector_sync_web.dart'
    if (dart.library.io) 'presenter_projector_sync_io.dart'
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

/// Optional loopback HTTP/SSE projector capability exposed on Desktop IO builds.
abstract class LoopbackPresenterProjectorBridge
    implements PresenterProjectorBridge {
  /// Loopback URL (`http://127.0.0.1:<port>/projector/<sessionId>`) while the
  /// local projector server is bound, or `null` when closed.
  String? get projectorUrl;

  /// Resolves with [projectorUrl] once the loopback server has bound.
  Future<String?> get ready;
}

extension PresenterProjectorBridgeExtensions on PresenterProjectorBridge {
  /// Returns the loopback projector URL when running on Desktop IO, or `null`.
  String? get projectorUrl {
    final self = this;
    return self is LoopbackPresenterProjectorBridge ? self.projectorUrl : null;
  }

  /// Waits for a loopback Desktop projector server to finish binding.
  Future<String?> waitUntilProjectorReady() async {
    final self = this;
    if (self is LoopbackPresenterProjectorBridge) {
      return self.ready;
    }
    return null;
  }
}

PresenterProjectorBridge createPresenterProjectorBridge(String sessionId) =>
    impl.createPresenterProjectorBridge(sessionId);
