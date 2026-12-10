import 'dart:io';

import 'package:varian/features/project_files/data/journal_secret_store_io.dart';
import 'package:varian/features/project_files/data/journal_secret_wiring_io.dart';
import 'package:varian/features/project_files/data/project_file_store.dart';
import 'package:varian/features/project_files/data/project_file_store_io.dart';
import 'varian_cli_runner.dart';

/// `varian_cli` entrypoint (spec §7 task 6, keputusan #5/#6/#7:
/// logika Dart lintas desktop, packaging Windows dulu). Dry-run is the
/// default; writes require `--apply --yes` (non-interactive agents must
/// pass both in one invocation).
///
/// Journal authentication (phase-3 wiring gate): the persistent
/// HMAC secret is loaded from `JournalSecretStore` (per-user support
/// directory, OUTSIDE the repo checkout — see that file's threat
/// model) and wired into BOTH the disk store and the runner/service,
/// so undo verifies journal tags by default and a self-consistent
/// attacker journal planted in a foreign checkout cannot restore
/// attacker content. When the secret cannot be established the CLI
/// refuses every write (`apply`/`undo`) with the named
/// `journalSecretUnavailable` exit-1; read-only commands
/// (`validate`/`show`/`diff`) still run against a secret-less store.
///
/// Item 36: the frozen exit-code contract holds at the process
/// boundary too — expected store/filesystem/format failures map to
/// exit 1 with a sanitized named message (no stack, no raw path)
/// instead of an unhandled exception.
Future<void> main(List<String> args) async {
  final root = Directory.current.path;
  String? journalSecret;
  try {
    journalSecret = await loadProductionJournalSecret();
  } on JournalSecretFailure {
    journalSecret = null;
  } on FileSystemException {
    journalSecret = null;
  } on Object {
    // Any other load failure (platform channel error, unwritable
    // support dir) is the same named refusal for writes below.
    journalSecret = null;
  }
  final runner = VarianCliRunner(
    store: IoProjectFileStore(root, journalSecret: journalSecret),
    journalSecret: journalSecret,
    requireJournalSecret: true,
  );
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
  } on UnsupportedError {
    stdout.writeln('error: unsupported value');
    exit(1);
  } on ArgumentError {
    stdout.writeln('error: invalid argument');
    exit(1);
  } on TypeError {
    stdout.writeln('error: invalid value type');
    exit(1);
  } on Object {
    // Wave-final A6/A20/B9: JsonUnsupportedObjectError and any other
    // Error escaping the service is a named exit-1 at the process
    // boundary too — the frozen exit table holds end to end.
    stdout.writeln('error: unsupported value');
    exit(1);
  }
  stdout.writeln(result.output);
  exit(result.code);
}
