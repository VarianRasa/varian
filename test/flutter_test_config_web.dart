import 'dart:async';

/// Browser tests use Flutter's in-memory comparator and do not need the
/// VM's repository-relative golden-file resolver.
Future<void> configureTest(FutureOr<void> Function() testMain) async {
  await testMain();
}
