import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/features/canvas/domain/command_palette.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/home/state/home_provider.dart';
import 'package:varian/features/search/search_service.dart';

enum SearchDialogMode { canvas, commands }

class SearchDialog extends ConsumerStatefulWidget {
  final void Function(String nodeId)? onSelectNode;
  final List<CanvasCommandDescriptor> commands;
  final List<String> recentToolIds;
  final ValueChanged<String>? onSelectCommand;
  final SearchDialogMode initialMode;

  const SearchDialog({
    super.key,
    this.onSelectNode,
    this.commands = const [],
    this.recentToolIds = const [],
    this.onSelectCommand,
    this.initialMode = SearchDialogMode.canvas,
  });

  @override
  ConsumerState<SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends ConsumerState<SearchDialog> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _dialogFocusNode = FocusNode();
  final FocusNode _queryFocusNode = FocusNode();
  String _query = '';
  late SearchDialogMode _mode;
  int _selectedCommandIndex = 0;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !ref.read(homeProjectsProvider).isLoading) return;
      unawaited(ref.read(homeProjectsProvider.notifier).loadProjects());
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _dialogFocusNode.dispose();
    _queryFocusNode.dispose();
    super.dispose();
  }

  List<CanvasCommandDescriptor> get _commandResults {
    final matches = widget.commands
        .where((command) => command.enabled && command.matches(_query))
        .toList(growable: false);
    final sorted = [...matches]
      ..sort((a, b) {
        final score = b.score(_query).compareTo(a.score(_query));
        if (score != 0) return score;
        if (_query.trim().isEmpty) {
          final aRecent = _recentToolIndex(a);
          final bRecent = _recentToolIndex(b);
          if (aRecent != bRecent) return aRecent.compareTo(bRecent);
        }
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    return sorted;
  }

  int _recentToolIndex(CanvasCommandDescriptor command) {
    if (!command.id.startsWith('tool.')) return 1000;
    final toolId = command.id.substring('tool.'.length);
    final index = widget.recentToolIds.indexOf(toolId);
    return index < 0 ? 999 : index;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    if (_mode != SearchDialogMode.commands) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _moveCommandSelection(1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _moveCommandSelection(-1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter) {
      _selectCurrentCommand();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _moveCommandSelection(int delta) {
    final results = _commandResults;
    if (results.isEmpty) return;
    setState(() {
      _selectedCommandIndex = (_selectedCommandIndex + delta).clamp(
        0,
        results.length - 1,
      );
    });
  }

  void _selectCurrentCommand() {
    final results = _commandResults;
    if (results.isEmpty) return;
    _selectCommand(results[_selectedCommandIndex.clamp(0, results.length - 1)]);
  }

  void _selectCommand(CanvasCommandDescriptor command) {
    final onSelectCommand = widget.onSelectCommand;
    if (onSelectCommand == null) return;
    Navigator.of(context).pop();
    onSelectCommand(command.id);
  }

  void _setMode(SearchDialogMode mode) {
    setState(() {
      _mode = mode;
      _selectedCommandIndex = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _queryFocusNode.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final nodes = ref.watch(documentNodesProvider);
    final projectState = ref.watch(homeProjectsProvider);
    final projects = projectState.value ?? [];
    final nodeResults = SearchService.searchNodes(nodes, _query);
    final projectResults = projects.where((p) {
      return p.name.toLowerCase().contains(_query.trim().toLowerCase());
    }).toList();
    final showModeToggle =
        widget.commands.isNotEmpty && widget.onSelectCommand != null;
    final commandMode = showModeToggle && _mode == SearchDialogMode.commands;
    final commandResults = _commandResults;
    final width = AppResponsive.dialogWidth(context, preferred: 420);
    final height = AppResponsive.dialogHeight(context, preferred: 468);
    final searchField = UiTextField(
      controller: _controller,
      focusNode: _queryFocusNode,
      label: commandMode
          ? 'Search tools and commands'
          : 'Search canvas objects and projects',
      hint: commandMode
          ? 'Search tools, commands, or shortcuts...'
          : 'Search canvas objects & projects...',
      prefix: Icon(
        commandMode ? LucideIcons.command : LucideIcons.search,
        size: 18,
      ),
      autofocus: true,
      onChanged: (value) => setState(() {
        _query = value;
        _selectedCommandIndex = 0;
      }),
    );

    return UiDialog(
      semanticsLabel: commandMode
          ? 'Search tools and commands'
          : 'Search canvas objects and projects',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 420,
        maxHeight: height,
      ),
      builder: (context, style) => SizedBox(
        width: width,
        height: height,
        child: Focus(
          focusNode: _dialogFocusNode,
          onKeyEvent: _onKey,
          child: Padding(
            padding: AppResponsive.dialogPadding(context),
            child: Column(
              children: [
                if (showModeToggle) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      SegmentedButton<SearchDialogMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: SearchDialogMode.canvas,
                            label: Text('Canvas'),
                          ),
                          ButtonSegment(
                            value: SearchDialogMode.commands,
                            label: Text('Tools'),
                          ),
                        ],
                        selected: {_mode},
                        onSelectionChanged: (selection) {
                          if (selection.isNotEmpty) _setMode(selection.first);
                        },
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      UiIconButton(
                        icon: LucideIcons.x,
                        tooltip: 'Close search',
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  searchField,
                ] else
                  Row(
                    children: [
                      Expanded(child: searchField),
                      const SizedBox(width: AppSpacing.sm),
                      UiIconButton(
                        icon: LucideIcons.x,
                        tooltip: 'Close search',
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                const SizedBox(height: AppSpacing.sm),
                Expanded(
                  child: commandMode
                      ? commandResults.isEmpty
                            ? const UiEmptyState(
                                icon: LucideIcons.search,
                                title: 'NO MATCHING TOOLS OR COMMANDS',
                                message:
                                    'Try a tool name, action, or shortcut.',
                              )
                            : ListView.builder(
                                itemCount: commandResults.length,
                                itemBuilder: (context, index) =>
                                    _commandTile(commandResults[index], index),
                              )
                      : _query.trim().isEmpty
                      ? const UiEmptyState(
                          icon: LucideIcons.search,
                          title: 'TYPE TO SEARCH',
                          message: 'Find canvas objects and project documents.',
                        )
                      : (nodeResults.isEmpty && projectResults.isEmpty)
                      ? UiEmptyState(
                          icon: LucideIcons.search,
                          title: 'NO RESULTS',
                          message: 'Try another search term.',
                          action: projectState.hasError
                              ? UiButton(
                                  variant: UiButtonVariant.outline,
                                  onPressed: () => ref
                                      .read(homeProjectsProvider.notifier)
                                      .loadProjects(),
                                  child: const Text('Retry projects'),
                                )
                              : null,
                        )
                      : ListView(
                          children: [
                            if (projectResults.isNotEmpty) ...[
                              _sectionHeader('PROJECTS'),
                              ...projectResults.map(_projectTile),
                            ],
                            if (nodeResults.isNotEmpty) ...[
                              _sectionHeader('CANVAS OBJECTS'),
                              ...nodeResults.map(_nodeTile),
                            ],
                          ],
                        ),
                ),
                if (commandMode) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '↑ ↓ Navigate   Enter Select   Esc Close',
                    textAlign: TextAlign.right,
                    style: AppTypography.mono(
                      context,
                      fontSize: AppTypography.metadataSize,
                      color: context.appTokens.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _commandTile(CanvasCommandDescriptor command, int index) {
    final tokens = context.appTokens;
    final selected = index == _selectedCommandIndex;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Semantics(
        container: true,
        button: true,
        selected: selected,
        label: command.title,
        hint: command.description,
        onTap: () => _selectCommand(command),
        child: ExcludeSemantics(
          child: AppInteractiveRow(
            selected: selected,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            onTap: () => _selectCommand(command),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  _iconFor(command.category),
                  size: 17,
                  color: selected ? tokens.text : tokens.textMuted,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        command.title,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: tokens.text,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                      Text(
                        command.description,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (command.shortcut != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  AppKeycap(command.shortcut!),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _iconFor(CanvasCommandCategory category) {
    return switch (category) {
      CanvasCommandCategory.navigation => LucideIcons.navigation,
      CanvasCommandCategory.create => LucideIcons.squarePlus,
      CanvasCommandCategory.edit => LucideIcons.pencil,
      CanvasCommandCategory.arrange => LucideIcons.gitBranch,
      CanvasCommandCategory.view => LucideIcons.eye,
      CanvasCommandCategory.history => LucideIcons.clock,
      CanvasCommandCategory.review => LucideIcons.messageSquareText,
      CanvasCommandCategory.export => LucideIcons.arrowUpToLine,
    };
  }

  Widget _sectionHeader(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.xs,
      AppSpacing.sm,
      AppSpacing.xs,
      AppSpacing.xs,
    ),
    child: UiSectionHeader(title: label),
  );

  Widget _projectTile(LocalProjectMetadata project) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
      child: AppInteractiveRow(
        onTap: () => Navigator.pop(context),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Icon(LucideIcons.folder, size: 17, color: tokens.textMuted),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    project.name,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    'Project',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _nodeTile(SearchResult result) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
      child: AppInteractiveRow(
        onTap: () {
          final nodeId = result.nodeId;
          if (nodeId == null) return;
          widget.onSelectNode?.call(nodeId);
          Navigator.pop(context);
        },
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Icon(result.icon, size: 17, color: result.color),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result.title,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    result.subtitle,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
