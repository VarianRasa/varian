import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'web_clipboard_paste_interface.dart';

WebClipboardPasteListener createWebClipboardPasteListener() =>
    _BrowserWebClipboardPasteListener();

class _BrowserWebClipboardPasteListener implements WebClipboardPasteListener {
  web.EventListener? _listener;

  @override
  void listen({
    required bool Function() shouldIgnore,
    required void Function(String dataUrl, String mimeType) onImagePasted,
    void Function(String text)? onTextPasted,
  }) {
    dispose();
    _listener = (web.Event rawEvent) {
      if (shouldIgnore()) return;
      final active = web.document.activeElement;
      if (active != null) {
        final tag = active.tagName.toUpperCase();
        if (tag == 'INPUT' || tag == 'TEXTAREA') return;
        if (active.isA<web.HTMLElement>() &&
            (active as web.HTMLElement).isContentEditable) {
          return;
        }
      }

      final evt = rawEvent as web.ClipboardEvent;
      final cd = evt.clipboardData;
      if (cd == null) return;

      web.File? imageFile;
      String imageMime = '';
      final items = cd.items;
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        if (item.kind == 'file' && item.type.startsWith('image/')) {
          final file = item.getAsFile();
          if (file != null) {
            imageFile = file;
            imageMime = item.type;
            break;
          }
        }
      }
      if (imageFile == null) {
        final files = cd.files;
        for (var i = 0; i < files.length; i++) {
          final file = files.item(i);
          if (file != null && file.type.startsWith('image/')) {
            imageFile = file;
            imageMime = file.type;
            break;
          }
        }
      }

      if (imageFile != null) {
        evt.preventDefault();
        final reader = web.FileReader();
        reader.onload = (web.Event _) {
          final result = reader.result;
          if (result.isA<JSString>()) {
            final dataUrl = (result as JSString).toDart;
            if (dataUrl.startsWith('data:image/')) {
              onImagePasted(dataUrl, imageMime);
            }
          }
        }.toJS;
        reader.readAsDataURL(imageFile);
        return;
      }

      if (onTextPasted != null) {
        final text = cd.getData('text/plain').trim();
        if (text.isNotEmpty) {
          onTextPasted(text);
        }
      }
    }.toJS;
    web.window.addEventListener('paste', _listener);
  }

  @override
  void dispose() {
    final listener = _listener;
    _listener = null;
    if (listener != null) {
      web.window.removeEventListener('paste', listener);
    }
  }
}
