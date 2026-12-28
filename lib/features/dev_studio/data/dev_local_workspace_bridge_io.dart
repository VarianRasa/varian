import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../canvas/state/workspace_studio_provider.dart';
import '../../mutation_review/domain/mutation_plan.dart';
import '../../terminal/data/terminal_session_io.dart';
import '../../terminal/data/terminal_spawn.dart';
import '../../terminal/domain/terminal_session.dart';
import '../domain/dev_layout_ir.dart';
import 'dev_local_workspace_bridge.dart';

bool _ioHooksRegistered = false;

void _ensureIoHooksRegistered() {
  if (_ioHooksRegistered) return;
  _ioHooksRegistered = true;
  DevLocalWorkspaceBridge.registerIoHooks(
    applyMutationPlan: applyLocalWriteMutationPlan,
    undoLastWrite: undoLocalLastWrite,
    watchTerminalExit: _watchIoTerminalExit,
  );
}

Future<int>? _watchIoTerminalExit(TerminalSession session) {
  if (session is IoTerminalSession) {
    return session.exitCode;
  }
  return null;
}

bool get isLocalWorkspaceSupported {
  _ensureIoHooksRegistered();
  return true;
}

Future<DevLocalWorkspaceProfile> inspectLocalWorkspace(String rootPath) async {
  final dir = Directory(rootPath);
  if (!await dir.exists()) {
    throw FileSystemException('Workspace directory does not exist.', rootPath);
  }
  final canonicalRoot = await dir.resolveSymbolicLinks();
  final entries = await dir.list(followLinks: false).toList();
  final names = {for (final e in entries) p.basename(e.path).toLowerCase()};

  final signals = <String>[];
  WorkspaceDevFramework? detected;
  var exportDir = 'src/components';

  if (names.contains('pubspec.yaml')) {
    signals.add('pubspec.yaml (Flutter/Dart)');
    detected = WorkspaceDevFramework.flutter;
    exportDir = 'lib/widgets';
  }

  if (names.contains('package.json')) {
    signals.add('package.json');
    try {
      final pkgText = await File(
        p.join(canonicalRoot, 'package.json'),
      ).readAsString();
      final pkg = jsonDecode(pkgText);
      if (pkg is Map) {
        final deps = <String, dynamic>{
          if (pkg['dependencies'] is Map)
            ...Map<String, dynamic>.from(pkg['dependencies'] as Map),
          if (pkg['devDependencies'] is Map)
            ...Map<String, dynamic>.from(pkg['devDependencies'] as Map),
        };
        if (deps.containsKey('next')) {
          signals.add('Next.js');
          detected ??= WorkspaceDevFramework.nextjs;
          exportDir = 'app/components';
        } else if (deps.containsKey('react-native') ||
            deps.containsKey('expo')) {
          signals.add('React Native');
          detected ??= WorkspaceDevFramework.reactNative;
          exportDir = 'src/components';
        } else if (deps.containsKey('svelte')) {
          signals.add('Svelte');
          detected ??= WorkspaceDevFramework.svelte;
          exportDir = 'src/lib/components';
        } else if (deps.containsKey('vue') || deps.containsKey('nuxt')) {
          signals.add('Vue 3');
          detected ??= WorkspaceDevFramework.vue;
          exportDir = 'src/components';
        } else if (deps.containsKey('react')) {
          signals.add('React');
          detected ??= WorkspaceDevFramework.react;
          exportDir = 'src/components';
        }
        if (deps.containsKey('tailwindcss')) {
          signals.add('Tailwind CSS');
          detected ??= WorkspaceDevFramework.tailwind;
        }
      }
    } catch (_) {
      // Malformed package.json still leaves directory inspection valid.
    }
  }

  if (names.contains('package.swift')) {
    signals.add('Package.swift (SwiftUI)');
    detected ??= WorkspaceDevFramework.swiftui;
    exportDir = 'Sources/Views';
  }

  if (names.contains('build.gradle.kts') ||
      names.contains('settings.gradle.kts')) {
    signals.add('Gradle Kotlin (Compose)');
    detected ??= WorkspaceDevFramework.compose;
    exportDir = 'app/src/main/java/ui';
  }

  if (names.any((n) => n.startsWith('tailwind.config'))) {
    if (!signals.contains('Tailwind CSS')) signals.add('Tailwind CSS');
  }

  return DevLocalWorkspaceProfile(
    rootPath: canonicalRoot,
    detectedFramework: detected,
    detectedSignals: List.unmodifiable(signals),
    suggestedExportDir: exportDir,
    scannedTopLevelEntries: entries.length,
  );
}

/// Verifies [candidate] lies lexically inside [canonicalRoot], is not a
/// symbolic link itself, and has no existing ancestor directory resolving
/// outside [canonicalRoot]. Returns a rejection message or `null` when safe.
Future<String?> _validateContainedNonSymlinkTarget({
  required String canonicalRoot,
  required String candidate,
  required String actionLabel,
}) async {
  if (!p.isWithin(canonicalRoot, candidate)) {
    return 'Resolved target path escapes the workspace root.';
  }
  final existingType = FileSystemEntity.typeSync(candidate, followLinks: false);
  if (existingType == FileSystemEntityType.link) {
    return 'Refusing to $actionLabel through a symbolic link.';
  }
  var probeDir = File(candidate).parent;
  while (!await probeDir.exists()) {
    final parent = probeDir.parent;
    if (parent.path == probeDir.path) break;
    probeDir = parent;
  }
  if (await probeDir.exists()) {
    final resolvedAncestor = await probeDir.resolveSymbolicLinks();
    if (resolvedAncestor != canonicalRoot &&
        !p.isWithin(canonicalRoot, resolvedAncestor)) {
      return 'Target directory resolves outside workspace root.';
    }
  }
  return null;
}

Future<DevFileWritePlan> planLocalFileWrite({
  required String rootPath,
  required String relativePath,
  required String content,
}) async {
  final validationError = DevCommandPolicy.validateRelativePath(relativePath);
  if (validationError != null) {
    throw ArgumentError(validationError);
  }
  final rootDir = Directory(rootPath);
  if (!await rootDir.exists()) {
    throw FileSystemException('Workspace directory does not exist.', rootPath);
  }
  final canonicalRoot = await rootDir.resolveSymbolicLinks();
  final normRel = relativePath.trim().replaceAll('\\', '/');
  final candidate = p.normalize(p.join(canonicalRoot, normRel));
  final targetError = await _validateContainedNonSymlinkTarget(
    canonicalRoot: canonicalRoot,
    candidate: candidate,
    actionLabel: 'read or write',
  );
  if (targetError != null) {
    throw ArgumentError(targetError);
  }

  final file = File(candidate);
  final existingType = FileSystemEntity.typeSync(candidate, followLinks: false);
  final existed = existingType == FileSystemEntityType.file;
  if (!existed && existingType != FileSystemEntityType.notFound) {
    throw ArgumentError('Target path is not a regular file: $normRel');
  }
  final previous = existed ? await file.readAsString() : '';
  final diff = DevLayoutIrBuilder.diffCode(previous, content);

  return DevFileWritePlan(
    rootPath: canonicalRoot,
    relativePath: normRel,
    resolvedPath: candidate,
    existedBefore: existed,
    previousContent: previous,
    nextContent: content,
    diffLines: List.unmodifiable(diff),
  );
}

Future<void> applyLocalFileWrite(DevFileWritePlan plan) async {
  _ensureIoHooksRegistered();
  final mutationPlan = DevLocalWorkspaceBridge.buildWriteMutationPlan(plan);
  final result = await applyLocalWriteMutationPlan(
    mutationPlan,
    rootPath: plan.rootPath,
    journal: DevLocalWorkspaceBridge.undoJournal,
  );
  switch (result) {
    case MutationApplyApplied<DevWritePlan, DevWriteUndoEntry>():
      return;
    case MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
      reason: final reason,
      detail: final detail,
    ):
      if (reason == MutationPlanRejectionReason.invalidPlanInput) {
        throw ArgumentError(detail ?? reason.userMessage);
      }
      throw StateError(detail ?? reason.userMessage);
  }
}

/// Applies a basis-guarded [MutationPlan<DevWritePlan>] on the local
/// filesystem. Aborts with [MutationPlanRejectionReason.staleBasis] if the
/// target file changed on disk since planning, and records a reversible
/// [DevWriteUndoEntry] in [journal].
Future<MutationApplyResult<DevWritePlan, DevWriteUndoEntry>>
applyLocalWriteMutationPlan(
  MutationPlan<DevWritePlan> plan, {
  required String rootPath,
  required DevWriteUndoJournal journal,
}) async {
  if (plan.bindings.isEmpty) {
    return const MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
      MutationPlanRejectionReason.invalidPlanInput,
      detail: 'Write mutation plan has no file write binding.',
    );
  }
  final basisGuard = plan.basisGuard;
  if (basisGuard is! CanvasFingerprintBasis) {
    return const MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
      MutationPlanRejectionReason.invalidPlanInput,
      detail: 'Write mutation plan requires a canonical basis fingerprint.',
    );
  }

  final writePlan = plan.bindings.single;
  final validationError = DevCommandPolicy.validateRelativePath(
    writePlan.relativePath,
  );
  if (validationError != null) {
    return MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
      MutationPlanRejectionReason.invalidPlanInput,
      detail: validationError,
    );
  }

  final rootDir = Directory(rootPath);
  if (!await rootDir.exists()) {
    return MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
      MutationPlanRejectionReason.invalidPlanInput,
      detail: 'Workspace directory does not exist: $rootPath',
    );
  }

  final canonicalRoot = await rootDir.resolveSymbolicLinks();
  final normRel = writePlan.relativePath.trim().replaceAll('\\', '/');
  final candidate = p.normalize(p.join(canonicalRoot, normRel));
  if (!p.isWithin(canonicalRoot, candidate)) {
    return const MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
      MutationPlanRejectionReason.invalidPlanInput,
      detail: 'Target path escapes workspace root.',
    );
  }

  // Reject symlink targets to prevent escaping the canonical root.
  final existingType = FileSystemEntity.typeSync(candidate, followLinks: false);
  if (existingType == FileSystemEntityType.link) {
    return const MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
      MutationPlanRejectionReason.invalidPlanInput,
      detail: 'Refusing to write through a symbolic link.',
    );
  }

  final file = File(candidate);
  // Check existing nearest ancestor directory does not escape canonicalRoot.
  var probeDir = file.parent;
  while (!await probeDir.exists()) {
    final parent = probeDir.parent;
    if (parent.path == probeDir.path) break;
    probeDir = parent;
  }
  if (await probeDir.exists()) {
    final resolvedAncestor = await probeDir.resolveSymbolicLinks();
    if (resolvedAncestor != canonicalRoot &&
        !p.isWithin(canonicalRoot, resolvedAncestor)) {
      return const MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'Target directory resolves outside workspace root.',
      );
    }
  }

  // Enforce pre-write basis fingerprint verification against live disk state.
  final existedNow = existingType == FileSystemEntityType.file;
  Uint8List? previousBytes;
  String currentContent = '';
  if (existedNow) {
    previousBytes = await file.readAsBytes();
    currentContent = utf8.decode(previousBytes, allowMalformed: true);
  } else if (existingType != FileSystemEntityType.notFound) {
    return MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
      MutationPlanRejectionReason.invalidPlanInput,
      detail: 'Target path is not a regular file: $normRel',
    );
  }

  final liveBasis = DevLocalWorkspaceBridge.computeWriteBasisFingerprint(
    relativePath: normRel,
    existedBefore: existedNow,
    previousContent: currentContent,
  );
  if (liveBasis != basisGuard.fingerprint) {
    return MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
      MutationPlanRejectionReason.staleBasis,
      detail:
          'Target file changed on disk since planning ($normRel). '
          'Refresh diff preview before writing.',
    );
  }

  try {
    await file.parent.create(recursive: true);
    // Atomic temp-file write + rename inside the same directory.
    final tmp = File(
      '$candidate.varian.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    await tmp.writeAsString(writePlan.nextContent, flush: true);
    await tmp.rename(candidate);

    final undoEntry = DevWriteUndoEntry(
      planId: plan.id,
      rootPath: canonicalRoot,
      relativePath: normRel,
      resolvedPath: candidate,
      existedBefore: existedNow,
      previousBytes: previousBytes,
      appliedAt: DateTime.now().toUtc(),
    );
    journal.record(undoEntry);
    return MutationApplyApplied<DevWritePlan, DevWriteUndoEntry>(undoEntry);
  } on Object catch (error) {
    return MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
      MutationPlanRejectionReason.applyFailed,
      detail: 'Failed to write $normRel: $error',
    );
  }
}

/// Restores the most recent [DevWriteUndoEntry] recorded in [journal]:
/// writes back the exact [DevWriteUndoEntry.previousBytes] if the file existed
/// before, or deletes the newly created file otherwise.
Future<DevWriteUndoEntry?> undoLocalLastWrite({
  required DevWriteUndoJournal journal,
}) async {
  final entry = journal.popLatest();
  if (entry == null) return null;

  final validationError = DevCommandPolicy.validateRelativePath(
    entry.relativePath,
  );
  if (validationError != null) {
    throw ArgumentError(validationError);
  }

  final rootDir = Directory(entry.rootPath);
  if (!await rootDir.exists()) {
    throw FileSystemException(
      'Workspace directory does not exist.',
      entry.rootPath,
    );
  }
  final canonicalRoot = await rootDir.resolveSymbolicLinks();
  final candidate = p.normalize(p.join(canonicalRoot, entry.relativePath));
  final targetError = await _validateContainedNonSymlinkTarget(
    canonicalRoot: canonicalRoot,
    candidate: candidate,
    actionLabel: 'undo',
  );
  if (targetError != null) {
    throw StateError(targetError);
  }

  final file = File(candidate);
  if (entry.existedBefore) {
    await file.parent.create(recursive: true);
    final tmp = File(
      '$candidate.varian.undo.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    await tmp.writeAsBytes(entry.previousBytes ?? Uint8List(0), flush: true);
    await tmp.rename(candidate);
  } else {
    if (await file.exists()) {
      await file.delete();
    }
  }
  return entry;
}

Future<DevCommandRunResult> runLocalDevCommand({
  required String workingDirectory,
  required String rawCommand,
  Duration timeout = const Duration(seconds: 30),
}) async {
  final parsed = DevCommandPolicy.parseCommand(rawCommand);
  if (parsed.error != null || parsed.executable == null) {
    return DevCommandRunResult(
      commandLine: rawCommand,
      exitCode: 2,
      stdout: '',
      stderr: parsed.error ?? 'Invalid command.',
      durationMs: 0,
    );
  }

  final dir = Directory(workingDirectory);
  if (!await dir.exists()) {
    return DevCommandRunResult(
      commandLine: rawCommand,
      exitCode: 2,
      stdout: '',
      stderr: 'Working directory does not exist: $workingDirectory',
      durationMs: 0,
    );
  }

  // Build allowlisted child environment via Varian's security contract
  // (includeParentEnvironment: false inside startTerminalProcess).
  final hostEnv = Platform.environment;
  final passThrough = <String, String>{};
  final hostOnly = <String, String>{};
  for (final entry in hostEnv.entries) {
    final upper = entry.key.trim().toUpperCase();
    if (TerminalEnvironmentAllowlist.hostOnlyNames.contains(upper)) {
      hostOnly[upper] = entry.value;
    } else if (TerminalEnvironmentAllowlist.allowedNames.contains(upper)) {
      passThrough[upper] = entry.value;
    }
  }
  final envReport = TerminalEnvironmentAllowlist.sanitize(
    passThrough,
    trustedHostEnvironment: hostOnly,
  );

  final sw = Stopwatch()..start();
  try {
    final exe = _resolveWindowsExecutable(parsed.executable!);
    final process = await startTerminalProcess<Process>(
      executable: exe,
      arguments: parsed.args,
      environment: envReport.environment,
      workingDirectory: workingDirectory,
    );

    final stdoutBuf = StringBuffer();
    final stderrBuf = StringBuffer();
    final outDone = process.stdout
        .transform(utf8.decoder)
        .listen(stdoutBuf.write)
        .asFuture<void>();
    final errDone = process.stderr
        .transform(utf8.decoder)
        .listen(stderrBuf.write)
        .asFuture<void>();

    final exitCode = await process.exitCode.timeout(
      timeout,
      onTimeout: () {
        process.kill();
        stderrBuf.writeln('\n[Timed out after ${timeout.inSeconds}s]');
        return 124;
      },
    );
    await Future.wait([outDone, errDone]);
    sw.stop();

    return DevCommandRunResult(
      commandLine: rawCommand,
      exitCode: exitCode,
      stdout: _clipOutput(stdoutBuf.toString()),
      stderr: _clipOutput(stderrBuf.toString()),
      durationMs: sw.elapsedMilliseconds,
    );
  } catch (e) {
    sw.stop();
    return DevCommandRunResult(
      commandLine: rawCommand,
      exitCode: 1,
      stdout: '',
      stderr: 'Failed to launch "${parsed.executable}": $e',
      durationMs: sw.elapsedMilliseconds,
    );
  }
}

String _resolveWindowsExecutable(String raw) {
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

String _clipOutput(String raw) {
  const maxChars = 16000;
  if (raw.length <= maxChars) return raw;
  return '${raw.substring(0, maxChars)}\n... [truncated ${raw.length - maxChars} chars]';
}
