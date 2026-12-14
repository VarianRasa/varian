import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/notes/domain/note_markdown_metadata.dart';
import 'package:varian/features/notes/domain/note_markdown_properties.dart';

class NotesPropertiesPanel extends StatefulWidget {
  const NotesPropertiesPanel({
    required this.markdown,
    required this.onMarkdownChanged,
    super.key,
  });

  final String markdown;
  final ValueChanged<String> onMarkdownChanged;

  @override
  State<NotesPropertiesPanel> createState() => _NotesPropertiesPanelState();
}

class _NotesPropertiesPanelState extends State<NotesPropertiesPanel> {
  late String _markdown = widget.markdown;
  String? _message;

  @override
  void didUpdateWidget(covariant NotesPropertiesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.markdown != widget.markdown) _markdown = widget.markdown;
  }

  @override
  Widget build(BuildContext context) {
    final metadata = parseNoteMarkdownMetadata(_markdown);
    final properties = metadata.yaml is Map ? metadata.yaml as Map : const {};
    final malformed = metadata.parseError != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Properties',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (!malformed)
              UiIconButton(
                key: const ValueKey('notes-property-add'),
                tooltip: 'Add property',
                onPressed: _addProperty,
                icon: shadcn.LucideIcons.plus,
              ),
          ],
        ),
        if (malformed)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: Text(
              'Malformed YAML frontmatter. Fix it in Markdown source before editing Properties.',
              key: ValueKey('notes-properties-malformed'),
            ),
          )
        else if (properties.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: Text('No Properties yet.'),
          )
        else
          Expanded(
            child: ListView(
              children: [
                for (final entry in properties.entries)
                  Padding(
                    key: ValueKey('notes-property-${entry.key}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${entry.key}',
                                style: TextStyle(color: context.appTokens.text),
                              ),
                              Text(
                                _displayValue(entry.value),
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: context.appTokens.textMuted,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        Wrap(
                          spacing: 0,
                          children: [
                            UiIconButton(
                              key: ValueKey('notes-property-edit-${entry.key}'),
                              tooltip: 'Edit ${entry.key}',
                              onPressed: () => _editProperty(
                                key: '${entry.key}',
                                value: entry.value,
                              ),
                              icon: shadcn.LucideIcons.pencil,
                            ),
                            UiIconButton(
                              key: ValueKey(
                                'notes-property-remove-${entry.key}',
                              ),
                              tooltip: 'Remove ${entry.key}',
                              onPressed: () => _removeProperty('${entry.key}'),
                              icon: shadcn.LucideIcons.x,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: Text(
              _message!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }

  Future<void> _addProperty() => _editProperty();

  Future<void> _editProperty({String? key, Object? value}) async {
    final metadata = parseNoteMarkdownMetadata(_markdown);
    if (metadata.parseError != null) return;
    final properties = metadata.yaml is Map ? metadata.yaml as Map : const {};
    final draft = await showUiDialog<_PropertyDraft>(
      context: context,
      builder: (context) => _PropertyEditorDialog(
        keyName: key,
        value: value,
        existingKeys: properties.keys.map((item) => '$item').toSet(),
      ),
    );
    if (draft == null || !mounted) return;
    try {
      final updated = key != null && draft.key != key
          ? renameNoteMarkdownProperty(
              _markdown,
              oldKey: key,
              newKey: draft.key,
              type: draft.type,
              value: draft.value,
            )
          : setNoteMarkdownProperty(
              _markdown,
              key: draft.key,
              type: draft.type,
              value: draft.value,
            );
      setState(() {
        _markdown = updated;
        _message = null;
      });
      widget.onMarkdownChanged(updated);
    } on Object catch (error) {
      setState(() => _message = _errorMessage(error));
    }
  }

  void _removeProperty(String key) {
    try {
      final updated = removeNoteMarkdownProperty(_markdown, key: key);
      setState(() {
        _markdown = updated;
        _message = null;
      });
      widget.onMarkdownChanged(updated);
    } on Object catch (error) {
      setState(() => _message = _errorMessage(error));
    }
  }

  String _errorMessage(Object error) => error is FormatException
      ? error.message
      : error is ArgumentError
      ? error.message?.toString() ?? 'Property could not be saved.'
      : 'Property could not be saved.';
}

class _PropertyDraft {
  const _PropertyDraft({
    required this.key,
    required this.type,
    required this.value,
  });

  final String key;
  final NotePropertyType type;
  final Object value;
}

class _PropertyEditorDialog extends StatefulWidget {
  const _PropertyEditorDialog({
    required this.keyName,
    required this.value,
    required this.existingKeys,
  });

  final String? keyName;
  final Object? value;
  final Set<String> existingKeys;

  @override
  State<_PropertyEditorDialog> createState() => _PropertyEditorDialogState();
}

class _PropertyEditorDialogState extends State<_PropertyEditorDialog> {
  late final _keyController = TextEditingController(text: widget.keyName ?? '');
  late final _valueController = TextEditingController(
    text: _initialValue(widget.value),
  );
  late NotePropertyType _type = _propertyType(widget.keyName, widget.value);
  late bool _checkboxValue = widget.value == true;
  String? _error;

  @override
  void dispose() {
    _keyController.dispose();
    _valueController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final heading = widget.keyName == null ? 'Add property' : 'Edit property';
    return UiDialog(
      semanticsLabel: heading,
      constraints: AppResponsive.dialogConstraints(context, maxWidth: 440),
      builder: (context, _) => SingleChildScrollView(
        padding: AppResponsive.dialogPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDialogHeader(
              title: heading,
              icon: shadcn.LucideIcons.slidersHorizontal,
              onClose: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: AppSpacing.md),
            UiTextField(
              key: const ValueKey('note-property-key-input'),
              controller: _keyController,
              autofocus: widget.keyName == null,
              label: 'Name',
            ),
            const SizedBox(height: AppSpacing.md),
            UiSelect<NotePropertyType>(
              key: const ValueKey('note-property-type-input'),
              label: 'Type',
              value: _type,
              items: {
                for (final type in NotePropertyType.values)
                  _typeLabel(type): type,
              },
              onChanged: (type) {
                if (type != null) setState(() => _type = type);
              },
            ),
            if (_type == NotePropertyType.checkbox)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: UiSwitch(
                  key: const ValueKey('note-property-checkbox-input'),
                  value: _checkboxValue,
                  onChange: (value) => setState(() => _checkboxValue = value),
                  label: const Text('Value'),
                ),
              )
            else ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: UiTextField(
                      key: const ValueKey('note-property-value-input'),
                      controller: _valueController,
                      keyboardType: _type == NotePropertyType.number
                          ? const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            )
                          : TextInputType.multiline,
                      minLines:
                          _type == NotePropertyType.list ||
                              _type == NotePropertyType.tags ||
                              _type == NotePropertyType.aliases
                          ? 3
                          : 1,
                      maxLines:
                          _type == NotePropertyType.list ||
                              _type == NotePropertyType.tags ||
                              _type == NotePropertyType.aliases
                          ? 6
                          : 3,
                      label: _type == NotePropertyType.dateTime
                          ? 'ISO date-time'
                          : _type == NotePropertyType.list ||
                                _type == NotePropertyType.tags ||
                                _type == NotePropertyType.aliases
                          ? 'One value per line'
                          : 'Value',
                    ),
                  ),
                  if (_type == NotePropertyType.dateTime) ...[
                    const SizedBox(width: AppSpacing.xs),
                    UiIconButton(
                      key: const ValueKey('note-property-date-picker'),
                      tooltip: 'Pick date',
                      icon: shadcn.LucideIcons.calendar,
                      onPressed: _pickDate,
                    ),
                  ],
                ],
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              UiAlert(
                title: _error!,
                icon: shadcn.LucideIcons.circleAlert,
                variant: UiAlertVariant.destructive,
                liveRegion: true,
              ),
            ],
            const AppDivider(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
            ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                UiButton(
                  variant: UiButtonVariant.ghost,
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                UiButton(
                  key: const ValueKey('note-property-save'),
                  onPressed: _save,
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final parsed = DateTime.tryParse(_valueController.text.trim());
    final initial = (parsed ?? DateTime.now()).toLocal();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    final preserved = DateTime.utc(
      picked.year,
      picked.month,
      picked.day,
      parsed?.toUtc().hour ?? 0,
      parsed?.toUtc().minute ?? 0,
      parsed?.toUtc().second ?? 0,
    );
    _valueController.text = preserved.toIso8601String();
    setState(() => _error = null);
  }

  void _save() {
    final key = _keyController.text;
    if (key != widget.keyName && widget.existingKeys.contains(key)) {
      setState(() => _error = 'A property with this name already exists.');
      return;
    }
    final Object? value;
    switch (_type) {
      case NotePropertyType.text:
        value = _valueController.text;
      case NotePropertyType.list:
      case NotePropertyType.tags:
      case NotePropertyType.aliases:
        value = _valueController.text
            .split('\n')
            .where((line) => line.isNotEmpty)
            .toList();
      case NotePropertyType.number:
        value = num.tryParse(_valueController.text.trim());
        if (value == null || (value is double && !value.isFinite)) {
          setState(() => _error = 'Enter a valid finite number.');
          return;
        }
      case NotePropertyType.checkbox:
        value = _checkboxValue;
      case NotePropertyType.dateTime:
        value = DateTime.tryParse(_valueController.text.trim());
        if (value == null) {
          setState(() => _error = 'Enter a valid ISO date-time.');
          return;
        }
    }
    try {
      _validatePropertyDraft(key, _type, value);
    } on Object catch (error) {
      setState(
        () => _error = error is ArgumentError
            ? error.message?.toString() ?? 'Check the property value.'
            : 'Check the property value.',
      );
      return;
    }
    Navigator.of(
      context,
    ).pop(_PropertyDraft(key: key, type: _type, value: value));
  }

  void _validatePropertyDraft(String key, NotePropertyType type, Object value) {
    setNoteMarkdownProperty('---\n---\n', key: key, type: type, value: value);
  }
}

NotePropertyType _propertyType(String? key, Object? value) {
  if (key == 'tags') return NotePropertyType.tags;
  if (key == 'aliases') return NotePropertyType.aliases;
  if (value is DateTime) return NotePropertyType.dateTime;
  if (value is bool) return NotePropertyType.checkbox;
  if (value is num) return NotePropertyType.number;
  if (value is List && value.every((item) => item is String)) {
    return NotePropertyType.list;
  }
  return NotePropertyType.text;
}

String _initialValue(Object? value) {
  if (value is DateTime) return value.toUtc().toIso8601String();
  if (value is List && value.every((item) => item is String)) {
    return value.join('\n');
  }
  return value?.toString() ?? '';
}

String _displayValue(Object? value) {
  if (value is Iterable && value is! String) {
    return value.map(_displayValue).join(', ');
  }
  if (value is Map) {
    return value.entries
        .map((entry) => '${entry.key}: ${_displayValue(entry.value)}')
        .join(', ');
  }
  return value?.toString() ?? 'null';
}

String _typeLabel(NotePropertyType type) => switch (type) {
  NotePropertyType.text => 'Text',
  NotePropertyType.list => 'List',
  NotePropertyType.number => 'Number',
  NotePropertyType.checkbox => 'Checkbox',
  NotePropertyType.dateTime => 'Date-time',
  NotePropertyType.tags => 'Tags',
  NotePropertyType.aliases => 'Aliases',
};
