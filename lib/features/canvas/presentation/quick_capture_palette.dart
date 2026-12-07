import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';

enum QuickCaptureAction {
  text,
  stickyNote,
  frame,
  rectangle,
  image,
  link,
  document,
  undo,
  redo,
  search,
}

class QuickCaptureCommand {
  final QuickCaptureAction action;
  final String label;
  final String description;
  final IconData icon;
  final String? shortcut;
  final bool enabled;

  const QuickCaptureCommand({
    required this.action,
    required this.label,
    required this.description,
    required this.icon,
    this.shortcut,
    this.enabled = true,
  });
}

class QuickCapturePalette extends StatefulWidget {
  final bool readOnly;
  final bool canUndo;
  final bool canRedo;
  final ValueChanged<QuickCaptureAction> onSelected;

  const QuickCapturePalette({
    super.key,
    required this.onSelected,
    this.readOnly = false,
    this.canUndo = true,
    this.canRedo = true,
  });

  @override
  State<QuickCapturePalette> createState() => _QuickCapturePaletteState();
}

class _QuickCapturePaletteState extends State<QuickCapturePalette> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  int _selectedIndex = 0;
  bool _closing = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<QuickCaptureCommand> get _commands {
    final safe = <QuickCaptureCommand>[
      const QuickCaptureCommand(
        action: QuickCaptureAction.search,
        label: 'Search canvas',
        description: 'Find canvas objects and projects',
        icon: LucideIcons.search,
        shortcut: 'Ctrl+F',
      ),
    ];
    if (widget.readOnly) return safe;

    return [
      const QuickCaptureCommand(
        action: QuickCaptureAction.text,
        label: 'Add text',
        description: 'Insert a text object at the viewport center',
        icon: LucideIcons.type,
        shortcut: 'T',
      ),
      const QuickCaptureCommand(
        action: QuickCaptureAction.stickyNote,
        label: 'Add sticky note',
        description: 'Insert a sticky note at the viewport center',
        icon: LucideIcons.fileText,
        shortcut: 'N',
      ),
      const QuickCaptureCommand(
        action: QuickCaptureAction.frame,
        label: 'Add frame',
        description: 'Insert a frame at the viewport center',
        icon: LucideIcons.focus,
        shortcut: 'F',
      ),
      const QuickCaptureCommand(
        action: QuickCaptureAction.rectangle,
        label: 'Add rectangle',
        description: 'Insert a rectangle at the viewport center',
        icon: LucideIcons.square,
        shortcut: 'R',
      ),
      const QuickCaptureCommand(
        action: QuickCaptureAction.image,
        label: 'Add image',
        description: 'Choose an image and place it at the viewport center',
        icon: LucideIcons.image,
        shortcut: 'I',
      ),
      const QuickCaptureCommand(
        action: QuickCaptureAction.link,
        label: 'Add link',
        description: 'Insert a link card at the viewport center',
        icon: LucideIcons.link,
      ),
      const QuickCaptureCommand(
        action: QuickCaptureAction.document,
        label: 'Add document',
        description: 'Insert a document at the viewport center',
        icon: LucideIcons.fileText,
      ),
      QuickCaptureCommand(
        action: QuickCaptureAction.undo,
        label: 'Undo',
        description: 'Undo the most recent canvas change',
        icon: LucideIcons.undo2,
        shortcut: 'Ctrl+Z',
        enabled: widget.canUndo,
      ),
      QuickCaptureCommand(
        action: QuickCaptureAction.redo,
        label: 'Redo',
        description: 'Redo the most recently undone canvas change',
        icon: LucideIcons.redo2,
        shortcut: 'Ctrl+Y',
        enabled: widget.canRedo,
      ),
      ...safe,
    ];
  }

  List<QuickCaptureCommand> get _filteredCommands {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return _commands;
    return _commands
        .where(
          (command) =>
              command.label.toLowerCase().contains(query) ||
              command.description.toLowerCase().contains(query) ||
              (command.shortcut?.toLowerCase().contains(query) ?? false),
        )
        .toList();
  }

  void _select(QuickCaptureCommand command) {
    if (_closing || !command.enabled) return;
    _closing = true;
    final action = command.action;
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onSelected(action);
    });
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  void _moveSelection(int delta) {
    final commands = _filteredCommands;
    if (commands.isEmpty) return;
    setState(() {
      _selectedIndex = (_selectedIndex + delta).clamp(0, commands.length - 1);
    });
  }

  void _activateSelected() {
    final commands = _filteredCommands;
    if (commands.isEmpty || _selectedIndex >= commands.length) return;
    _select(commands[_selectedIndex]);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _moveSelection(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _moveSelection(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      if (_filteredCommands.isNotEmpty) setState(() => _selectedIndex = 0);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      final count = _filteredCommands.length;
      if (count > 0) setState(() => _selectedIndex = count - 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter) {
      _activateSelected();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _close();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final commands = _filteredCommands;
    if (commands.isEmpty) _selectedIndex = 0;
    if (_selectedIndex >= commands.length && commands.isNotEmpty) {
      _selectedIndex = commands.length - 1;
    }

    final width = AppResponsive.dialogWidth(context, preferred: 480);
    final height = AppResponsive.dialogHeight(context, preferred: 520);

    return UiDialog(
      semanticsLabel: 'Quick capture command palette',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 480,
        maxHeight: 520,
      ),
      builder: (context, style) => Focus(
        onKeyEvent: _handleKeyEvent,
        child: SizedBox(
          width: width,
          height: height,
          child: Padding(
            padding: AppResponsive.dialogPadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: tokens.panel,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(
                          color: tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        LucideIcons.zap,
                        color: tokens.text,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'QUICK CAPTURE',
                        style: style.titleTextStyle.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    UiIconButton(
                      icon: LucideIcons.x,
                      tooltip: 'Close quick capture',
                      onPressed: _close,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                UiTextField(
                  controller: _searchController,
                  hint: 'Search commands...',
                  prefix: const Icon(LucideIcons.search),
                  autofocus: true,
                  onChanged: (value) => setState(() {
                    _query = value;
                    _selectedIndex = 0;
                  }),
                  onSubmitted: (_) => _activateSelected(),
                ),
                const AppDivider(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                ),
                Expanded(
                  child: commands.isEmpty
                      ? const UiEmptyState(
                          icon: LucideIcons.search,
                          title: 'NO COMMANDS',
                          message: 'Try another command name.',
                        )
                      : ListView.builder(
                          itemCount: commands.length,
                          itemBuilder: (context, index) {
                            final command = commands[index];
                            final selected = index == _selectedIndex;
                            final shortcut = command.shortcut;
                            return Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.xxs,
                              ),
                              child: Focus(
                                onFocusChange: (focused) {
                                  if (focused && mounted) {
                                    setState(() => _selectedIndex = index);
                                  }
                                },
                                canRequestFocus: command.enabled,
                                child: Semantics(
                                  container: true,
                                  button: true,
                                  selected: selected,
                                  enabled: command.enabled,
                                  sortKey: OrdinalSortKey(index.toDouble()),
                                  label: command.label,
                                  hint: shortcut == null
                                      ? command.description
                                      : '${command.description}. Shortcut $shortcut',
                                  onTap: command.enabled
                                      ? () => _select(command)
                                      : null,
                                  child: ExcludeSemantics(
                                    child: AnimatedContainer(
                                      duration: AppMotion.durationFor(
                                        context,
                                        AppMotion.hover,
                                      ),
                                      curve: AppMotion.smoothCurve,
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? tokens.accent
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.control,
                                        ),
                                      ),
                                      child: UiPressable(
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.control,
                                        ),
                                        onTap: command.enabled
                                            ? () => _select(command)
                                            : null,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: AppSpacing.md,
                                            vertical: AppSpacing.sm,
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                command.icon,
                                                size: 17,
                                                color: command.enabled
                                                    ? (selected
                                                          ? tokens
                                                                .accentForeground
                                                          : tokens.textMuted)
                                                    : tokens.textMuted
                                                          .withValues(
                                                            alpha: AppOpacity
                                                                .disabled,
                                                          ),
                                              ),
                                              const SizedBox(
                                                width: AppSpacing.md,
                                              ),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Tooltip(
                                                      message: command.label,
                                                      child: Text(
                                                        command.label,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .bodyMedium!
                                                            .copyWith(
                                                              color:
                                                                  command
                                                                      .enabled
                                                                  ? (selected
                                                                        ? tokens
                                                                              .accentForeground
                                                                        : tokens
                                                                              .text)
                                                                  : tokens
                                                                        .textMuted,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                            ),
                                                      ),
                                                    ),
                                                    Tooltip(
                                                      message:
                                                          command.description,
                                                      child: Text(
                                                        command.description,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .labelSmall!
                                                            .copyWith(
                                                              color: selected
                                                                  ? tokens
                                                                        .accentForeground
                                                                        .withValues(
                                                                          alpha:
                                                                              0.75,
                                                                        )
                                                                  : tokens
                                                                        .textMuted,
                                                            ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (shortcut != null) ...[
                                                const SizedBox(
                                                  width: AppSpacing.sm,
                                                ),
                                                AppKeycap(shortcut),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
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
                  '↑ ↓ Navigate   Enter Select   Esc Close',
                  textAlign: TextAlign.right,
                  style: AppTypography.mono(context, color: tokens.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
