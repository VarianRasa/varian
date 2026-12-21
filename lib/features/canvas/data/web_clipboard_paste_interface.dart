/// Listens for native OS/browser paste events on Flutter Web so images and
/// URLs copied from outside Chrome or Snipping Tool drop directly onto canvas.
abstract class WebClipboardPasteListener {
  void listen({
    required bool Function() shouldIgnore,
    required void Function(String dataUrl, String mimeType) onImagePasted,
    void Function(String text)? onTextPasted,
  });

  void dispose();
}
