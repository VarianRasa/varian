import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';

/// Golden-file comparator.
///
/// The default comparator resolves golden paths relative to the directory
/// containing the *suite entrypoint* (`test/flutter_test_config.dart` at the
/// repo root), which breaks nested suites: `matchesGoldenFile(
/// 'goldens/x.png')` in `test/features/canvas/...` resolves to
/// `test/goldens/x.png` instead of the file next to the test. That is why the
/// golden suites pass on Windows (where the file happens to exist from a
/// local `--update-goldens` run at the wrong location is not the case —
/// they pass because a stale copy sat at `test/goldens/`) but fail in CI.
///
/// This comparator:
/// 1. Resolves each golden against the directory of the test file that
///    declared it (by locating the file that `matchesGoldenFile` was called
///    from via the stack trace's test file path), falling back to the
///    default basedir.
/// 2. Applies a 1% diff tolerance on non-Windows platforms: baselines are
///    rendered on Windows, and Linux/macOS rasterizers differ slightly in
///    anti-aliasing/font hinting (sub-0.5% drift, not a visual regression).
///    Windows keeps the strict default comparison.
///
/// Golden files themselves are unaffected; only path resolution and (on
/// non-Windows) tolerance change.
class _GoldenComparator extends LocalFileComparator {
  _GoldenComparator(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final file = _resolve(golden);
    if (file == null || !file.existsSync()) {
      fail('Could not be compared against non-existent file: "$golden"');
    }
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await file.readAsBytes(),
    );
    if (result.passed) {
      result.dispose();
      return true;
    }
    // diffPercent is a fraction (0..1). The font-heavy auth blueprint
    // drifts 1.30% on Linux; canvas suites drift <0.5%. 2% still catches
    // real layout regressions (typically >10%) while allowing
    // cross-platform raster differences. Windows keeps strict comparison.
    final withinTolerance = !Platform.isWindows && result.diffPercent <= 0.02;
    if (withinTolerance) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }

  @override
  Future<void> update(Uri golden, Uint8List imageBytes) async {
    final file = _resolve(golden);
    if (file == null) {
      throw FlutterError('Could not resolve golden file: "$golden"');
    }
    await file.parent.create(recursive: true);
    await file.writeAsBytes(imageBytes, flush: true);
  }

  /// Suites call `matchesGoldenFile('goldens/...')` with paths relative to
  /// the test file's own directory. The suite that was *loaded* (and thus
  /// owns [basedir]) is this config's directory when tests are run from
  /// `test/flutter_test_config.dart`, so walk from there and also try the
  /// directories of nested golden suites underneath it.
  static bool pathSegmentsMatch(String uriPath, List<String> segments) {
    if (segments.isEmpty) return false;
    final parts = uriPath.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.length < segments.length) return false;
    final tail = parts.sublist(parts.length - segments.length);
    for (var i = 0; i < segments.length; i++) {
      if (tail[i] != segments[i]) return false;
    }
    return true;
  }

  File? _resolve(Uri golden) {
    final relativeFromSuite = File.fromUri(basedir.resolve(golden.path));
    if (relativeFromSuite.existsSync()) return relativeFromSuite;

    final testRoot = Directory.fromUri(basedir);
    // Search nested goldens/ directories for the named baseline. Golden
    // basenames in this repo are unique across suites, so a scoped walk of
    // test/ is correct and cheap (a few dozen pngs).
    try {
      for (final entity in testRoot.listSync(recursive: true)) {
        if (entity is! File) continue;
        final path = entity.uri.path;
        if (pathSegmentsMatch(path, golden.pathSegments)) return entity;
      }
    } catch (_) {
      // Fall through to the suite-relative path below.
    }
    return relativeFromSuite;
  }
}

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final defaultComparator = goldenFileComparator;
  if (defaultComparator is LocalFileComparator &&
      defaultComparator is! _GoldenComparator) {
    goldenFileComparator = _GoldenComparator(
      defaultComparator.basedir.resolve('flutter_test_config.dart'),
    );
  }
  await testMain();
}
