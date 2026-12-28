import 'package:flutter/foundation.dart';

import '../domain/dev_studio_models.dart';
import 'dev_local_workspace_bridge.dart';

/// Injectable command runner signature matching [DevLocalWorkspaceBridge.runCommand].
typedef DevGitCommandRunner =
    Future<DevCommandRunResult> Function({
      required String workingDirectory,
      required String rawCommand,
      Duration timeout,
    });

/// Parsed result of `git status --porcelain=v1 -b`.
@immutable
class DevGitStatusResult {
  final String? branch;
  final List<String> modifiedFiles;
  final List<String> addedFiles;
  final List<String> deletedFiles;
  final List<String> untrackedFiles;
  final DevCommandRunResult commandResult;

  const DevGitStatusResult({
    required this.branch,
    this.modifiedFiles = const [],
    this.addedFiles = const [],
    this.deletedFiles = const [],
    this.untrackedFiles = const [],
    required this.commandResult,
  });

  bool get ok => commandResult.ok;

  bool get isClean =>
      ok &&
      modifiedFiles.isEmpty &&
      addedFiles.isEmpty &&
      deletedFiles.isEmpty &&
      untrackedFiles.isEmpty;

  List<String> get allChangedFiles => List.unmodifiable([
    ...modifiedFiles,
    ...addedFiles,
    ...deletedFiles,
    ...untrackedFiles,
  ]);
}

/// Safe Git, PR, and Issue workflow bridge for Dev Studio.
///
/// All shell execution delegates strictly to [DevLocalWorkspaceBridge.runCommand]
/// with allowlisted `git` invocations only and strict branch/path/message
/// validation to prevent command or flag injection.
class DevGitWorkflowBridge {
  static final RegExp _branchPattern = RegExp(r'^[A-Za-z0-9._/-]{1,80}$');
  static final RegExp _forbiddenChars = RegExp(r'[;&|`$><\r\n"]');
  static final RegExp _githubIssuePattern = RegExp(
    r'^([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)#([1-9][0-9]*)$',
  );
  static final RegExp _shortGithubIssuePattern = RegExp(r'^#([1-9][0-9]*)$');
  static final RegExp _linearIssuePattern = RegExp(
    r'^([A-Z][A-Z0-9]{1,9}-[1-9][0-9]{0,6})$',
  );
  static final RegExp _slugPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');
  static final RegExp _repoPattern = RegExp(
    r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$',
  );

  final DevGitCommandRunner runCommand;

  const DevGitWorkflowBridge({
    this.runCommand = DevLocalWorkspaceBridge.runCommand,
  });

  /// Validates a git branch name against `^[A-Za-z0-9._/-]{1,80}$` and rejects
  /// `..`, leading `-`, leading/trailing `/` or `.`, `//`, and `.lock`.
  /// Returns `null` when valid or a descriptive error message when invalid.
  static String? validateBranchName(String branchName) {
    final trimmed = branchName.trim();
    if (trimmed.isEmpty) return 'Branch name is required.';
    if (trimmed.length > 80) {
      return 'Branch name must be 80 characters or fewer.';
    }
    if (trimmed.startsWith('-')) {
      return 'Branch name must not start with "-".';
    }
    if (trimmed.contains('..')) {
      return 'Branch name must not contain "..".';
    }
    if (!_branchPattern.hasMatch(trimmed)) {
      return 'Branch name may only contain letters, digits, ".", "_", "/", and "-".';
    }
    if (trimmed.startsWith('/') ||
        trimmed.endsWith('/') ||
        trimmed.startsWith('.') ||
        trimmed.endsWith('.') ||
        trimmed.contains('//') ||
        trimmed.endsWith('.lock')) {
      return 'Branch name has invalid path or lock suffix structure.';
    }
    return null;
  }

  /// Validates a commit message for safe single-line invocation through
  /// [DevCommandPolicy.parseCommand].
  static String? validateCommitMessage(String message) {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return 'Commit message is required.';
    if (trimmed.length > 200) {
      return 'Commit message must be 200 characters or fewer.';
    }
    if (_forbiddenChars.hasMatch(trimmed)) {
      return 'Commit message contains disallowed shell or quote characters.';
    }
    if (trimmed.startsWith('-')) {
      return 'Commit message must not start with "-".';
    }
    return null;
  }

  /// Runs `git status --porcelain=v1 -b` and returns structured status data.
  Future<DevGitStatusResult> status(String workingDirectory) async {
    final res = await runCommand(
      workingDirectory: workingDirectory,
      rawCommand: 'git status --porcelain=v1 -b',
    );
    if (!res.ok) {
      return DevGitStatusResult(branch: null, commandResult: res);
    }

    String? branch;
    final modified = <String>[];
    final added = <String>[];
    final deleted = <String>[];
    final untracked = <String>[];

    for (final rawLine in res.stdout.split('\n')) {
      final line = rawLine.replaceAll('\r', '');
      if (line.isEmpty) continue;
      if (line.startsWith('## ')) {
        final header = line.substring(3).trim();
        final dots = header.indexOf('...');
        branch = dots >= 0 ? header.substring(0, dots).trim() : header;
        continue;
      }
      if (line.length < 4) continue;
      final code = line.substring(0, 2);
      final file = line.substring(3).trim();
      if (file.isEmpty) continue;
      if (code == '??') {
        untracked.add(file);
      } else if (code.contains('D')) {
        deleted.add(file);
      } else if (code.contains('A')) {
        added.add(file);
      } else {
        modified.add(file);
      }
    }

    return DevGitStatusResult(
      branch: branch,
      modifiedFiles: List.unmodifiable(modified),
      addedFiles: List.unmodifiable(added),
      deletedFiles: List.unmodifiable(deleted),
      untrackedFiles: List.unmodifiable(untracked),
      commandResult: res,
    );
  }

  /// Runs `git diff --stat` (optionally against a validated [baseRef]).
  Future<DevCommandRunResult> diffStat(
    String workingDirectory, {
    String? baseRef,
  }) async {
    if (baseRef != null && baseRef.trim().isNotEmpty) {
      final refErr = validateBranchName(baseRef);
      if (refErr != null) {
        return DevCommandRunResult(
          commandLine: 'git diff --stat',
          exitCode: -1,
          stdout: '',
          stderr: 'Invalid base ref: $refErr',
          durationMs: 0,
        );
      }
      return runCommand(
        workingDirectory: workingDirectory,
        rawCommand: 'git diff --stat ${baseRef.trim()}',
      );
    }
    return runCommand(
      workingDirectory: workingDirectory,
      rawCommand: 'git diff --stat',
    );
  }

  /// Creates and checks out a new branch via `git checkout -b <branchName>`.
  Future<DevCommandRunResult> createBranch(
    String workingDirectory,
    String branchName,
  ) async {
    final error = validateBranchName(branchName);
    if (error != null) {
      return DevCommandRunResult(
        commandLine: 'git checkout -b',
        exitCode: -1,
        stdout: '',
        stderr: error,
        durationMs: 0,
      );
    }
    return runCommand(
      workingDirectory: workingDirectory,
      rawCommand: 'git checkout -b ${branchName.trim()}',
    );
  }

  /// Stages validated repo-relative [paths] and creates a commit with [message].
  Future<DevCommandRunResult> stageAndCommit({
    required String workingDirectory,
    required List<String> paths,
    required String message,
  }) async {
    if (paths.isEmpty) {
      return const DevCommandRunResult(
        commandLine: 'git add',
        exitCode: -1,
        stdout: '',
        stderr: 'At least one relative file path is required to stage.',
        durationMs: 0,
      );
    }
    final sanitizedPaths = <String>[];
    for (final rawPath in paths) {
      final cleaned = rawPath.trim().replaceAll('\\', '/');
      final pathError = DevCommandPolicy.validateRelativePath(cleaned);
      if (pathError != null) {
        return DevCommandRunResult(
          commandLine: 'git add',
          exitCode: -1,
          stdout: '',
          stderr: pathError,
          durationMs: 0,
        );
      }
      if (cleaned.startsWith('-') || _forbiddenChars.hasMatch(cleaned)) {
        return DevCommandRunResult(
          commandLine: 'git add',
          exitCode: -1,
          stdout: '',
          stderr: 'Unsafe path rejected: "$cleaned".',
          durationMs: 0,
        );
      }
      sanitizedPaths.add(cleaned.contains(' ') ? '"$cleaned"' : cleaned);
    }

    final msgError = validateCommitMessage(message);
    if (msgError != null) {
      return DevCommandRunResult(
        commandLine: 'git commit',
        exitCode: -1,
        stdout: '',
        stderr: msgError,
        durationMs: 0,
      );
    }

    final addResult = await runCommand(
      workingDirectory: workingDirectory,
      rawCommand: 'git add -- ${sanitizedPaths.join(' ')}',
    );
    if (!addResult.ok) return addResult;

    return runCommand(
      workingDirectory: workingDirectory,
      rawCommand: 'git commit -m "${message.trim()}"',
    );
  }

  /// Resolves a GitHub (`owner/repo#123` or `#123` with [defaultGitHubRepo]) or
  /// Linear (`ENG-123`) issue reference into a safe HTTPS URL.
  /// Returns `null` for unrecognized or unsafe references.
  static String? resolveIssueUrl(
    String issueRef, {
    String? defaultGitHubRepo,
    String? linearWorkspaceSlug,
  }) {
    final trimmed = issueRef.trim();
    if (trimmed.isEmpty) return null;

    final ghMatch = _githubIssuePattern.firstMatch(trimmed);
    if (ghMatch != null) {
      return 'https://github.com/${ghMatch.group(1)}/issues/${ghMatch.group(2)}';
    }

    final shortGhMatch = _shortGithubIssuePattern.firstMatch(trimmed);
    if (shortGhMatch != null &&
        defaultGitHubRepo != null &&
        _repoPattern.hasMatch(defaultGitHubRepo.trim())) {
      return 'https://github.com/${defaultGitHubRepo.trim()}/issues/${shortGhMatch.group(1)}';
    }

    final linearMatch = _linearIssuePattern.firstMatch(trimmed);
    if (linearMatch != null) {
      final issueKey = linearMatch.group(1)!;
      final slug = linearWorkspaceSlug?.trim();
      if (slug != null && slug.isNotEmpty && _slugPattern.hasMatch(slug)) {
        return 'https://linear.app/$slug/issue/$issueKey';
      }
      return 'https://linear.app/issue/$issueKey';
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null &&
        uri.scheme == 'https' &&
        (uri.host == 'github.com' || uri.host == 'linear.app') &&
        uri.userInfo.isEmpty) {
      return uri.toString();
    }

    return null;
  }

  /// Builds a reviewer-ready Markdown pull request description from Dev Studio
  /// handoff metadata, linked issues, diffs, annotations, and checklists.
  static String buildPullRequestMarkdown({
    required String title,
    String? branchName,
    String? summary,
    List<String> issueRefs = const [],
    String? defaultGitHubRepo,
    String? linearWorkspaceSlug,
    List<String> changedFiles = const [],
    List<DevHandoffChecklistItem> checklist = const [],
    List<DevSpecAnnotation> annotations = const [],
    List<DevPropertyDiff> propertyDiffs = const [],
    String? diffStatOutput,
  }) {
    final buf = StringBuffer()
      ..writeln(
        '## ${title.trim().isEmpty ? 'Design Handoff Implementation' : title.trim()}',
      )
      ..writeln();

    if (summary != null && summary.trim().isNotEmpty) {
      buf
        ..writeln(summary.trim())
        ..writeln();
    }

    if (branchName != null && branchName.trim().isNotEmpty) {
      buf
        ..writeln('- **Branch:** `${branchName.trim()}`')
        ..writeln();
    }

    if (issueRefs.isNotEmpty) {
      buf.writeln('### Linked Issues');
      for (final rawRef in issueRefs) {
        final ref = rawRef.trim();
        if (ref.isEmpty) continue;
        final url = resolveIssueUrl(
          ref,
          defaultGitHubRepo: defaultGitHubRepo,
          linearWorkspaceSlug: linearWorkspaceSlug,
        );
        if (url != null) {
          buf.writeln('- [$ref]($url)');
        } else {
          buf.writeln('- `$ref`');
        }
      }
      buf.writeln();
    }

    if (propertyDiffs.isNotEmpty) {
      buf.writeln('### Design Spec Changes');
      for (final diff in propertyDiffs) {
        buf.writeln(
          '- **${diff.nodeName}** (`${diff.property}`, ${diff.kind}): `${diff.before}` -> `${diff.after}`',
        );
      }
      buf.writeln();
    }

    if (changedFiles.isNotEmpty) {
      buf.writeln('### Changed Files');
      for (final file in changedFiles) {
        buf.writeln('- `$file`');
      }
      buf.writeln();
    }

    if (diffStatOutput != null && diffStatOutput.trim().isNotEmpty) {
      buf
        ..writeln('### Git Diff Summary')
        ..writeln('```text')
        ..writeln(diffStatOutput.trimRight())
        ..writeln('```')
        ..writeln();
    }

    if (annotations.isNotEmpty) {
      buf.writeln('### Engineering Notes');
      for (final note in annotations) {
        final status = note.resolved ? 'Resolved' : 'Open';
        buf.writeln(
          '- [${note.category.label} · $status] **${note.title}**: ${note.body}',
        );
      }
      buf.writeln();
    }

    if (checklist.isNotEmpty) {
      buf.writeln('### Handoff Checklist');
      for (final item in checklist) {
        buf.writeln('- [${item.done ? 'x' : ' '}] ${item.label}');
      }
      buf.writeln();
    }

    return buf.toString().trimRight();
  }
}
