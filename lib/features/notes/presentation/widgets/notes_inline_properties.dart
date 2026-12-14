import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/app/workspace_timestamp.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/note_markdown_properties.dart';

/// Obsidian-style expandable inline YAML frontmatter Properties section
/// displayed directly beneath the note title.
class NotesInlinePropertiesSection extends StatefulWidget {
  const NotesInlinePropertiesSection({
    required this.markdown,
    required this.onMarkdownChanged,
    this.readOnly = false,
    super.key,
  });

  final String markdown;
  final ValueChanged<String> onMarkdownChanged;
  final bool readOnly;

  @override
  State<NotesInlinePropertiesSection> createState() =>
      _NotesInlinePropertiesSectionState();
}

class _NotesInlinePropertiesSectionState
    extends State<NotesInlinePropertiesSection> {
  bool _expanded = true;
  bool _addingNew = false;
  String? _error;

  void _applyUpdate(String Function() updater) {
    try {
      final updated = updater();
      setState(() => _error = null);
      widget.onMarkdownChanged(updated);
    } on Object catch (error) {
      final message = error is FormatException
          ? error.message
          : error is ArgumentError
          ? error.message?.toString() ?? 'Property could not be updated.'
          : 'Property could not be updated.';
      setState(() => _error = message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final metadata = parseNoteMarkdownMetadata(widget.markdown);
    final malformed = metadata.parseError != null;
    final properties = metadata.yaml is Map ? metadata.yaml as Map : const {};
    final hasProperties = properties.isNotEmpty || malformed || _addingNew;

    if (!hasProperties && widget.readOnly) {
      return const SizedBox.shrink();
    }

    if (!hasProperties) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Align(
          alignment: Alignment.centerLeft,
          child: UiButton(
            key: const ValueKey('notes-inline-property-add'),
            variant: UiButtonVariant.ghost,
            size: UiButtonSize.sm,
            prefix: Icon(
              shadcn.LucideIcons.plus,
              size: 13,
              color: tokens.textMuted,
            ),
            onPressed: () => setState(() {
              _expanded = true;
              _addingNew = true;
              _error = null;
            }),
            child: const Text('Add property'),
          ),
        ),
      );
    }

    return Container(
      key: const ValueKey('notes-inline-properties-section'),
      margin: const EdgeInsets.only(top: AppSpacing.xs),
      decoration: BoxDecoration(
        color: tokens.panel.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(
          color: tokens.panelBorder.withValues(alpha: 0.8),
          width: AppBorder.thin,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            key: const ValueKey('notes-inline-properties-toggle'),
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              child: Row(
                children: [
                  Icon(
                    _expanded
                        ? shadcn.LucideIcons.chevronDown
                        : shadcn.LucideIcons.chevronRight,
                    size: 14,
                    color: tokens.textMuted,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'Properties',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (properties.isNotEmpty) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      '${properties.length}',
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                    ),
                  ],
                  const Spacer(),
                  if (!malformed && !widget.readOnly)
                    UiButton(
                      key: const ValueKey('notes-inline-property-add'),
                      variant: UiButtonVariant.ghost,
                      size: UiButtonSize.sm,
                      prefix: Icon(
                        shadcn.LucideIcons.plus,
                        size: 13,
                        color: tokens.textMuted,
                      ),
                      onPressed: () => setState(() {
                        _expanded = true;
                        _addingNew = true;
                        _error = null;
                      }),
                      child: const Text('Add property'),
                    ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            Divider(
              height: 1,
              thickness: AppBorder.thin,
              color: tokens.panelBorder.withValues(alpha: 0.5),
            ),
            if (malformed)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Text(
                  'Malformed YAML frontmatter. Fix it in Markdown source before editing Properties.',
                  key: const ValueKey('notes-inline-properties-malformed'),
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tokens.warning),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final entry in properties.entries)
                      _InlinePropertyRow(
                        key: ValueKey('inline-property-${entry.key}'),
                        propertyKey: '${entry.key}',
                        value: entry.value,
                        readOnly: widget.readOnly,
                        onRenameKey: (newKey, type, value) => _applyUpdate(
                          () => renameNoteMarkdownProperty(
                            widget.markdown,
                            oldKey: '${entry.key}',
                            newKey: newKey,
                            type: type,
                            value: value,
                          ),
                        ),
                        onUpdateValue: (type, value) => _applyUpdate(
                          () => setNoteMarkdownProperty(
                            widget.markdown,
                            key: '${entry.key}',
                            type: type,
                            value: value,
                          ),
                        ),
                        onRemove: () => _applyUpdate(
                          () => removeNoteMarkdownProperty(
                            widget.markdown,
                            key: '${entry.key}',
                          ),
                        ),
                      ),
                    if (_addingNew && !widget.readOnly)
                      _InlineNewPropertyRow(
                        existingKeys: {
                          for (final key in properties.keys) '$key',
                        },
                        onCancel: () => setState(() => _addingNew = false),
                        onSave: (key, type, value) {
                          _applyUpdate(
                            () => setNoteMarkdownProperty(
                              widget.markdown,
                              key: key,
                              type: type,
                              value: value,
                            ),
                          );
                          if (_error == null && mounted) {
                            setState(() => _addingNew = false);
                          }
                        },
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(
                          _error!,
                          key: const ValueKey('notes-inline-properties-error'),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: tokens.danger),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _InlinePropertyRow extends StatefulWidget {
  const _InlinePropertyRow({
    required this.propertyKey,
    required this.value,
    required this.readOnly,
    required this.onRenameKey,
    required this.onUpdateValue,
    required this.onRemove,
    super.key,
  });

  final String propertyKey;
  final Object? value;
  final bool readOnly;
  final void Function(String newKey, NotePropertyType type, Object value)
  onRenameKey;
  final void Function(NotePropertyType type, Object value) onUpdateValue;
  final VoidCallback onRemove;

  @override
  State<_InlinePropertyRow> createState() => _InlinePropertyRowState();
}

class _InlinePropertyRowState extends State<_InlinePropertyRow> {
  bool _editingKey = false;
  bool _editingScalar = false;
  bool _addingListItem = false;
  late final TextEditingController _keyController = TextEditingController(
    text: widget.propertyKey,
  );
  late final TextEditingController _scalarController = TextEditingController(
    text: _scalarDisplay(widget.value),
  );
  late final TextEditingController _listItemController =
      TextEditingController();

  @override
  void didUpdateWidget(covariant _InlinePropertyRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.propertyKey != widget.propertyKey && !_editingKey) {
      _keyController.text = widget.propertyKey;
    }
    if (oldWidget.value != widget.value && !_editingScalar) {
      _scalarController.text = _scalarDisplay(widget.value);
    }
  }

  @override
  void dispose() {
    _keyController.dispose();
    _scalarController.dispose();
    _listItemController.dispose();
    super.dispose();
  }

  NotePropertyType get _type => _inferType(widget.propertyKey, widget.value);

  Object _normalizedCurrentValue() {
    switch (_type) {
      case NotePropertyType.checkbox:
        return widget.value == true;
      case NotePropertyType.number:
        return widget.value is num ? widget.value as num : 0;
      case NotePropertyType.dateTime:
        return _parseDate(widget.value) ?? DateTime.now().toUtc();
      case NotePropertyType.list:
      case NotePropertyType.tags:
      case NotePropertyType.aliases:
        return _stringList(widget.value);
      case NotePropertyType.text:
        return widget.value?.toString() ?? '';
    }
  }

  void _commitKeyRename() {
    final nextKey = _keyController.text.trim();
    setState(() => _editingKey = false);
    if (nextKey.isEmpty || nextKey == widget.propertyKey) {
      _keyController.text = widget.propertyKey;
      return;
    }
    widget.onRenameKey(nextKey, _type, _normalizedCurrentValue());
  }

  void _commitScalar() {
    final raw = _scalarController.text;
    setState(() => _editingScalar = false);
    if (_type == NotePropertyType.number) {
      final parsed = num.tryParse(raw.trim());
      if (parsed == null || (parsed is double && !parsed.isFinite)) {
        _scalarController.text = _scalarDisplay(widget.value);
        return;
      }
      widget.onUpdateValue(NotePropertyType.number, parsed);
      return;
    }
    widget.onUpdateValue(NotePropertyType.text, raw);
  }

  Future<void> _pickDate() async {
    final current = _parseDate(widget.value);
    final currentLocal = current?.toLocal();
    final picked = await showDatePicker(
      context: context,
      initialDate: currentLocal ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    final next = DateTime(
      picked.year,
      picked.month,
      picked.day,
      currentLocal?.hour ?? 0,
      currentLocal?.minute ?? 0,
      currentLocal?.second ?? 0,
    ).toUtc();
    widget.onUpdateValue(NotePropertyType.dateTime, next);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final type = _type;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 132,
            child: _editingKey && !widget.readOnly
                ? TextField(
                    key: ValueKey(
                      'inline-property-key-input-${widget.propertyKey}',
                    ),
                    controller: _keyController,
                    autofocus: true,
                    style: Theme.of(
                      context,
                    ).textTheme.labelMedium?.copyWith(color: tokens.text),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 4),
                    ),
                    onSubmitted: (_) => _commitKeyRename(),
                    onTapOutside: (_) => _commitKeyRename(),
                  )
                : InkWell(
                    key: ValueKey('inline-property-key-${widget.propertyKey}'),
                    onTap: widget.readOnly
                        ? null
                        : () => setState(() => _editingKey = true),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _typeIcon(type),
                            size: 13,
                            color: tokens.textMuted,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Text(
                              widget.propertyKey,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(color: tokens.textMuted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(child: _buildValueEditor(context, tokens, type)),
          if (!widget.readOnly)
            UiIconButton(
              key: ValueKey('inline-property-remove-${widget.propertyKey}'),
              tooltip: 'Remove ${widget.propertyKey}',
              size: UiButtonSize.sm,
              icon: shadcn.LucideIcons.x,
              onPressed: widget.onRemove,
            ),
        ],
      ),
    );
  }

  Widget _buildValueEditor(
    BuildContext context,
    AppTokens tokens,
    NotePropertyType type,
  ) {
    switch (type) {
      case NotePropertyType.checkbox:
        return Align(
          alignment: Alignment.centerLeft,
          child: UiSwitch(
            key: ValueKey('inline-property-checkbox-${widget.propertyKey}'),
            semanticsLabel: widget.propertyKey,
            value: widget.value == true,
            onChange: widget.readOnly
                ? null
                : (next) =>
                      widget.onUpdateValue(NotePropertyType.checkbox, next),
          ),
        );
      case NotePropertyType.dateTime:
        final date = _parseDate(widget.value);
        final formatted = date != null
            ? formatWorkspaceDateKey(date.toLocal())
            : '${widget.value ?? ''}';
        return Align(
          alignment: Alignment.centerLeft,
          child: InkWell(
            key: ValueKey('inline-property-date-${widget.propertyKey}'),
            onTap: widget.readOnly ? null : _pickDate,
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 3,
              ),
              decoration: BoxDecoration(
                color: tokens.panelElevated,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    shadcn.LucideIcons.calendar,
                    size: 12,
                    color: tokens.textMuted,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    formatted,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: tokens.text),
                  ),
                ],
              ),
            ),
          ),
        );
      case NotePropertyType.tags:
      case NotePropertyType.aliases:
      case NotePropertyType.list:
        final items = _stringList(widget.value);
        return Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (var i = 0; i < items.length; i++)
              Container(
                key: ValueKey(
                  'inline-property-pill-${widget.propertyKey}-${items[i]}',
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: type == NotePropertyType.tags
                      ? tokens.accentSoft
                      : tokens.panelElevated,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      type == NotePropertyType.tags ? '#${items[i]}' : items[i],
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: type == NotePropertyType.tags
                            ? tokens.accent
                            : tokens.text,
                      ),
                    ),
                    if (!widget.readOnly) ...[
                      const SizedBox(width: 4),
                      InkWell(
                        key: ValueKey(
                          'inline-property-pill-remove-${widget.propertyKey}-${items[i]}',
                        ),
                        onTap: () {
                          final updated = List<String>.of(items)..removeAt(i);
                          widget.onUpdateValue(type, updated);
                        },
                        child: Icon(
                          shadcn.LucideIcons.x,
                          size: 11,
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (!widget.readOnly)
              _addingListItem
                  ? SizedBox(
                      width: 110,
                      child: TextField(
                        key: ValueKey(
                          'inline-property-item-input-${widget.propertyKey}',
                        ),
                        controller: _listItemController,
                        autofocus: true,
                        style: Theme.of(
                          context,
                        ).textTheme.labelSmall?.copyWith(color: tokens.text),
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: 'Add…',
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 3),
                        ),
                        onSubmitted: (value) {
                          final trimmed = value.trim();
                          _listItemController.clear();
                          setState(() => _addingListItem = false);
                          if (trimmed.isEmpty) return;
                          widget.onUpdateValue(type, [...items, trimmed]);
                        },
                        onTapOutside: (_) {
                          _listItemController.clear();
                          setState(() => _addingListItem = false);
                        },
                      ),
                    )
                  : InkWell(
                      key: ValueKey(
                        'inline-property-add-item-${widget.propertyKey}',
                      ),
                      onTap: () => setState(() => _addingListItem = true),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Icon(
                          shadcn.LucideIcons.plus,
                          size: 13,
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
          ],
        );
      case NotePropertyType.number:
      case NotePropertyType.text:
        if (_editingScalar && !widget.readOnly) {
          return TextField(
            key: ValueKey(
              type == NotePropertyType.number
                  ? 'inline-property-number-input-${widget.propertyKey}'
                  : 'inline-property-value-input-${widget.propertyKey}',
            ),
            controller: _scalarController,
            autofocus: true,
            keyboardType: type == NotePropertyType.number
                ? const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  )
                : TextInputType.text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tokens.text),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 4),
            ),
            onSubmitted: (_) => _commitScalar(),
            onTapOutside: (_) => _commitScalar(),
          );
        }
        return InkWell(
          key: ValueKey(
            type == NotePropertyType.number
                ? 'inline-property-number-${widget.propertyKey}'
                : 'inline-property-value-${widget.propertyKey}',
          ),
          onTap: widget.readOnly
              ? null
              : () => setState(() => _editingScalar = true),
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: 4,
            ),
            child: Text(
              _scalarDisplay(widget.value).isEmpty
                  ? 'Empty'
                  : _scalarDisplay(widget.value),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: _scalarDisplay(widget.value).isEmpty
                    ? tokens.textMuted
                    : tokens.text,
              ),
            ),
          ),
        );
    }
  }
}

class _InlineNewPropertyRow extends StatefulWidget {
  const _InlineNewPropertyRow({
    required this.existingKeys,
    required this.onSave,
    required this.onCancel,
  });

  final Set<String> existingKeys;
  final void Function(String key, NotePropertyType type, Object value) onSave;
  final VoidCallback onCancel;

  @override
  State<_InlineNewPropertyRow> createState() => _InlineNewPropertyRowState();
}

class _InlineNewPropertyRowState extends State<_InlineNewPropertyRow> {
  final _keyController = TextEditingController();
  final _valueController = TextEditingController();
  NotePropertyType _type = NotePropertyType.text;
  bool _checkboxValue = false;
  DateTime _dateValue = DateTime.now().toUtc();
  String? _localError;

  @override
  void dispose() {
    _keyController.dispose();
    _valueController.dispose();
    super.dispose();
  }

  void _submit() {
    final key = _keyController.text.trim();
    if (key.isEmpty) {
      setState(() => _localError = 'Enter a property name.');
      return;
    }
    if (widget.existingKeys.contains(key)) {
      setState(() => _localError = 'Property "$key" already exists.');
      return;
    }
    final Object value;
    switch (_type) {
      case NotePropertyType.text:
        value = _valueController.text;
      case NotePropertyType.list:
      case NotePropertyType.tags:
      case NotePropertyType.aliases:
        value = _valueController.text
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(growable: false);
      case NotePropertyType.number:
        final parsed = num.tryParse(_valueController.text.trim());
        if (parsed == null || (parsed is double && !parsed.isFinite)) {
          setState(() => _localError = 'Enter a valid number.');
          return;
        }
        value = parsed;
      case NotePropertyType.checkbox:
        value = _checkboxValue;
      case NotePropertyType.dateTime:
        value = _dateValue;
    }
    widget.onSave(key, _type, value);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      key: const ValueKey('inline-property-new-row'),
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 132,
                child: UiTextField(
                  key: const ValueKey('inline-property-new-key'),
                  controller: _keyController,
                  autofocus: true,
                  hint: 'name',
                ),
              ),
              SizedBox(
                width: 120,
                child: UiSelect<NotePropertyType>(
                  key: const ValueKey('inline-property-new-type'),
                  value: _type,
                  items: const {
                    'Text': NotePropertyType.text,
                    'Tags': NotePropertyType.tags,
                    'Aliases': NotePropertyType.aliases,
                    'Number': NotePropertyType.number,
                    'Checkbox': NotePropertyType.checkbox,
                    'Date': NotePropertyType.dateTime,
                    'List': NotePropertyType.list,
                  },
                  onChanged: (next) {
                    if (next != null) {
                      setState(() {
                        _type = next;
                        _localError = null;
                      });
                    }
                  },
                ),
              ),
              if (_type == NotePropertyType.checkbox)
                UiSwitch(
                  key: const ValueKey('inline-property-new-checkbox'),
                  value: _checkboxValue,
                  onChange: (v) => setState(() => _checkboxValue = v),
                )
              else if (_type == NotePropertyType.dateTime)
                UiButton(
                  key: const ValueKey('inline-property-new-date'),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _dateValue.toLocal(),
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null && mounted) {
                      setState(() {
                        _dateValue = DateTime.utc(
                          picked.year,
                          picked.month,
                          picked.day,
                        );
                      });
                    }
                  },
                  child: Text(formatWorkspaceDateKey(_dateValue.toLocal())),
                )
              else
                SizedBox(
                  width: 180,
                  child: UiTextField(
                    key: const ValueKey('inline-property-new-value'),
                    controller: _valueController,
                    hint:
                        _type == NotePropertyType.list ||
                            _type == NotePropertyType.tags ||
                            _type == NotePropertyType.aliases
                        ? 'comma, separated'
                        : 'value',
                    onSubmitted: (_) => _submit(),
                  ),
                ),
              UiButton(
                key: const ValueKey('inline-property-new-save'),
                size: UiButtonSize.sm,
                onPressed: _submit,
                child: const Text('Add'),
              ),
              UiIconButton(
                tooltip: 'Cancel',
                size: UiButtonSize.sm,
                icon: shadcn.LucideIcons.x,
                onPressed: widget.onCancel,
              ),
            ],
          ),
          if (_localError != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs),
              child: Text(
                _localError!,
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: tokens.danger),
              ),
            ),
        ],
      ),
    );
  }
}

NotePropertyType _inferType(String key, Object? value) {
  if (key == 'tags') return NotePropertyType.tags;
  if (key == 'aliases') return NotePropertyType.aliases;
  if (value is DateTime) return NotePropertyType.dateTime;
  if (value is String &&
      RegExp(r'^\d{4}-\d{2}-\d{2}(?:T.*)?$').hasMatch(value.trim())) {
    if (DateTime.tryParse(value.trim()) != null) {
      return NotePropertyType.dateTime;
    }
  }
  if (value is bool) return NotePropertyType.checkbox;
  if (value is num) return NotePropertyType.number;
  if (value is List) return NotePropertyType.list;
  return NotePropertyType.text;
}

DateTime? _parseDate(Object? value) {
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value.trim());
  return null;
}

List<String> _stringList(Object? value) {
  if (value is List) {
    return [
      for (final item in value)
        if (item != null) '$item',
    ];
  }
  if (value is String && value.trim().isNotEmpty) {
    return [value.trim()];
  }
  return const [];
}

String _scalarDisplay(Object? value) {
  if (value == null) return '';
  if (value is Iterable && value is! String) {
    return value.map((e) => '$e').join(', ');
  }
  return '$value';
}

IconData _typeIcon(NotePropertyType type) => switch (type) {
  NotePropertyType.tags => shadcn.LucideIcons.hash,
  NotePropertyType.aliases => shadcn.LucideIcons.atSign,
  NotePropertyType.list => shadcn.LucideIcons.list,
  NotePropertyType.number => shadcn.LucideIcons.hash,
  NotePropertyType.checkbox => shadcn.LucideIcons.squareCheck,
  NotePropertyType.dateTime => shadcn.LucideIcons.calendar,
  NotePropertyType.text => shadcn.LucideIcons.alignLeft,
};
