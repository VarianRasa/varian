import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import '../../../../app/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../../../app/responsive.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../domain/command_palette.dart';

class CanvasCommandPalette extends StatefulWidget {
  final List<CanvasCommandDescriptor> commands;
  final List<String> recentToolIds;
  final ValueChanged<String> onSelected;
  final CanvasMultiStepPrompt? activeMultiStep;
  final ValueChanged<String>? onMultiStepSelected;
  final VoidCallback? onMultiStepBack;

  const CanvasCommandPalette({
    super.key,
    required this.commands,
    this.recentToolIds = const [],
    required this.onSelected,
    this.activeMultiStep,
    this.onMultiStepSelected,
    this.onMultiStepBack,
  });

  @override
  State<CanvasCommandPalette> createState() => _CanvasCommandPaletteState();
}

class _CanvasCommandPaletteState extends State<CanvasCommandPalette> {
  final _queryController = TextEditingController();
  final _focusNode = FocusNode();
  String _query = '';
  int _selectedIndex = 0;

  List<CanvasMultiStepOption> get _multiStepResults {
    final prompt = widget.activeMultiStep;
    if (prompt == null) return const [];
    return prompt.options
        .where((option) => option.matches(_query))
        .toList(growable: false);
  }

  List<CanvasCommandDescriptor> get _results {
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

  @override
  void initState() {
    super.initState();
    _queryController.addListener(() {
      if (!mounted) return;
      setState(() {
        _query = _queryController.text;
        _selectedIndex = 0;
      });
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void didUpdateWidget(covariant CanvasCommandPalette oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeMultiStep?.commandId !=
            widget.activeMultiStep?.commandId ||
        oldWidget.activeMultiStep?.stepTitle !=
            widget.activeMultiStep?.stepTitle) {
      _queryController.clear();
      _query = '';
      _selectedIndex = 0;
    }
  }

  @override
  void dispose() {
    _queryController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _selectMultiStepOption(CanvasMultiStepOption option) {
    final prompt = widget.activeMultiStep;
    if (prompt == null) return;
    if (widget.onMultiStepSelected != null) {
      widget.onMultiStepSelected!(option.id);
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
    widget.onSelected('${prompt.commandId}:${option.id}');
  }

  void _handleEscape() {
    if (widget.activeMultiStep != null && widget.onMultiStepBack != null) {
      _queryController.clear();
      widget.onMultiStepBack!();
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _selectCurrent() {
    if (widget.activeMultiStep != null) {
      final options = _multiStepResults;
      if (options.isEmpty) return;
      final index = _selectedIndex.clamp(0, options.length - 1);
      _selectMultiStepOption(options[index]);
      return;
    }
    final results = _results;
    if (results.isEmpty) return;
    final index = _selectedIndex.clamp(0, results.length - 1);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
    widget.onSelected(results[index].id);
  }

  void _moveSelection(int delta) {
    final count = widget.activeMultiStep != null
        ? _multiStepResults.length
        : _results.length;
    if (count == 0) return;
    setState(() {
      _selectedIndex = (_selectedIndex + delta).clamp(0, count - 1);
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _moveSelection(1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _moveSelection(-1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter) {
      _selectCurrent();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _handleEscape();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final multiStep = widget.activeMultiStep;
    final multiStepResults = _multiStepResults;
    final results = _results;
    final theme = Theme.of(context);
    final maxWidth = AppResponsive.dialogWidth(context, preferred: 680);
    final maxHeight = AppResponsive.dialogHeight(context, preferred: 620);
    return UiDialog(
      semanticsLabel: multiStep?.stepTitle ?? 'Command palette',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      builder: (dialogContext, style) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
        child: Focus(
          focusNode: _focusNode,
          onKeyEvent: _onKey,
          child: Padding(
            padding: AppResponsive.dialogPadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (multiStep != null &&
                        widget.onMultiStepBack != null) ...[
                      UiPressable(
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        onTap: _handleEscape,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: context.appTokens.panel,
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
                            border: Border.all(
                              color: context.appTokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            LucideIcons.chevronLeft,
                            size: 15,
                            color: context.appTokens.text,
                          ),
                        ),
                      ),
                    ] else ...[
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: context.appTokens.panel,
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          border: Border.all(
                            color: context.appTokens.panelBorder,
                            width: AppBorder.thin,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          LucideIcons.code,
                          size: 15,
                          color: context.appTokens.text,
                        ),
                      ),
                    ],
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        multiStep?.stepTitle ?? 'COMMAND PALETTE',
                        style: style.titleTextStyle.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    AppKeycap(multiStep != null ? 'Esc Back' : 'Esc'),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                UiTextField(
                  controller: _queryController,
                  autofocus: true,
                  label: multiStep != null
                      ? 'Filter options'
                      : 'Search commands',
                  hint: multiStep != null
                      ? 'Filter options...'
                      : 'Search commands, tools, or shortcuts',
                  prefix: const Icon(LucideIcons.search),
                ),
                const AppDivider(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                ),
                Expanded(
                  child: multiStep != null
                      ? (multiStepResults.isEmpty
                            ? const UiEmptyState(
                                icon: LucideIcons.search,
                                title: 'No matching options',
                                message: 'Try a different filter term.',
                              )
                            : ListView.builder(
                                itemCount: multiStepResults.length,
                                itemBuilder: (context, index) {
                                  final option = multiStepResults[index];
                                  final selected = index == _selectedIndex;
                                  final tokens = context.appTokens;
                                  return Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: AppSpacing.xs,
                                    ),
                                    child: Semantics(
                                      container: true,
                                      button: true,
                                      selected: selected,
                                      enabled: true,
                                      sortKey: OrdinalSortKey(index.toDouble()),
                                      label: option.label,
                                      hint: option.subtitle,
                                      onTap: () =>
                                          _selectMultiStepOption(option),
                                      child: ExcludeSemantics(
                                        child: AppInteractiveRow(
                                          selected: selected,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: AppSpacing.md,
                                            vertical: AppSpacing.sm,
                                          ),
                                          onTap: () =>
                                              _selectMultiStepOption(option),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            children: [
                                              Icon(
                                                LucideIcons.chevronRight,
                                                size: 17,
                                                color: selected
                                                    ? tokens.text
                                                    : tokens.textMuted,
                                              ),
                                              const SizedBox(
                                                width: AppSpacing.md,
                                              ),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      option.label,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: theme
                                                          .textTheme
                                                          .bodyMedium
                                                          ?.copyWith(
                                                            color: tokens.text,
                                                            fontWeight: selected
                                                                ? FontWeight
                                                                      .w600
                                                                : FontWeight
                                                                      .w500,
                                                          ),
                                                    ),
                                                    if (option.subtitle !=
                                                        null) ...[
                                                      Text(
                                                        option.subtitle!,
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: theme
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              color: tokens
                                                                  .textMuted,
                                                            ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ))
                      : results.isEmpty
                      ? const UiEmptyState(
                          icon: LucideIcons.search,
                          title: 'No matching commands',
                          message: 'Try a tool name, action, or shortcut.',
                        )
                      : ListView.builder(
                          itemCount: results.length,
                          itemBuilder: (context, index) {
                            final command = results[index];
                            final selected = index == _selectedIndex;
                            final tokens = context.appTokens;
                            return Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.xs,
                              ),
                              child: Semantics(
                                container: true,
                                button: true,
                                selected: selected,
                                enabled: command.enabled,
                                sortKey: OrdinalSortKey(index.toDouble()),
                                label: command.title,
                                hint: command.shortcut == null
                                    ? command.description
                                    : '${command.description} Shortcut ${command.shortcut}',
                                onTap: command.enabled
                                    ? () {
                                        Navigator.of(dialogContext).pop();
                                        widget.onSelected(command.id);
                                      }
                                    : null,
                                child: ExcludeSemantics(
                                  child: AppInteractiveRow(
                                    selected: selected,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.md,
                                      vertical: AppSpacing.sm,
                                    ),
                                    onTap: () {
                                      Navigator.of(dialogContext).pop();
                                      widget.onSelected(command.id);
                                    },
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Icon(
                                          _iconFor(command.category),
                                          size: 17,
                                          color: selected
                                              ? tokens.text
                                              : tokens.textMuted,
                                        ),
                                        const SizedBox(width: AppSpacing.md),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Tooltip(
                                                message: command.title,
                                                child: Text(
                                                  command.title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        color: tokens.text,
                                                        fontWeight: selected
                                                            ? FontWeight.w600
                                                            : FontWeight.w500,
                                                      ),
                                                ),
                                              ),
                                              Tooltip(
                                                message: command.description,
                                                child: Text(
                                                  command.description,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: tokens.textMuted,
                                                      ),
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
                          },
                        ),
                ),
                const AppDivider(
                  padding: EdgeInsets.only(
                    top: AppSpacing.xs,
                    bottom: AppSpacing.sm,
                  ),
                ),
                Text(
                  multiStep != null
                      ? '↑ ↓ Navigate   Enter Select   Esc Back'
                      : '↑ ↓ Navigate   Enter Select   Esc Close',
                  textAlign: TextAlign.right,
                  style: AppTypography.mono(
                    context,
                    color: context.appTokens.textMuted,
                  ),
                ),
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
}
