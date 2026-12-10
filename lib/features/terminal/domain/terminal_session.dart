/// TerminalSession contract — Stacki Fase 5, Jalur A (kontrak saja).
///
/// This slice ships ONLY the contract plus a named rejecting stub. There
/// is deliberately no PTY implementation here: `dart:io`'s
/// `Process.start` gives pipes, not a pseudo-terminal, and claiming a
/// pipe is an interactive terminal would break REPLs/TUIs while looking
/// finished. The pending platform decision (desktop ConPTY-native via
/// FFI vs remote worker) is recorded in the Fase 5 spec §9.1; this file
/// fixes the surface that decision must satisfy:
///
/// * child environment is an ALLOWLIST — secrets never inherit;
/// * resize is part of the contract from day one;
/// * failures are named values ([TerminalFailureKind]), never raw
///   exceptions leaking platform details.
///
/// The contract is pure Dart (no `dart:io`) so it can be tested with an
/// in-memory fake on every platform.
abstract interface class TerminalSession {
  /// Raw terminal output (screen bytes as text). The stream stays open
  /// for the session lifetime and is closed by [dispose].
  Stream<String> get output;

  /// Emitted whenever the terminal size actually changes.
  Stream<TerminalSize> get sizeChanges;

  bool get isAlive;

  /// Starts the shell. Must sanitize [TerminalSpawnRequest.environment]
  /// through [TerminalEnvironmentAllowlist] before handing it to any
  /// process — implementations do not get to choose.
  Future<void> spawn(TerminalSpawnRequest request);

  /// Sends input exactly as typed (the caller sends `\r` for Enter).
  Future<void> write(String data);

  /// Tells the terminal its new size. Pipe-based implementations record
  /// the size without effect; real PTY implementations apply it.
  Future<void> resize(TerminalSize size);

  /// Terminates the child if running. Always safe to call, idempotent.
  Future<void> kill();

  /// Releases streams/resources. Always safe to call, idempotent.
  Future<void> dispose();
}

/// Everything needed to start one terminal session.
class TerminalSpawnRequest {
  /// Shell executable as the platform resolves it (e.g. `pwsh`,
  /// `/bin/sh`). Presenting a default shell is the platform
  /// implementation's decision, deferred with the PTY decision.
  final String shell;

  final String workingDirectory;

  /// Requested child environment. Implementations MUST pass it through
  /// [TerminalEnvironmentAllowlist.sanitize] first.
  final Map<String, String> environment;

  final TerminalSize size;

  const TerminalSpawnRequest({
    required this.shell,
    required this.workingDirectory,
    this.environment = const {},
    required this.size,
  });
}

/// Terminal grid size in character cells.
class TerminalSize {
  final int cols;
  final int rows;

  const TerminalSize({required this.cols, required this.rows});

  @override
  bool operator ==(Object other) =>
      other is TerminalSize && other.cols == cols && other.rows == rows;

  @override
  int get hashCode => Object.hash(cols, rows);

  @override
  String toString() => '${cols}x$rows';
}

/// Named reasons a [TerminalSession] operation can fail.
enum TerminalFailureKind {
  /// No interactive terminal exists on this platform in this slice.
  unsupportedPlatform,

  /// The operation needs a running session but none was spawned.
  notSpawned,

  /// A session is already running; spawn was requested twice.
  alreadyRunning,

  /// The requested shell could not be started.
  spawnFailed,

  /// The session ended unexpectedly (I/O error, child crash).
  ioFailure;

  String get _message => switch (this) {
    TerminalFailureKind.unsupportedPlatform =>
      'Interactive terminals are not available on this platform yet.',
    TerminalFailureKind.notSpawned => 'No terminal session is running.',
    TerminalFailureKind.alreadyRunning =>
      'A terminal session is already running.',
    TerminalFailureKind.spawnFailed =>
      'The terminal shell could not be started.',
    TerminalFailureKind.ioFailure =>
      'The terminal session failed unexpectedly.',
  };
}

/// Exception carrying a named [TerminalFailureKind]. Platform errors stay
/// in [cause] for logging; UI code branches on [failure].
class TerminalException implements Exception {
  final TerminalFailureKind failure;
  final Object? cause;

  const TerminalException(this.failure, {this.cause});

  String get message => failure._message;

  @override
  String toString() =>
      'TerminalException.${failure.name}: $message'
      '${cause != null ? ' ($cause)' : ''}';
}

/// Result of sanitizing a requested child environment against the
/// allowlist. Rejected names are reported (never values) so callers can
/// explain what was dropped without leaking a secret into logs/UI.
class TerminalEnvironmentReport {
  /// Entries that survived sanitization, keyed by their original name.
  final Map<String, String> allowed;

  /// Names that were dropped because they are not on the allowlist.
  final List<String> rejectedNames;

  const TerminalEnvironmentReport({
    required this.allowed,
    required this.rejectedNames,
  });

  bool get hasRejections => rejectedNames.isNotEmpty;

  /// Log/UI-safe summary: allowed names plus rejected *names* only.
  String toControlPlane() =>
      'TerminalEnvironment(allowed: ${allowed.keys.join(',')}; '
      'rejected: ${rejectedNames.join(',')})';
}

/// Allowlist for terminal child-process environments.
///
/// A terminal child must never inherit the host process's secrets:
/// anything not named here — tokens, API keys, credential helpers,
/// loader-injection variables (`LD_*`, `DYLD_*`), interpreter hooks
/// (`NODE_OPTIONS`, `PYTHONPATH`, `BASH_ENV`) — is dropped. This mirrors
/// the posture of `hasUnsafeTerminalEnvironment` in
/// `ai_agent_runtime_contract.dart`, inverted: here the default is
/// deny-by-absence unless the variable is an explicit baseline need.
abstract final class TerminalEnvironmentAllowlist {
  /// Windows + POSIX baseline variables a shell legitimately needs.
  /// Matching is case-insensitive because Windows environment names are.
  static const Set<String> allowedNames = {
    'PATH',
    'PATHEXT',
    'SYSTEMROOT',
    'WINDIR',
    'COMSPEC',
    'TEMP',
    'TMP',
    'TMPDIR',
    'USERPROFILE',
    'HOME',
    'HOMEDRIVE',
    'HOMEPATH',
    'APPDATA',
    'LOCALAPPDATA',
    'PROGRAMFILES',
    'PROGRAMFILES(X86)',
    'PROGRAMDATA',
    'LANG',
    'LC_ALL',
    'LC_CTYPE',
    'TERM',
    'COLORTERM',
    'TZ',
    'SHELL',
    'USERNAME',
    'USER',
    'LOGNAME',
    'NUMBER_OF_PROCESSORS',
    'PROCESSOR_ARCHITECTURE',
    'OS',
  };

  static bool isAllowed(String name) =>
      allowedNames.contains(name.trim().toUpperCase());

  /// Splits [environment] into allowed entries and rejected names.
  /// Values of rejected entries are discarded immediately.
  static TerminalEnvironmentReport sanitize(Map<String, String> environment) {
    final allowed = <String, String>{};
    final rejected = <String>[];
    environment.forEach((name, value) {
      if (isAllowed(name)) {
        allowed[name] = value;
      } else {
        rejected.add(name);
      }
    });
    return TerminalEnvironmentReport(
      allowed: Map.unmodifiable(allowed),
      rejectedNames: List.unmodifiable(rejected),
    );
  }
}
