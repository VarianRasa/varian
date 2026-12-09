import 'dart:math' as math;

import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/app/responsive.dart';
import '../../../../domain/models/node.dart';
import '../../../../domain/models/node_payload.dart';

class TableMatrixEditorModal extends StatefulWidget {
  final CanvasNode node;
  final ValueChanged<CanvasNode> onSave;
  final VoidCallback onCancel;
  final bool embedded;

  const TableMatrixEditorModal({
    super.key,
    required this.node,
    required this.onSave,
    required this.onCancel,
    this.embedded = false,
  });

  /// Opens the table editor in a dialog that forwards saves to [onUpdate]
  /// and closes on save/cancel. Matches the TodoList/Component show pattern
  /// the responsive editor tests and canvas callers expect.
  static Future<void> show(
    BuildContext context, {
    required CanvasNode node,
    required ValueChanged<CanvasNode> onUpdate,
  }) {
    return showUiDialog<void>(
      context: context,
      builder: (dialogContext) => TableMatrixEditorModal(
        node: node,
        embedded: false,
        onSave: (updated) {
          onUpdate(updated);
          if (dialogContext.mounted) Navigator.of(dialogContext).pop();
        },
        onCancel: () {
          if (dialogContext.mounted) Navigator.of(dialogContext).pop();
        },
      ),
    );
  }

  @override
  State<TableMatrixEditorModal> createState() => _TableMatrixEditorModalState();
}

class _TableMatrixEditorModalState extends State<TableMatrixEditorModal> {
  late TablePayload _payload;
  late TablePayload _pendingPayload;
  late TextEditingController _titleController;
  late List<String> _columns;
  late List<List<String>> _rows;
  late List<TableCellType> _columnTypes;
  final Map<String, TextEditingController> _cellControllers = {};
  final Map<int, TextEditingController> _columnControllers = {};

  TextEditingController _cellController(
    int rowIndex,
    int colIndex,
    String value,
  ) {
    final key = '$rowIndex:$colIndex';
    final controller = _cellControllers.putIfAbsent(
      key,
      () => TextEditingController(text: value),
    );
    if (controller.text != value && !controller.value.composing.isValid) {
      controller.value = controller.value.copyWith(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
        composing: TextRange.empty,
      );
    }
    return controller;
  }

  TextEditingController _columnController(int colIndex, String value) {
    final controller = _columnControllers.putIfAbsent(
      colIndex,
      () => TextEditingController(text: value),
    );
    if (controller.text != value && !controller.value.composing.isValid) {
      controller.value = controller.value.copyWith(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
        composing: TextRange.empty,
      );
    }
    return controller;
  }

  @override
  void initState() {
    super.initState();
    _payload = widget.node.payload is TablePayload
        ? widget.node.payload as TablePayload
        : TablePayload();
    _pendingPayload = _payload;
    _titleController = TextEditingController(text: _payload.name);
    _columns = List<String>.from(_payload.columns, growable: true);
    _rows = _payload.rows
        .map((r) => List<String>.of(r, growable: true))
        .toList(growable: true);
    _columnTypes = List<TableCellType>.from(
      _payload.columnTypes,
      growable: true,
    );
    while (_columnTypes.length < _columns.length) {
      _columnTypes.add(TableCellType.text);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    for (final controller in _cellControllers.values) {
      controller.dispose();
    }
    for (final controller in _columnControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _syncChanges() {
    final updatedPayload = _payload.copyWith(
      name: _titleController.text.trim(),
      columns: _columns,
      rows: _rows,
      columnTypes: _columnTypes,
    );
    _pendingPayload = updatedPayload;
  }

  void _addRow() {
    setState(() {
      _rows.add(List.filled(_columns.length, '', growable: true));
    });
    _syncChanges();
  }

  void _removeRow(int index) {
    if (_rows.length <= 1) return;
    setState(() {
      _rows.removeAt(index);
    });
    _syncChanges();
  }

  void _addColumn() {
    setState(() {
      _columns.add('Column ${_columns.length + 1}');
      _columnTypes.add(TableCellType.text);
      for (var rowIndex = 0; rowIndex < _rows.length; rowIndex++) {
        _rows[rowIndex] = [..._rows[rowIndex], ''];
      }
    });
    _syncChanges();
  }

  void _removeColumn(int index) {
    if (_columns.length <= 1) return;
    setState(() {
      _columns.removeAt(index);
      if (index < _columnTypes.length) {
        _columnTypes.removeAt(index);
      }
      for (final r in _rows) {
        if (index < r.length) {
          r.removeAt(index);
        }
      }
    });
    _syncChanges();
  }

  bool _validateCell(String val, TableCellType type) {
    if (val.trim().isEmpty) return true;
    switch (type) {
      case TableCellType.number:
        return double.tryParse(val.trim()) != null;
      case TableCellType.currency:
        final clean = val.replaceAll(RegExp(r'[\$,Rp\s]'), '');
        return double.tryParse(clean) != null;
      case TableCellType.percentage:
        final clean = val.replaceAll(RegExp(r'[%\s]'), '');
        return double.tryParse(clean) != null;
      case TableCellType.date:
        return DateTime.tryParse(val.trim()) != null ||
            RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(val.trim()) ||
            RegExp(r'^\d{1,2}/\d{1,2}/\d{4}$').hasMatch(val.trim());
      case TableCellType.time:
        return RegExp(r'^\d{1,2}:\d{2}(:\d{2})?$').hasMatch(val.trim());
      case TableCellType.formula:
        return val.trim().startsWith('=');
      case TableCellType.checkbox:
      case TableCellType.text:
        return true;
    }
  }

  Future<void> _pickDateForCell(int rowIndex, int colIndex) async {
    final cur = _rows[rowIndex][colIndex];
    DateTime initial = DateTime.now();
    final parsed = DateTime.tryParse(cur);
    if (parsed != null) initial = parsed;

    final picked = await showUiDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2050),
    );

    if (picked != null) {
      final formatted =
          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      setState(() {
        _rows[rowIndex][colIndex] = formatted;
      });
      _syncChanges();
    }
  }

  Future<void> _pickTimeForCell(int rowIndex, int colIndex) async {
    final picked = await showUiTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );

    if (picked != null) {
      final formatted =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      setState(() {
        _rows[rowIndex][colIndex] = formatted;
      });
      _syncChanges();
    }
  }

  void _showImportCsvDialog() {
    final csvController = TextEditingController();
    showUiDialog<void>(
      context: context,
      builder: (dialogContext) {
        final tokens = dialogContext.appTokens;
        return UiDialog(
          constraints: AppResponsive.dialogConstraints(
            dialogContext,
            maxWidth: 520,
            maxHeight: 560,
          ),
          builder: (context, style) => SingleChildScrollView(
            child: Padding(
              padding: widget.embedded
                  ? const EdgeInsets.all(AppSpacing.xs)
                  : AppResponsive.dialogPadding(context),
              child: Column(
                children: [
                  Text('Import CSV Data', style: style.titleTextStyle),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Paste comma or tab-separated values. The first row will be used as column headers.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  UiTextField(
                    controller: csvController,
                    hint:
                        'Feature,Priority,Status\nAuth,High,Done\nEngine,High,Active',
                    minLines: 8,
                    maxLines: 8,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      UiButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        variant: UiButtonVariant.ghost,
                        child: const Text('Cancel'),
                      ),
                      UiButton(
                        onPressed: () {
                          final text = csvController.text.trim();
                          if (text.isNotEmpty) {
                            final lines = text
                                .split('\n')
                                .map((line) => line.trim())
                                .where((line) => line.isNotEmpty)
                                .toList();
                            if (lines.isNotEmpty) {
                              final delimiter = lines.first.contains('\t')
                                  ? '\t'
                                  : ',';
                              final headers = lines.first
                                  .split(delimiter)
                                  .map((header) => header.trim())
                                  .toList();
                              final parsedRows = <List<String>>[];
                              for (var i = 1; i < lines.length; i++) {
                                final row = lines[i]
                                    .split(delimiter)
                                    .map((cell) => cell.trim())
                                    .toList();
                                while (row.length < headers.length) {
                                  row.add('');
                                }
                                parsedRows.add(row.sublist(0, headers.length));
                              }
                              setState(() {
                                _columns = headers;
                                _rows = parsedRows.isEmpty
                                    ? [List.filled(headers.length, '')]
                                    : parsedRows;
                                _columnTypes = List.filled(
                                  headers.length,
                                  TableCellType.text,
                                );
                              });
                              _syncChanges();
                            }
                          }
                          Navigator.pop(dialogContext);
                        },
                        variant: UiButtonVariant.primary,
                        child: const Text('Import CSV'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _exportCsv() {
    final buffer = StringBuffer();
    buffer.writeln(
      _columns.map((c) => '"${c.replaceAll('"', '""')}"').join(','),
    );
    for (final row in _rows) {
      buffer.writeln(row.map((c) => '"${c.replaceAll('"', '""')}"').join(','));
    }
    Clipboard.setData(ClipboardData(text: buffer.toString()));
    showUiToast(
      context,
      'CSV data copied to clipboard!',
      variant: UiToastVariant.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final titleField = UiTextField(
      controller: _titleController,
      hint: 'Table Title...',
      minimal: widget.embedded,
      textStyle: widget.embedded
          ? Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 12,
            )
          : null,
      onChanged: (_) => _syncChanges(),
    );
    final closeButton = UiIconButton(
      icon: LucideIcons.x,
      tooltip: 'Close',
      size: UiButtonSize.sm,
      onPressed: widget.onCancel,
    );
    final importButton = UiButton(
      onPressed: _showImportCsvDialog,
      variant: UiButtonVariant.outline,
      size: UiButtonSize.sm,
      prefix: const Icon(LucideIcons.arrowUpToLine, size: 14),
      child: const Text('Import CSV'),
    );
    final exportButton = UiButton(
      onPressed: _exportCsv,
      variant: UiButtonVariant.outline,
      size: UiButtonSize.sm,
      prefix: const Icon(LucideIcons.arrowDownToLine, size: 14),
      child: const Text('Copy CSV'),
    );
    if (widget.embedded) {
      return _buildEmbeddedEditor(
        tokens: tokens,
        titleField: titleField,
        importButton: importButton,
        exportButton: exportButton,
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        borderRadius: BorderRadius.circular(tokens.panelRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Bar
            LayoutBuilder(
              builder: (context, constraints) => constraints.maxWidth < 700
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              LucideIcons.table,
                              color: tokens.accent,
                              size: 20,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(child: titleField),
                            closeButton,
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [importButton, exportButton],
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Icon(LucideIcons.table, color: tokens.accent, size: 20),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: titleField),
                        importButton,
                        const SizedBox(width: AppSpacing.sm),
                        exportButton,
                        const SizedBox(width: AppSpacing.sm),
                        closeButton,
                      ],
                    ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Toolbar Controls (Add Row, Add Col, Toggle Summary)
            _buildToolbar(tokens),

            const SizedBox(height: AppSpacing.md),

            // Spreadsheet Data Table Grid
            Expanded(child: _buildSpreadsheetGrid(tokens)),

            const SizedBox(height: AppSpacing.md),

            LayoutBuilder(
              builder: (context, constraints) {
                final formulaHint = Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.lightbulb,
                      size: AppIconSize.compact,
                      color: tokens.textMuted,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'Formula syntax: =SUM(A1:A5), =AVG(B1:B3), =A1+B1',
                        style: Theme.of(context).textTheme.labelSmall!.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                  ],
                );
                final saveButton = UiButton(
                  onPressed: () {
                    widget.onSave(
                      widget.node.copyWith(payload: _pendingPayload),
                    );
                    if (!widget.embedded) widget.onCancel();
                  },
                  variant: UiButtonVariant.primary,
                  prefix: const Icon(LucideIcons.check, size: 16),
                  child: const Text('Save & Close'),
                );
                if (constraints.maxWidth < 500) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      formulaHint,
                      Align(
                        alignment: Alignment.centerRight,
                        child: saveButton,
                      ),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: formulaHint),
                    const SizedBox(width: AppSpacing.md),
                    saveButton,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmbeddedEditor({
    required AppTokens tokens,
    required Widget titleField,
    required Widget importButton,
    required Widget exportButton,
  }) {
    final header = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Row(
        children: [
          Expanded(child: titleField),
          UiIconButton(
            icon: LucideIcons.x,
            tooltip: 'Cancel changes',
            size: UiButtonSize.xs,
            onPressed: widget.onCancel,
          ),
        ],
      ),
    );

    final footer = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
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
                  UiButton(
                    onPressed: _addRow,
                    variant: UiButtonVariant.ghost,
                    size: UiButtonSize.xs,
                    prefix: const Icon(LucideIcons.plus, size: 12),
                    child: const Text('Add Row'),
                  ),
                  UiButton(
                    onPressed: _addColumn,
                    variant: UiButtonVariant.ghost,
                    size: UiButtonSize.xs,
                    prefix: const Icon(LucideIcons.columns3, size: 12),
                    child: const Text('Add Column'),
                  ),
                  UiButton(
                    onPressed: () {
                      setState(() {
                        _payload = _payload.copyWith(
                          showSummaryRow: !_payload.showSummaryRow,
                        );
                      });
                      _syncChanges();
                    },
                    variant: _payload.showSummaryRow
                        ? UiButtonVariant.secondary
                        : UiButtonVariant.ghost,
                    size: UiButtonSize.xs,
                    child: const Text('Summary'),
                  ),
                  UiMenuButton<String>(
                    icon: LucideIcons.ellipsis,
                    tooltip: 'Table actions',
                    items: const [
                      UiMenuAction(
                        value: 'import',
                        label: 'Import CSV',
                        icon: LucideIcons.arrowUpToLine,
                      ),
                      UiMenuAction(
                        value: 'copy',
                        label: 'Copy CSV',
                        icon: LucideIcons.arrowDownToLine,
                      ),
                    ],
                    onSelected: (action) {
                      if (action == 'import') {
                        _showImportCsvDialog();
                      } else if (action == 'copy') {
                        _exportCsv();
                      }
                    },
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
            onPressed: () =>
                widget.onSave(widget.node.copyWith(payload: _pendingPayload)),
            variant: UiButtonVariant.primary,
            size: UiButtonSize.xs,
            child: const Text('Save'),
          ),
        ],
      ),
    );

    return UiSurface(
      padding: EdgeInsets.zero,
      color: tokens.panel,
      borderColor: tokens.panelBorder,
      borderRadius: BorderRadius.circular(tokens.panelRadius),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(tokens.panelRadius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final colCount = math.max(1, _columns.length);
                  final colWidth = math.max(
                    116.0,
                    constraints.maxWidth / colCount,
                  );
                  return _buildSpreadsheetGrid(
                    tokens,
                    columnWidth: colWidth,
                    fullBleed: true,
                  );
                },
              ),
            ),
            footer,
          ],
        ),
      ),
    );
  }

  Widget _buildToolbar(AppTokens tokens, {bool compact = false}) => Wrap(
    spacing: compact ? AppSpacing.xs : AppSpacing.sm,
    runSpacing: AppSpacing.xs,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      UiButton(
        onPressed: _addRow,
        variant: UiButtonVariant.outline,
        size: compact ? UiButtonSize.xs : UiButtonSize.sm,
        prefix: const Icon(LucideIcons.plus, size: 14),
        child: const Text('Add Row'),
      ),
      UiButton(
        onPressed: _addColumn,
        variant: UiButtonVariant.outline,
        size: compact ? UiButtonSize.xs : UiButtonSize.sm,
        prefix: const Icon(LucideIcons.columns3, size: 14),
        child: const Text('Add Column'),
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Text(
              'Summary Row:',
              style: Theme.of(
                context,
              ).textTheme.labelMedium!.copyWith(color: tokens.textMuted),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          UiSwitch(
            semanticsLabel: 'Summary Row',
            value: _payload.showSummaryRow,
            onChange: (val) {
              setState(() {
                _payload = _payload.copyWith(showSummaryRow: val);
              });
              _syncChanges();
            },
          ),
        ],
      ),
    ],
  );

  Widget _buildSpreadsheetGrid(
    AppTokens tokens, {
    double columnWidth = 180,
    bool fullBleed = false,
  }) => Container(
    key: const ValueKey('table-editor-viewport-frame'),
    decoration: fullBleed
        ? BoxDecoration(color: tokens.panel)
        : BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
    child: ClipRRect(
      borderRadius: fullBleed
          ? BorderRadius.zero
          : BorderRadius.circular(tokens.controlRadius),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SingleChildScrollView(
          scrollDirection: Axis.vertical,
          child: Table(
            defaultColumnWidth: FixedColumnWidth(columnWidth),
            border: fullBleed
                ? TableBorder(
                    horizontalInside: BorderSide(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                    verticalInside: BorderSide(
                      color: tokens.panelBorder.withValues(alpha: 0.6),
                      width: AppBorder.thin,
                    ),
                    bottom: BorderSide(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  )
                : TableBorder.all(
                    color: tokens.panelBorder,
                    width: AppBorder.thin,
                  ),
            children: [
              TableRow(
                decoration: BoxDecoration(color: tokens.accentSoft),
                children: [
                  for (int c = 0; c < _columns.length; c++) _buildHeaderCell(c),
                ],
              ),
              for (int r = 0; r < _rows.length; r++)
                TableRow(
                  decoration: BoxDecoration(
                    color: fullBleed
                        ? (r % 2 == 1
                              ? tokens.accentSoft.withValues(alpha: 0.35)
                              : tokens.panel)
                        : (r % 2 == 0 ? tokens.panelElevated : tokens.panel),
                  ),
                  children: [
                    for (int c = 0; c < _columns.length; c++)
                      _buildDataCell(r, c),
                  ],
                ),
              if (_payload.showSummaryRow)
                TableRow(
                  decoration: BoxDecoration(color: tokens.accentSoft),
                  children: [
                    for (int c = 0; c < _columns.length; c++)
                      _buildSummaryCell(c),
                  ],
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _buildHeaderCell(int colIndex) {
    final tokens = context.appTokens;
    final colType = colIndex < _columnTypes.length
        ? _columnTypes[colIndex]
        : TableCellType.text;
    if (widget.embedded) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xxs,
        ),
        child: Row(
          children: [
            Expanded(
              child: UiTextField(
                controller: _columnController(colIndex, _columns[colIndex]),
                minimal: true,
                textStyle: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                ),
                onChanged: (val) {
                  _columns[colIndex] = val;
                  _syncChanges();
                },
              ),
            ),
            UiMenuButton<TableCellType>(
              tooltip: 'Column type: ${colType.name}',
              trigger: Icon(
                LucideIcons.chevronDown,
                size: 12,
                color: tokens.textMuted,
              ),
              items: [
                for (final type in TableCellType.values)
                  UiMenuAction(
                    value: type,
                    label: type.name.toUpperCase(),
                    selected: type == colType,
                  ),
              ],
              onSelected: (newType) {
                setState(() {
                  while (_columnTypes.length <= colIndex) {
                    _columnTypes.add(TableCellType.text);
                  }
                  _columnTypes[colIndex] = newType;
                });
                _syncChanges();
              },
            ),
            if (_columns.length > 1)
              UiIconButton(
                icon: LucideIcons.x,
                tooltip: 'Remove column',
                size: UiButtonSize.xs,
                color: tokens.textMuted,
                onPressed: () => _removeColumn(colIndex),
              ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs + AppSpacing.xxs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: UiTextField(
                  controller: _columnController(colIndex, _columns[colIndex]),
                  onChanged: (val) {
                    _columns[colIndex] = val;
                    _syncChanges();
                  },
                ),
              ),
              if (_columns.length > 1)
                UiIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Remove column',
                  size: UiButtonSize.sm,
                  onPressed: () => _removeColumn(colIndex),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          UiSelect<TableCellType>(
            items: {
              for (final type in TableCellType.values)
                type.name.toUpperCase(): type,
            },
            value: colType,
            label: 'COLUMN TYPE',
            onChanged: (newType) {
              if (newType == null) return;
              setState(() {
                while (_columnTypes.length <= colIndex) {
                  _columnTypes.add(TableCellType.text);
                }
                _columnTypes[colIndex] = newType;
              });
              _syncChanges();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDataCell(int rowIndex, int colIndex) {
    final tokens = context.appTokens;
    final colType = colIndex < _columnTypes.length
        ? _columnTypes[colIndex]
        : TableCellType.text;
    final val = (colIndex < _rows[rowIndex].length)
        ? _rows[rowIndex][colIndex]
        : '';
    final isValid = _validateCell(val, colType);

    if (colType == TableCellType.checkbox) {
      final checked =
          val.toLowerCase() == 'true' || val == '1' || val.toLowerCase() == 'x';
      return Container(
        height: AppControlSize.minimumHitTarget,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: AppSpacing.sm + AppSpacing.xxs),
        child: Row(
          children: [
            UiCheckbox(
              value: checked,
              semanticsLabel: 'Toggle row ${rowIndex + 1}',
              hitTargetSize: AppControlSize.minimumHitTarget,
              onChange: (b) {
                setState(() {
                  _rows[rowIndex][colIndex] = b ? 'true' : 'false';
                });
                _syncChanges();
              },
            ),
            const Spacer(),
            if (colIndex == _columns.length - 1 && _rows.length > 1)
              UiIconButton(
                icon: LucideIcons.trash2,
                tooltip: 'Remove row',
                variant: widget.embedded
                    ? UiButtonVariant.ghost
                    : UiButtonVariant.destructive,
                color: widget.embedded ? tokens.textMuted : null,
                size: widget.embedded ? UiButtonSize.xs : UiButtonSize.sm,
                onPressed: () => _removeRow(rowIndex),
              ),
          ],
        ),
      );
    }

    return Container(
      height: widget.embedded ? 34 : 44,
      padding: EdgeInsets.symmetric(
        horizontal: widget.embedded ? AppSpacing.xs : AppSpacing.md,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: !isValid
            ? tokens.danger.withValues(alpha: 0.12)
            : Colors.transparent,
        border: !isValid
            ? Border.all(color: tokens.danger, width: AppBorder.thin)
            : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: UiTextField(
              controller: _cellController(rowIndex, colIndex, val),
              minimal: widget.embedded,
              textStyle: widget.embedded
                  ? Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      fontFamily: colType == TableCellType.formula
                          ? AppTypography.monoFamily
                          : null,
                      fontFeatures:
                          colType == TableCellType.number ||
                              colType == TableCellType.currency ||
                              colType == TableCellType.percentage ||
                              colType == TableCellType.date ||
                              colType == TableCellType.time ||
                              colType == TableCellType.formula
                          ? const [FontFeature.tabularFigures()]
                          : null,
                    )
                  : null,
              hint: colType == TableCellType.formula
                  ? '=SUM(...)'
                  : (colType == TableCellType.date
                        ? 'YYYY-MM-DD'
                        : (colType == TableCellType.time ? 'HH:MM' : null)),
              onChanged: (newVal) {
                setState(() {
                  _rows[rowIndex][colIndex] = newVal;
                });
                _syncChanges();
              },
            ),
          ),
          if (!isValid)
            Tooltip(
              message: 'Invalid format for this column type',
              child: Icon(
                LucideIcons.triangleAlert,
                size: 14,
                color: tokens.danger,
              ),
            ),
          if (colType == TableCellType.date)
            UiIconButton(
              icon: LucideIcons.calendar,
              tooltip: 'Pick date',
              size: UiButtonSize.sm,
              onPressed: () => _pickDateForCell(rowIndex, colIndex),
            ),
          if (colType == TableCellType.time)
            UiIconButton(
              icon: LucideIcons.clock,
              tooltip: 'Pick time',
              size: UiButtonSize.sm,
              onPressed: () => _pickTimeForCell(rowIndex, colIndex),
            ),
          if (colIndex == _columns.length - 1 && _rows.length > 1)
            UiIconButton(
              icon: LucideIcons.trash2,
              tooltip: 'Remove row',
              variant: widget.embedded
                  ? UiButtonVariant.ghost
                  : UiButtonVariant.destructive,
              color: widget.embedded ? tokens.textMuted : null,
              size: widget.embedded ? UiButtonSize.xs : UiButtonSize.sm,
              onPressed: () => _removeRow(rowIndex),
            ),
        ],
      ),
    );
  }

  Widget _buildSummaryCell(int colIndex) {
    final tokens = context.appTokens;
    final colType = colIndex < _columnTypes.length
        ? _columnTypes[colIndex]
        : TableCellType.text;
    if (colType == TableCellType.number ||
        colType == TableCellType.currency ||
        colType == TableCellType.percentage) {
      double sum = 0;
      for (final r in _rows) {
        if (colIndex < r.length) {
          final parsed = double.tryParse(
            r[colIndex].replaceAll(RegExp(r'[^0-9.-]'), ''),
          );
          if (parsed != null) {
            sum += parsed;
          }
        }
      }
      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        child: Text(
          'SUM: ${sum == sum.roundToDouble() ? sum.toInt() : sum.toStringAsFixed(2)}',
          style: TextStyle(
            color: tokens.text,
            fontSize: AppTypography.metadataSize,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      child: Text(
        'Count: ${_rows.length}',
        style: TextStyle(
          color: tokens.textMuted,
          fontSize: AppTypography.metadataSize,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
