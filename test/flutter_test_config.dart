import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// Golden-file comparator.
///
/// Baselines are rendered on Windows (the project's development platform).
/// Linux/macOS renderers differ in anti-aliasing and font hinting, producing
/// sub-0.5% pixel drift that is not a visual regression. A 1% tolerance keeps
/// the gate meaningful for real regressions while allowing cross-platform
/// raster differences. On Windows the tolerance is tightened back to the
/// default (0) because baselines are generated there.
class _TolerantGoldenComparator extends LocalFileComparator {
  _TolerantGoldenComparator(super.testFile, this.tolerance);

  final double tolerance;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed) return true;
    return result.diffPercent <= tolerance;
  }
}

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (Platform.isWindows) {
    await testMain();
    return;
  }
  final defaultComparator = goldenFileComparator;
  if (defaultComparator is LocalFileComparator) {
    goldenFileComparator = _TolerantGoldenComparator(
      defaultComparator.basedir,
      0.01,
    );
  }
  await testMain();
}
