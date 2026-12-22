import 'dart:async';

import 'flutter_test_config_io.dart'
    if (dart.library.html) 'flutter_test_config_web.dart'
    as platform;

/// Applies VM-only golden-file behavior without importing `dart:io` in the
/// browser test entrypoint.
Future<void> testExecutable(FutureOr<void> Function() testMain) {
  return platform.configureTest(testMain);
}
