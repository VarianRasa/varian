// Run only from an isolated Windows QA build.
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../media_decoder_runtime_probe.dart' as media;
import 'r0_canvas.dart' as canvas;
import 'r1_store.dart' as store;

Future<void> main(List<String> args) async {
  if (!Platform.isWindows || !args.contains('--varian-offline-probe')) {
    throw StateError('Expected Windows with --varian-offline-probe');
  }
  if (args.contains('--frames')) {
    final log = File('${Directory.systemTemp.path}/varian-r1-$pid.log');
    final previous = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null && message.startsWith('R0_CANVAS ')) {
        log.writeAsStringSync('$message\n', mode: FileMode.append);
      }
      previous(message, wrapWidth: wrapWidth);
    };
    canvas.main();
  } else if (args.contains('--media')) {
    await media.main();
  } else {
    await store.main();
  }
}
