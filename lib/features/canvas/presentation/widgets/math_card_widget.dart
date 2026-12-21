import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../../../domain/models/node_payload.dart';
import '../../domain/math_formula_engine.dart';

/// Shared visual card surface used by both preview [MathCardWidget] and
/// inline editor [MathInlineEditor] so preview and edit chrome match 1:1.
class _MathFormulaCardSurface extends StatelessWidget {
  final MathNodePayload payload;
  final bool isEditing;
  final VoidCallback? onTapCard;

  const _MathFormulaCardSurface({
    required this.payload,
    this.isEditing = false,
    this.onTapCard,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = payload.accentColor ?? tokens.accent;
    final surface = isDark ? tokens.panelElevated : tokens.panel;
    final borderColor = isEditing
        ? accent.withValues(alpha: 0.72)
        : (payload.accentColor != null
              ? accent.withValues(alpha: 0.45)
              : tokens.panelBorder);

    final latex = MathFormulaEngine.toLatex(
      payload.expression,
      syntax: payload.syntax,
    );
    final evalResult = payload.showEvaluation
        ? MathFormulaEngine.evaluate(payload.expression)
        : null;
    final hasExpression = payload.expression.trim().isNotEmpty;
    final hasNote = payload.note.trim().isNotEmpty;

    final alignment = switch (payload.align) {
      MathFormulaAlign.left => Alignment.centerLeft,
      MathFormulaAlign.right => Alignment.centerRight,
      MathFormulaAlign.center => Alignment.center,
    };

    final cardContent = Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(
          color: borderColor,
          width: isEditing ? AppBorder.focus : AppBorder.thin,
        ),
        boxShadow: AppShadows.ambient(tokens),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.max,
        children: [
          if (hasNote || (evalResult != null && payload.showEvaluation))
            Row(
              children: [
                if (hasNote)
                  Expanded(
                    child: Text(
                      payload.note.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall!.copyWith(
                        color: tokens.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else
                  const Spacer(),
                if (evalResult != null && payload.showEvaluation)
                  Container(
                    key: const ValueKey('math-card-eval-pill'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: isDark ? 0.2 : 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.35),
                        width: AppBorder.thin,
                      ),
                    ),
                    child: Text(
                      '= ${evalResult.formatted}',
                      style: Theme.of(context).textTheme.labelSmall!.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
          Expanded(
            child: Align(
              alignment: alignment,
              child: hasExpression
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: alignment,
                      child: Math.tex(
                        latex,
                        mathStyle: MathStyle.display,
                        textStyle: TextStyle(
                          fontSize: payload.fontSize,
                          color: tokens.text,
                          height: 1.25,
                        ),
                        onErrorFallback: (_) => Text(
                          payload.expression.trim(),
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: math.max(13.0, payload.fontSize * 0.72),
                            color: tokens.text,
                          ),
                        ),
                      ),
                    )
                  : Text(
                      'f(x) — Double-click to edit formula',
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: tokens.textMuted,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );

    if (onTapCard == null) return cardContent;
    return GestureDetector(onTap: onTapCard, child: cardContent);
  }
}

/// Non-edit canvas card renderer for [MathNodeMode.formula].
class MathCardWidget extends StatelessWidget {
  final MathNodePayload payload;

  const MathCardWidget({super.key, required this.payload});

  @override
  Widget build(BuildContext context) {
    return _MathFormulaCardSurface(payload: payload);
  }
}

/// Inline on-canvas editor for [MathNodeMode.formula].
///
/// Mirrors the exact preview card geometry on top (updating live on every
/// keystroke) with an attached tldraw-inspired monospace AsciiMath/LaTeX input
/// bar, quick-insert symbol chips, templates dropdown, and live evaluation
/// readout directly beneath the card.
class MathInlineEditor extends StatefulWidget {
  final MathNodePayload payload;
  final double cardWidth;
  final double cardHeight;
  final double zoom;
  final ValueChanged<MathNodePayload> onSave;
  final ValueChanged<MathNodePayload>? onSwitchToWorkflow;
  final VoidCallback onCancel;

  const MathInlineEditor({
    super.key,
    required this.payload,
    required this.cardWidth,
    required this.cardHeight,
    this.zoom = 1.0,
    required this.onSave,
    this.onSwitchToWorkflow,
    required this.onCancel,
  });

  @override
  State<MathInlineEditor> createState() => _MathInlineEditorState();
}

class _MathInlineEditorState extends State<MathInlineEditor> {
  late final TextEditingController _expressionController;
  late final TextEditingController _noteController;
  final FocusNode _expressionFocusNode = FocusNode();
  final FocusNode _noteFocusNode = FocusNode();
  late MathNodePayload _draft;
  bool _showNoteField = false;

  @override
  void initState() {
    super.initState();
    _draft = widget.payload;
    _expressionController = TextEditingController(text: _draft.expression);
    _noteController = TextEditingController(text: _draft.note);
    _showNoteField = _draft.note.trim().isNotEmpty;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _expressionFocusNode.requestFocus();
      _expressionController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _expressionController.text.length,
      );
    });
  }

  @override
  void dispose() {
    _expressionController.dispose();
    _noteController.dispose();
    _expressionFocusNode.dispose();
    _noteFocusNode.dispose();
    super.dispose();
  }

  void _toggleNoteField() {
    setState(() => _showNoteField = !_showNoteField);
    (_showNoteField ? _noteFocusNode : _expressionFocusNode).requestFocus();
  }

  void _updateDraft(MathNodePayload next) {
    setState(() {
      _draft = next;
    });
  }

  void _insertSnippet(MathSymbolSnippet snippet) {
    final currentText = _expressionController.text;
    final selection = _expressionController.selection;
    final start = selection.isValid
        ? selection.start.clamp(0, currentText.length)
        : currentText.length;
    final end = selection.isValid
        ? selection.end.clamp(start, currentText.length)
        : currentText.length;

    final updatedText = currentText.replaceRange(
      start,
      end,
      snippet.insertText,
    );
    final cursorOffset =
        (start + snippet.insertText.length - snippet.cursorBackOffset).clamp(
          0,
          updatedText.length,
        );

    _expressionController.value = TextEditingValue(
      text: updatedText,
      selection: TextSelection.collapsed(offset: cursorOffset),
    );
    _updateDraft(_draft.copyWith(expression: updatedText));
    _expressionFocusNode.requestFocus();
  }

  void _applyTemplate(MathTemplateItem template) {
    _expressionController.value = TextEditingValue(
      text: template.expression,
      selection: TextSelection.collapsed(offset: template.expression.length),
    );
    _noteController.text = template.title;
    _updateDraft(
      _draft.copyWith(
        expression: template.expression,
        syntax: template.syntax,
        note: template.title,
      ),
    );
    _expressionFocusNode.requestFocus();
  }

  void _commit() {
    widget.onSave(
      _draft.copyWith(
        expression: _expressionController.text,
        note: _noteController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = _draft.accentColor ?? tokens.accent;
    final scaledCardW = widget.cardWidth * widget.zoom;
    final scaledCardH = widget.cardHeight * widget.zoom;
    final editorWidth = math.max(scaledCardW, 430.0);

    final liveDraft = _draft.copyWith(
      expression: _expressionController.text,
      note: _noteController.text.trim(),
    );
    final evalResult = liveDraft.showEvaluation
        ? MathFormulaEngine.evaluate(liveDraft.expression)
        : null;
    final activeModeLabel = switch (liveDraft.syntax) {
      MathSyntaxFormat.latex => 'LaTeX',
      MathSyntaxFormat.asciiMath => 'AsciiMath → LaTeX',
      MathSyntaxFormat.auto =>
        MathFormulaEngine.looksLikeLatex(liveDraft.expression)
            ? 'Auto (LaTeX)'
            : 'Auto (AsciiMath → LaTeX)',
    };

    return Focus(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          widget.onCancel();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Material(
        color: Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. Live preview card matching the exact canvas node bounds
            SizedBox(
              width: scaledCardW,
              height: scaledCardH,
              child: FittedBox(
                fit: BoxFit.fill,
                child: SizedBox(
                  width: widget.cardWidth,
                  height: widget.cardHeight,
                  child: _MathFormulaCardSurface(
                    payload: liveDraft,
                    isEditing: true,
                    onTapCard: () => _expressionFocusNode.requestFocus(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),

            // 2. Attached tldraw-style formula editor dock directly under card
            Container(
              key: const ValueKey('math-inline-editor-dock'),
              width: editorWidth,
              decoration: BoxDecoration(
                color: isDark ? tokens.panelElevated : tokens.panel,
                borderRadius: BorderRadius.circular(AppRadius.panel),
                border: Border.all(color: accent, width: AppBorder.focus),
                boxShadow: AppShadows.dock(tokens, dark: isDark),
              ),
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Top control bar: syntax pills, align, font size, eval, templates, workflow
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _syntaxSegment(tokens, accent),
                        const SizedBox(width: AppSpacing.sm),
                        _alignButton(tokens, accent),
                        const SizedBox(width: AppSpacing.xs),
                        _fontSizeControls(tokens),
                        const SizedBox(width: AppSpacing.xs),
                        _toggleChip(
                          key: const ValueKey('math-editor-eval-toggle'),
                          label: '=',
                          tooltip: 'Show live numeric evaluation',
                          active: liveDraft.showEvaluation,
                          tokens: tokens,
                          accent: accent,
                          onTap: () => _updateDraft(
                            _draft.copyWith(
                              showEvaluation: !_draft.showEvaluation,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        _toggleChip(
                          key: const ValueKey('math-editor-note-toggle'),
                          label: 'Title',
                          tooltip: 'Toggle formula label/note',
                          active: _showNoteField,
                          tokens: tokens,
                          accent: accent,
                          onTap: _toggleNoteField,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        _templatesMenu(tokens),
                        if (widget.onSwitchToWorkflow != null) ...[
                          const SizedBox(width: AppSpacing.xs),
                          UiButton(
                            key: const ValueKey('math-editor-switch-workflow'),
                            size: UiButtonSize.xs,
                            variant: UiButtonVariant.outline,
                            prefix: const Icon(LucideIcons.gitBranch, size: 12),
                            onPressed: () => widget.onSwitchToWorkflow!(
                              liveDraft.copyWith(mode: MathNodeMode.workflow),
                            ),
                            child: const Text('Workflow'),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: AppSpacing.xs + 2),

                  // Quick-insert mathematical symbol & structure strip
                  SizedBox(
                    height: 28,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: MathFormulaEngine.quickSymbols.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(width: AppSpacing.xs),
                      itemBuilder: (context, index) {
                        final item = MathFormulaEngine.quickSymbols[index];
                        return Tooltip(
                          message: item.tooltip,
                          child: UiPressable(
                            key: ValueKey('math-symbol-chip-$index'),
                            borderRadius: BorderRadius.circular(
                              AppRadius.control,
                            ),
                            onTap: () => _insertSnippet(item),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: isDark ? tokens.panel : tokens.canvas,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.control,
                                ),
                                border: Border.all(
                                  color: tokens.panelBorder,
                                  width: AppBorder.thin,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                item.label,
                                style: Theme.of(context).textTheme.labelSmall!
                                    .copyWith(
                                      color: tokens.text,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  if (_showNoteField) ...[
                    const SizedBox(height: AppSpacing.xs + 2),
                    TextField(
                      key: const ValueKey('math-note-input'),
                      controller: _noteController,
                      focusNode: _noteFocusNode,
                      onChanged: (_) => setState(() {}),
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall!.copyWith(color: tokens.text),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Optional title or step note...',
                        hintStyle: TextStyle(color: tokens.textMuted),
                        filled: true,
                        fillColor: isDark ? tokens.panel : tokens.canvas,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs + 2,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          borderSide: BorderSide(color: tokens.panelBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          borderSide: BorderSide(color: tokens.panelBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          borderSide: BorderSide(color: accent),
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: AppSpacing.xs + 2),

                  // Main monospace formula input (AsciiMath / LaTeX)
                  CallbackShortcuts(
                    bindings: {
                      const SingleActivator(
                        LogicalKeyboardKey.enter,
                        control: true,
                      ): _commit,
                      const SingleActivator(
                        LogicalKeyboardKey.enter,
                        meta: true,
                      ): _commit,
                    },
                    child: TextField(
                      key: const ValueKey('math-expression-input'),
                      controller: _expressionController,
                      focusNode: _expressionFocusNode,
                      maxLines: 4,
                      minLines: 1,
                      onChanged: (value) =>
                          _updateDraft(_draft.copyWith(expression: value)),
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13.5,
                        color: tokens.text,
                        height: 1.4,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'x = (-b +- sqrt(b^2 - 4ac))/(2a)',
                        hintStyle: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          color: tokens.textMuted,
                        ),
                        filled: true,
                        fillColor: isDark ? tokens.panel : tokens.canvas,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm + 2,
                          vertical: AppSpacing.sm,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          borderSide: BorderSide(color: tokens.panelBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          borderSide: BorderSide(color: tokens.panelBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            AppRadius.control,
                          ),
                          borderSide: BorderSide(color: accent, width: 1.4),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: AppSpacing.xs + 2),

                  // Bottom status readout + Cancel / Done
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          evalResult != null && liveDraft.showEvaluation
                              ? '$activeModeLabel  •  = ${evalResult.formatted}'
                              : '$activeModeLabel  •  Ctrl+Enter to save',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall!
                              .copyWith(
                                color:
                                    evalResult != null &&
                                        liveDraft.showEvaluation
                                    ? accent
                                    : tokens.textMuted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ),
                      UiButton(
                        key: const ValueKey('math-editor-cancel'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.ghost,
                        onPressed: widget.onCancel,
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      UiButton(
                        key: const ValueKey('math-editor-done'),
                        size: UiButtonSize.xs,
                        variant: UiButtonVariant.primary,
                        prefix: const Icon(LucideIcons.check, size: 12),
                        onPressed: _commit,
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _syntaxSegment(AppTokens tokens, Color accent) {
    return Container(
      decoration: BoxDecoration(
        color: tokens.panelBorder.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in const [
            (MathSyntaxFormat.auto, 'Auto'),
            (MathSyntaxFormat.asciiMath, 'Ascii'),
            (MathSyntaxFormat.latex, 'LaTeX'),
          ])
            UiPressable(
              key: ValueKey('math-syntax-${entry.$1.name}'),
              borderRadius: BorderRadius.circular(AppRadius.control - 2),
              onTap: () => _updateDraft(_draft.copyWith(syntax: entry.$1)),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: _draft.syntax == entry.$1
                      ? accent.withValues(alpha: 0.18)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.control - 2),
                ),
                child: Text(
                  entry.$2,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: _draft.syntax == entry.$1
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: _draft.syntax == entry.$1
                        ? accent
                        : tokens.textMuted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _alignButton(AppTokens tokens, Color accent) {
    const order = MathFormulaAlign.values;
    final icon = switch (_draft.align) {
      MathFormulaAlign.left => LucideIcons.alignLeft,
      MathFormulaAlign.center => LucideIcons.alignCenter,
      MathFormulaAlign.right => LucideIcons.alignRight,
    };
    return UiIconButton(
      key: const ValueKey('math-editor-align'),
      icon: icon,
      tooltip: 'Cycle formula alignment',
      size: UiButtonSize.xs,
      onPressed: () {
        final next = order[(order.indexOf(_draft.align) + 1) % order.length];
        _updateDraft(_draft.copyWith(align: next));
      },
    );
  }

  Widget _fontSizeControls(AppTokens tokens) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        UiIconButton(
          key: const ValueKey('math-font-dec'),
          icon: LucideIcons.minus,
          tooltip: 'Decrease formula size',
          size: UiButtonSize.xs,
          onPressed: () => _updateDraft(
            _draft.copyWith(fontSize: (_draft.fontSize - 2).clamp(12.0, 64.0)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Text(
            '${_draft.fontSize.round()}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: tokens.textMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        UiIconButton(
          key: const ValueKey('math-font-inc'),
          icon: LucideIcons.plus,
          tooltip: 'Increase formula size',
          size: UiButtonSize.xs,
          onPressed: () => _updateDraft(
            _draft.copyWith(fontSize: (_draft.fontSize + 2).clamp(12.0, 64.0)),
          ),
        ),
      ],
    );
  }

  Widget _toggleChip({
    required Key key,
    required String label,
    required String tooltip,
    required bool active,
    required AppTokens tokens,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: UiPressable(
        key: key,
        borderRadius: BorderRadius.circular(AppRadius.control),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: active
                ? accent.withValues(alpha: 0.16)
                : tokens.panelBorder.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: active
                  ? accent.withValues(alpha: 0.5)
                  : tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: active ? accent : tokens.textMuted,
            ),
          ),
        ),
      ),
    );
  }

  Widget _templatesMenu(AppTokens tokens) {
    return UiMenuButton<String>(
      tooltip: 'Insert Formula Template',
      onSelected: (templateId) {
        final template = MathFormulaEngine.templates
            .where((item) => item.id == templateId)
            .firstOrNull;
        if (template != null) {
          _applyTemplate(template);
        }
      },
      items: [
        for (final item in MathFormulaEngine.templates)
          UiMenuAction<String>(
            value: item.id,
            label: item.title,
            height: 36,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.text,
                  ),
                ),
                Text(
                  '${item.category} • ${item.expression.replaceAll('\n', '; ')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: tokens.textMuted),
                ),
              ],
            ),
          ),
      ],
      trigger: Container(
        key: const ValueKey('math-templates-trigger'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: tokens.panelBorder.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.sparkles, size: 12, color: tokens.textMuted),
            const SizedBox(width: 4),
            Text(
              'Templates',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: tokens.text,
              ),
            ),
            const SizedBox(width: 2),
            Icon(LucideIcons.chevronDown, size: 12, color: tokens.textMuted),
          ],
        ),
      ),
    );
  }
}
