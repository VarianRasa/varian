import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';

class ColumnCardEditorModal extends StatefulWidget {
  final CanvasNode node;
  final ValueChanged<CanvasNode> onUpdate;

  const ColumnCardEditorModal({
    super.key,
    required this.node,
    required this.onUpdate,
  });

  static Future<void> show(
    BuildContext context, {
    required CanvasNode node,
    required ValueChanged<CanvasNode> onUpdate,
  }) {
    return showUiDialog<void>(
      context: context,
      builder: (context) =>
          ColumnCardEditorModal(node: node, onUpdate: onUpdate),
    );
  }

  @override
  State<ColumnCardEditorModal> createState() => _ColumnCardEditorModalState();
}

class _ColumnCardEditorModalState extends State<ColumnCardEditorModal> {
  late TextEditingController _titleController;
  late TextEditingController _newCardTitleController;
  late List<ColumnCardItem> _cards;
  late ColumnPayload _payload;
  int _wipLimit = 0;
  String _filter = 'all'; // 'all', 'active', 'done'
  late TextEditingController _wipLimitController;
  final FocusNode _inputFocus = FocusNode();

  static const List<Color> _palette = [
    Color(0xFF3B82F6), // Blue
    Color(0xFFF97316), // Orange
    Color(0xFF10B981), // Green
    Color(0xFFEF4444), // Red
    Color(0xFF8B5CF6), // Purple
    Color(0xFFEC4899), // Pink
    Color(0xFF06B6D4), // Cyan
    Color(0xFF6B7280), // Gray
  ];

  @override
  void initState() {
    super.initState();
    _payload = widget.node.payload is ColumnPayload
        ? widget.node.payload as ColumnPayload
        : ColumnPayload();
    _titleController = TextEditingController(text: _payload.headerTitle);
    _newCardTitleController = TextEditingController();
    _cards = List<ColumnCardItem>.from(_payload.cards);
    _wipLimit = _payload.wipLimit;
    _wipLimitController = TextEditingController(text: _wipLimit.toString());
    _filter = _payload.filterMode;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _newCardTitleController.dispose();
    _wipLimitController.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _syncChanges() {
    final updatedPayload = _payload.copyWith(
      headerTitle: _titleController.text.trim().isEmpty
          ? 'Column'
          : _titleController.text.trim(),
      cards: _cards,
      wipLimit: _wipLimit,
      filterMode: _filter,
    );
    widget.onUpdate(widget.node.copyWith(payload: updatedPayload));
  }

  void _addNewCard([String? titleOverride]) {
    final title = titleOverride ?? _newCardTitleController.text.trim();
    if (title.isEmpty) return;

    final newId = const Uuid().v4();
    setState(() {
      _cards.add(
        ColumnCardItem(
          id: newId,
          title: title,
          isDone: false,
          priority: ColumnCardPriority.none,
        ),
      );
      if (titleOverride == null) {
        _newCardTitleController.clear();
      }
    });
    _syncChanges();
    _inputFocus.requestFocus();
  }

  void _toggleDone(int index) {
    setState(() {
      _cards[index] = _cards[index].copyWith(isDone: !_cards[index].isDone);
    });
    _syncChanges();
  }

  void _deleteCard(int index) {
    setState(() {
      _cards.removeAt(index);
    });
    _syncChanges();
  }

  void _showCardDetailDialog(int index) {
    final card = _cards[index];
    final titleCtrl = TextEditingController(text: card.title);
    final descCtrl = TextEditingController(text: card.description);
    final tagCtrl = TextEditingController();
    final assigneeCtrl = TextEditingController(text: card.assignee ?? '');
    ColumnCardPriority priority = card.priority;
    List<String> tags = List<String>.from(card.tags);
    String? dueDate = card.dueDate;
    Color? cardColor = card.cardColor;

    showUiDialog<void>(
      context: context,
      builder: (dialogContext) {
        final tokens = dialogContext.theme.appTokens;
        void addTag(StateSetter setDialogState) {
          final trimmed = tagCtrl.text.trim();
          if (trimmed.isNotEmpty && !tags.contains(trimmed)) {
            setDialogState(() {
              tags.add(trimmed);
              tagCtrl.clear();
            });
          }
        }

        return StatefulBuilder(
          builder: (context, setDialogState) => FDialog(
            builder: (context, style) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.dashboard_customize_outlined,
                      size: 20,
                      color: tokens.accent,
                    ),
                    const SizedBox(width: 8),
                    Text('Card Properties', style: style.titleTextStyle),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: 480,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        UiTextField(
                          controller: titleCtrl,
                          label: 'Card Title *',
                        ),
                        const SizedBox(height: 12),
                        UiTextField(
                          controller: descCtrl,
                          label: 'Description / Notes',
                          minLines: 3,
                          maxLines: 3,
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'PRIORITY',
                                    style: TextStyle(
                                      color: tokens.textMuted,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  UiSelect<ColumnCardPriority>(
                                    items: const {
                                      '⚪ None': ColumnCardPriority.none,
                                      '🔵 Low': ColumnCardPriority.low,
                                      '🟡 Medium': ColumnCardPriority.medium,
                                      '🔴 High': ColumnCardPriority.high,
                                    },
                                    value: priority,
                                    label: 'PRIORITY',
                                    onChanged: (value) {
                                      if (value != null) {
                                        setDialogState(() => priority = value);
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: UiTextField(
                                controller: assigneeCtrl,
                                label: 'ASSIGNEE',
                                hint: '@username',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'DUE DATE',
                                    style: TextStyle(
                                      color: tokens.textMuted,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  UiButton(
                                    onPressed: () async {
                                      final initial = dueDate == null
                                          ? DateTime.now()
                                          : DateTime.tryParse(dueDate!) ??
                                                DateTime.now();
                                      final picked = await showUiDatePicker(
                                        context: context,
                                        initialDate: initial,
                                        firstDate: DateTime(2000),
                                        lastDate: DateTime(2100),
                                      );
                                      if (picked != null) {
                                        setDialogState(() {
                                          dueDate =
                                              '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                                        });
                                      }
                                    },
                                    variant: FButtonVariant.outline,
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        dueDate ?? 'Pick due date...',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'CARD ACCENT COLOR',
                                    style: TextStyle(
                                      color: tokens.textMuted,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    children: [
                                      GestureDetector(
                                        onTap: () => setDialogState(
                                          () => cardColor = null,
                                        ),
                                        child: Icon(
                                          Icons.block,
                                          color: cardColor == null
                                              ? tokens.accent
                                              : tokens.textMuted,
                                          size: 22,
                                        ),
                                      ),
                                      ..._palette.map((color) {
                                        final selected =
                                            cardColor?.toARGB32() ==
                                            color.toARGB32();
                                        return GestureDetector(
                                          onTap: () => setDialogState(
                                            () => cardColor = color,
                                          ),
                                          child: Container(
                                            width: 22,
                                            height: 22,
                                            decoration: BoxDecoration(
                                              color: color,
                                              shape: BoxShape.circle,
                                              border: selected
                                                  ? Border.all(
                                                      color: tokens.handle,
                                                      width: 2,
                                                    )
                                                  : null,
                                            ),
                                          ),
                                        );
                                      }),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'TAGS & LABELS',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: UiTextField(
                                controller: tagCtrl,
                                hint: 'Add tag (e.g. Design, Bug, UI)...',
                                onSubmitted: (_) => addTag(setDialogState),
                              ),
                            ),
                            const SizedBox(width: 8),
                            UiButton(
                              onPressed: () => addTag(setDialogState),
                              variant: FButtonVariant.outline,
                              prefix: const Icon(Icons.add, size: 14),
                              child: const Text('Add Tag'),
                            ),
                          ],
                        ),
                        if (tags.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: tags
                                .map(
                                  (tag) => UiBadge(
                                    tag,
                                    variant: FBadgeVariant.secondary,
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    UiButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      variant: FButtonVariant.ghost,
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    UiButton(
                      onPressed: () {
                        final newTitle = titleCtrl.text.trim();
                        if (newTitle.isEmpty) return;
                        setState(() {
                          _cards[index] = _cards[index].copyWith(
                            title: newTitle,
                            description: descCtrl.text.trim(),
                            priority: priority,
                            assignee: assigneeCtrl.text.trim().isEmpty
                                ? null
                                : assigneeCtrl.text.trim(),
                            dueDate: dueDate,
                            cardColor: cardColor,
                            tags: tags,
                          );
                        });
                        _syncChanges();
                        Navigator.of(dialogContext).pop();
                      },
                      variant: FButtonVariant.primary,
                      child: const Text('Save Card'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showBatchImportDialog() {
    final batchController = TextEditingController();
    showUiDialog<void>(
      context: context,
      builder: (dialogContext) {
        final tokens = dialogContext.theme.appTokens;
        return FDialog(
          builder: (context, style) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Batch Add Cards', style: style.titleTextStyle),
              const SizedBox(height: 8),
              Text(
                'Paste multiple lines. Each line creates a new card in this column.',
                style: TextStyle(color: tokens.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              UiTextField(
                controller: batchController,
                hint:
                    'Design Homepage Mockup\nIntegrate Auth APIs\nSetup Cloudflare Worker\nQA Regression Test',
                minLines: 8,
                maxLines: 8,
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    variant: FButtonVariant.ghost,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  UiButton(
                    onPressed: () {
                      final lines = batchController.text
                          .split('\n')
                          .map((e) => e.trim())
                          .where((e) => e.isNotEmpty)
                          .toList();
                      for (final line in lines) {
                        _addNewCard(line);
                      }
                      if (lines.isNotEmpty) _syncChanges();
                      Navigator.of(dialogContext).pop();
                    },
                    variant: FButtonVariant.primary,
                    child: const Text('Add All Cards'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final filteredIndices = <int>[];
    for (int i = 0; i < _cards.length; i++) {
      if (_filter == 'active' && _cards[i].isDone) continue;
      if (_filter == 'done' && !_cards[i].isDone) continue;
      filteredIndices.add(i);
    }

    final totalCards = _cards.length;
    final doneCards = _cards.where((c) => c.isDone).length;
    final isWipExceeded = _wipLimit > 0 && totalCards > _wipLimit;

    return FDialog(
      builder: (context, style) {
        final screenSize = MediaQuery.sizeOf(context);
        final dialogWidth = (screenSize.width - 24).clamp(280.0, 720.0);
        final dialogHeight = (screenSize.height - 24).clamp(360.0, 660.0);
        return SizedBox(
          width: dialogWidth,
          height: dialogHeight,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header: Title, Color, WIP, Close
                Row(
                  children: [
                    Icon(
                      Icons.view_column_rounded,
                      color: _payload.headerColor,
                      size: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: UiTextField(
                        controller: _titleController,
                        hint: 'Column / Stage Title...',
                        onChanged: (_) => _syncChanges(),
                      ),
                    ),
                    UiIconButton(
                      icon: Icons.close,
                      tooltip: 'Close Modal',
                      size: FButtonSizeVariant.sm,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: _palette.map((color) {
                    final isSelected =
                        _payload.headerColor.toARGB32() == color.toARGB32();
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _payload = _payload.copyWith(headerColor: color);
                        });
                        _syncChanges();
                      },
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: isSelected
                              ? Border.all(color: tokens.handle, width: 2)
                              : null,
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                const Divider(),
                const SizedBox(height: 14),

                // WIP Limit & Progress Row
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E222B),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isWipExceeded
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF2E323E),
                    ),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final summary = Row(
                        children: [
                          Icon(
                            isWipExceeded
                                ? Icons.warning_amber_rounded
                                : Icons.checklist_rtl_rounded,
                            size: 16,
                            color: isWipExceeded
                                ? const Color(0xFFEF4444)
                                : const Color(0xFF10B981),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Cards: $totalCards${_wipLimit > 0 ? ' / WIP Limit $_wipLimit' : ''} • Completed: $doneCards',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isWipExceeded
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFFD1D5DB),
                                fontSize: 12,
                                fontWeight: isWipExceeded
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                        ],
                      );
                      final limit = Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'WIP Limit: ',
                            style: TextStyle(
                              color: Color(0xFF9CA3AF),
                              fontSize: 11,
                            ),
                          ),
                          SizedBox(
                            width: 60,
                            child: UiTextField(
                              controller: _wipLimitController,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              onChanged: (val) {
                                final parsed = int.tryParse(val) ?? 0;
                                setState(
                                  () => _wipLimit = parsed.clamp(0, 999),
                                );
                                _syncChanges();
                              },
                            ),
                          ),
                        ],
                      );
                      if (constraints.maxWidth < 520) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [summary, const SizedBox(height: 6), limit],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: summary),
                          const SizedBox(width: 8),
                          limit,
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),

                // Filter Tabs & Batch Add Action
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _buildFilterButton('all', 'All ($totalCards)'),
                    _buildFilterButton(
                      'active',
                      'Active (${totalCards - doneCards})',
                    ),
                    _buildFilterButton('done', 'Done ($doneCards)'),
                    UiButton(
                      onPressed: _showBatchImportDialog,
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      prefix: const Icon(Icons.playlist_add, size: 14),
                      child: const Text('Batch Add'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Add new card input bar
                UiSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  color: tokens.panelElevated,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final input = UiTextField(
                        controller: _newCardTitleController,
                        onSubmitted: (_) => _addNewCard(),
                        hint: 'Type card title and press Enter...',
                      );
                      final addButton = UiButton(
                        onPressed: _addNewCard,
                        variant: FButtonVariant.primary,
                        size: FButtonSizeVariant.sm,
                        child: const Text('Add Card'),
                      );
                      if (constraints.maxWidth < 420) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.add_task_rounded,
                                  color: tokens.textMuted,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: input),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerRight,
                              child: addButton,
                            ),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Icon(
                            Icons.add_task_rounded,
                            color: tokens.textMuted,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: input),
                          const SizedBox(width: 8),
                          addButton,
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),

                // Reorderable Card List
                Expanded(
                  child: filteredIndices.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.inbox_outlined,
                                size: 42,
                                color: Colors.white.withValues(alpha: 0.2),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'No cards found for current filter',
                                style: TextStyle(
                                  color: Color(0xFF9CA3AF),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ReorderableListView.builder(
                          itemCount: filteredIndices.length,
                          onReorderItem: (oldIndex, newIndex) {
                            setState(() {
                              final actualOld = filteredIndices[oldIndex];
                              final actualNew = filteredIndices[newIndex];
                              final moved = _cards.removeAt(actualOld);
                              _cards.insert(actualNew, moved);
                            });
                            _syncChanges();
                          },
                          itemBuilder: (context, index) {
                            final actualIndex = filteredIndices[index];
                            final card = _cards[actualIndex];

                            Color priorityColor = const Color(0xFF9CA3AF);
                            String priorityLabel = '';
                            switch (card.priority) {
                              case ColumnCardPriority.high:
                                priorityColor = const Color(0xFFEF4444);
                                priorityLabel = 'HIGH';
                                break;
                              case ColumnCardPriority.medium:
                                priorityColor = const Color(0xFFF59E0B);
                                priorityLabel = 'MED';
                                break;
                              case ColumnCardPriority.low:
                                priorityColor = const Color(0xFF3B82F6);
                                priorityLabel = 'LOW';
                                break;
                              case ColumnCardPriority.none:
                                break;
                            }

                            return Container(
                              key: ValueKey(card.id),
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color:
                                    card.cardColor?.withValues(alpha: 0.15) ??
                                    const Color(0xFF20232C),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color:
                                      card.cardColor ?? const Color(0xFF323642),
                                  width: card.cardColor != null ? 1.4 : 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.drag_indicator,
                                    color: Color(0xFF6B7280),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 6),
                                  // Checkbox
                                  FCheckbox(
                                    value: card.isDone,
                                    semanticsLabel:
                                        'Mark ${card.title} as done',
                                    onChange: (_) => _toggleDone(actualIndex),
                                  ),
                                  const SizedBox(width: 4),
                                  // Card Content & Badges
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () =>
                                          _showCardDetailDialog(actualIndex),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              if (card.priority !=
                                                  ColumnCardPriority.none)
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 5,
                                                        vertical: 1.5,
                                                      ),
                                                  margin: const EdgeInsets.only(
                                                    right: 6,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: priorityColor
                                                        .withValues(alpha: 0.2),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          4,
                                                        ),
                                                    border: Border.all(
                                                      color: priorityColor,
                                                      width: 0.8,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    priorityLabel,
                                                    style: TextStyle(
                                                      color: priorityColor,
                                                      fontSize: 9,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              Expanded(
                                                child: Text(
                                                  card.title,
                                                  style: TextStyle(
                                                    color: card.isDone
                                                        ? const Color(
                                                            0xFF9CA3AF,
                                                          )
                                                        : Colors.white,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                    decoration: card.isDone
                                                        ? TextDecoration
                                                              .lineThrough
                                                        : null,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (card.description.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              card.description,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Color(0xFF9CA3AF),
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                          if (card.tags.isNotEmpty ||
                                              card.dueDate != null ||
                                              card.assignee != null) ...[
                                            const SizedBox(height: 6),
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 4,
                                              children: [
                                                if (card.dueDate != null)
                                                  Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      const Icon(
                                                        Icons.schedule,
                                                        size: 11,
                                                        color: Color(
                                                          0xFFF59E0B,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 3),
                                                      Text(
                                                        card.dueDate!,
                                                        style: const TextStyle(
                                                          color: Color(
                                                            0xFFF59E0B,
                                                          ),
                                                          fontSize: 10,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                if (card.assignee != null)
                                                  Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      const Icon(
                                                        Icons.person_outline,
                                                        size: 11,
                                                        color: Color(
                                                          0xFF60A5FA,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 3),
                                                      ConstrainedBox(
                                                        constraints:
                                                            const BoxConstraints(
                                                              maxWidth: 140,
                                                            ),
                                                        child: Text(
                                                          card.assignee!,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style:
                                                              const TextStyle(
                                                                color: Color(
                                                                  0xFF60A5FA,
                                                                ),
                                                                fontSize: 10,
                                                              ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ...card.tags.map(
                                                  (t) => ConstrainedBox(
                                                    constraints:
                                                        const BoxConstraints(
                                                          maxWidth: 120,
                                                        ),
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 4,
                                                            vertical: 1,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: const Color(
                                                          0xFF282B34,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              3,
                                                            ),
                                                      ),
                                                      child: Text(
                                                        t,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          color: Color(
                                                            0xFFD1D5DB,
                                                          ),
                                                          fontSize: 9,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                  // Edit & Delete
                                  UiIconButton(
                                    icon: Icons.edit_outlined,
                                    tooltip: 'Edit Card Detail',
                                    onPressed: () =>
                                        _showCardDetailDialog(actualIndex),
                                  ),
                                  UiIconButton(
                                    icon: Icons.delete_outline,
                                    tooltip: 'Delete Card',
                                    variant: FButtonVariant.destructive,
                                    onPressed: () => _deleteCard(actualIndex),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterButton(String key, String label) {
    final isSelected = _filter == key;
    return UiButton(
      onPressed: () {
        setState(() => _filter = key);
        _syncChanges();
      },
      variant: isSelected ? FButtonVariant.primary : FButtonVariant.outline,
      size: FButtonSizeVariant.sm,
      child: Text(label),
    );
  }
}
