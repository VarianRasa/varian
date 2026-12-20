import 'dart:io';

import 'package:flutter/foundation.dart';

Future<void> report(String message) async {
  debugPrint(message);
  if (Platform.isWindows) {
    await File(
      '${Directory.systemTemp.path}/varian-r1-$pid.log',
    ).writeAsString('$message\n', mode: FileMode.append, flush: true);
  }
}
