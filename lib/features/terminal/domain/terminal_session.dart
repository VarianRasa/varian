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
/// * child environment is an ALLOWLIST — secrets never inherit. The
///   mechanism is the internal safe-spawn helper in
///   `terminal_spawn.dart` (`startTerminalProcess`), which hardcodes
///   `includeParentEnvironment: false`; sanitization returns a distinct
///   [SanitizedEnvironment] type that ONLY that helper consumes.
///   Sanitizing the request map alone is NOT sufficient — a raw map
///   handed to `Process.start` alongside parent inheritance would still
///   leak host secrets. (This contract does not, and cannot, make
///   inheritance impossible at compile time for code that bypasses the
///   helper entirely; the helper plus code review is the enforcement.)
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
  /// [TerminalEnvironmentAllowlist.sanitize] and hand the returned
  /// [SanitizedEnvironment] ONLY to the internal safe-spawn helper
  /// (`startTerminalProcess` in `terminal_spawn.dart`), which hardcodes
  /// `includeParentEnvironment: false`. Handing a filtered raw map to
  /// `Process.start` while parent inheritance stays enabled still leaks
  /// every host secret — sanitizing the request map alone is not
  /// sufficient. Implementations do not get to choose. This is a
  /// contract enforced by the helper + review + tests, NOT a
  /// compile-time impossibility claim.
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
/// the internal safe-spawn helper (`startTerminalProcess`) consumes.
/// It is deliberately NOT a general-purpose public map: general spawn
/// code must not receive it, because `Process.start` callers can
/// re-enable parent inheritance around any plain map. (Until a real PTY
/// spawn exists, no implementation consumes this type at all — the
/// helper is the sole sanctioned consumer by contract + review, not by
/// compile-time impossibility.)
class SanitizedEnvironment {
  final Map<String, String> _values;

  SanitizedEnvironment._(Map<String, String> values)
    : _values = Map.unmodifiable(values);

  /// The sanitized entries keyed by canonical (trimmed, uppercased)
  /// name. For the safe-spawn helper ONLY — never hand this map to a
  /// caller-controlled `Process.start`.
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
///
/// Safety is enforced HERE, not merely at sanitize time: the
/// constructor sanitizes and defensively copies every rejected name
/// through the log-safe sanitizer, so [toControlPlane] is safe no
/// matter how the report was constructed. The old public plain-map
/// `allowed` view is gone (Fase 5 item 17) — spawn code consumes
/// [environment] only, via the internal safe-spawn helper.
class TerminalEnvironmentReport {
  /// The sanitized environment the child may receive — consumed ONLY
  /// by the internal safe-spawn helper.
  final SanitizedEnvironment environment;

  /// Names that were dropped, sanitized through the log-safe
  /// sanitizer and defensively copied at construction: the Unicode
  /// separator/control class and the log delimiters (`,` `;`) are
  /// stripped, truncated to the display budget. Never raw request
  /// names, and mutating the caller's list afterwards has no effect.
  final List<String> rejectedNames;

  TerminalEnvironmentReport({
    required this.environment,
    required List<String> rejectedNames,
  }) : rejectedNames = List.unmodifiable([
         for (final name in rejectedNames)
           TerminalEnvironmentAllowlist._reportableName(name),
       ]);

  bool get hasRejections => rejectedNames.isNotEmpty;

  /// Log/UI-safe summary: allowed names plus rejected *names* only.
  /// Safe because every rejected name passed the log-safe sanitizer at
  /// construction time.
  String toControlPlane() =>
      'TerminalEnvironment(allowed: ${environment.asMap().keys.join(',')}; '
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

  /// ONE Unicode-aware separator/control class shared by the
  /// whitespace/control gate and the log-stripping sanitizer (Fase 5
  /// items 18+19, extended by the wave-2 review addendum), so a name
  /// can never pass one check while smuggling characters past the
  /// other:
  ///
  /// * `\s` — ASCII whitespace plus Unicode White_Space separators
  ///   Dart's `\s` covers (U+00A0, U+1680, U+2000–U+200A, U+202F,
  ///   U+205F, U+3000);
  /// * U+0085 (NEL), U+2028 (LINE SEPARATOR, Zl), U+2029 (PARAGRAPH
  ///   SEPARATOR, Zp) — White_Space/line-break members Dart's `\s`
  ///   does NOT cover;
  /// * `\x00-\x1f` Cc/C0, `\x7f-\x9f` DEL + C1 (incl. U+009B);
  /// * the Cf format set: U+00AD SOFT HYPHEN, U+061C ARABIC LETTER
  ///   MARK, U+180E MONGOLIAN VOWEL SEPARATOR, U+200B–U+200F
  ///   (ZWSP/ZWNJ/ZWJ/LRM/RLM), U+202A–U+202E (bidi embeddings and
  ///   overrides, incl. U+202E), U+2060 WORD JOINER, U+2066–U+2069
  ///   (bidi isolates), U+206A–U+206F (deprecated format controls),
  ///   U+FEFF BOM/ZWNBSP, U+FFF0–U+FFFB (specials/interlinear
  ///   anchors), plus the supplementary-plane Cf ranges
  ///   (U+1BCA0–U+1BCA3, U+1D173–U+1D17A, U+E0001, U+E0020–U+E007F).
  static final RegExp _whitespaceOrControl = RegExp(
    r'[\s\x00-\x1f\x7f-\x9f\u00ad\u061c\u180e\u200b-\u200f'
    r'\u2028\u2029\u202a-\u202e\u2060\u2066-\u206f\ufeff'
    r'\ufff0-\ufffb\u{1bca0}-\u{1bca3}\u{1d173}-\u{1d17a}'
    r'\u{e0001}\u{e0020}-\u{e007f}]',
    unicode: true,
  );

  /// The same class plus the control-plane structural delimiters
  /// `,`/`;` — what the log-safe sanitizer strips.
  static final RegExp _logUnsafe = RegExp(
    r'[\s\x00-\x1f\x7f-\x9f\u00ad\u061c\u180e\u200b-\u200f'
    r'\u2028\u2029\u202a-\u202e\u2060\u2066-\u206f\ufeff'
    r'\ufff0-\ufffb\u{1bca0}-\u{1bca3}\u{1d173}-\u{1d17a}'
    r'\u{e0001}\u{e0020}-\u{e007f},;]',
    unicode: true,
  );

  static String _canonical(String name) => name.trim().toUpperCase();

  /// Log-safe display form of a rejected name: the shared Unicode
  /// separator/control class AND the control-plane delimiters `,`/`;`
  /// are stripped everywhere (not just callers that already look
  /// hostile), then the result is trimmed and truncated to the display
  /// budget (160 chars). Applied to EVERY rejected branch at sanitize
  /// time and again defensively in the report constructor.
  static String _reportableName(String rawName) {
    final stripped = rawName.replaceAll(_logUnsafe, '');
    final trimmed = stripped.trim();
    // Truncate per CODE POINT (rune), never per UTF-16 unit: a
    // substring cut can slice a surrogate pair in half and emit a
    // lone surrogate into logs.
    final runes = trimmed.runes;
    if (runes.length <= 160) return trimmed;
    return String.fromCharCodes(runes.take(160));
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
        // EVERY rejected branch — the well-shaped canonical form
        // included — goes through the log-safe sanitizer (Fase 5 item
        // 18): a canonical name can still carry ','/';' delimiters
        // that would forge extra fields in toControlPlane().
        rejected.add(_reportableName(canonical));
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
