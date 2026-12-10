import 'dart:io';

import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/data/project_file_store_io.dart';
import 'varian_cli_runner.dart';

/// `varian_cli` entrypoint (spec §7 task 6, keputusan #5/#6/#7:
/// logika Dart lintas desktop, packaging Windows dulu). Dry-run is the
/// default; writes require `--apply --yes` (non-interactive agents must
/// pass both in one invocation).
///
/// Item 36: the frozen exit-code contract holds at the process
/// boundary too — expected store/filesystem/format failures map to
/// exit 1 with a sanitized named message (no stack, no raw path)
/// instead of an unhandled exception.
Future<void> main(List<String> args) async {
  final root = Directory.current.path;
  final runner = VarianCliRunner(store: IoProjectFileStore(root));
  final VarianCliExit result;
  try {
    result = await runner.run(args);
  } on ProjectFileStoreFailure catch (failure) {
    stdout.writeln('error: ${failure.kind.name}');
    exit(1);
  } on FileSystemException {
    stdout.writeln('error: filesystem failure');
    exit(1);
  } on FormatException {
    stdout.writeln('error: malformed input');
    exit(1);
  }
  stdout.writeln(result.output);
  exit(result.code);
}
