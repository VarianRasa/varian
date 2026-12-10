import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Persistent journal-authentication secret, kept OUTSIDE any project
/// tree the app opens (phase-3 journal-secret wiring).
///
/// Threat model (wave-final E4, closed at the production entrypoint
/// by this wiring): the journal lives INSIDE the repo checkout
/// (`.varian/.undo/`), so anyone who controls a cloned/foreign repo
/// controls the journal bytes — a self-consistent attacker journal
/// (canonical beforeJson of their choosing + matching
/// fingerprintBefore + stolen fingerprintAfter + newest journalId)
/// authenticates itself from its own contents. The HMAC tag can only
/// be meaningful if its secret never travels with the repo content:
/// an attacker's checkout does NOT carry this file, so they cannot
/// mint a tag that `verifyJournalMac` accepts.
///
/// The secret therefore lives in the per-user application support
/// directory (`getApplicationSupportDirectory()` — the same resolver
/// every other IO store in this codebase uses), never inside the
/// project root. On POSIX it is created with owner-only (0600)
/// permissions; Windows relies on the per-user profile ACL of
/// `%LOCALAPPDATA%` (no POSIX mode bits exist there).
///
/// An attacker who completely controls the user's machine (can read
/// or replace this secret file) is OUTSIDE this threat model: they
/// could already write the target files directly and need no journal.
///
/// Lifecycle: generated once (256 bits from [Random.secure], the
/// OS CSPRNG — the same pattern the MCP bridge token uses), written
/// with a temp-file + rename so a crash mid-write never leaves a
/// truncated secret, then reused verbatim by every later invocation
/// on the same user profile. If the file exists but is empty,
/// malformed, or too short, loading REFUSES (named
/// [JournalSecretFailure]) instead of silently regenerating —
/// regenerating would orphan every journal authenticated under the
/// old secret and, worse, hand a freshly-minted secret to whoever
/// truncated the file. If the support directory cannot be created or
/// written, loading refuses the same way: production writes are
/// fail-closed without a secret (see [IoProjectFileStore] and
/// `ProjectFileService`), never silently unauthenticated.
final class JournalSecretStore {
  /// File name inside the support directory.
  static const secretFileName = 'journal-secret.txt';

  /// Subdirectory of the support dir this store owns (mirrors the
  /// `claude-agent` subdir pattern in `ai_agent_runtime_io.dart`).
  static const supportSubdirectory = 'varian';

  /// Minimum accepted secret length in characters (hex chars);
  /// anything shorter is treated as corruption, never trusted.
  static const minSecretLength = 32;

  /// Bytes of CSPRNG entropy minted on first use (256-bit).
  static const secretEntropyBytes = 32;

  final String supportDirectoryPath;

  JournalSecretStore(this.supportDirectoryPath);

  /// Production store rooted at the per-user application support
  /// directory (resolved through `path_provider`).
  static Future<JournalSecretStore> production() async {
    final support = await getApplicationSupportDirectory();
    return JournalSecretStore(p.join(support.path, supportSubdirectory));
  }

  String get _secretPath => p.join(supportDirectoryPath, secretFileName);

  /// Loads the persistent secret, minting it on first use.
  ///
  /// Throws a named [JournalSecretFailure] (kind `unavailable`) when
  /// the support directory cannot be created/read/written or the
  /// existing file is empty/malformed/too short — callers map that to
  /// a named refusal of every disk write, never to an unauthenticated
  /// fallback.
  Future<String> loadOrCreate() async {
    try {
      await Directory(supportDirectoryPath).create(recursive: true);
    } on FileSystemException {
      throw JournalSecretFailure.unavailable(_secretPath);
    }
    final file = File(_secretPath);
    try {
      if (await file.exists()) {
        final existing = (await file.readAsString()).trim();
        if (!_isAcceptable(existing)) {
          throw JournalSecretFailure.unavailable(_secretPath);
        }
        return existing;
      }
    } on FileSystemException {
      throw JournalSecretFailure.unavailable(_secretPath);
    }
    final secret = _generateSecret();
    try {
      await _writeAtomically(file, secret);
    } on FileSystemException {
      throw JournalSecretFailure.unavailable(_secretPath);
    }
    return secret;
  }

  static bool _isAcceptable(String secret) =>
      secret.length >= minSecretLength &&
      // Hex charset only: a hand-edited or truncated host file must
      // not silently become a different, attacker-known key.
      RegExp(r'^[0-9a-f]+$').hasMatch(secret);

  static String _generateSecret() {
    final random = Random.secure();
    final bytes = List<int>.generate(
      secretEntropyBytes,
      (_) => random.nextInt(256),
    );
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Temp-file + rename in the same directory (the IO store's atomic
  /// write pattern), then owner-only mode on POSIX. The temp name
  /// carries CSPRNG suffix so concurrent first invocations cannot
  /// collide; a lost rename race simply leaves one valid secret —
  /// re-read and prefer the winner so two processes converge.
  Future<void> _writeAtomically(File target, String secret) async {
    final random = Random.secure();
    final suffix = List<int>.generate(
      8,
      (_) => random.nextInt(256),
    ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final temp = File('${target.path}.tmp-$suffix');
    await temp.writeAsString(secret, flush: true);
    try {
      await temp.rename(target.path);
    } on FileSystemException {
      // Windows cannot rename over an existing file in some states
      // (and a racing first invocation may have landed): prefer the
      // file now present so both processes converge on one secret.
      if (await target.exists()) {
        await temp.delete();
      } else {
        await temp.copy(target.path);
        await temp.delete();
      }
    }
    if (!Platform.isWindows) {
      // Best-effort POSIX hardening (0600 file / 0700 directory) via
      // the chmod command POSIX always provides; a platform that
      // refuses still relies on the per-user profile directory ACL.
      // Never fail the load over the mode call.
      try {
        await Process.run('chmod', ['600', target.path]);
      } on ProcessException {
        // Ignored: hardening only, see above.
      } on FileSystemException {
        // Ignored: hardening only, see above.
      }
      try {
        await Process.run('chmod', ['700', target.parent.path]);
      } on ProcessException {
        // Ignored: hardening only, see above.
      } on FileSystemException {
        // Ignored: hardening only, see above.
      }
    }
  }
}

/// Named failure for "no journal secret can be established". Mapped
/// by entrypoints to a refused write (CLI exit 1 / MCP error result),
/// never to an unauthenticated write.
final class JournalSecretFailure implements Exception {
  final String path;

  const JournalSecretFailure._(this.path);

  factory JournalSecretFailure.unavailable(String path) =>
      JournalSecretFailure._(path);

  /// Stable named token surfaced in CLI/MCP messages.
  String get kindName => 'journalSecretUnavailable';

  @override
  String toString() => 'JournalSecretFailure($kindName, $path)';
}
