import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'terminal_session_contract.dart';
import 'terminal_spawn.dart';

export 'terminal_session_stub.dart'
    show UnsupportedTerminalSession, createUnsupportedTerminalSession;

/// Desktop streaming [TerminalSession] backed by [startTerminalProcess].
///
/// Security invariants:
/// - Always spawns via [startTerminalProcess], which hardcodes
///   `includeParentEnvironment: false`.
/// - Always sanitizes child environment variables through
///   [TerminalEnvironmentAllowlist.sanitize], supplying host-only executable
///   search variables (`PATH`, `PATHEXT`, `COMSPEC`, `SHELL`) solely from the
///   trusted host environment and never from [TerminalSpawnRequest.environment].
/// - Streams `stdout` and `stderr` chunks in real time, supports `stdin`
///   writes, resize notifications, idempotent `kill()`/`close()`/`dispose()`,
///   and awaits exit-code completion.
class IoTerminalSession implements TerminalSession {
  final StreamController<String> _outputController =
      StreamController<String>.broadcast();
  final StreamController<TerminalSize> _sizeController =
      StreamController<TerminalSize>.broadcast();

  Process? _process;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;
  Completer<int>? _exitCodeCompleter;
  TerminalSize? _currentSize;
  TerminalEnvironmentReport? _lastEnvironmentReport;
  int? _lastExitCode;
  bool _alive = false;
  bool _disposed = false;

  @override
  Stream<String> get output => _outputController.stream;

  @override
  Stream<TerminalSize> get sizeChanges => _sizeController.stream;

  @override
  bool get isAlive => _alive;

  /// Completes with the process exit code once the spawned process finishes
  /// and its stdout/stderr streams have drained. Null before the first spawn.
  Future<int>? get exitCode => _exitCodeCompleter?.future;

  /// Most recently observed process exit code, or null if still running or
  /// not yet spawned.
  int? get lastExitCode => _lastExitCode;

  /// Most recent environment allowlist sanitization report.
  TerminalEnvironmentReport? get lastEnvironmentReport =>
      _lastEnvironmentReport;

  /// Last recorded terminal grid size.
  TerminalSize? get currentSize => _currentSize;

  @override
  Future<void> spawn(TerminalSpawnRequest request) async {
    final trimmed = request.shell.trim();
    if (trimmed.isEmpty) {
      throw const TerminalException(TerminalFailureKind.spawnFailed);
    }

    String executable;
    List<String> arguments;
    if (File(trimmed).existsSync()) {
      executable = trimmed;
      arguments = const [];
    } else {
      final tokens = _tokenizeCommand(trimmed);
      if (tokens.isEmpty) {
        throw const TerminalException(TerminalFailureKind.spawnFailed);
      }
      executable = tokens.first;
      arguments = tokens.length > 1 ? tokens.sublist(1) : const [];
    }

    await spawnCommand(
      executable: executable,
      arguments: arguments,
      workingDirectory: request.workingDirectory,
      environment: request.environment,
      size: request.size,
    );
  }

  /// Spawns an explicit [executable] with [arguments] using the sanitized
  /// [TerminalEnvironmentAllowlist] and [startTerminalProcess].
  Future<void> spawnCommand({
    required String executable,
    List<String> arguments = const [],
    required String workingDirectory,
    Map<String, String> environment = const {},
    TerminalSize size = const TerminalSize(cols: 80, rows: 24),
    bool includeSafeHostBaseline = true,
  }) async {
    if (_disposed) {
      throw const TerminalException(TerminalFailureKind.ioFailure);
    }
    if (_alive) {
      throw const TerminalException(TerminalFailureKind.alreadyRunning);
    }
    final exeTrimmed = executable.trim();
    if (exeTrimmed.isEmpty) {
      throw const TerminalException(TerminalFailureKind.spawnFailed);
    }

    final report = _buildSanitizedEnvironment(
      environment,
      includeSafeHostBaseline: includeSafeHostBaseline,
    );
    _lastEnvironmentReport = report;

    final resolvedExe = _resolvePlatformExecutable(exeTrimmed);
    Process process;
    try {
      process = await startTerminalProcess<Process>(
        executable: resolvedExe,
        arguments: arguments,
        environment: report.environment,
        workingDirectory: workingDirectory.trim().isEmpty
            ? null
            : workingDirectory,
      );
    } on Object catch (error) {
      throw TerminalException(TerminalFailureKind.spawnFailed, cause: error);
    }

    _process = process;
    _alive = true;
    _lastExitCode = null;
    _currentSize = size;
    if (!_sizeController.isClosed) {
      _sizeController.add(size);
    }

    final exitCompleter = Completer<int>();
    _exitCodeCompleter = exitCompleter;

    final stdoutDone = Completer<void>();
    final stderrDone = Completer<void>();

    _stdoutSub = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(
          (chunk) {
            if (!_outputController.isClosed) {
              _outputController.add(chunk);
            }
          },
          onError: (_) {
            if (!stdoutDone.isCompleted) stdoutDone.complete();
          },
          onDone: () {
            if (!stdoutDone.isCompleted) stdoutDone.complete();
          },
        );

    _stderrSub = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(
          (chunk) {
            if (!_outputController.isClosed) {
              _outputController.add(chunk);
            }
          },
          onError: (_) {
            if (!stderrDone.isCompleted) stderrDone.complete();
          },
          onDone: () {
            if (!stderrDone.isCompleted) stderrDone.complete();
          },
        );

    unawaited(
      process.exitCode.then(
        (code) async {
          await Future.wait([
            stdoutDone.future.timeout(
              const Duration(seconds: 2),
              onTimeout: () {},
            ),
            stderrDone.future.timeout(
              const Duration(seconds: 2),
              onTimeout: () {},
            ),
          ]);
          if (identical(_process, process)) {
            _alive = false;
            _lastExitCode = code;
            _process = null;
          }
          if (!exitCompleter.isCompleted) {
            exitCompleter.complete(code);
          }
        },
        onError: (Object error) {
          if (identical(_process, process)) {
            _alive = false;
            _lastExitCode = -1;
            _process = null;
          }
          if (!exitCompleter.isCompleted) {
            exitCompleter.complete(-1);
          }
        },
      ),
    );
  }

  @override
  Future<void> write(String data) async {
    final process = _process;
    if (!_alive || process == null) {
      throw const TerminalException(TerminalFailureKind.notSpawned);
    }
    try {
      process.stdin.write(data);
      await process.stdin.flush();
    } on Object catch (error) {
      throw TerminalException(TerminalFailureKind.ioFailure, cause: error);
    }
  }

  /// Closes the child process's `stdin` stream (signals EOF) when alive.
  Future<void> closeInput() async {
    final process = _process;
    if (!_alive || process == null) return;
    try {
      await process.stdin.close();
    } on Object {
      // Closing stdin on an already-exiting child is safe to ignore.
    }
  }

  @override
  Future<void> resize(TerminalSize size) async {
    if (!_alive) {
      throw const TerminalException(TerminalFailureKind.notSpawned);
    }
    if (_currentSize != size) {
      _currentSize = size;
      if (!_sizeController.isClosed) {
        _sizeController.add(size);
      }
    }
  }

  @override
  Future<void> kill() async {
    final process = _process;
    _alive = false;
    if (process != null) {
      try {
        process.kill();
      } on Object {
        // Process may already have exited; kill() is idempotent by contract.
      }
    }
  }

  /// Alias for [dispose] matching resource-closing conventions.
  Future<void> close() => dispose();

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await kill();
    try {
      await _stdoutSub?.cancel();
    } on Object {
      // Ignore stream cancellation races during teardown.
    }
    try {
      await _stderrSub?.cancel();
    } on Object {
      // Ignore stream cancellation races during teardown.
    }
    _stdoutSub = null;
    _stderrSub = null;
    _process = null;
    final exitCompleter = _exitCodeCompleter;
    if (exitCompleter != null && !exitCompleter.isCompleted) {
      exitCompleter.complete(_lastExitCode ?? -1);
    }
    if (!_outputController.isClosed) {
      await _outputController.close();
    }
    if (!_sizeController.isClosed) {
      await _sizeController.close();
    }
  }

  static TerminalEnvironmentReport _buildSanitizedEnvironment(
    Map<String, String> requestedEnvironment, {
    required bool includeSafeHostBaseline,
  }) {
    final hostEnv = Platform.environment;
    final trustedHostOnly = <String, String>{};
    for (final entry in hostEnv.entries) {
      final upper = entry.key.trim().toUpperCase();
      if (TerminalEnvironmentAllowlist.hostOnlyNames.contains(upper)) {
        trustedHostOnly[upper] = entry.value;
      }
    }

    final mergedRequest = <String, String>{...requestedEnvironment};
    if (includeSafeHostBaseline) {
      final requestedCanonical = {
        for (final key in requestedEnvironment.keys) key.trim().toUpperCase(),
      };
      for (final entry in hostEnv.entries) {
        final upper = entry.key.trim().toUpperCase();
        if (TerminalEnvironmentAllowlist.allowedNames.contains(upper) &&
            !requestedCanonical.contains(upper)) {
          mergedRequest[upper] = entry.value;
        }
      }
    }

    return TerminalEnvironmentAllowlist.sanitize(
      mergedRequest,
      trustedHostEnvironment: trustedHostOnly,
    );
  }

  static String _resolvePlatformExecutable(String raw) {
    if (!Platform.isWindows) return raw;
    final lower = raw.toLowerCase();
    if (lower.endsWith('.exe') ||
        lower.endsWith('.bat') ||
        lower.endsWith('.cmd')) {
      return raw;
    }
    return switch (lower) {
      'flutter' => 'flutter.bat',
      'dart' => 'dart.bat',
      'npm' => 'npm.cmd',
      'npx' => 'npx.cmd',
      'pnpm' => 'pnpm.cmd',
      'yarn' => 'yarn.cmd',
      _ => raw,
    };
  }

  static List<String> _tokenizeCommand(String input) {
    final out = <String>[];
    final buf = StringBuffer();
    String? quote;
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (quote != null) {
        if (ch == quote) {
          quote = null;
        } else {
          buf.write(ch);
        }
      } else if (ch == '"' || ch == "'") {
        quote = ch;
      } else if (ch.trim().isEmpty) {
        if (buf.isNotEmpty) {
          out.add(buf.toString());
          buf.clear();
        }
      } else {
        buf.write(ch);
      }
    }
    if (buf.isNotEmpty) out.add(buf.toString());
    return out;
  }
}

/// Creates the platform terminal session: [IoTerminalSession] on Desktop/IO
/// platforms, [UnsupportedTerminalSession] on Web.
TerminalSession createTerminalSession() => IoTerminalSession();
