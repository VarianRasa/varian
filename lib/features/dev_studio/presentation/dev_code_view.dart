import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../canvas/domain/code_block_highlighter.dart';
import '../domain/dev_studio_models.dart';

/// Syntax-highlighted, selectable, monospace code viewer powered by Varian's
/// [CodeBlockHighlighter] and semantic [AppTokens].
class DevSyntaxCodeView extends StatelessWidget {
  final String code;
  final String language;
  final double maxHeight;
  final bool showLineNumbers;
  final Key? textKey;

  const DevSyntaxCodeView({
    super.key,
    required this.code,
    required this.language,
    this.maxHeight = 320,
    this.showLineNumbers = true,
    this.textKey,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final lines = code.split('\n');
    final baseStyle = AppTypography.mono(
      context,
      fontSize: 11.2,
      color: tokens.text,
    ).copyWith(height: 1.48);

    final spans = <TextSpan>[];
    final lineNumWidth = '${lines.length}'.length;

    for (var i = 0; i < lines.length; i++) {
      if (showLineNumbers) {
        final numStr = '${i + 1}'.padLeft(lineNumWidth);
        spans.add(
          TextSpan(
            text: '$numStr  ',
            style: baseStyle.copyWith(
              color: tokens.textMuted.withValues(alpha: 0.65),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        );
      }
      final lineTokens = CodeBlockHighlighter.tokenizeLine(lines[i], language);
      if (lineTokens.isEmpty) {
        spans.add(TextSpan(text: lines[i], style: baseStyle));
      } else {
        for (final tok in lineTokens) {
          spans.add(
            TextSpan(
              text: tok.text,
              style: baseStyle.copyWith(color: _colorForKind(tok.kind, tokens)),
            ),
          );
        }
      }
      if (i < lines.length - 1) {
        spans.add(const TextSpan(text: '\n'));
      }
    }

    return Container(
      width: double.infinity,
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Scrollbar(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SelectableText.rich(TextSpan(children: spans), key: textKey),
          ),
        ),
      ),
    );
  }

  Color _colorForKind(CodeTokenKind kind, AppTokens tokens) => switch (kind) {
    CodeTokenKind.keyword => tokens.accent,
    CodeTokenKind.string => tokens.success,
    CodeTokenKind.comment => tokens.textMuted,
    CodeTokenKind.number => tokens.warning,
    CodeTokenKind.plain => tokens.text,
  };
}

/// Compact unified code diff viewer for Compare Changes in Dev Studio.
class DevCodeDiffView extends StatelessWidget {
  final List<DevCodeDiffLine> lines;
  final double maxHeight;

  const DevCodeDiffView({super.key, required this.lines, this.maxHeight = 240});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final mono = AppTypography.mono(
      context,
      fontSize: 10.8,
      color: tokens.text,
    ).copyWith(height: 1.45);

    final changedCount = lines.where((l) => l.prefix != ' ').length;
    if (changedCount == 0) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: Text(
          'No code differences since the captured snapshot.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
        ),
      );
    }

    return Container(
      width: double.infinity,
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in lines)
                Container(
                  color: switch (line.prefix) {
                    '+' => tokens.success.withValues(alpha: 0.14),
                    '-' => tokens.danger.withValues(alpha: 0.14),
                    _ => Colors.transparent,
                  },
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 1,
                  ),
                  child: Text(
                    '${line.prefix} ${line.text}',
                    style: mono.copyWith(
                      color: switch (line.prefix) {
                        '+' => tokens.success,
                        '-' => tokens.danger,
                        _ => tokens.textMuted,
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
