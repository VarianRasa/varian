import 'package:flutter/foundation.dart';

import '../../canvas/state/workspace_studio_provider.dart';
import '../domain/dev_studio_models.dart';
import 'dev_local_workspace_bridge_stub.dart'
    if (dart.library.io) 'dev_local_workspace_bridge_io.dart'
    as impl;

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
/// file sync, and sanitized Dev Command Runner. Cleanly degrades on Web.
abstract final class DevLocalWorkspaceBridge {
  static bool get isSupported => impl.isLocalWorkspaceSupported;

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

  static Future<void> applyWrite(DevFileWritePlan plan) =>
      impl.applyLocalFileWrite(plan);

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
