import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/charts/presentation/chart_node_widget.dart';
import 'package:varian/features/charts/presentation/chart_theme_colors.dart';

class ChartInlineEditor extends StatefulWidget {
  final ChartPayload payload;
  final ValueChanged<ChartPayload> onSave;
  final VoidCallback onCancel;

  const ChartInlineEditor({
    required this.payload,
    required this.onSave,
    required this.onCancel,
    super.key,
  });

  @override
  State<ChartInlineEditor> createState() => _ChartInlineEditorState();
}

class _ChartInlineEditorState extends State<ChartInlineEditor> {
  late ChartPayload _draft;
  late final TextEditingController _titleController;
  late final TextEditingController _pasteController;
  late final ScrollController _scrollController;
  bool _showPasteRow = false;
  String? _pasteError;

  @override
  void initState() {
    super.initState();
    _draft = widget.payload.clone();
    _titleController = TextEditingController(text: _draft.title);
    _pasteController = TextEditingController();
    _scrollController = ScrollController();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _pasteController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  int get _rowCount => [
    _draft.categories.length,
    for (final series in _draft.series) series.values.length,
  ].fold(1, (maxCount, len) => math.max(maxCount, len));

  String _categoryAt(int index) => index < _draft.categories.length
      ? _draft.categories[index]
      : 'Category ${index + 1}';

  double _valueAt(ChartSeries series, int index) =>
      index < series.values.length ? series.values[index] : 0;

  void _updateTitle(String value) {
    final nextTitle = value.trim().isEmpty
        ? '${chartTypeShortLabel(_draft.chartType)} Chart'
        : value;
    setState(() {
      _draft = _draft.copyWith(title: nextTitle);
    });
  }

  void _updateCategory(int index, String value) {
    final categories = List<String>.from(_draft.categories);
    while (categories.length <= index) {
      categories.add('Category ${categories.length + 1}');
    }
    categories[index] = value.trim().isEmpty ? 'Category ${index + 1}' : value;
    setState(() {
      _draft = _draft.copyWith(categories: categories);
    });
  }

  void _updateValue(int seriesIndex, int rowIndex, String raw) {
    final parsed = double.tryParse(raw.trim());
    if (parsed == null || !parsed.isFinite) return;
    final target = _draft.series[seriesIndex];
    final values = List<double>.from(target.values);
    while (values.length <= rowIndex) {
      values.add(0);
    }
    values[rowIndex] = parsed;
    final nextSeries = List<ChartSeries>.from(_draft.series)
      ..[seriesIndex] = target.copyWith(values: values);
    setState(() {
      _draft = _draft.copyWith(series: nextSeries);
    });
  }

  void _updateSeriesName(int seriesIndex, String name) {
    final next = List<ChartSeries>.from(_draft.series)
      ..[seriesIndex] = _draft.series[seriesIndex].copyWith(name: name);
    setState(() {
      _draft = _draft.copyWith(series: next);
    });
  }

  void _cycleSeriesColor(int seriesIndex, List<Color> palette) {
    if (palette.isEmpty) return;
    final current = resolveChartSeriesColor(_draft, seriesIndex, palette);
    final idx = palette.indexWhere((c) => c.toARGB32() == current.toARGB32());
    final nextColor = palette[(idx + 1) % palette.length];
    final nextSeries = List<ChartSeries>.from(_draft.series)
      ..[seriesIndex] = _draft.series[seriesIndex].copyWith(color: nextColor);
    setState(() {
      _draft = _draft.copyWith(series: nextSeries);
    });
  }

  void _addRow() {
    final categories = List<String>.from(_draft.categories)
      ..add('Item ${_rowCount + 1}');
    final nextSeries = [
      for (final series in _draft.series)
        series.copyWith(values: [...series.values, 0]),
    ];
    setState(() {
      _draft = _draft.copyWith(categories: categories, series: nextSeries);
    });
  }

  void _removeRow(int rowIndex) {
    if (_rowCount <= 1) return;
    final categories = List<String>.from(_draft.categories);
    if (rowIndex < categories.length) categories.removeAt(rowIndex);
    final nextSeries = [
      for (final series in _draft.series)
        if (rowIndex < series.values.length)
          series.copyWith(
            values: List<double>.from(series.values)..removeAt(rowIndex),
          )
        else
          series,
    ];
    setState(() {
      _draft = _draft.copyWith(categories: categories, series: nextSeries);
    });
  }

  void _addSeries(List<Color> palette) {
    if (_draft.series.length >= 8) return;
    final index = _draft.series.length;
    final color = palette[index % palette.length];
    setState(() {
      _draft = _draft.copyWith(
        series: [
          ..._draft.series,
          ChartSeries(
            name: 'Series ${index + 1}',
            values: List<double>.filled(_rowCount, 0),
            color: color,
          ),
        ],
      );
    });
  }

  void _removeSeries(int index) {
    if (_draft.series.length <= 1) return;
    final next = List<ChartSeries>.from(_draft.series)..removeAt(index);
    setState(() {
      _draft = _draft.copyWith(series: next);
    });
  }

  void _applyQuickPaste(List<Color> palette) {
    final raw = _pasteController.text.trim();
    if (raw.isEmpty) return;

    try {
      if (raw.startsWith('{') || raw.startsWith('[')) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic> &&
            decoded['categories'] is List &&
            decoded['series'] is List) {
          final parsed = ChartPayload.fromJson(decoded);
          setState(() {
            _draft = _draft.copyWith(
              categories: parsed.categories,
              series: parsed.series,
            );
            _pasteError = null;
            _showPasteRow = false;
          });
          return;
        }
      }

      final lines = raw
          .split(RegExp(r'\r?\n'))
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .take(50)
          .toList();
      if (lines.isEmpty) return;
      final delimiter = lines.any((l) => l.contains('\t')) ? '\t' : ',';
      final rows = lines
          .map((l) => l.split(delimiter).map((c) => c.trim()).toList())
          .toList();
      final hasHeader =
          rows.length > 1 &&
          rows.first.length > 1 &&
          rows.first.skip(1).any((c) => double.tryParse(c) == null);
      final header = hasHeader ? rows.first : null;
      final dataRows = hasHeader ? rows.skip(1).toList() : rows;
      if (dataRows.isEmpty) return;
      final seriesCount = dataRows.fold<int>(
        1,
        (maxCols, r) => math.max(maxCols, r.length - 1),
      );
      final categories = <String>[];
      final seriesValues = List.generate(seriesCount, (_) => <double>[]);
      for (var rIdx = 0; rIdx < dataRows.length; rIdx++) {
        final row = dataRows[rIdx];
        categories.add(row.isNotEmpty && row[0].isNotEmpty ? row[0] : 'R$rIdx');
        for (var sIdx = 0; sIdx < seriesCount; sIdx++) {
          final double? v = sIdx + 1 < row.length
              ? double.tryParse(row[sIdx + 1])
              : 0.0;
          seriesValues[sIdx].add(v != null && v.isFinite ? v : 0.0);
        }
      }
      final nextSeries = [
        for (var i = 0; i < seriesCount; i++)
          ChartSeries(
            name:
                header != null &&
                    i + 1 < header.length &&
                    header[i + 1].isNotEmpty
                ? header[i + 1]
                : i < _draft.series.length
                ? _draft.series[i].name
                : 'Series ${i + 1}',
            values: seriesValues[i],
            color: i < _draft.series.length
                ? resolveChartSeriesColor(_draft, i, palette)
                : palette[i % palette.length],
          ),
      ];
      setState(() {
        _draft = _draft.copyWith(categories: categories, series: nextSeries);
        _pasteError = null;
        _showPasteRow = false;
      });
    } on Object {
      setState(() {
        _pasteError = 'Use CSV/TSV rows or valid chart JSON.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final palette = chartPaletteForContext(context);

    final header = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: tokens.accentSoft,
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Row(
        children: [
          Icon(
            chartTypeIcon(_draft.chartType),
            size: AppIconSize.small,
            color: tokens.accent,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: UiTextField(
              key: const ValueKey('chart-inline-title'),
              controller: _titleController,
              label: 'Chart title',
              showVisibleLabel: false,
              hint: 'Chart title',
              minimal: true,
              textStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              onChanged: _updateTitle,
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          UiMenuButton<ChartType>(
            buttonKey: const ValueKey('chart-inline-type-menu'),
            tooltip: 'Chart type',
            trigger: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(tokens.controlRadius),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    chartTypeShortLabel(_draft.chartType),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    LucideIcons.chevronDown,
                    size: 11,
                    color: tokens.textMuted,
                  ),
                ],
              ),
            ),
            items: [
              for (final type in ChartType.values)
                UiMenuAction<ChartType>(
                  value: type,
                  label: chartTypeLabel(type),
                  icon: chartTypeIcon(type),
                  selected: type == _draft.chartType,
                ),
            ],
            onSelected: (type) => setState(() {
              _draft = _draft.copyWith(chartType: type);
            }),
          ),
          UiIconButton(
            icon: LucideIcons.x,
            tooltip: 'Cancel changes',
            size: UiButtonSize.xs,
            onPressed: widget.onCancel,
          ),
        ],
      ),
    );

    final styleToolbar = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: 2.0,
      ),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          top: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            UiIconButton(
              key: const ValueKey('chart-inline-toggle-grid'),
              icon: LucideIcons.grid3x3,
              tooltip: 'Toggle Grid',
              size: UiButtonSize.xs,
              selected: _draft.showGrid,
              onPressed: () => setState(() {
                _draft = _draft.copyWith(showGrid: !_draft.showGrid);
              }),
            ),
            UiIconButton(
              key: const ValueKey('chart-inline-toggle-legend'),
              icon: LucideIcons.list,
              tooltip: 'Toggle Legend',
              size: UiButtonSize.xs,
              selected: _draft.showLegend,
              onPressed: () => setState(() {
                _draft = _draft.copyWith(showLegend: !_draft.showLegend);
              }),
            ),
            UiIconButton(
              key: const ValueKey('chart-inline-toggle-values'),
              icon: LucideIcons.hash,
              tooltip: 'Toggle Values',
              size: UiButtonSize.xs,
              selected: _draft.showValues,
              onPressed: () => setState(() {
                _draft = _draft.copyWith(showValues: !_draft.showValues);
              }),
            ),
            if (_draft.chartType == ChartType.line)
              UiIconButton(
                key: const ValueKey('chart-inline-toggle-curved'),
                icon: LucideIcons.spline,
                tooltip: 'Smooth Curve',
                size: UiButtonSize.xs,
                selected: _draft.lineCurved,
                onPressed: () => setState(() {
                  _draft = _draft.copyWith(lineCurved: !_draft.lineCurved);
                }),
              ),
            if (_draft.chartType == ChartType.bar)
              UiIconButton(
                key: const ValueKey('chart-inline-toggle-orientation'),
                icon: LucideIcons.chartBar,
                tooltip: 'Horizontal Bars',
                size: UiButtonSize.xs,
                selected:
                    _draft.barOrientation == ChartBarOrientation.horizontal,
                onPressed: () => setState(() {
                  _draft = _draft.copyWith(
                    barOrientation:
                        _draft.barOrientation == ChartBarOrientation.vertical
                        ? ChartBarOrientation.horizontal
                        : ChartBarOrientation.vertical,
                  );
                }),
              ),
            Container(
              width: 1,
              height: 16,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: tokens.panelBorder,
            ),
            UiIconButton(
              key: const ValueKey('chart-inline-paste-toggle'),
              icon: LucideIcons.clipboard,
              tooltip: 'Paste CSV / JSON',
              size: UiButtonSize.xs,
              selected: _showPasteRow,
              onPressed: () => setState(() => _showPasteRow = !_showPasteRow),
            ),
            UiButton(
              key: const ValueKey('chart-inline-add-row'),
              onPressed: _addRow,
              variant: UiButtonVariant.ghost,
              size: UiButtonSize.xs,
              prefix: const Icon(LucideIcons.plus, size: 11),
              child: const Text('Row'),
            ),
            UiButton(
              key: const ValueKey('chart-inline-add-series'),
              onPressed: _draft.series.length >= 8
                  ? null
                  : () => _addSeries(palette),
              variant: UiButtonVariant.ghost,
              size: UiButtonSize.xs,
              prefix: const Icon(LucideIcons.plus, size: 11),
              child: const Text('Series'),
            ),
          ],
        ),
      ),
    );

    final dataTableSection = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 210),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 84,
                  child: Text(
                    'Category',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                for (var sIdx = 0; sIdx < _draft.series.length; sIdx++)
                  SizedBox(
                    width: 96,
                    child: Row(
                      children: [
                        Semantics(
                          button: true,
                          label: 'Cycle series ${sIdx + 1} color',
                          child: GestureDetector(
                            onTap: () => _cycleSeriesColor(sIdx, palette),
                            child: Container(
                              width: 10,
                              height: 10,
                              margin: const EdgeInsets.only(right: 4),
                              decoration: BoxDecoration(
                                color: resolveChartSeriesColor(
                                  _draft,
                                  sIdx,
                                  palette,
                                ),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: tokens.panelBorder,
                                  width: 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: _InlineChartCell(
                            key: ValueKey('chart-inline-series-name-$sIdx'),
                            value: _draft.series[sIdx].name,
                            hint: 'Series',
                            onChanged: (v) => _updateSeriesName(sIdx, v),
                          ),
                        ),
                        if (_draft.series.length > 1)
                          UiIconButton(
                            icon: LucideIcons.x,
                            tooltip: 'Remove series',
                            size: UiButtonSize.xs,
                            onPressed: () => _removeSeries(sIdx),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            for (var rIdx = 0; rIdx < _rowCount; rIdx++)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    SizedBox(
                      width: 84,
                      child: _InlineChartCell(
                        key: ValueKey('chart-inline-category-$rIdx'),
                        value: _categoryAt(rIdx),
                        hint: 'Item',
                        onChanged: (v) => _updateCategory(rIdx, v),
                      ),
                    ),
                    for (var sIdx = 0; sIdx < _draft.series.length; sIdx++)
                      SizedBox(
                        width: 96,
                        child: _InlineChartCell(
                          key: ValueKey('chart-inline-value-$rIdx-$sIdx'),
                          value: _formatValue(
                            _valueAt(_draft.series[sIdx], rIdx),
                          ),
                          numeric: true,
                          hint: '0',
                          onChanged: (v) => _updateValue(sIdx, rIdx, v),
                        ),
                      ),
                    if (_rowCount > 1)
                      UiIconButton(
                        icon: LucideIcons.trash2,
                        tooltip: 'Delete row',
                        size: UiButtonSize.xs,
                        color: tokens.textMuted,
                        onPressed: () => _removeRow(rIdx),
                      ),
                  ],
                ),
              ),
          ],
        ),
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
      child: Align(
        alignment: Alignment.centerRight,
        child: Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xxs,
          children: [
            UiButton(
              onPressed: widget.onCancel,
              variant: UiButtonVariant.ghost,
              size: UiButtonSize.xs,
              child: const Text('Cancel'),
            ),
            UiButton(
              key: const ValueKey('chart-inline-save'),
              onPressed: () => widget.onSave(_draft),
              variant: UiButtonVariant.primary,
              size: UiButtonSize.xs,
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    final livePreviewBox = SizedBox(
      height: 112,
      child: IgnorePointer(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xs,
            AppSpacing.xs,
            AppSpacing.xs,
            0,
          ),
          child: ChartNodeWidget(payload: _draft, showHeader: false),
        ),
      ),
    );

    final scrollableBody = Scrollbar(
      controller: _scrollController,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _scrollController,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            livePreviewBox,
            styleToolbar,
            if (_showPasteRow)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xs,
                  AppSpacing.xs,
                  AppSpacing.xs,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: UiTextField(
                            key: const ValueKey('chart-inline-paste-input'),
                            controller: _pasteController,
                            label: 'Paste CSV/JSON',
                            showVisibleLabel: false,
                            hint: 'Q1, 10, 7  (or JSON)',
                            minimal: true,
                            maxLines: 2,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        UiButton(
                          key: const ValueKey('chart-inline-apply-paste'),
                          onPressed: () => _applyQuickPaste(palette),
                          size: UiButtonSize.xs,
                          child: const Text('Apply'),
                        ),
                      ],
                    ),
                    if (_pasteError != null)
                      Text(
                        _pasteError!,
                        style: Theme.of(
                          context,
                        ).textTheme.labelSmall?.copyWith(color: tokens.danger),
                      ),
                  ],
                ),
              ),
            dataTableSection,
          ],
        ),
      ),
    );

    return UiSurface(
      padding: EdgeInsets.zero,
      color: tokens.panel,
      borderColor: tokens.panelBorder,
      borderRadius: BorderRadius.circular(tokens.panelRadius),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(tokens.panelRadius),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxHeight < 220) {
              return Scrollbar(
                controller: _scrollController,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _scrollController,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      livePreviewBox,
                      styleToolbar,
                      dataTableSection,
                      footer,
                    ],
                  ),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Expanded(child: scrollableBody),
                footer,
              ],
            );
          },
        ),
      ),
    );
  }

  String _formatValue(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString();
}

class _InlineChartCell extends StatefulWidget {
  final String value;
  final String hint;
  final bool numeric;
  final ValueChanged<String> onChanged;

  const _InlineChartCell({
    required this.value,
    required this.hint,
    required this.onChanged,
    this.numeric = false,
    super.key,
  });

  @override
  State<_InlineChartCell> createState() => _InlineChartCellState();
}

class _InlineChartCellState extends State<_InlineChartCell> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
    _focusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant _InlineChartCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.text != widget.value && !_focusNode.hasFocus) {
      _syncing = true;
      try {
        _controller.value = TextEditingValue(
          text: widget.value,
          selection: TextSelection.collapsed(offset: widget.value.length),
        );
      } finally {
        _syncing = false;
      }
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Container(
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: tokens.canvas,
        borderRadius: BorderRadius.circular(tokens.controlRadius * 0.6),
        border: Border.all(
          color: tokens.panelBorder.withValues(alpha: 0.7),
          width: AppBorder.thin,
        ),
      ),
      child: UiTextField(
        controller: _controller,
        focusNode: _focusNode,
        hint: widget.hint,
        minimal: true,
        showVisibleLabel: false,
        keyboardType: widget.numeric
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : TextInputType.text,
        textStyle: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(fontSize: 11),
        onChanged: (v) {
          if (!_syncing) widget.onChanged(v);
        },
      ),
    );
  }
}
