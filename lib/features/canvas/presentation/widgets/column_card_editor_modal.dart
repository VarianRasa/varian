import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';

class ColumnCardEditorModal extends StatefulWidget {
  final CanvasNode node;
  final ValueChanged<CanvasNode> onUpdate;
  final bool embedded;
  final VoidCallback? onCancel;

  const ColumnCardEditorModal({
    super.key,
    required this.node,
    required this.onUpdate,
    this.embedded = false,
    this.onCancel,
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
  final ScrollController _headerColorScrollController = ScrollController();
  final ScrollController _filterScrollController = ScrollController();
  int? _editingCardIndex;
  late TextEditingController _detailTitleController;
  late TextEditingController _detailDescriptionController;
  late TextEditingController _detailAssigneeController;
  late TextEditingController _detailPointsController;
  late TextEditingController _detailStatusController;
  late TextEditingController _detailTagsController;
  ColumnCardPriority _detailPriority = ColumnCardPriority.none;
  TShirtSize? _detailTshirtSize;
  List<String> _detailTags = [];
  String? _detailDueDate;
  Color? _detailColor;

  static const List<(String, Color)> _palette = [
    ('Blue', Color(0xFF3B82F6)),
    ('Orange', Color(0xFFF97316)),
    ('Green', Color(0xFF10B981)),
    ('Red', Color(0xFFEF4444)),
    ('Purple', Color(0xFF8B5CF6)),
    ('Pink', Color(0xFFEC4899)),
    ('Cyan', Color(0xFF06B6D4)),
    ('Gray', Color(0xFF6B7280)),
  ];

  Widget _buildPaletteSwatch({
    required String label,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final tokens = context.appTokens;
    return Semantics(
      label: label,
      selected: selected,
      child: UiPressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: SizedBox(
          width: AppControlSize.minimumHitTarget,
          height: AppControlSize.minimumHitTarget,
          child: Center(
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: selected
                    ? Border.all(color: tokens.handle, width: AppBorder.focus)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNoCardAccentSwatch({
    required bool selected,
    required VoidCallback onTap,
  }) {
    final tokens = context.appTokens;
    return Semantics(
      label: 'Card accent color: None',
      selected: selected,
      child: UiPressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: SizedBox(
          width: AppControlSize.minimumHitTarget,
          height: AppControlSize.minimumHitTarget,
          child: Icon(
            LucideIcons.ban,
            color: selected ? tokens.accent : tokens.textMuted,
            size: 18,
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderColorSwatch((String, Color) entry) {
    final (name, color) = entry;
    return _buildPaletteSwatch(
      label: 'Column header color: $name',
      color: color,
      selected: _payload.headerColor.toARGB32() == color.toARGB32(),
      onTap: () {
        setState(() {
          _payload = _payload.copyWith(headerColor: color);
        });
        _syncChanges();
      },
    );
  }

  Widget _buildCardAccentField(
    AppTokens tokens,
    Color? selectedColor,
    ValueChanged<Color?> onSelected,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'CARD ACCENT COLOR',
          style: Theme.of(context).textTheme.labelSmall!.copyWith(
            color: tokens.textMuted,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        Wrap(
          spacing: AppSpacing.xxs,
          runSpacing: AppSpacing.xxs,
          children: [
            _buildNoCardAccentSwatch(
              selected: selectedColor == null,
              onTap: () => onSelected(null),
            ),
            ..._palette.map((entry) {
              final (name, color) = entry;
              return _buildPaletteSwatch(
                label: 'Card accent color: $name',
                color: color,
                selected: selectedColor?.toARGB32() == color.toARGB32(),
                onTap: () => onSelected(color),
              );
            }),
          ],
        ),
      ],
    );
  }

  Widget _buildPriorityField(
    AppTokens tokens,
    ColumnCardPriority priority,
    ValueChanged<ColumnCardPriority> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PRIORITY',
          style: Theme.of(context).textTheme.labelSmall!.copyWith(
            color: tokens.textMuted,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        UiSelect<ColumnCardPriority>(
          items: const {
            'None': ColumnCardPriority.none,
            'Low': ColumnCardPriority.low,
            'Medium': ColumnCardPriority.medium,
            'High': ColumnCardPriority.high,
          },
          value: priority,
          label: 'PRIORITY',
          onChanged: (value) {
            if (value != null) onChanged(value);
          },
        ),
      ],
    );
  }

  Widget _buildTShirtSizeField(
    AppTokens tokens,
    TShirtSize? tshirtSize,
    ValueChanged<TShirtSize?> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'T-SHIRT SIZE',
          style: Theme.of(context).textTheme.labelSmall!.copyWith(
            color: tokens.textMuted,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        UiSelect<String>(
          items: const {
            'None': '',
            'XS': 'xs',
            'S': 's',
            'M': 'm',
            'L': 'l',
            'XL': 'xl',
          },
          value: tshirtSize?.name ?? '',
          label: 'T-SHIRT SIZE',
          onChanged: (value) {
            onChanged(TShirtSize.tryParse(value));
          },
        ),
      ],
    );
  }

  Widget _buildDueDateField(
    AppTokens tokens,
    BuildContext context,
    String? dueDate,
    ValueChanged<String> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'DUE DATE',
          style: Theme.of(context).textTheme.labelSmall!.copyWith(
            color: tokens.textMuted,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        UiButton(
          onPressed: () async {
            final initial = dueDate == null
                ? DateTime.now()
                : DateTime.tryParse(dueDate) ?? DateTime.now();
            final picked = await showUiDatePicker(
              context: context,
              initialDate: initial,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (picked != null) {
              onChanged(
                '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}',
              );
            }
          },
          variant: UiButtonVariant.outline,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(dueDate ?? 'Pick due date...'),
          ),
        ),
      ],
    );
  }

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
    _detailTitleController = TextEditingController();
    _detailDescriptionController = TextEditingController();
    _detailAssigneeController = TextEditingController();
    _detailPointsController = TextEditingController();
    _detailStatusController = TextEditingController();
    _detailTagsController = TextEditingController();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _newCardTitleController.dispose();
    _wipLimitController.dispose();
    _inputFocus.dispose();
    _headerColorScrollController.dispose();
    _filterScrollController.dispose();
    _detailTitleController.dispose();
    _detailDescriptionController.dispose();
    _detailAssigneeController.dispose();
    _detailPointsController.dispose();
    _detailStatusController.dispose();
    _detailTagsController.dispose();
    super.dispose();
  }

  ColumnPayload _composePayload() => _payload.copyWith(
    headerTitle: _titleController.text.trim().isEmpty
        ? 'Column'
        : _titleController.text.trim(),
    cards: _cards,
    wipLimit: _wipLimit,
    filterMode: _filter,
  );

  void _syncChanges() {
    final updatedPayload = _composePayload();
    _payload = updatedPayload;
    if (!widget.embedded) {
      widget.onUpdate(widget.node.copyWith(payload: updatedPayload));
    }
  }

  void _saveEmbeddedChanges() {
    if (_editingCardIndex != null) {
      _saveCardDetails();
    }
    widget.onUpdate(widget.node.copyWith(payload: _composePayload()));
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
    if (index < 0 || index >= _cards.length) return;
    final card = _cards[index];
    setState(() {
      _editingCardIndex = index;
      _detailTitleController.text = card.title;
      _detailDescriptionController.text = card.description;
      _detailAssigneeController.text = card.assignee ?? '';
      _detailPointsController.text = card.storyPoints?.toString() ?? '';
      _detailStatusController.text = card.statusTag ?? '';
      _detailTagsController.clear();
      _detailPriority = card.priority;
      _detailTshirtSize = card.tshirtSize;
      _detailTags = List<String>.from(card.tags);
      _detailDueDate = card.dueDate;
      _detailColor = card.cardColor;
    });
  }

  void _addDetailTag() {
    final tag = _detailTagsController.text.trim();
    if (tag.isEmpty || _detailTags.contains(tag)) return;
    setState(() {
      _detailTags = [..._detailTags, tag];
      _detailTagsController.clear();
    });
  }

  void _saveCardDetails() {
    final index = _editingCardIndex;
    if (index == null || index >= _cards.length) return;
    final title = _detailTitleController.text.trim();
    if (title.isEmpty) return;
    final assignee = _detailAssigneeController.text.trim();
    final status = _detailStatusController.text.trim();
    final points = int.tryParse(_detailPointsController.text.trim());
    setState(() {
      _cards[index] = _cards[index].copyWith(
        title: title,
        description: _detailDescriptionController.text.trim(),
        priority: _detailPriority,
        assignee: assignee.isEmpty ? null : assignee,
        clearAssignee: assignee.isEmpty,
        storyPoints: points,
        clearStoryPoints: points == null,
        tshirtSize: _detailTshirtSize,
        clearTshirtSize: _detailTshirtSize == null,
        statusTag: status.isEmpty ? null : status,
        clearStatusTag: status.isEmpty,
        tags: _detailTags,
        dueDate: _detailDueDate,
        cardColor: _detailColor,
        clearCardColor: _detailColor == null,
      );
      _editingCardIndex = null;
    });
    _syncChanges();
  }

  void _showBatchImportDialog() {
    showUiDialog<void>(
      context: context,
      builder: (context) => _BatchAddCardsDialog(
        onAdd: (lines) {
          for (final line in lines) {
            _addNewCard(line);
          }
          if (lines.isNotEmpty) _syncChanges();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final shortCompactViewport =
        AppResponsive.isCompact(context) &&
        MediaQuery.sizeOf(context).height < 560;
    final filteredIndices = <int>[];
    for (int i = 0; i < _cards.length; i++) {
      if (_filter == 'active' && _cards[i].isDone) continue;
      if (_filter == 'done' && !_cards[i].isDone) continue;
      filteredIndices.add(i);
    }

    final totalCards = _cards.length;
    final doneCards = _cards.where((c) => c.isDone).length;
    final totalStoryPoints = _cards.fold<int>(
      0,
      (sum, c) => sum + (c.storyPoints ?? 0),
    );
    final isWipExceeded = _wipLimit > 0 && totalCards > _wipLimit;
    final filterButtons = [
      _buildFilterButton('all', 'All ($totalCards)'),
      _buildFilterButton('active', 'Active (${totalCards - doneCards})'),
      _buildFilterButton('done', 'Done ($doneCards)'),
      UiButton(
        onPressed: _showBatchImportDialog,
        variant: UiButtonVariant.outline,
        size: UiButtonSize.sm,
        prefix: const Icon(LucideIcons.plus, size: 14),
        child: const Text('Batch Add'),
      ),
    ];
    final filterActions = shortCompactViewport
        ? SizedBox(
            height: AppControlSize.minimumHitTarget,
            child: Scrollbar(
              controller: _filterScrollController,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _filterScrollController,
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (
                      var index = 0;
                      index < filterButtons.length;
                      index++
                    ) ...[
                      if (index > 0)
                        const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                      filterButtons[index],
                    ],
                  ],
                ),
              ),
            ),
          )
        : Wrap(
            spacing: AppSpacing.xs + AppSpacing.xxs,
            runSpacing: AppSpacing.xs + AppSpacing.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: filterButtons,
          );
    final addCardInput = widget.embedded
        ? Row(
            children: [
              Expanded(
                child: UiTextField(
                  controller: _newCardTitleController,
                  minimal: true,
                  prefix: Icon(
                    LucideIcons.plus,
                    color: tokens.textMuted,
                    size: AppIconSize.small,
                  ),
                  onSubmitted: (_) => _addNewCard(),
                  hint: 'Add a card...',
                ),
              ),
              UiIconButton(
                icon: LucideIcons.plus,
                tooltip: 'Add Card',
                size: UiButtonSize.xs,
                onPressed: _addNewCard,
              ),
            ],
          )
        : UiSurface(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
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
                  variant: UiButtonVariant.primary,
                  size: UiButtonSize.sm,
                  child: const Text('Add Card'),
                );
                if (constraints.maxWidth < 420 && !shortCompactViewport) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            LucideIcons.plus,
                            color: tokens.textMuted,
                            size: 18,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: input),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
                      Align(alignment: Alignment.centerRight, child: addButton),
                    ],
                  );
                }
                return Row(
                  children: [
                    Icon(LucideIcons.plus, color: tokens.textMuted, size: 18),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: input),
                    const SizedBox(width: AppSpacing.sm),
                    addButton,
                  ],
                );
              },
            ),
          );

    final cardListContent = filteredIndices.isEmpty
        ? Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.md,
            ),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Center(
              child: shortCompactViewport || widget.embedded
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.inbox,
                          size: AppIconSize.regular,
                          color: tokens.textMuted,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Flexible(
                          child: Text(
                            'No cards found for current filter',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: AppTypography.labelSize,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.inbox,
                          size: 36,
                          color: tokens.textMuted,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'No cards found for current filter',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: AppTypography.labelSize,
                          ),
                        ),
                      ],
                    ),
            ),
          )
        : ReorderableListView.builder(
            shrinkWrap: widget.embedded,
            buildDefaultDragHandles: !widget.embedded,
            physics: widget.embedded
                ? const NeverScrollableScrollPhysics()
                : null,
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

              Color priorityColor = tokens.textMuted;
              String priorityLabel = '';
              switch (card.priority) {
                case ColumnCardPriority.high:
                  priorityColor = tokens.danger;
                  priorityLabel = 'HIGH';
                  break;
                case ColumnCardPriority.medium:
                  priorityColor = tokens.warning;
                  priorityLabel = 'MED';
                  break;
                case ColumnCardPriority.low:
                  priorityColor = tokens.accent;
                  priorityLabel = 'LOW';
                  break;
                case ColumnCardPriority.none:
                  break;
              }

              return Container(
                key: ValueKey(card.id),
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                padding: widget.embedded
                    ? const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xxs,
                      )
                    : const EdgeInsets.all(AppSpacing.sm + AppSpacing.xxs),
                decoration: BoxDecoration(
                  color: card.cardColor != null
                      ? Color.alphaBlend(
                          card.cardColor!.withValues(alpha: 0.14),
                          tokens.panelElevated,
                        )
                      : tokens.panelElevated,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(
                    color: card.cardColor ?? tokens.panelBorder,
                    width: card.cardColor != null ? 1.4 : AppBorder.thin,
                  ),
                ),
                child: Row(
                  children: [
                    if (widget.embedded)
                      ReorderableDragStartListener(
                        index: index,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.grab,
                          child: Padding(
                            padding: const EdgeInsets.only(
                              right: AppSpacing.xs,
                            ),
                            child: Icon(
                              LucideIcons.gripVertical,
                              color: tokens.textMuted,
                              size: AppIconSize.small,
                            ),
                          ),
                        ),
                      )
                    else ...[
                      Icon(LucideIcons.menu, color: tokens.textMuted, size: 18),
                      const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                    ],
                    UiCheckbox(
                      value: card.isDone,
                      semanticsLabel: 'Mark ${card.title} as done',
                      onChange: (_) => _toggleDone(actualIndex),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _showCardDetailDialog(actualIndex),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (card.priority != ColumnCardPriority.none)
                                  Container(
                                    key: ValueKey(
                                      'column-card-priority-${card.id}',
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.xs,
                                      vertical: AppSpacing.xxs,
                                    ),
                                    margin: const EdgeInsets.only(
                                      right: AppSpacing.sm,
                                    ),
                                    decoration: BoxDecoration(
                                      color: priorityColor.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.control,
                                      ),
                                      border: Border.all(
                                        color: priorityColor,
                                        width: AppBorder.thin,
                                      ),
                                    ),
                                    child: Text(
                                      priorityLabel,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall!
                                          .copyWith(
                                            color: priorityColor,
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                  ),
                                Expanded(
                                  child: Text(
                                    card.title,
                                    style: TextStyle(
                                      color: card.isDone
                                          ? tokens.textMuted
                                          : tokens.text,
                                      fontSize: widget.embedded
                                          ? 11.5
                                          : AppTypography.bodySize,
                                      fontWeight: widget.embedded
                                          ? FontWeight.w500
                                          : FontWeight.w600,
                                      decoration: card.isDone
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (card.description.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.xxs),
                              Tooltip(
                                message: card.description,
                                child: Text(
                                  card.description,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall!
                                      .copyWith(color: tokens.textMuted),
                                ),
                              ),
                            ],
                            if (card.storyPoints != null ||
                                card.tshirtSize != null ||
                                (card.statusTag != null &&
                                    card.statusTag!.isNotEmpty) ||
                                card.tags.isNotEmpty ||
                                card.dueDate != null ||
                                card.assignee != null) ...[
                              const SizedBox(
                                height: AppSpacing.xs + AppSpacing.xxs,
                              ),
                              Wrap(
                                spacing: AppSpacing.sm,
                                runSpacing: AppSpacing.xs,
                                children: [
                                  if (card.storyPoints != null)
                                    UiBadge(
                                      '${card.storyPoints} pts',
                                      variant: UiBadgeVariant.secondary,
                                    ),
                                  if (card.tshirtSize != null)
                                    UiBadge(
                                      card.tshirtSize!.label,
                                      variant: UiBadgeVariant.outline,
                                    ),
                                  if (card.statusTag != null &&
                                      card.statusTag!.isNotEmpty)
                                    UiBadge(
                                      card.statusTag!,
                                      variant: UiBadgeVariant.secondary,
                                    ),
                                  if (card.dueDate != null)
                                    Semantics(
                                      container: true,
                                      label:
                                          CreativeStudioLocalizations.of(
                                            context,
                                          ).columnCardDueDateSemantics(
                                            card.dueDate!,
                                          ),
                                      child: ExcludeSemantics(
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              LucideIcons.clock,
                                              size: AppIconSize.small,
                                              color: tokens.warning,
                                            ),
                                            const SizedBox(
                                              width: AppSpacing.xs,
                                            ),
                                            Flexible(
                                              child: Text(
                                                card.dueDate!,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall!
                                                    .copyWith(
                                                      color: tokens.warning,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  if (card.assignee != null)
                                    Semantics(
                                      container: true,
                                      label:
                                          CreativeStudioLocalizations.of(
                                            context,
                                          ).columnCardAssigneeSemantics(
                                            card.assignee!,
                                          ),
                                      child: ExcludeSemantics(
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              LucideIcons.user,
                                              size: AppIconSize.small,
                                              color: tokens.accent,
                                            ),
                                            const SizedBox(
                                              width: AppSpacing.xs,
                                            ),
                                            Flexible(
                                              child: ConstrainedBox(
                                                constraints:
                                                    const BoxConstraints(
                                                      maxWidth: 140,
                                                    ),
                                                child: Text(
                                                  card.assignee!,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall!
                                                      .copyWith(
                                                        color: tokens.accent,
                                                      ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ...card.tags.map(
                                    (tag) => Semantics(
                                      container: true,
                                      label: CreativeStudioLocalizations.of(
                                        context,
                                      ).columnCardTagSemantics(tag),
                                      child: ExcludeSemantics(
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 120,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: AppSpacing.xs,
                                              vertical: AppSpacing.xxs,
                                            ),
                                            decoration: BoxDecoration(
                                              color: tokens.panel,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    AppRadius.control,
                                                  ),
                                            ),
                                            child: Text(
                                              tag,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall!
                                                  .copyWith(color: tokens.text),
                                            ),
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
                    UiIconButton(
                      icon: LucideIcons.pencil,
                      tooltip: 'Edit Card Detail',
                      color: widget.embedded ? tokens.textMuted : null,
                      size: widget.embedded ? UiButtonSize.xs : UiButtonSize.sm,
                      onPressed: () => _showCardDetailDialog(actualIndex),
                    ),
                    UiIconButton(
                      icon: LucideIcons.trash2,
                      tooltip: 'Delete Card',
                      variant: widget.embedded
                          ? UiButtonVariant.ghost
                          : UiButtonVariant.destructive,
                      color: widget.embedded ? tokens.textMuted : null,
                      size: widget.embedded ? UiButtonSize.xs : UiButtonSize.sm,
                      onPressed: () => _deleteCard(actualIndex),
                    ),
                  ],
                ),
              );
            },
          );

    final wipSection = Container(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: shortCompactViewport || widget.embedded
            ? AppSpacing.xs
            : AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(
          color: isWipExceeded ? tokens.danger : tokens.panelBorder,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final summary = Row(
            children: [
              Icon(
                isWipExceeded
                    ? LucideIcons.triangleAlert
                    : LucideIcons.circleCheck,
                size: 16,
                color: isWipExceeded ? tokens.danger : tokens.success,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Cards: $totalCards${_wipLimit > 0 ? ' / WIP Limit $_wipLimit' : ''} • Completed: $doneCards${totalStoryPoints > 0 ? ' • $totalStoryPoints pts' : ''}',
                  style: Theme.of(context).textTheme.bodySmall!.copyWith(
                    color: isWipExceeded ? tokens.danger : tokens.text,
                    fontWeight: isWipExceeded
                        ? FontWeight.w600
                        : FontWeight.normal,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          );
          final limit = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'WIP Limit: ',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
              ),
              SizedBox(
                width: 60,
                child: UiTextField(
                  controller: _wipLimitController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (val) {
                    final parsed = int.tryParse(val) ?? 0;
                    setState(() => _wipLimit = parsed.clamp(0, 999));
                    _syncChanges();
                  },
                ),
              ),
            ],
          );
          if (shortCompactViewport) {
            return Row(
              children: [
                Expanded(child: summary),
                const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
                limit,
              ],
            );
          }
          if (constraints.maxWidth < 520) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                summary,
                const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
                limit,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: summary),
              const SizedBox(width: AppSpacing.sm),
              limit,
            ],
          );
        },
      ),
    );

    final detailsSection = _editingCardIndex == null
        ? null
        : Container(
            key: const ValueKey('column-card-inline-details'),
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: tokens.panelElevated,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: math.min(220, constraints.maxHeight),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Card details',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      UiTextField(
                        controller: _detailTitleController,
                        label: 'Card title',
                        onSubmitted: (_) => _saveCardDetails(),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      UiTextField(
                        controller: _detailDescriptionController,
                        label: 'Description',
                        minLines: 2,
                        maxLines: 2,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        children: [
                          SizedBox(
                            width: 180,
                            child: _buildPriorityField(
                              tokens,
                              _detailPriority,
                              (value) =>
                                  setState(() => _detailPriority = value),
                            ),
                          ),
                          SizedBox(
                            width: 180,
                            child: _buildTShirtSizeField(
                              tokens,
                              _detailTshirtSize,
                              (value) =>
                                  setState(() => _detailTshirtSize = value),
                            ),
                          ),
                          SizedBox(
                            width: 180,
                            child: UiTextField(
                              controller: _detailAssigneeController,
                              label: 'Assignee',
                            ),
                          ),
                          SizedBox(
                            width: 150,
                            child: UiTextField(
                              controller: _detailPointsController,
                              label: 'Story points',
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 180,
                            child: UiTextField(
                              controller: _detailStatusController,
                              label: 'Status tag',
                            ),
                          ),
                          SizedBox(
                            width: 220,
                            child: UiTextField(
                              controller: _detailTagsController,
                              label: 'Add tag',
                              onSubmitted: (_) => _addDetailTag(),
                            ),
                          ),
                          UiButton(
                            onPressed: _addDetailTag,
                            variant: UiButtonVariant.outline,
                            child: const Text('Add tag'),
                          ),
                          for (final tag in _detailTags)
                            UiBadge(tag, variant: UiBadgeVariant.secondary),
                          _buildCardAccentField(
                            tokens,
                            _detailColor,
                            (value) => setState(() => _detailColor = value),
                          ),
                          _buildDueDateField(
                            tokens,
                            context,
                            _detailDueDate,
                            (value) => setState(() => _detailDueDate = value),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: AppSpacing.xs,
                        children: [
                          UiButton(
                            onPressed: () =>
                                setState(() => _editingCardIndex = null),
                            variant: UiButtonVariant.ghost,
                            child: const Text('Cancel details'),
                          ),
                          UiButton(
                            onPressed: _saveCardDetails,
                            variant: UiButtonVariant.primary,
                            child: const Text('Save details'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

    final content = LayoutBuilder(
      builder: (context, constraints) => Container(
        constraints: BoxConstraints(
          maxWidth: constraints.maxWidth,
          maxHeight: constraints.maxHeight,
        ),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(tokens.panelRadius),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        padding: widget.embedded
            ? EdgeInsets.zero
            : const EdgeInsets.all(AppSpacing.sm),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.panelRadius),
          child: Column(
            mainAxisSize: MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.embedded) ...[
                // Mirrors preview card header band (36px accentSoft + hairline)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: isWipExceeded
                        ? Color.alphaBlend(
                            tokens.danger.withValues(alpha: 0.10),
                            tokens.accentSoft,
                          )
                        : tokens.accentSoft,
                    border: Border(
                      bottom: BorderSide(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: UiTextField(
                          controller: _titleController,
                          hint: 'Column / Stage Title...',
                          minimal: true,
                          textStyle: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                          onChanged: (_) => _syncChanges(),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      UiBadge(
                        _wipLimit > 0
                            ? '$totalCards/$_wipLimit'
                            : '$totalCards',
                        variant: isWipExceeded
                            ? UiBadgeVariant.destructive
                            : UiBadgeVariant.outline,
                      ),
                      UiIconButton(
                        icon: LucideIcons.x,
                        tooltip: 'Cancel changes',
                        size: UiButtonSize.xs,
                        onPressed: widget.onCancel,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (detailsSection != null) ...[
                          detailsSection,
                          const SizedBox(height: AppSpacing.sm),
                        ],
                        cardListContent,
                        const SizedBox(height: AppSpacing.xs),
                        addCardInput,
                      ],
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.panel,
                    border: Border(
                      top: BorderSide(
                        color: tokens.panelBorder,
                        width: AppBorder.thin,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildFilterButton('all', 'All'),
                              const SizedBox(width: AppSpacing.xxs),
                              _buildFilterButton('active', 'Active'),
                              const SizedBox(width: AppSpacing.xxs),
                              _buildFilterButton('done', 'Done'),
                              const SizedBox(width: AppSpacing.sm),
                              Text(
                                'WIP',
                                style: Theme.of(context).textTheme.labelSmall!
                                    .copyWith(color: tokens.textMuted),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              SizedBox(
                                width: 38,
                                child: UiTextField(
                                  controller: _wipLimitController,
                                  minimal: true,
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
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      UiButton(
                        onPressed: widget.onCancel,
                        variant: UiButtonVariant.ghost,
                        size: UiButtonSize.xs,
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      UiButton(
                        onPressed: _saveEmbeddedChanges,
                        variant: UiButtonVariant.primary,
                        size: UiButtonSize.xs,
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                Row(
                  children: [
                    Icon(
                      LucideIcons.columns3,
                      color: tokens.textMuted,
                      size: 20,
                    ),
                    SizedBox(
                      width: shortCompactViewport
                          ? AppSpacing.xs + AppSpacing.xxs
                          : AppSpacing.md,
                    ),
                    Expanded(
                      child: UiTextField(
                        controller: _titleController,
                        hint: 'Column / Stage Title...',
                        onChanged: (_) => _syncChanges(),
                      ),
                    ),
                    UiIconButton(
                      icon: LucideIcons.x,
                      tooltip: 'Close Modal',
                      size: UiButtonSize.sm,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                SizedBox(
                  height: shortCompactViewport ? AppSpacing.xs : AppSpacing.sm,
                ),
                if (AppResponsive.isCompact(context))
                  SizedBox(
                    height: AppControlSize.minimumHitTarget,
                    child: Scrollbar(
                      controller: _headerColorScrollController,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: _headerColorScrollController,
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final entry in _palette) ...[
                              if (entry != _palette.first)
                                const SizedBox(width: AppSpacing.xxs),
                              _buildHeaderColorSwatch(entry),
                            ],
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  Wrap(
                    spacing: AppSpacing.xxs,
                    runSpacing: AppSpacing.xxs,
                    children: [
                      for (final entry in _palette)
                        _buildHeaderColorSwatch(entry),
                    ],
                  ),
                const SizedBox(height: AppSpacing.sm),
                const AppDivider(),
                const SizedBox(
                  height: AppSpacing.sm + AppSpacing.xs + AppSpacing.xxs,
                ),
                wipSection,
                const SizedBox(height: AppSpacing.md),
                filterActions,
                const SizedBox(height: AppSpacing.md),
                addCardInput,
                const SizedBox(height: AppSpacing.md),
                if (detailsSection != null) ...[
                  detailsSection,
                  const SizedBox(height: AppSpacing.sm),
                ],
                Flexible(fit: FlexFit.tight, child: cardListContent),
              ],
            ],
          ),
        ),
      ),
    );
    return widget.embedded
        ? content
        : UiDialog(
            constraints: AppResponsive.dialogConstraints(
              context,
              maxWidth: 720,
              maxHeight: 660,
            ),
            builder: (context, style) => content,
          );
  }

  Widget _buildFilterButton(String key, String label) {
    final isSelected = _filter == key;
    return UiButton(
      onPressed: () {
        setState(() => _filter = key);
        _syncChanges();
      },
      variant: widget.embedded
          ? (isSelected ? UiButtonVariant.secondary : UiButtonVariant.ghost)
          : (isSelected ? UiButtonVariant.primary : UiButtonVariant.outline),
      size: widget.embedded ? UiButtonSize.xs : UiButtonSize.sm,
      child: Text(label),
    );
  }
}

class _BatchAddCardsDialog extends StatefulWidget {
  const _BatchAddCardsDialog({required this.onAdd});

  final ValueChanged<List<String>> onAdd;

  @override
  State<_BatchAddCardsDialog> createState() => _BatchAddCardsDialogState();
}

class _BatchAddCardsDialogState extends State<_BatchAddCardsDialog> {
  late final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return UiDialog(
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: 520,
        maxHeight: 560,
      ),
      builder: (context, style) => SizedBox(
        width: AppResponsive.dialogWidth(context, preferred: 520),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: AppResponsive.dialogHeight(context, preferred: 560),
          ),
          child: Padding(
            padding: AppResponsive.dialogPadding(context),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Batch Add Cards', style: style.titleTextStyle),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Paste multiple lines. Each line creates a new card in this column.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  UiTextField(
                    controller: _controller,
                    hint:
                        'Design Homepage Mockup\nIntegrate Auth APIs\nSetup Cloudflare Worker\nQA Regression Test',
                    minLines: AppResponsive.isCompact(context) ? 3 : 6,
                    maxLines: 8,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      UiButton(
                        onPressed: () => Navigator.of(context).pop(),
                        variant: UiButtonVariant.ghost,
                        child: const Text('Cancel'),
                      ),
                      UiButton(
                        onPressed: () {
                          widget.onAdd(
                            _controller.text
                                .split('\n')
                                .map((line) => line.trim())
                                .where((line) => line.isNotEmpty)
                                .toList(),
                          );
                          Navigator.of(context).pop();
                        },
                        variant: UiButtonVariant.primary,
                        child: const Text('Add All Cards'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
