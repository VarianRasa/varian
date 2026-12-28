import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../app/theme.dart';
import '../../../app/widgets/ui_primitives.dart';
import '../../canvas/state/workspace_studio_provider.dart';
import '../data/dev_local_workspace_bridge.dart';
import '../state/dev_studio_provider.dart';
import 'dev_code_view.dart';
import 'dev_studio_tabs_secondary.dart';

/// Embedded bottom Dev Terminal & Local Repo Writer drawer inside Dev Studio.
///
/// On Desktop (Windows/macOS/Linux): links a real repository folder, detects
/// stack (`pubspec.yaml`, `package.json`, `Package.swift`, Gradle), previews
/// file diffs before atomic write, and runs allowlisted dev commands through
/// Varian's sanitized process spawner (`includeParentEnvironment: false`).
/// On Web: clearly reports the browser filesystem boundary and directs users
/// to File Export / ZIP Bundle without placebo actions.
class DevWorkspaceTerminalDrawer extends ConsumerStatefulWidget {
  final WorkspaceDevFramework framework;
  final String generatedCode;
  final VoidCallback onClose;

  const DevWorkspaceTerminalDrawer({
    super.key,
    required this.framework,
    required this.generatedCode,
    required this.onClose,
  });

  @override
  ConsumerState<DevWorkspaceTerminalDrawer> createState() =>
      _DevWorkspaceTerminalDrawerState();
}

class _DevWorkspaceTerminalDrawerState
    extends ConsumerState<DevWorkspaceTerminalDrawer> {
  final _targetPathCtrl = TextEditingController();
  final _commandCtrl = TextEditingController(text: 'git status -sb');
  DevFileWritePlan? _pendingPlan;
  bool _runningCommand = false;
  bool _writingFile = false;
  String? _statusError;
  final List<DevCommandRunResult> _history = [];
  int _activePane = 0; // 0 = Terminal Runner, 1 = Write to Repo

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
    _targetPathCtrl.dispose();
    _commandCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickWorkspaceFolder() async {
    if (!DevLocalWorkspaceBridge.isSupported) return;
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
      });
      showUiToast(context, 'Linked workspace: ${profile.rootPath}');
    } catch (e) {
      if (mounted) {
        setState(() => _statusError = 'Could not inspect folder: $e');
      }
    }
  }

  Future<void> _previewWrite(DevLocalWorkspaceProfile profile) async {
    try {
      final plan = await DevLocalWorkspaceBridge.planWrite(
        rootPath: profile.rootPath,
        relativePath: _targetPathCtrl.text.trim(),
        content: widget.generatedCode,
      );
      if (!mounted) return;
      setState(() {
        _pendingPlan = plan;
        _statusError = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _pendingPlan = null;
          _statusError = e.toString();
        });
      }
    }
  }

  Future<void> _confirmWrite() async {
    final plan = _pendingPlan;
    if (plan == null) return;
    setState(() => _writingFile = true);
    try {
      await DevLocalWorkspaceBridge.applyWrite(plan);
      if (!mounted) return;
      setState(() {
        _pendingPlan = null;
        _statusError = null;
      });
      showUiToast(context, 'Wrote ${plan.relativePath}');
    } catch (e) {
      if (mounted) {
        setState(() => _statusError = 'Write failed: $e');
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
    setState(() {
      _runningCommand = true;
      _statusError = null;
    });
    try {
      final result = await DevLocalWorkspaceBridge.runCommand(
        workingDirectory: profile.rootPath,
        rawCommand: command,
      );
      if (!mounted) return;
      setState(() {
        _history.insert(0, result);
        if (_history.length > 20) _history.removeLast();
      });
    } finally {
      if (mounted) setState(() => _runningCommand = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final profile = ref.watch(devLocalWorkspaceProfileProvider);
    final supported = DevLocalWorkspaceBridge.isSupported;

    return Container(
      key: const ValueKey('dev-workspace-terminal-drawer'),
      height: 256,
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
                  key: const ValueKey('dev-drawer-tab-writer'),
                  label: 'Write to Repo',
                  selected: _activePane == 1,
                  accentColor: tokens.success,
                  onTap: () => setState(() => _activePane = 1),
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
                : (_activePane == 0
                      ? _buildTerminalPane(context, tokens, profile)
                      : _buildRepoWriterPane(context, tokens, profile)),
          ),
        ],
      ),
    );
  }

  Widget _buildWebNotice(BuildContext context, AppTokens tokens) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Text(
          'Local repository sync and shell command runner require the Desktop app (Windows, macOS, or Linux). In Web mode, use Save File or Export ZIP Bundle in Dev Studio.',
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
              'Link a local repository folder to auto-detect your framework, preview file diffs before writing, and run allowlisted dev checks.',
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
    final latest = _history.isEmpty ? null : _history.first;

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
              if (latest != null) ...[
                const SizedBox(width: AppSpacing.xs),
                UiIconButton(
                  icon: LucideIcons.copy,
                  tooltip: 'Copy command output',
                  size: UiButtonSize.sm,
                  onPressed: () {
                    final log = '${latest.stdout}\n${latest.stderr}'.trim();
                    Clipboard.setData(ClipboardData(text: log));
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
              child: latest == null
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
                        '\$ ${latest.commandLine}  (exit ${latest.exitCode} · ${latest.durationMs}ms)\n'
                        '${latest.stdout}${latest.stderr.isNotEmpty ? '\n${latest.stderr}' : ''}',
                        style: AppTypography.mono(
                          context,
                          fontSize: 11,
                          color: latest.ok ? tokens.text : tokens.danger,
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRepoWriterPane(
    BuildContext context,
    AppTokens tokens,
    DevLocalWorkspaceProfile profile,
  ) {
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
                  onPressed: _writingFile ? null : _confirmWrite,
                  child: Text(_writingFile ? 'Writing...' : 'Confirm Write'),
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
