import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Synchronizes live visual styles (`filter`, `objectFit`, `transform`,
/// `borderRadius`) onto matching HTML `<video>` elements rendered by
/// `video_player_web` on Flutter Web.
void syncWebVideoElementStyle({
  required String? sourceUrl,
  required String cssFilter,
  required String objectFit,
  required bool flipHorizontal,
  required bool flipVertical,
  required double borderRadius,
}) {
  final target = sourceUrl?.trim();
  if (target == null || target.isEmpty) return;
  final videos = web.document.querySelectorAll('video');
  final transform = (flipHorizontal || flipVertical)
      ? 'scale(${flipHorizontal ? -1 : 1}, ${flipVertical ? -1 : 1})'
      : 'none';
  final cssFit = switch (objectFit) {
    'contain' => 'contain',
    'fill' => 'fill',
    _ => 'cover',
  };
  final radiusCss = borderRadius > 0
      ? '${borderRadius.toStringAsFixed(1)}px'
      : '0px';

  for (var i = 0; i < videos.length; i++) {
    final node = videos.item(i);
    if (node == null || !node.isA<web.HTMLVideoElement>()) continue;
    final video = node as web.HTMLVideoElement;
    if (video.src == target || video.currentSrc == target) {
      video.style.filter = cssFilter;
      video.style.objectFit = cssFit;
      video.style.transform = transform;
      video.style.borderRadius = radiusCss;
    }
  }
}
