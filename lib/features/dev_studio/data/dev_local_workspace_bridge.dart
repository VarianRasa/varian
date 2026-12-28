import 'package:flutter/foundation.dart';

import '../../canvas/state/workspace_studio_provider.dart';
import '../../mutation_review/domain/mutation_plan.dart';
import '../../mutation_review/domain/mutation_plan_fingerprint.dart';
import '../../terminal/domain/terminal_session.dart';
import '../domain/dev_studio_models.dart';
import 'dev_local_workspace_bridge_stub.dart'
    if (dart.library.io) 'dev_local_workspace_bridge_io.dart'
    as impl;

/// Alias for [DevFileWritePlan] used by `MutationPlan`-gated local repo writes.
typedef DevWritePlan = DevFileWritePlan;

/// Auto-detected stack profile of a local repository linked to Dev Studio.
@immutable
class DevLocalWorkspaceProfile {
  final String rootPath;
  final WorkspaceDevFramework? detectedFramework;
  final List<String> detectedSignals;
  final String suggestedExportDir;
  final int scannedTopLevelEntries;

  const DevLocalWorkspaceProfile({
    required this.rootPath,
    this.detectedFramework,
    this.detectedSignals = const [],
    this.suggestedExportDir = 'src/components',
    this.scannedTopLevelEntries = 0,
  });
}

/// Preview-before-write plan for saving generated code into a local repo.
@immutable
class DevFileWritePlan {
  final String rootPath;
  final String relativePath;
  final String resolvedPath;
  final bool existedBefore;
  final String previousContent;
  final String nextContent;
  final List<DevCodeDiffLine> diffLines;

  const DevFileWritePlan({
    required this.rootPath,
    required this.relativePath,
    required this.resolvedPath,
    required this.existedBefore,
    required this.previousContent,
    required this.nextContent,
    required this.diffLines,
  });

  int get addedLines => diffLines.where((l) => l.prefix == '+').length;
  int get removedLines => diffLines.where((l) => l.prefix == '-').length;

  /// Canonical basis fingerprint of the target file at plan time.
  String get basisFingerprint =>
      DevLocalWorkspaceBridge.computeWriteBasisFingerprint(
        relativePath: relativePath,
        existedBefore: existedBefore,
        previousContent: previousContent,
      );
}

/// Snapshot recorded for a single applied local repository write so it can be
/// cleanly undone (restoring exact previous bytes or deleting newly created
/// files).
@immutable
class DevWriteUndoEntry {
  final String planId;
  final String rootPath;
  final String relativePath;
  final String resolvedPath;
  final bool existedBefore;
  final Uint8List? previousBytes;
  final DateTime appliedAt;

  const DevWriteUndoEntry({
    required this.planId,
    required this.rootPath,
    required this.relativePath,
    required this.resolvedPath,
    required this.existedBefore,
    required this.previousBytes,
    required this.appliedAt,
  });
}

/// In-memory LIFO undo journal for `MutationPlan`-gated local repo writes.
class DevWriteUndoJournal {
  final int maxEntries;
  final List<DevWriteUndoEntry> _entries = [];

  DevWriteUndoJournal({this.maxEntries = 32});

  List<DevWriteUndoEntry> get entries => List.unmodifiable(_entries);
  bool get isEmpty => _entries.isEmpty;
  bool get isNotEmpty => _entries.isNotEmpty;
  int get length => _entries.length;
  DevWriteUndoEntry? get latest => _entries.isEmpty ? null : _entries.last;

  void record(DevWriteUndoEntry entry) {
    _entries.add(entry);
    while (_entries.length > maxEntries) {
      _entries.removeAt(0);
    }
  }

  DevWriteUndoEntry? popLatest() =>
      _entries.isEmpty ? null : _entries.removeLast();

  void clear() => _entries.clear();
}

/// Result of running a single allowlisted command inside the local repo.
@immutable
class DevCommandRunResult {
  final String commandLine;
  final int exitCode;
  final String stdout;
  final String stderr;
  final int durationMs;
  final bool supported;

  const DevCommandRunResult({
    required this.commandLine,
    required this.exitCode,
    required this.stdout,
    required this.stderr,
    required this.durationMs,
    this.supported = true,
  });

  bool get ok => supported && exitCode == 0;
}

/// Explicit allowlist of safe developer CLI executables permitted by the
/// Dev Studio command runner. Shell metacharacters and arbitrary binaries are
/// refused by design.
abstract final class DevCommandPolicy {
  static const Set<String> allowedExecutables = {
    'flutter',
    'dart',
    'npm',
    'npx',
    'pnpm',
    'yarn',
    'git',
    'node',
    'python',
    'cargo',
    'swift',
  };

  static final RegExp _forbiddenChars = RegExp(r'[;&|`$><\r\n]');

  /// Parses and validates [rawCommand] into `(executable, arguments)` or returns
  /// a descriptive error message when rejected.
  static ({String? executable, List<String> args, String? error}) parseCommand(
    String rawCommand,
  ) {
    final trimmed = rawCommand.trim();
    if (trimmed.isEmpty) {
      return (
        executable: null,
        args: const [],
        error: 'Enter a command to run.',
      );
    }
    if (_forbiddenChars.hasMatch(trimmed)) {
      return (
        executable: null,
        args: const [],
        error:
            'Shell chaining and redirection characters (;, &, |, >, <, \$, `) are not allowed.',
      );
    }
    final tokens = _tokenizeArgs(trimmed);
    if (tokens.isEmpty) {
      return (
        executable: null,
        args: const [],
        error: 'Enter a command to run.',
      );
    }
    final exe = tokens.first.toLowerCase();
    final baseName =
        exe.endsWith('.exe') || exe.endsWith('.cmd') || exe.endsWith('.bat')
        ? exe.substring(0, exe.lastIndexOf('.'))
        : exe;
    if (!allowedExecutables.contains(baseName)) {
      return (
        executable: null,
        args: const [],
        error:
            'Executable "$baseName" is not in the Dev Studio allowlist '
            '(${allowedExecutables.join(', ')}).',
      );
    }
    return (
      executable: tokens.first,
      args: List.unmodifiable(tokens.skip(1)),
      error: null,
    );
  }

  /// Validates that [relativePath] stays strictly inside the project root.
  static String? validateRelativePath(String relativePath) {
    final norm = relativePath.trim().replaceAll('\\', '/');
    if (norm.isEmpty) return 'Target file path is required.';
    if (norm.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(norm)) {
      return 'Target path must be relative to the linked workspace root.';
    }
    final segments = norm.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.any((s) => s == '..' || s == '.')) {
      return 'Relative path cannot contain "." or ".." traversal segments.';
    }
    if (segments.any((s) => s.toLowerCase() == '.git')) {
      return 'Writing inside .git is forbidden.';
    }
    return null;
  }

  static List<String> _tokenizeArgs(String input) {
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

/// Cross-platform bridge for Desktop Local Repo Detection, Preview-Before-Write
/// file sync, `MutationPlan`-gated atomic writes with undo journal, and
/// sanitized Dev Command Runner. Cleanly degrades on Web.
abstract final class DevLocalWorkspaceBridge {
  /// Default in-memory undo journal for applied local repo writes.
  static final DevWriteUndoJournal undoJournal = DevWriteUndoJournal();

  static Future<MutationApplyResult<DevWritePlan, DevWriteUndoEntry>> Function(
    MutationPlan<DevWritePlan> plan, {
    required String rootPath,
    required DevWriteUndoJournal journal,
  })?
  _ioApplyMutationPlan;

  static Future<DevWriteUndoEntry?> Function({
    required DevWriteUndoJournal journal,
  })?
  _ioUndoLastWrite;

  static Future<int>? Function(TerminalSession session)? _ioWatchTerminalExit;

  /// Registers desktop IO hooks when `dev_local_workspace_bridge_io.dart` is
  /// active via conditional import. No-op on Web.
  static void registerIoHooks({
    required Future<MutationApplyResult<DevWritePlan, DevWriteUndoEntry>>
    Function(
      MutationPlan<DevWritePlan> plan, {
      required String rootPath,
      required DevWriteUndoJournal journal,
    })
    applyMutationPlan,
    required Future<DevWriteUndoEntry?> Function({
      required DevWriteUndoJournal journal,
    })
    undoLastWrite,
    required Future<int>? Function(TerminalSession session) watchTerminalExit,
  }) {
    _ioApplyMutationPlan = applyMutationPlan;
    _ioUndoLastWrite = undoLastWrite;
    _ioWatchTerminalExit = watchTerminalExit;
  }

  static bool get isSupported => impl.isLocalWorkspaceSupported;

  /// Canonical basis fingerprint of a target file's pre-write state.
  static String computeWriteBasisFingerprint({
    required String relativePath,
    required bool existedBefore,
    required String previousContent,
  }) => MutationPlanFingerprints.canonicalJson({
    'relativePath': relativePath.trim().replaceAll('\\', '/'),
    'existedBefore': existedBefore,
    'previousContent': previousContent,
  });

  static Future<DevLocalWorkspaceProfile> inspectWorkspace(String rootPath) =>
      impl.inspectLocalWorkspace(rootPath);

  static Future<DevFileWritePlan> planWrite({
    required String rootPath,
    required String relativePath,
    required String content,
  }) => impl.planLocalFileWrite(
    rootPath: rootPath,
    relativePath: relativePath,
    content: content,
  );

  /// Wraps a planned file write in a basis-guarded [MutationPlan].
  static MutationPlan<DevWritePlan> buildWriteMutationPlan(DevWritePlan plan) {
    final normPath = plan.relativePath.trim().replaceAll('\\', '/');
    final entries = MutationDiff.derive(
      {'existedBefore': plan.existedBefore, 'content': plan.previousContent},
      {'existedBefore': true, 'content': plan.nextContent},
      nodeId: normPath,
    );
    return MutationPlan<DevWritePlan>(
      id: 'dev-write-${normPath.replaceAll('/', '_')}-${plan.nextContent.length}',
      label: plan.existedBefore ? 'Update $normPath' : 'Create $normPath',
      createdAt: DateTime.now().toUtc(),
      entries: entries,
      subjectIds: [normPath],
      basisGuard: MutationPlanBasis.canvasFingerprint(plan.basisFingerprint),
      bindings: [plan],
    );
  }

  /// Applies a [MutationPlan<DevWritePlan>] after verifying the target file's
  /// on-disk basis fingerprint has not drifted since planning, and records a
  /// reversible [DevWriteUndoEntry] in [journal] (or [undoJournal]).
  static Future<MutationApplyResult<DevWritePlan, DevWriteUndoEntry>>
  applyMutationPlan(
    MutationPlan<DevWritePlan> plan, {
    required String rootPath,
    DevWriteUndoJournal? journal,
  }) async {
    if (!isSupported) {
      return const MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
        MutationPlanRejectionReason.gateBlocked,
        detail:
            'Direct repository file writes are available on Desktop builds.',
      );
    }
    final hook = _ioApplyMutationPlan;
    if (hook == null) {
      return const MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
        MutationPlanRejectionReason.gateBlocked,
        detail: 'Local repository write handler is not initialized.',
      );
    }
    return hook(plan, rootPath: rootPath, journal: journal ?? undoJournal);
  }

  /// Reverts the most recent write recorded in [journal] (or [undoJournal]),
  /// restoring exact previous bytes or deleting a newly created file.
  static Future<DevWriteUndoEntry?> undoLastWrite({
    DevWriteUndoJournal? journal,
  }) async {
    if (!isSupported) {
      throw UnsupportedError(
        'Undo local repository write is available on Desktop builds.',
      );
    }
    final hook = _ioUndoLastWrite;
    if (hook == null) return null;
    return hook(journal: journal ?? undoJournal);
  }

  /// Backward-compatible write API that routes through [buildWriteMutationPlan]
  /// and [applyMutationPlan] with basis verification and undo journaling.
  static Future<void> applyWrite(DevFileWritePlan plan) async {
    if (!isSupported) {
      await impl.applyLocalFileWrite(plan);
      return;
    }
    final mutationPlan = buildWriteMutationPlan(plan);
    final result = await applyMutationPlan(
      mutationPlan,
      rootPath: plan.rootPath,
    );
    switch (result) {
      case MutationApplyApplied<DevWritePlan, DevWriteUndoEntry>():
        return;
      case MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
        reason: final reason,
        detail: final detail,
      ):
        switch (reason) {
          case MutationPlanRejectionReason.invalidPlanInput:
            throw ArgumentError(detail ?? reason.userMessage);
          case MutationPlanRejectionReason.gateBlocked:
            throw UnsupportedError(detail ?? reason.userMessage);
          case MutationPlanRejectionReason.staleBasis:
          case MutationPlanRejectionReason.noChanges:
          case MutationPlanRejectionReason.applyFailed:
            throw StateError(detail ?? reason.userMessage);
        }
    }
  }

  /// Returns the child exit-code future for a desktop streaming
  /// [TerminalSession], or null on Web / custom sessions without an exit hook.
  static Future<int>? watchTerminalExit(TerminalSession session) {
    if (!isSupported) return null;
    return _ioWatchTerminalExit?.call(session);
  }

  static Future<DevCommandRunResult> runCommand({
    required String workingDirectory,
    required String rawCommand,
    Duration timeout = const Duration(seconds: 30),
  }) => impl.runLocalDevCommand(
    workingDirectory: workingDirectory,
    rawCommand: rawCommand,
    timeout: timeout,
  );
}
