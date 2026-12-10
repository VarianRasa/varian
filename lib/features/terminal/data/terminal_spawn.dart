import 'dart:io';

import 'package:meta/meta.dart' show internal;

import '../domain/terminal_session.dart';

/// The ONLY sanctioned way for a terminal implementation to turn a
/// [SanitizedEnvironment] into a child process environment (Fase 5
/// security item 17).
///
/// `Process.start` defaults to `includeParentEnvironment: true`, which
/// inherits every host secret the allowlist just dropped. This helper
/// hardcodes `includeParentEnvironment: false` in its single production
/// code path: callers supply the sanitized environment (and nothing
/// else), and there is NO production parameter — no starter callback,
/// no flag — to turn inheritance back on. A future real PTY
/// implementation MUST spawn through this helper (or an equivalent
/// whose production path likewise hardcodes the flag false).
///
/// What this construction guarantees, and what it does not: within this
/// helper the flag is hardcoded false, and production callers cannot
/// override it. It does NOT make inheritance impossible for code that
/// bypasses the helper entirely (any code can call `Process.start`
/// itself) — that residual is enforced by review and by the
/// `@internal` test hook below staying test-only.
Future<T> startTerminalProcess<T>({
  required String executable,
  List<String> arguments = const [],
  required SanitizedEnvironment environment,
  String? workingDirectory,
}) {
  final starter = terminalProcessStarterForTest;
  if (starter != null) {
    return starter(
          executable,
          arguments,
          environment.asMap(),
          false,
          workingDirectory,
        )
        as Future<T>;
  }
  return _defaultStarter<T>(
    executable,
    arguments,
    environment.asMap(),
    workingDirectory,
  );
}

Future<T> _defaultStarter<T>(
  String executable,
  List<String> arguments,
  Map<String, String> environment,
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

/// TEST-ONLY seam: lets contract tests assert that
/// [startTerminalProcess] passes `includeParentEnvironment: false`
/// without launching a real child process.
///
/// This is deliberately NOT a parameter of the production API and NOT a
/// public typedef production callers can supply: it is a top-level hook
/// annotated `@internal`, settable only via
/// [withTerminalProcessStarterForTest], which scopes and restores it.
/// Production code must never set this — doing so in production code is
/// a review failure, and the analyzer flags cross-package use.
typedef TerminalProcessStarterForTest<T> =
    Future<T> Function(
      String executable,
      List<String> arguments,
      Map<String, String> environment,
      bool includeParentEnvironment,
      String? workingDirectory,
    );

@internal
TerminalProcessStarterForTest<dynamic>? terminalProcessStarterForTest;

/// Runs [body] with [starter] installed as the test hook, restoring the
/// previous hook afterwards (even on throw). Nested scopes restore in
/// LIFO order. TEST-ONLY: the hook variable itself carries `@internal`;
/// production code must never call this.
Future<R> withTerminalProcessStarterForTest<R>(
  TerminalProcessStarterForTest<dynamic> starter,
  Future<R> Function() body,
) async {
  final previous = terminalProcessStarterForTest;
  terminalProcessStarterForTest = starter;
  try {
    return await body();
  } finally {
    terminalProcessStarterForTest = previous;
  }
}
