import 'dart:io';

import 'package:varian/features/project_files/data/project_file_store_io.dart';
import 'varian_cli_runner.dart';

/// `varian_cli` entrypoint (spec §7 task 6, keputusan #5/#6/#7:
/// logika Dart lintas desktop, packaging Windows dulu). Dry-run is the
/// default; writes require `--apply --yes` (non-interactive agents must
/// pass both in one invocation).
Future<void> main(List<String> args) async {
  final root = Directory.current.path;
  final runner = VarianCliRunner(store: IoProjectFileStore(root));
  final result = await runner.run(args);
  stdout.writeln(result.output);
  exit(result.code);
}
