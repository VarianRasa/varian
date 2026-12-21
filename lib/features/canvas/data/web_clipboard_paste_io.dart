import 'web_clipboard_paste_interface.dart';

WebClipboardPasteListener createWebClipboardPasteListener() =>
    _NoopWebClipboardPasteListener();

class _NoopWebClipboardPasteListener implements WebClipboardPasteListener {
  @override
  void listen({
    required bool Function() shouldIgnore,
    required void Function(String dataUrl, String mimeType) onImagePasted,
    void Function(String text)? onTextPasted,
  }) {}

  @override
  void dispose() {}
}
