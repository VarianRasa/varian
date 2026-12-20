import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:varian/main.dart' as app;

import '../media_decoder_runtime_probe.dart' as media;
import 'r0_canvas.dart' as canvas;
import 'r1_store.dart' as store;

Future<void> main() async {
  if (!Platform.isAndroid ||
      kReleaseMode ||
      const String.fromEnvironment('SUPABASE_URL') !=
          'http://127.0.0.1:54331' ||
      const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY').isEmpty) {
    throw StateError('Requires Android debug/profile with local Supabase');
  }
  debugPrint('R1_ANDROID mode=${kProfileMode ? "profile" : "debug"}');
  switch (PlatformDispatcher.instance.defaultRouteName) {
    case '/store':
      await store.main();
    case '/frames':
      canvas.main();
    case '/media':
      await media.main();
    default:
      await app.main();
  }
}
