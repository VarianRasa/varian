import 'package:flutter/material.dart';
import 'package:varian/features/media/inline_embed_frame.dart';
import 'browser_live_view_controller.dart';

/// Web browser surface using the sandboxed `InlineEmbedFrame` for embeddable
/// sites. Non-embeddable hosts (Google, Pinterest, Figma) are handled by
/// [BrowserPanel]'s integrated search/discovery mode and Chrome popout.
class BrowserLiveView extends StatelessWidget {
  final String url;
  final BrowserLiveController controller;
  final void Function({String? url, String? title})? onMetaChanged;
  final ValueChanged<bool>? onLoadingChanged;
  final VoidCallback? onHistoryChanged;

  const BrowserLiveView({
    super.key,
    required this.url,
    required this.controller,
    this.onMetaChanged,
    this.onLoadingChanged,
    this.onHistoryChanged,
  });

  static bool get isNativeChromium => false;

  @override
  Widget build(BuildContext context) {
    return InlineEmbedFrame(
      url: url,
      onLoaded: () => onLoadingChanged?.call(false),
    );
  }
}
