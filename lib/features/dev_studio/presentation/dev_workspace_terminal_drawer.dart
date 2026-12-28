import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../../canvas/data/project_scan_source.dart';
import '../../canvas/domain/project_scan.dart';
import '../../canvas/state/workspace_studio_provider.dart';
import '../../mutation_review/domain/mutation_plan.dart';
import '../../terminal/data/terminal_session.dart';
import '../data/dev_local_workspace_bridge.dart';
import '../state/dev_studio_provider.dart';
import 'dev_code_view.dart';
import 'dev_studio_tabs_secondary.dart';

/// Embedded bottom Dev Workspace drawer inside Dev Studio with:
/// - **Terminal**: live streaming output via [TerminalSession] on Desktop
///   (with Stop/Kill and `stdin` input, allowlisted via [DevCommandPolicy] and
///   sanitized with `includeParentEnvironment: false`), plus honest fallback;
/// - **Project Files (`ProjectScan`)**: browsable repository file tree powered
///   by [ProjectScanSource] (`IoProjectScanSource` on Desktop) with search
///   filtering and file/folder/warning stats, and honest unsupported notice on
///   Web;
/// - **Write to Repo**: preview-before-write diff, `MutationPlan` basis guard,
///   and reversible Undo Last Write journal.
class DevWorkspaceTerminalDrawer extends ConsumerStatefulWidget {
  final WorkspaceDevFramework framework;
  final String generatedCode;
  final VoidCallback onClose;

  /// Optional factory seam for injecting a custom/fake [TerminalSession] in tests.
  final TerminalSession Function()? terminalSessionFactory;

  /// Optional [ProjectScanSource] seam for tests; defaults to
  /// [createProjectScanSource].
  final ProjectScanSource? projectScanSource;

  /// Optional platform support override for tests; defaults to
  /// [DevLocalWorkspaceBridge.isSupported].
  final bool? isWorkspaceSupportedOverride;

  const DevWorkspaceTerminalDrawer({
    super.key,
    required this.framework,
    required this.generatedCode,
    required this.onClose,
    this.terminalSessionFactory,
    this.projectScanSource,
    this.isWorkspaceSupportedOverride,
  });

  @override
  ConsumerState<DevWorkspaceTerminalDrawer> createState() =>
      _DevWorkspaceTerminalDrawerState();
}

class _DevWorkspaceTerminalDrawerState
    extends ConsumerState<DevWorkspaceTerminalDrawer> {
  final _targetPathCtrl = TextEditingController();
  final _commandCtrl = TextEditingController(text: 'git status -sb');
  final _stdinCtrl = TextEditingController();
  final _scanFilterCtrl = TextEditingController();

  // Active tab: 0 = Terminal, 1 = Project Files (ProjectScan), 2 = Write to Repo
  int _activePane = 0;

  // Live streaming terminal state
  TerminalSession? _activeSession;
  StreamSubscription<String>? _sessionOutputSub;
  final StringBuffer _liveOutputBuf = StringBuffer();
  String? _liveCommandLine;
  int? _liveExitCode;
  int? _liveDurationMs;
  bool _runningCommand = false;
  final List<DevCommandRunResult> _history = [];

  // ProjectScan repo file tree state
  StreamSubscription<ProjectScanEvent>? _scanSub;
  String? _scannedRootPath;
  bool _scanningProject = false;
  bool _scanUnavailable = false;
  final List<ProjectScanEntry> _scanEntries = [];
  int _scanWarningCount = 0;
  String _scanFilterQuery = '';

  // MutationPlan-gated repo writer state
  DevFileWritePlan? _pendingPlan;
  MutationPlan<DevWritePlan>? _pendingMutationPlan;
  bool _writingFile = false;
  String? _statusError;

  bool get _isSupported =>
      widget.isWorkspaceSupportedOverride ??
      DevLocalWorkspaceBridge.isSupported;

  @override
  void initState() {
    super.initState();
    _targetPathCtrl.text = widget.framework.sampleFileName;
  }

  @override
  void didUpdateWidget(covariant DevWorkspaceTerminalDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.framework != widget.framework &&
        _targetPathCtrl.text == oldWidget.framework.sampleFileName) {
      _targetPathCtrl.text = widget.framework.sampleFileName;
    }
  }

  @override
  void dispose() {
    unawaited(_teardownActiveSession());
    unawaited(_scanSub?.cancel());
    _targetPathCtrl.dispose();
    _commandCtrl.dispose();
    _stdinCtrl.dispose();
    _scanFilterCtrl.dispose();
    super.dispose();
  }

  Future<void> _teardownActiveSession() async {
    final sub = _sessionOutputSub;
    _sessionOutputSub = null;
    await sub?.cancel();
    final session = _activeSession;
    _activeSession = null;
    if (session != null) {
      await session.dispose();
    }
  }

  Future<void> _pickWorkspaceFolder() async {
    if (!_isSupported) return;
    final picked = await FilePicker.getDirectoryPath(
      dialogTitle: 'Select Local Repository Root',
    );
    if (picked == null || picked.trim().isEmpty || !mounted) return;
    try {
      final profile = await DevLocalWorkspaceBridge.inspectWorkspace(picked);
      if (!mounted) return;
      ref.read(devLocalWorkspaceProfileProvider.notifier).state = profile;
      setState(() {
        _statusError = null;
        _pendingPlan = null;
        _pendingMutationPlan = null;
        _scannedRootPath = null;
        _scanEntries.clear();
        _scanWarningCount = 0;
        _scanUnavailable = false;
      });
      if (_activePane == 1) {
        _startProjectScan(profile.rootPath);
      }
      showUiToast(context, 'Linked workspace: ${profile.rootPath}');
    } catch (e) {
      if (mounted) {
        setState(() => _statusError = 'Could not inspect folder: $e');
      }
    }
  }

  void _startProjectScan(String rootPath) {
    unawaited(_scanSub?.cancel());
    setState(() {
      _scannedRootPath = rootPath;
      _scanningProject = true;
      _scanUnavailable = false;
      _scanEntries.clear();
      _scanWarningCount = 0;
    });

    final Stream<ProjectScanEvent> stream;
    if (!_isSupported && widget.projectScanSource == null) {
      stream = unsupportedProjectScan(rootPath);
    } else {
      final source = widget.projectScanSource ?? createProjectScanSource();
      stream = ProjectScanner(source).scan(rootPath);
    }

    _scanSub = stream.listen(
      (event) {
        if (!mounted) return;
        switch (event) {
          case ProjectScanSlice(entries: final chunk):
            setState(() {
              _scanEntries.addAll(chunk);
            });
          case ProjectScanWarningEvent():
            setState(() {
              _scanWarningCount++;
            });
          case ProjectScanCompleted(warningCount: final warnings):
            setState(() {
              _scanWarningCount = warnings;
              _scanningProject = false;
            });
          case ProjectScanUnavailable():
            setState(() {
              _scanUnavailable = true;
              _scanningProject = false;
            });
        }
      },
      onError: (_) {
        if (!mounted) return;
        setState(() {
          _scanningProject = false;
        });
      },
      onDone: () {
        if (!mounted) return;
        if (_scanningProject) {
          setState(() => _scanningProject = false);
        }
      },
    );
  }

  Future<void> _previewWrite(DevLocalWorkspaceProfile profile) async {
    try {
      final plan = await DevLocalWorkspaceBridge.planWrite(
        rootPath: profile.rootPath,
        relativePath: _targetPathCtrl.text.trim(),
        content: widget.generatedCode,
      );
      final mutationPlan = DevLocalWorkspaceBridge.buildWriteMutationPlan(plan);
      if (!mounted) return;
      setState(() {
        _pendingPlan = plan;
        _pendingMutationPlan = mutationPlan;
        _statusError = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _pendingPlan = null;
          _pendingMutationPlan = null;
          _statusError = e.toString();
        });
      }
    }
  }

  Future<void> _confirmWrite(DevLocalWorkspaceProfile profile) async {
    final plan = _pendingPlan;
    final mutationPlan = _pendingMutationPlan;
    if (plan == null || mutationPlan == null) return;
    setState(() => _writingFile = true);
    try {
      final result = await DevLocalWorkspaceBridge.applyMutationPlan(
        mutationPlan,
        rootPath: profile.rootPath,
      );
      if (!mounted) return;
      switch (result) {
        case MutationApplyApplied<DevWritePlan, DevWriteUndoEntry>():
          setState(() {
            _pendingPlan = null;
            _pendingMutationPlan = null;
            _statusError = null;
          });
          showUiToast(context, 'Wrote ${plan.relativePath}');
        case MutationApplyRejected<DevWritePlan, DevWriteUndoEntry>(
          reason: final reason,
          detail: final detail,
        ):
          setState(() {
            _statusError = detail ?? reason.userMessage;
          });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusError = 'Write failed: $e');
      }
    } finally {
      if (mounted) setState(() => _writingFile = false);
    }
  }

  Future<void> _undoLastWrite() async {
    setState(() => _writingFile = true);
    try {
      final undone = await DevLocalWorkspaceBridge.undoLastWrite();
      if (!mounted) return;
      if (undone == null) {
        showUiToast(context, 'No recent writes to undo');
      } else {
        setState(() => _statusError = null);
        showUiToast(
          context,
          undone.existedBefore
              ? 'Restored ${undone.relativePath}'
              : 'Removed newly created ${undone.relativePath}',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusError = 'Undo failed: $e');
      }
    } finally {
      if (mounted) setState(() => _writingFile = false);
    }
  }

  Future<void> _runCommand(
    DevLocalWorkspaceProfile profile,
    String command,
  ) async {
    if (_runningCommand) return;
    final parsed = DevCommandPolicy.parseCommand(command);
    if (parsed.error != null || parsed.executable == null) {
      final rejected = DevCommandRunResult(
        commandLine: command,
        exitCode: 2,
        stdout: '',
        stderr: parsed.error ?? 'Invalid command.',
        durationMs: 0,
      );
      setState(() {
        _liveCommandLine = command;
        _liveExitCode = 2;
        _liveDurationMs = 0;
        _liveOutputBuf
          ..clear()
          ..write(rejected.stderr);
        _history.insert(0, rejected);
        if (_history.length > 20) _history.removeLast();
      });
      return;
    }

    await _teardownActiveSession();
    final sw = Stopwatch()..start();
    final session = (widget.terminalSessionFactory ?? createTerminalSession)();

    setState(() {
      _activeSession = session;
      _runningCommand = true;
      _statusError = null;
      _liveCommandLine = command.trim();
      _liveExitCode = null;
      _liveDurationMs = null;
      _liveOutputBuf.clear();
    });

    _sessionOutputSub = session.output.listen((chunk) {
      if (!mounted || !identical(_activeSession, session)) return;
      setState(() {
        _liveOutputBuf.write(chunk);
      });
    });

    try {
      await session.spawn(
        TerminalSpawnRequest(
          shell: command.trim(),
          workingDirectory: profile.rootPath,
          size: const TerminalSize(cols: 120, rows: 24),
        ),
      );
    } on TerminalException catch (error) {
      await _teardownActiveSession();
      if (error.failure == TerminalFailureKind.unsupportedPlatform) {
        // Honest fallback to the one-shot runner when interactive streaming
        // is unsupported on the current host.
        await _runOneShotFallback(profile, command);
        return;
      }
      sw.stop();
      if (!mounted) return;
      final failed = DevCommandRunResult(
        commandLine: command,
        exitCode: 1,
        stdout: '',
        stderr: error.message,
        durationMs: sw.elapsedMilliseconds,
      );
      setState(() {
        _runningCommand = false;
        _liveExitCode = 1;
        _liveDurationMs = sw.elapsedMilliseconds;
        _liveOutputBuf
          ..clear()
          ..write(error.message);
        _history.insert(0, failed);
        if (_history.length > 20) _history.removeLast();
      });
      return;
    }

    final exitFuture = DevLocalWorkspaceBridge.watchTerminalExit(session);
    if (exitFuture != null) {
      unawaited(
        exitFuture.then((code) async {
          sw.stop();
          if (!mounted || !identical(_activeSession, session)) return;
          final output = _liveOutputBuf.toString();
          final result = DevCommandRunResult(
            commandLine: command.trim(),
            exitCode: code,
            stdout: output,
            stderr: '',
            durationMs: sw.elapsedMilliseconds,
          );
          await _teardownActiveSession();
          if (!mounted) return;
          setState(() {
            _runningCommand = false;
            _liveExitCode = code;
            _liveDurationMs = sw.elapsedMilliseconds;
            _history.insert(0, result);
            if (_history.length > 20) _history.removeLast();
          });
        }),
      );
    }
  }

  Future<void> _runOneShotFallback(
    DevLocalWorkspaceProfile profile,
    String command,
  ) async {
    try {
      final result = await DevLocalWorkspaceBridge.runCommand(
        workingDirectory: profile.rootPath,
        rawCommand: command,
      );
      if (!mounted) return;
      setState(() {
        _runningCommand = false;
        _liveCommandLine = result.commandLine;
        _liveExitCode = result.exitCode;
        _liveDurationMs = result.durationMs;
        _liveOutputBuf
          ..clear()
          ..write(result.stdout);
        if (result.stderr.isNotEmpty) {
          if (_liveOutputBuf.isNotEmpty) _liveOutputBuf.writeln();
          _liveOutputBuf.write(result.stderr);
        }
        _history.insert(0, result);
        if (_history.length > 20) _history.removeLast();
      });
    } finally {
      if (mounted && _runningCommand) {
        setState(() => _runningCommand = false);
      }
    }
  }

  Future<void> _killActiveSession() async {
    final session = _activeSession;
    final sub = _sessionOutputSub;
    _activeSession = null;
    _sessionOutputSub = null;
    setState(() {
      _runningCommand = false;
      _liveExitCode ??= -1;
      if (_liveOutputBuf.isNotEmpty &&
          !_liveOutputBuf.toString().endsWith('\n')) {
        _liveOutputBuf.writeln();
      }
      _liveOutputBuf.write('[Process terminated]');
    });
    if (session != null) {
      await session.kill();
    }
    await sub?.cancel();
    if (session != null) {
      await session.dispose();
    }
  }

  Future<void> _sendStdin() async {
    final session = _activeSession;
    if (session == null || !session.isAlive) return;
    final text = _stdinCtrl.text;
    _stdinCtrl.clear();
    try {
      await session.write('$text\n');
    } on TerminalException catch (error) {
      if (!mounted) return;
      setState(() {
        _liveOutputBuf.writeln('\n[stdin error: ${error.message}]');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final profile = ref.watch(devLocalWorkspaceProfileProvider);
    final supported = _isSupported;

    if (supported &&
        profile != null &&
        _activePane == 1 &&
        _scannedRootPath != profile.rootPath &&
        !_scanningProject) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _activePane == 1 &&
            _scannedRootPath != profile.rootPath) {
          _startProjectScan(profile.rootPath);
        }
      });
    }

    return Container(
      key: const ValueKey('dev-workspace-terminal-drawer'),
      height: 272,
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header strip
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            child: Row(
              children: [
                Icon(LucideIcons.terminal, size: 14, color: tokens.success),
                const SizedBox(width: 6),
                Text(
                  'DEV WORKSPACE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w700,
                    letterSpacing: AppTypography.overlineTracking,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                DevChoiceChip(
                  key: const ValueKey('dev-drawer-tab-terminal'),
                  label: 'Terminal',
                  selected: _activePane == 0,
                  accentColor: tokens.success,
                  onTap: () => setState(() => _activePane = 0),
                ),
                const SizedBox(width: 4),
                DevChoiceChip(
                  key: const ValueKey('dev-drawer-tab-files'),
                  label: 'Project Files',
                  selected: _activePane == 1,
                  accentColor: tokens.success,
                  onTap: () {
                    setState(() => _activePane = 1);
                    if (supported &&
                        profile != null &&
                        _scannedRootPath != profile.rootPath) {
                      _startProjectScan(profile.rootPath);
                    }
                  },
                ),
                const SizedBox(width: 4),
                DevChoiceChip(
                  key: const ValueKey('dev-drawer-tab-writer'),
                  label: 'Write to Repo',
                  selected: _activePane == 2,
                  accentColor: tokens.success,
                  onTap: () => setState(() => _activePane = 2),
                ),
                const SizedBox(width: AppSpacing.sm),
                if (supported)
                  UiButton(
                    key: const ValueKey('dev-workspace-pick-folder'),
                    size: UiButtonSize.sm,
                    variant: UiButtonVariant.outline,
                    onPressed: _pickWorkspaceFolder,
                    prefix: const Icon(LucideIcons.folderOpen, size: 13),
                    child: Text(
                      profile == null ? 'Link Repo Folder' : 'Change Folder',
                    ),
                  ),
                if (profile != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      profile.rootPath,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.mono(
                        context,
                        fontSize: 10.5,
                        color: tokens.textMuted,
                      ),
                    ),
                  ),
                  if (profile.detectedFramework != null &&
                      profile.detectedFramework != widget.framework) ...[
                    const SizedBox(width: AppSpacing.xs),
                    DevChoiceChip(
                      label: 'Use ${profile.detectedFramework!.label}',
                      selected: false,
                      accentColor: tokens.accent,
                      onTap: () {
                        ref.read(workspaceDevFrameworkProvider.notifier).state =
                            profile.detectedFramework!;
                        showUiToast(
                          context,
                          'Switched target to ${profile.detectedFramework!.label}',
                        );
                      },
                    ),
                  ],
                ] else
                  const Spacer(),
                UiIconButton(
                  key: const ValueKey('dev-drawer-close'),
                  icon: LucideIcons.x,
                  tooltip: 'Close Dev Workspace drawer',
                  size: UiButtonSize.sm,
                  onPressed: widget.onClose,
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            thickness: AppBorder.thin,
            color: tokens.panelBorder,
          ),
          Expanded(
            child: !supported
                ? _buildWebNotice(context, tokens)
                : profile == null
                ? _buildUnlinkedState(context, tokens)
                : switch (_activePane) {
                    0 => _buildTerminalPane(context, tokens, profile),
                    1 => _buildProjectFilesPane(context, tokens, profile),
                    _ => _buildRepoWriterPane(context, tokens, profile),
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildWebNotice(BuildContext context, AppTokens tokens) {
    final copy = _activePane == 1
        ? 'Repository file scanning (ProjectScan) requires the Desktop app (Windows, macOS, or Linux) because browsers cannot enumerate local filesystem trees.'
        : 'Local repository sync and streaming terminal require the Desktop app (Windows, macOS, or Linux). In Web mode, use Save File or Export ZIP Bundle in Dev Studio.';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Text(
          key: const ValueKey('dev-drawer-web-unsupported'),
          copy,
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
        ),
      ),
    );
  }

  Widget _buildUnlinkedState(BuildContext context, AppTokens tokens) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Link a local repository folder to auto-detect your framework, browse ProjectScan files, preview diffs before writing, and stream allowlisted dev commands.',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
            const SizedBox(height: AppSpacing.sm),
            UiButton(
              size: UiButtonSize.sm,
              onPressed: _pickWorkspaceFolder,
              prefix: const Icon(LucideIcons.folderOpen, size: 14),
              child: const Text('Select Local Repo Folder'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTerminalPane(
    BuildContext context,
    AppTokens tokens,
    DevLocalWorkspaceProfile profile,
  ) {
    const presets = [
      'git status -sb',
      'flutter analyze --no-pub',
      'dart format --output=none --set-exit-if-changed lib',
      'npm run lint',
    ];
    final hasOutput = _liveCommandLine != null;
    final outputText = _liveOutputBuf.toString();
    final isLiveRunning = _runningCommand && (_activeSession?.isAlive ?? false);
    final headerSuffix = _runningCommand
        ? 'running...'
        : 'exit ${_liveExitCode ?? 0}'
              '${_liveDurationMs != null ? ' · ${_liveDurationMs}ms' : ''}';
    final isErrorExit = !_runningCommand && (_liveExitCode ?? 0) != 0;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('dev-terminal-command-input'),
                  controller: _commandCtrl,
                  onSubmitted: (cmd) => _runCommand(profile, cmd),
                  style: AppTypography.mono(
                    context,
                    fontSize: 11.5,
                    color: tokens.text,
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText:
                        'Allowlisted command (flutter, dart, npm, git, node, python, cargo)',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              UiButton(
                key: const ValueKey('dev-terminal-run-btn'),
                size: UiButtonSize.sm,
                onPressed: _runningCommand
                    ? null
                    : () => _runCommand(profile, _commandCtrl.text),
                prefix: _runningCommand
                    ? const UiProgressIndicator(
                        semanticsLabel: 'Running command',
                      )
                    : const Icon(LucideIcons.play, size: 13),
                child: Text(_runningCommand ? 'Running...' : 'Run'),
              ),
              if (_runningCommand) ...[
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('dev-terminal-kill-btn'),
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.outline,
                  onPressed: _killActiveSession,
                  prefix: Icon(
                    LucideIcons.square,
                    size: 12,
                    color: tokens.danger,
                  ),
                  child: const Text('Stop'),
                ),
              ],
              if (hasOutput) ...[
                const SizedBox(width: AppSpacing.xs),
                UiIconButton(
                  icon: LucideIcons.copy,
                  tooltip: 'Copy command output',
                  size: UiButtonSize.sm,
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: outputText.trim()));
                    showUiToast(context, 'Command output copied');
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final cmd in presets) ...[
                  DevChoiceChip(
                    label: cmd,
                    selected: false,
                    onTap: _runningCommand
                        ? null
                        : () {
                            _commandCtrl.text = cmd;
                            _runCommand(profile, cmd);
                          },
                  ),
                  const SizedBox(width: 4),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: !hasOutput
                  ? Text(
                      'Ready in ${profile.rootPath} · Signals: ${profile.detectedSignals.isEmpty ? 'Generic repo' : profile.detectedSignals.join(', ')}',
                      style: AppTypography.mono(
                        context,
                        fontSize: 11,
                        color: tokens.textMuted,
                      ),
                    )
                  : SingleChildScrollView(
                      child: SelectableText(
                        key: const ValueKey('dev-terminal-live-output'),
                        '\$ $_liveCommandLine  ($headerSuffix)\n$outputText',
                        style: AppTypography.mono(
                          context,
                          fontSize: 11,
                          color: isErrorExit ? tokens.danger : tokens.text,
                        ),
                      ),
                    ),
            ),
          ),
          if (isLiveRunning) ...[
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('dev-terminal-stdin-input'),
                    controller: _stdinCtrl,
                    onSubmitted: (_) => _sendStdin(),
                    style: AppTypography.mono(
                      context,
                      fontSize: 11,
                      color: tokens.text,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Send stdin line to running process...',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('dev-terminal-stdin-send-btn'),
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.outline,
                  onPressed: _sendStdin,
                  child: const Text('Send'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProjectFilesPane(
    BuildContext context,
    AppTokens tokens,
    DevLocalWorkspaceProfile profile,
  ) {
    if (_scanUnavailable) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Text(
            key: const ValueKey('dev-project-scan-unavailable'),
            'ProjectScan is unavailable on this platform.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          ),
        ),
      );
    }

    final query = _scanFilterQuery.trim().toLowerCase();
    final filtered = query.isEmpty
        ? _scanEntries
        : _scanEntries
              .where((e) => e.path.toLowerCase().contains(query))
              .toList(growable: false);
    final fileCount = _scanEntries.where((e) => !e.isDirectory).length;
    final dirCount = _scanEntries.where((e) => e.isDirectory).length;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('dev-project-scan-search'),
                  controller: _scanFilterCtrl,
                  onChanged: (value) =>
                      setState(() => _scanFilterQuery = value),
                  style: AppTypography.mono(
                    context,
                    fontSize: 11.5,
                    color: tokens.text,
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Filter repository files (ProjectScan)...',
                    prefixIcon: Icon(LucideIcons.search, size: 13),
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Container(
                key: const ValueKey('dev-project-scan-stats'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Text(
                  _scanningProject
                      ? 'Scanning... $fileCount files'
                      : '$fileCount files · $dirCount dirs'
                            '${_scanWarningCount > 0 ? ' · $_scanWarningCount warn' : ''}',
                  style:
                      AppTypography.mono(
                        context,
                        fontSize: 10.5,
                        color: tokens.textMuted,
                      ).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              UiIconButton(
                key: const ValueKey('dev-project-scan-refresh'),
                icon: LucideIcons.refreshCw,
                tooltip: 'Rescan repository files',
                size: UiButtonSize.sm,
                onPressed: () => _startProjectScan(profile.rootPath),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        _scanningProject
                            ? 'Scanning ${profile.rootPath}...'
                            : (query.isEmpty
                                  ? 'No files discovered in ${profile.rootPath}.'
                                  : 'No files matching "$query".'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    )
                  : ListView.builder(
                      key: const ValueKey('dev-project-scan-tree'),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final entry = filtered[index];
                        final indent = ((entry.depth - 1).clamp(0, 8)) * 12.0;
                        final basename = entry.path.contains('/')
                            ? entry.path.split('/').last
                            : entry.path;
                        return InkWell(
                          onTap: entry.isDirectory
                              ? null
                              : () {
                                  _targetPathCtrl.text = entry.path;
                                  setState(() => _activePane = 2);
                                },
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              AppSpacing.sm + indent,
                              3,
                              AppSpacing.sm,
                              3,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  entry.isDirectory
                                      ? LucideIcons.folder
                                      : LucideIcons.fileCode,
                                  size: 13,
                                  color: entry.isDirectory
                                      ? tokens.accent
                                      : tokens.textMuted,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    query.isEmpty ? basename : entry.path,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.mono(
                                      context,
                                      fontSize: 11,
                                      color: entry.isDirectory
                                          ? tokens.text
                                          : tokens.textMuted,
                                    ),
                                  ),
                                ),
                                if (!entry.isDirectory)
                                  Text(
                                    _formatBytes(entry.sizeBytes),
                                    style:
                                        AppTypography.mono(
                                          context,
                                          fontSize: 10,
                                          color: tokens.textMuted,
                                        ).copyWith(
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '${bytes}B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)}KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
  }

  Widget _buildRepoWriterPane(
    BuildContext context,
    AppTokens tokens,
    DevLocalWorkspaceProfile profile,
  ) {
    final canUndo = DevLocalWorkspaceBridge.undoJournal.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('dev-repo-write-path-input'),
                  controller: _targetPathCtrl,
                  style: AppTypography.mono(
                    context,
                    fontSize: 11.5,
                    color: tokens.text,
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText:
                        'Relative target path (e.g. lib/widgets/card.dart)',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              UiButton(
                key: const ValueKey('dev-repo-preview-diff-btn'),
                size: UiButtonSize.sm,
                variant: UiButtonVariant.outline,
                onPressed: () => _previewWrite(profile),
                child: const Text('Preview Diff'),
              ),
              if (_pendingPlan != null) ...[
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('dev-repo-confirm-write-btn'),
                  size: UiButtonSize.sm,
                  onPressed: _writingFile ? null : () => _confirmWrite(profile),
                  child: Text(_writingFile ? 'Writing...' : 'Confirm Write'),
                ),
              ],
              if (canUndo) ...[
                const SizedBox(width: AppSpacing.xs),
                UiButton(
                  key: const ValueKey('dev-repo-undo-write-btn'),
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.outline,
                  onPressed: _writingFile ? null : _undoLastWrite,
                  prefix: const Icon(LucideIcons.rotateCcw, size: 13),
                  child: const Text('Undo Write'),
                ),
              ],
            ],
          ),
          if (_statusError != null) ...[
            const SizedBox(height: 4),
            Text(
              _statusError!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.danger),
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: _pendingPlan == null
                ? Center(
                    child: Text(
                      'Click Preview Diff to inspect exact line changes before writing into ${profile.rootPath}.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                    ),
                  )
                : DevCodeDiffView(
                    lines: _pendingPlan!.diffLines,
                    maxHeight: 160,
                  ),
          ),
        ],
      ),
    );
  }
}
