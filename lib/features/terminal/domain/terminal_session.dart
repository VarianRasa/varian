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
/// * child environment is an ALLOWLIST — secrets never inherit. This is
///   enforceable, not doctrine: sanitization returns a distinct
///   [SanitizedEnvironment] type that the spawn implementation MUST
///   consume, and must pass it to process creation with
///   `includeParentEnvironment: false`. Sanitizing the request map
///   alone is NOT sufficient — a raw map handed to `Process.start`
///   alongside parent inheritance would still leak host secrets.
/// * executable-search variables (`PATH`, `PATHEXT`, `COMSPEC`, `SHELL`)
///   are never taken from the request; when a child needs them they come
///   from trusted host values supplied by the implementation;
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

  /// Starts the shell. Implementations MUST sanitize
  /// [TerminalSpawnRequest.environment] through
  /// [TerminalEnvironmentAllowlist.sanitize] and consume ONLY the
  /// returned [SanitizedEnvironment], passing it to process creation
  /// with `includeParentEnvironment: false`. Handing a filtered raw map
  /// to `Process.start` while parent inheritance stays enabled still
  /// leaks every host secret — sanitizing the request map alone is not
  /// sufficient. Implementations do not get to choose.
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
  /// [TerminalEnvironmentAllowlist.sanitize] and spawn with the returned
  /// [SanitizedEnvironment] plus `includeParentEnvironment: false`.
  /// Executable-search variables (`PATH`, `PATHEXT`, `COMSPEC`, `SHELL`)
  /// in this map are always ignored — see
  /// [TerminalEnvironmentAllowlist.hostOnlyNames].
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

/// Exception carrying a named [TerminalFailureKind]. UI code branches on
/// [failure]. [cause] keeps the raw platform error as a structured field
/// for callers that redact before logging — it is deliberately NOT
/// interpolated into [toString], and must never be stringified into logs
/// or UI without redaction first.
class TerminalException implements Exception {
  final TerminalFailureKind failure;
  final Object? cause;

  const TerminalException(this.failure, {this.cause});

  String get message => failure._message;

  @override
  String toString() => 'TerminalException.${failure.name}: $message';
}

/// The sanitized child environment: the ONLY environment representation
/// a spawn implementation may hand to process creation (with
/// `includeParentEnvironment: false`). A raw request map can never be
/// substituted for this type without a compile-time-visible change.
class SanitizedEnvironment {
  final Map<String, String> _values;

  SanitizedEnvironment._(Map<String, String> values)
    : _values = Map.unmodifiable(values);

  /// The sanitized entries keyed by canonical (trimmed, uppercased) name.
  Map<String, String> asMap() => _values;

  bool contains(String canonicalName) => _values.containsKey(canonicalName);

  String? operator [](String canonicalName) => _values[canonicalName];

  int get length => _values.length;

  @override
  String toString() => 'SanitizedEnvironment(${_values.keys.join(',')})';
}

/// Result of sanitizing a requested child environment against the
/// allowlist. Rejected names are reported (never values) so callers can
/// explain what was dropped without leaking a secret into logs/UI.
/// Rejected names are stored in their sanitized canonical form (see
/// [TerminalEnvironmentAllowlist]) at sanitize time, so
/// [toControlPlane] is safe by construction.
class TerminalEnvironmentReport {
  /// The sanitized environment the child may receive. Spawn code must
  /// use [environment]; [allowed] remains as the plain-map view.
  final SanitizedEnvironment environment;

  /// Entries that survived sanitization, keyed by canonical name
  /// (trimmed + uppercased). Prefer [environment] in spawn code.
  final Map<String, String> allowed;

  /// Names that were dropped, in sanitized canonical form: control
  /// characters and log delimiters (`,` `;`) stripped, truncated to the
  /// display budget. Never raw request names.
  final List<String> rejectedNames;

  TerminalEnvironmentReport({
    required SanitizedEnvironment environment,
    required this.rejectedNames,
  }) : environment = environment,
       allowed = environment.asMap();

  bool get hasRejections => rejectedNames.isNotEmpty;

  /// Log/UI-safe summary: allowed names plus rejected *names* only.
  /// Safe because rejected names were sanitized at sanitize time.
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
///
/// Names are canonicalized as `name.trim().toUpperCase()` and that
/// canonical form is BOTH the storage key and the rejection record —
/// there is no second, original-name representation to disagree with
/// it. Names containing whitespace or control characters are rejected,
/// never trim-accepted. Executable-search variables are host-only (see
/// [hostOnlyNames]): a request value for them is always dropped.
abstract final class TerminalEnvironmentAllowlist {
  /// Windows + POSIX baseline variables a shell legitimately needs.
  /// Matching is case-insensitive because Windows environment names are.
  /// Executable-search variables live in [hostOnlyNames] instead: they
  /// may exist in a child, but only with trusted host values.
  static const Set<String> allowedNames = {
    'SYSTEMROOT',
    'WINDIR',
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
    'USERNAME',
    'USER',
    'LOGNAME',
    'NUMBER_OF_PROCESSORS',
    'PROCESSOR_ARCHITECTURE',
    'OS',
  };

  /// Executable-search variables. A request may never supply these —
  /// `PATH`/`PATHEXT`/`COMSPEC`/`SHELL` values are attacker-controlled
  /// code-location input. When a child needs them, the spawn
  /// implementation fills them from trusted host sources (e.g.
  /// `Platform.environment` or known system paths) via
  /// [sanitize]'s `trustedHostEnvironment`, the same posture as
  /// `hasUnsafeTerminalEnvironment`.
  static const Set<String> hostOnlyNames = {
    'PATH',
    'PATHEXT',
    'COMSPEC',
    'SHELL',
  };

  static final RegExp _whitespaceOrControl = RegExp(r'[\s\x00-\x1f\x7f]');

  static String _canonical(String name) => name.trim().toUpperCase();

  /// Log-safe display form of a rejected raw name: control characters
  /// and the control-plane delimiters `,`/`;` are stripped, the result
  /// is trimmed and truncated to the sibling `_displayText` budget
  /// (160 chars). Applied at sanitize time so stored rejected names are
  /// safe by construction.
  static String _reportableName(String rawName) {
    final stripped = rawName.replaceAll(RegExp(r'[\x00-\x1f\x7f,;]'), '');
    final trimmed = stripped.trim();
    return trimmed.length <= 160 ? trimmed : trimmed.substring(0, 160);
  }

  static bool isAllowed(String name) {
    if (_whitespaceOrControl.hasMatch(name)) return false;
    return allowedNames.contains(_canonical(name));
  }

  /// Splits [environment] into allowed entries and rejected names.
  /// Values of rejected entries are discarded immediately.
  ///
  /// Allowed entries are stored under their canonical name
  /// (`trim().toUpperCase()`); a later entry whose canonical name is
  /// already present is rejected as a duplicate. Names with whitespace
  /// or control characters are rejected rather than normalized.
  ///
  /// [trustedHostEnvironment] is the implementation-supplied source for
  /// [hostOnlyNames]: only names listed there are added to the child,
  /// and values for those names in [environment] are always ignored.
  /// Pass-through names are never read from the trusted map.
  static TerminalEnvironmentReport sanitize(
    Map<String, String> environment, {
    Map<String, String> trustedHostEnvironment = const {},
  }) {
    final allowed = <String, String>{};
    final rejected = <String>[];
    final seenCanonical = <String>{};

    environment.forEach((name, value) {
      final canonical = _canonical(name);
      // Names must be already-canonical: any whitespace/control inside
      // the raw name rejects it outright (never trim-accept).
      if (_whitespaceOrControl.hasMatch(name) ||
          canonical.isEmpty ||
          hostOnlyNames.contains(canonical) ||
          !allowedNames.contains(canonical) ||
          !seenCanonical.add(canonical)) {
        // Rejected names are kept in canonical form when the name is
        // well-shaped enough to have one; hostile names fall back to
        // the stripped display form. Both forms stay within the
        // display budget.
        final recorded =
            _whitespaceOrControl.hasMatch(name) || canonical.isEmpty
            ? _reportableName(name)
            : canonical;
        rejected.add(
          recorded.length <= 160 ? recorded : recorded.substring(0, 160),
        );
        return;
      }
      allowed[canonical] = value;
    });

    // Host-only executable-search variables come exclusively from the
    // trusted host source, never from the request.
    trustedHostEnvironment.forEach((name, value) {
      final canonical = _canonical(name);
      if (!hostOnlyNames.contains(canonical)) return;
      if (_whitespaceOrControl.hasMatch(name)) return;
      allowed.putIfAbsent(canonical, () => value);
    });

    return TerminalEnvironmentReport(
      environment: SanitizedEnvironment._(allowed),
      rejectedNames: List.unmodifiable(rejected),
    );
  }
}
