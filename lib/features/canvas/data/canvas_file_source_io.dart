import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

Future<Uint8List?> readCanvasFileBytes(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;
  return file.readAsBytes();
}

String? writeCanvasCroppedImage(Uint8List bytes) {
  final file = File(
    p.join(
      Directory.systemTemp.path,
      'cropped_${DateTime.now().millisecondsSinceEpoch}.png',
    ),
  );
  file.writeAsBytesSync(bytes, flush: true);
  return file.path;
}
