import 'dart:io';

import '../domain/terminal_session.dart';

/// The ONLY sanctioned way for a terminal implementation to turn a
/// [SanitizedEnvironment] into a child process environment (Fase 5
/// security item 17).
///
/// `Process.start` defaults to `includeParentEnvironment: true`, which
/// inherits every host secret the allowlist just dropped. This helper
/// hardcodes `includeParentEnvironment: false`: callers supply the
/// sanitized entries (and nothing else), and there is no parameter to
/// turn inheritance back on. A future real PTY implementation MUST spawn
/// through this helper (or an equivalent that keeps the flag hardcoded
/// false) — handing `SanitizedEnvironment.asMap()` to a caller-built
/// `Process.start` is exactly what this helper exists to prevent.
///
/// The [starter] seam exists so contract tests can assert the flag with
/// a fake process starter instead of launching a real child. Production
/// callers omit it and get [Process.start] itself.
typedef TerminalProcessStarter<T> =
    Future<T> Function(
      String executable,
      List<String> arguments,
      Map<String, String> environment,
      bool includeParentEnvironment,
      String? workingDirectory,
    );

Future<T> startTerminalProcess<T>({
  required String executable,
  List<String> arguments = const [],
  required SanitizedEnvironment environment,
  String? workingDirectory,
  TerminalProcessStarter<T>? starter,
}) {
  final start = starter ?? _defaultStarter<T>;
  return start(
    executable,
    arguments,
    environment.asMap(),
    false,
    workingDirectory,
  );
}

Future<T> _defaultStarter<T>(
  String executable,
  List<String> arguments,
  Map<String, String> environment,
  bool includeParentEnvironment,
  String? workingDirectory,
) async {
  final process = await Process.start(
    executable,
    arguments,
    environment: environment,
    includeParentEnvironment: false,
    workingDirectory: workingDirectory,
  );
  return process as T;
}
