import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/rich_text.dart';

import '../../utils/brush_path_smoother.dart';
import 'planner_skeuo_controls.dart';

InputDecoration _transparentBareDecoration({
  required String hint,
  Color? hintColor,
}) => InputDecoration(
  isDense: true,
  filled: false,
  fillColor: Colors.transparent,
  hoverColor: Colors.transparent,
  focusColor: Colors.transparent,
  hintText: hint,
  hintStyle: TextStyle(color: hintColor ?? const Color(0xFF64748B)),
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  errorBorder: InputBorder.none,
  focusedErrorBorder: InputBorder.none,
  disabledBorder: InputBorder.none,
  contentPadding: EdgeInsets.zero,
  counterText: '',
);

/// Inline Code Block editor rendered seamlessly inside the dark skeuomorphic
/// Code Block card chrome (zero white light-theme bleed, full-height line
/// gutter, machined dark keycaps, and single-row action bar).
class CodeBlockInlineEditor extends StatefulWidget {
  const CodeBlockInlineEditor({
    super.key,
    required this.payload,
    required this.onSave,
    required this.onCancel,
  });

  final CodeBlockPayload payload;
  final ValueChanged<CodeBlockPayload> onSave;
  final VoidCallback onCancel;

  static const List<String> languages = [
    'dart',
    'typescript',
    'python',
    'sql',
    'json',
    'yaml',
    'javascript',
    'bash',
  ];

  static const Map<String, String> starterSnippets = {
    'dart': "void main() {\n  print('Hello Varian');\n}",
    'typescript':
        "function greet(name: string): void {\n  console.log(`Hello \${name}`);\n}\n\ngreet('Varian');",
    'python':
        'def main() -> None:\n    print("Hello Varian")\n\n\nif __name__ == "__main__":\n    main()',
    'sql':
        "SELECT id, title\nFROM projects\nWHERE status = 'active'\nORDER BY created_at DESC;",
    'json': '{\n  "name": "Varian",\n  "language": "json",\n  "ready": true\n}',
    'yaml': 'name: Varian\nlanguage: yaml\nready: true',
    'javascript':
        "function greet(name) {\n  console.log(`Hello \${name}`);\n}\n\ngreet('Varian');",
    'bash': '#!/usr/bin/env bash\necho "Hello Varian"',
  };

  static bool isStarterSnippet(String code) {
    final normalized = code.replaceAll('\r\n', '\n').trim();
    if (normalized.isEmpty) return true;
    return starterSnippets.values.any(
      (snippet) => snippet.replaceAll('\r\n', '\n').trim() == normalized,
    );
  }

  @override
  State<CodeBlockInlineEditor> createState() => _CodeBlockInlineEditorState();
}

class _SyntaxCodeController extends TextEditingController {
  _SyntaxCodeController({required super.text, required this.language});

  String language;

  static const _keywordMap = <String, Set<String>>{
    'dart': {
      'void',
      'main',
      'class',
      'final',
      'const',
      'var',
      'return',
      'if',
      'else',
      'for',
      'while',
      'import',
      'async',
      'await',
      'true',
      'false',
      'null',
      'new',
    },
    'typescript': {
      'function',
      'const',
      'let',
      'var',
      'return',
      'if',
      'else',
      'for',
      'while',
      'import',
      'export',
      'interface',
      'type',
      'async',
      'await',
      'void',
      'string',
      'number',
      'boolean',
      'true',
      'false',
      'null',
    },
    'javascript': {
      'function',
      'const',
      'let',
      'var',
      'return',
      'if',
      'else',
      'for',
      'while',
      'import',
      'export',
      'async',
      'await',
      'true',
      'false',
      'null',
      'new',
    },
    'python': {
      'def',
      'class',
      'return',
      'if',
      'elif',
      'else',
      'for',
      'while',
      'import',
      'from',
      'as',
      'with',
      'async',
      'await',
      'None',
      'True',
      'False',
      'and',
      'or',
      'not',
      'in',
    },
    'sql': {
      'SELECT',
      'FROM',
      'WHERE',
      'ORDER',
      'BY',
      'GROUP',
      'INSERT',
      'INTO',
      'VALUES',
      'UPDATE',
      'SET',
      'DELETE',
      'JOIN',
      'LEFT',
      'RIGHT',
      'INNER',
      'ON',
      'AS',
      'AND',
      'OR',
      'LIMIT',
      'DESC',
      'ASC',
      'NULL',
    },
    'json': {'true', 'false', 'null'},
    'yaml': {'true', 'false', 'null'},
    'bash': {
      'echo',
      'if',
      'then',
      'else',
      'fi',
      'for',
      'do',
      'done',
      'export',
      'cd',
      'ls',
      'cat',
      'grep',
      'exit',
      'set',
    },
  };

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final baseStyle = style ?? const TextStyle(color: Color(0xFFE2E8F0));
    final keywords = _keywordMap[language] ?? const <String>{};
    final commentPattern =
        (language == 'python' || language == 'yaml' || language == 'bash')
        ? r'#[^\n]*'
        : language == 'sql'
        ? r'--[^\n]*'
        : r'//[^\n]*|/\*[\s\S]*?\*/';
    final regex = RegExp(
      '(?<comment>$commentPattern)'
      '|(?<string>"(?:\\\\.|[^"\\\\])*"|\'(?:\\\\.|[^\'\\\\])*\'|`(?:\\\\.|[^`\\\\])*`)'
      '|(?<number>\\b\\d+(?:\\.\\d+)?\\b)'
      '|(?<word>\\b[A-Za-z_][A-Za-z0-9_]*\\b)',
      multiLine: true,
    );

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in regex.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(text: text.substring(cursor, match.start), style: baseStyle),
        );
      }
      final token = match.group(0)!;
      if (match.namedGroup('comment') != null) {
        spans.add(
          TextSpan(
            text: token,
            style: baseStyle.copyWith(color: const Color(0xFF64748B)),
          ),
        );
      } else if (match.namedGroup('string') != null) {
        final trailingRest = text.substring(match.end);
        final isJsonKey =
            language == 'json' && RegExp(r'^\s*:').hasMatch(trailingRest);
        spans.add(
          TextSpan(
            text: token,
            style: baseStyle.copyWith(
              color: isJsonKey
                  ? const Color(0xFF7DD3FC)
                  : const Color(0xFF6EE7B7),
            ),
          ),
        );
      } else if (match.namedGroup('number') != null) {
        spans.add(
          TextSpan(
            text: token,
            style: baseStyle.copyWith(color: const Color(0xFFFBBF24)),
          ),
        );
      } else if (match.namedGroup('word') != null) {
        final trailingRest = text.substring(match.end);
        final isYamlKey =
            language == 'yaml' && RegExp(r'^\s*:').hasMatch(trailingRest);
        final isKeyword =
            keywords.contains(token) ||
            (language == 'sql' && keywords.contains(token.toUpperCase()));
        if (isYamlKey) {
          spans.add(
            TextSpan(
              text: token,
              style: baseStyle.copyWith(color: const Color(0xFF7DD3FC)),
            ),
          );
        } else if (isKeyword) {
          spans.add(
            TextSpan(
              text: token,
              style: baseStyle.copyWith(color: const Color(0xFFC084FC)),
            ),
          );
        } else {
          spans.add(TextSpan(text: token, style: baseStyle));
        }
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
    }
    return TextSpan(style: baseStyle, children: spans);
  }
}

class _CodeBlockInlineEditorState extends State<CodeBlockInlineEditor> {
  late final TextEditingController _titleController = TextEditingController(
    text: widget.payload.title,
  );
  late String _language = widget.payload.language.trim().isEmpty
      ? 'dart'
      : widget.payload.language.trim().toLowerCase();
  late final _SyntaxCodeController _codeController = _SyntaxCodeController(
    text: widget.payload.code,
    language: _language,
  );
  final FocusNode _codeFocus = FocusNode();
  late bool _showLineNumbers = widget.payload.showLineNumbers;
  bool _copied = false;

  void _selectLanguage(String nextLang) {
    final normalized = nextLang.trim().toLowerCase();
    if (normalized == _language) return;
    setState(() {
      _language = normalized;
      _codeController.language = normalized;
      final nextStarter = CodeBlockInlineEditor.starterSnippets[normalized];
      if (nextStarter != null &&
          CodeBlockInlineEditor.isStarterSnippet(_codeController.text)) {
        _codeController.value = TextEditingValue(
          text: nextStarter,
          selection: TextSelection.collapsed(offset: nextStarter.length),
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _codeController.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _codeFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _codeController.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _commit() {
    final trimmedTitle = _titleController.text.trim();
    widget.onSave(
      widget.payload.copyWith(
        title: trimmedTitle.isEmpty ? 'Code Block' : trimmedTitle,
        language: _language,
        showLineNumbers: _showLineNumbers,
        code: _codeController.text,
      ),
    );
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _codeController.text));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final lineCount = '\n'.allMatches(_codeController.text).length + 1;
    const headerTop = Color(0xFF283448);
    const headerBottom = Color(0xFF1B2434);
    const bodyBg = Color(0xFF0A0F1A);
    const gutterBg = Color(0xFF0F1726);
    const border = Color(0xFF2D3B52);
    const textMain = Color(0xFFF1F5F9);
    const textMuted = Color(0xFF64748B);

    return Focus(
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          widget.onCancel();
          return KeyEventResult.handled;
        }
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.enter &&
            (HardwareKeyboard.instance.isControlPressed ||
                HardwareKeyboard.instance.isMetaPressed)) {
          _commit();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Theme(
        data: Theme.of(context).copyWith(
          brightness: Brightness.dark,
          inputDecorationTheme: const InputDecorationTheme(
            filled: false,
            fillColor: Colors.transparent,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            errorBorder: InputBorder.none,
            focusedErrorBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
          ),
          textSelectionTheme: const TextSelectionThemeData(
            cursorColor: Color(0xFF38BDF8),
            selectionColor: Color(0x5538BDF8),
            selectionHandleColor: Color(0xFF38BDF8),
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bodyBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.72),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.42),
                offset: const Offset(0, 10),
                blurRadius: 22,
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.08),
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12.6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Traffic-light header matching the resting skeuomorphic card.
                Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [headerTop, headerBottom],
                    ),
                    border: Border(bottom: BorderSide(color: border)),
                  ),
                  child: Row(
                    children: [
                      for (final c in const [
                        Color(0xFFFF5F56),
                        Color(0xFFFFBD2E),
                        Color(0xFF27C93F),
                      ])
                        Container(
                          width: 9,
                          height: 9,
                          margin: const EdgeInsets.only(right: 5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              center: const Alignment(-0.3, -0.3),
                              colors: [Color.lerp(c, Colors.white, 0.35)!, c],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                offset: const Offset(0, 0.8),
                                blurRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('code-inline-title'),
                          controller: _titleController,
                          style: const TextStyle(
                            color: textMain,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: AppTypography.controlLabelTracking,
                          ),
                          decoration: _transparentBareDecoration(
                            hint: 'Code Block',
                            hintColor: textMuted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<String>(
                        tooltip: 'Language',
                        color: const Color(0xFF1E293B),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(color: Color(0xFF334155)),
                        ),
                        initialValue: _language,
                        onSelected: _selectLanguage,
                        itemBuilder: (_) => [
                          for (final lang in {
                            ...CodeBlockInlineEditor.languages,
                            _language,
                          })
                            PopupMenuItem(
                              value: lang,
                              height: 32,
                              child: Row(
                                children: [
                                  Text(
                                    lang.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: lang == _language
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: lang == _language
                                          ? const Color(0xFF93C5FD)
                                          : const Color(0xFFE2E8F0),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0B1220),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: Text(
                            _language.toUpperCase(),
                            style: const TextStyle(
                              color: Color(0xFF93C5FD),
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: AppTypography.menuSectionTracking,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Full-height code body with seamless vertical gutter.
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, viewport) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: viewport.maxHeight,
                        ),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_showLineNumbers)
                                Container(
                                  width: 38,
                                  padding: const EdgeInsets.fromLTRB(
                                    4,
                                    10,
                                    9,
                                    10,
                                  ),
                                  decoration: const BoxDecoration(
                                    color: gutterBg,
                                    border: Border(
                                      right: BorderSide(color: border),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      for (var i = 1; i <= lineCount; i++)
                                        Text(
                                          '$i',
                                          style: TextStyle(
                                            fontFamily: 'SF Mono',
                                            fontFamilyFallback: const [
                                              'Consolas',
                                              'Menlo',
                                              'monospace',
                                            ],
                                            fontSize: 12,
                                            height: 1.5,
                                            color: const Color(
                                              0xFF64748B,
                                            ).withValues(alpha: 0.8),
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    10,
                                    12,
                                    10,
                                  ),
                                  child: TextField(
                                    key: const ValueKey('code-inline-body'),
                                    controller: _codeController,
                                    focusNode: _codeFocus,
                                    maxLines: null,
                                    minLines: 4,
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    keyboardType: TextInputType.multiline,
                                    cursorColor: const Color(0xFF38BDF8),
                                    style: const TextStyle(
                                      fontFamily: 'SF Mono',
                                      fontFamilyFallback: [
                                        'Consolas',
                                        'Menlo',
                                        'monospace',
                                      ],
                                      fontSize: 12,
                                      height: 1.5,
                                      color: Color(0xFFE2E8F0),
                                    ),
                                    decoration: _transparentBareDecoration(
                                      hint: '// Type code directly on card...',
                                      hintColor: const Color(0xFF475569),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Single-row dark machined keycap footer bar.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [headerBottom, Color(0xFF141B27)],
                    ),
                    border: Border(top: BorderSide(color: border)),
                  ),
                  child: LayoutBuilder(
                    builder: (_, box) {
                      final tight = box.maxWidth < 250;
                      final left = Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TactileKeycapButton(
                            label: _showLineNumbers ? 'Lines' : 'No lines',
                            active: _showLineNumbers,
                            forceDark: true,
                            ledColor: const Color(0xFF38BDF8),
                            height: 24,
                            horizontalPadding: tight ? 6 : 8,
                            fontSize: 10,
                            onPressed: () => setState(
                              () => _showLineNumbers = !_showLineNumbers,
                            ),
                          ),
                          const SizedBox(width: 6),
                          TactileKeycapButton(
                            label: _copied ? 'Copied' : 'Copy',
                            active: _copied,
                            forceDark: true,
                            ledColor: const Color(0xFF34D399),
                            height: 24,
                            horizontalPadding: tight ? 6 : 8,
                            fontSize: 10,
                            onPressed: _copy,
                          ),
                        ],
                      );
                      final right = Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TactileKeycapButton(
                            label: 'Cancel',
                            forceDark: true,
                            height: 24,
                            horizontalPadding: tight ? 6 : 8,
                            fontSize: 10,
                            onPressed: widget.onCancel,
                          ),
                          const SizedBox(width: 6),
                          TactileKeycapButton(
                            label: 'Save',
                            accent: true,
                            forceDark: true,
                            height: 24,
                            horizontalPadding: tight ? 8 : 11,
                            fontSize: 10,
                            onPressed: _commit,
                          ),
                        ],
                      );
                      if (tight) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            left,
                            const SizedBox(height: 5),
                            Align(
                              alignment: Alignment.centerRight,
                              child: right,
                            ),
                          ],
                        );
                      }
                      return Row(children: [left, const Spacer(), right]);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Inline Color Swatch editor directly inside the swatch card.
class ColorSwatchInlineEditor extends StatefulWidget {
  const ColorSwatchInlineEditor({
    super.key,
    required this.payload,
    required this.onSave,
    required this.onCancel,
  });

  final ColorSwatchPayload payload;
  final ValueChanged<ColorSwatchPayload> onSave;
  final VoidCallback onCancel;

  static const List<Color> presets = [
    Color(0xFF0F172A),
    Color(0xFF2563EB),
    Color(0xFF7C3AED),
    Color(0xFFE11D48),
    Color(0xFFEA580C),
    Color(0xFFF59E0B),
    Color(0xFF16A34A),
    Color(0xFF0D9488),
    Color(0xFF64748B),
    Color(0xFFF8FAFC),
  ];

  @override
  State<ColorSwatchInlineEditor> createState() =>
      _ColorSwatchInlineEditorState();
}

class _ColorSwatchInlineEditorState extends State<ColorSwatchInlineEditor> {
  late Color _color = widget.payload.color;
  late final TextEditingController _labelController = TextEditingController(
    text: widget.payload.label,
  );
  late final TextEditingController _hexController = TextEditingController(
    text: formatSwatchHex(_color),
  );

  static String formatSwatchHex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  @override
  void dispose() {
    _labelController.dispose();
    _hexController.dispose();
    super.dispose();
  }

  void _applyHex(String raw) {
    final cleaned = raw.trim().replaceFirst('#', '');
    if (cleaned.length != 6) return;
    final parsed = int.tryParse(cleaned, radix: 16);
    if (parsed != null) {
      setState(() => _color = Color(0xFF000000 | parsed));
    }
  }

  void _save() {
    widget.onSave(
      ColorSwatchPayload(
        label: _labelController.text.trim(),
        color: _color,
        colorHex: formatSwatchHex(_color),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inputBg = isDark
        ? Colors.black.withValues(alpha: 0.24)
        : tokens.text.withValues(alpha: 0.04);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.accent, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            offset: const Offset(0, 4),
            blurRadius: 10,
          ),
        ],
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 36,
              decoration: BoxDecoration(
                color: _color,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: tokens.text.withValues(alpha: 0.2)),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final p in ColorSwatchInlineEditor.presets)
                  InkWell(
                    borderRadius: BorderRadius.circular(5),
                    onTap: () => setState(() {
                      _color = p;
                      _hexController.text = formatSwatchHex(p);
                    }),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: p,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: _color.toARGB32() == p.toARGB32()
                              ? tokens.accent
                              : tokens.text.withValues(alpha: 0.25),
                          width: _color.toARGB32() == p.toARGB32() ? 2 : 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _hexController,
              onChanged: _applyHex,
              style: TextStyle(
                color: tokens.text,
                fontSize: 11,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: inputBg,
                labelText: 'Hex',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 6,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: tokens.panelBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: tokens.panelBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: tokens.accent),
                ),
              ),
            ),
            const SizedBox(height: 5),
            TextField(
              controller: _labelController,
              style: TextStyle(color: tokens.text, fontSize: 11),
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: inputBg,
                labelText: 'Label',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 6,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: tokens.panelBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: tokens.panelBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: tokens.accent),
                ),
              ),
            ),
            const SizedBox(height: 7),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TactileKeycapButton(
                  label: 'Cancel',
                  height: 22,
                  horizontalPadding: 7,
                  fontSize: 10,
                  onPressed: widget.onCancel,
                ),
                const SizedBox(width: 5),
                TactileKeycapButton(
                  label: 'Save',
                  accent: true,
                  height: 22,
                  horizontalPadding: 9,
                  fontSize: 10,
                  onPressed: _save,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Inline Sketch Card drawing editor directly on the card surface.
class SketchCardInlineEditor extends StatefulWidget {
  const SketchCardInlineEditor({
    super.key,
    required this.node,
    required this.onSave,
    required this.onCancel,
  });

  final CanvasNode node;
  final ValueChanged<SketchCardPayload> onSave;
  final VoidCallback onCancel;

  @override
  State<SketchCardInlineEditor> createState() => _SketchCardInlineEditorState();
}

class _SketchCardInlineEditorState extends State<SketchCardInlineEditor> {
  late final SketchCardPayload _initial =
      widget.node.payload is SketchCardPayload
      ? widget.node.payload as SketchCardPayload
      : SketchCardPayload();
  late final List<List<Offset>> _strokes = _initial.strokes
      .map((s) => List<Offset>.from(s))
      .toList();
  late Color _color = _initial.strokeColor;
  late final double _width = _initial.strokeWidth;
  late bool _smooth = _initial.smoothCurves;
  bool _eraser = false;

  static const _colors = [
    Color(0xFFF59E0B),
    Color(0xFFEF4444),
    Color(0xFF10B981),
    Color(0xFF3B82F6),
    Color(0xFF8B5CF6),
    Color(0xFF0F172A),
    Color(0xFFF8FAFC),
  ];

  void _onPanStart(DragStartDetails d, BoxConstraints c) {
    final nx = (d.localPosition.dx / c.maxWidth).clamp(0.0, 1.0);
    final ny = (d.localPosition.dy / c.maxHeight).clamp(0.0, 1.0);
    final pt = Offset(nx * widget.node.width, ny * widget.node.height);
    if (_eraser) {
      setState(() {
        _strokes.removeWhere(
          (stroke) => stroke.any((p) => (p - pt).distance < 16),
        );
      });
      return;
    }
    setState(() => _strokes.add([pt]));
  }

  void _onPanUpdate(DragUpdateDetails d, BoxConstraints c) {
    final nx = (d.localPosition.dx / c.maxWidth).clamp(0.0, 1.0);
    final ny = (d.localPosition.dy / c.maxHeight).clamp(0.0, 1.0);
    final pt = Offset(nx * widget.node.width, ny * widget.node.height);
    if (_eraser) {
      setState(() {
        _strokes.removeWhere(
          (stroke) => stroke.any((p) => (p - pt).distance < 16),
        );
      });
      return;
    }
    if (_strokes.isNotEmpty) {
      setState(() => _strokes.last.add(pt));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _initial.backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.accent, width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: BoxDecoration(
                color: tokens.panelElevated,
                border: Border(bottom: BorderSide(color: tokens.panelBorder)),
              ),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final c in _colors)
                    InkWell(
                      onTap: () => setState(() {
                        _color = c;
                        _eraser = false;
                      }),
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: c,
                          border: Border.all(
                            color: !_eraser && _color.toARGB32() == c.toARGB32()
                                ? tokens.accent
                                : Colors.black26,
                            width: !_eraser && _color.toARGB32() == c.toARGB32()
                                ? 2
                                : 1,
                          ),
                        ),
                      ),
                    ),
                  TactileKeycapButton(
                    label: _eraser ? 'Pen' : 'Erase',
                    active: _eraser,
                    ledColor: tokens.danger,
                    height: 20,
                    horizontalPadding: 6,
                    fontSize: 9.5,
                    onPressed: () => setState(() => _eraser = !_eraser),
                  ),
                  TactileKeycapButton(
                    label: 'Undo',
                    height: 20,
                    horizontalPadding: 6,
                    fontSize: 9.5,
                    onPressed: _strokes.isEmpty
                        ? null
                        : () => setState(() => _strokes.removeLast()),
                  ),
                  TactileKeycapButton(
                    label: 'Clear',
                    height: 20,
                    horizontalPadding: 6,
                    fontSize: 9.5,
                    onPressed: _strokes.isEmpty
                        ? null
                        : () => setState(_strokes.clear),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (_, c) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (d) => _onPanStart(d, c),
                  onPanUpdate: (d) => _onPanUpdate(d, c),
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _InlineSketchPainter(
                      strokes: _strokes,
                      color: _color,
                      strokeWidth: _width,
                      smooth: _smooth,
                      cardWidth: widget.node.width,
                      cardHeight: widget.node.height,
                    ),
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: BoxDecoration(
                color: tokens.panelElevated,
                border: Border(top: BorderSide(color: tokens.panelBorder)),
              ),
              child: Row(
                children: [
                  TactileKeycapButton(
                    label: _smooth ? 'Smooth' : 'Raw',
                    active: _smooth,
                    height: 22,
                    horizontalPadding: 6,
                    fontSize: 9.5,
                    onPressed: () => setState(() => _smooth = !_smooth),
                  ),
                  const Spacer(),
                  TactileKeycapButton(
                    label: 'Cancel',
                    height: 22,
                    horizontalPadding: 7,
                    fontSize: 9.5,
                    onPressed: widget.onCancel,
                  ),
                  const SizedBox(width: 4),
                  TactileKeycapButton(
                    label: 'Save',
                    accent: true,
                    height: 22,
                    horizontalPadding: 9,
                    fontSize: 9.5,
                    onPressed: () => widget.onSave(
                      _initial.copyWith(
                        strokes: _strokes,
                        strokeColor: _color,
                        strokeWidth: _width,
                        smoothCurves: _smooth,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineSketchPainter extends CustomPainter {
  const _InlineSketchPainter({
    required this.strokes,
    required this.color,
    required this.strokeWidth,
    required this.smooth,
    required this.cardWidth,
    required this.cardHeight,
  });

  final List<List<Offset>> strokes;
  final Color color;
  final double strokeWidth;
  final bool smooth;
  final double cardWidth;
  final double cardHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = cardWidth <= 0 ? 1.0 : size.width / cardWidth;
    final sy = cardHeight <= 0 ? 1.0 : size.height / cardHeight;
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final raw in strokes) {
      if (raw.isEmpty) continue;
      final scaled = [for (final p in raw) Offset(p.dx * sx, p.dy * sy)];
      if (scaled.length == 1) {
        canvas.drawCircle(scaled.first, strokeWidth / 2, paint);
      } else {
        final path = smooth
            ? BrushPathSmoother.buildSmoothPath(scaled)
            : (Path()
                ..moveTo(scaled.first.dx, scaled.first.dy)
                ..addPolygon(scaled, false));
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_InlineSketchPainter old) => true;
}

/// Inline Mermaid source editor directly inside the Mermaid canvas card.
class MermaidInlineEditor extends StatefulWidget {
  const MermaidInlineEditor({
    super.key,
    required this.payload,
    required this.onSave,
    required this.onCancel,
  });

  final MermaidPayload payload;
  final ValueChanged<MermaidPayload> onSave;
  final VoidCallback onCancel;

  @override
  State<MermaidInlineEditor> createState() => _MermaidInlineEditorState();
}

class _MermaidInlineEditorState extends State<MermaidInlineEditor> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.payload.source,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.accent, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 8, 5),
            child: Row(
              children: [
                Text(
                  'MERMAID',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: AppTypography.spacedCtaTracking,
                    color: tokens.textMuted,
                  ),
                ),
                const Spacer(),
                TactileKeycapButton(
                  label: 'Cancel',
                  height: 22,
                  horizontalPadding: 7,
                  fontSize: 10,
                  onPressed: widget.onCancel,
                ),
                const SizedBox(width: 4),
                TactileKeycapButton(
                  label: 'Save',
                  accent: true,
                  height: 22,
                  horizontalPadding: 9,
                  fontSize: 10,
                  onPressed: () => widget.onSave(
                    widget.payload.updateSource(_controller.text),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: tokens.panelBorder),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: TextField(
                controller: _controller,
                autofocus: true,
                maxLines: null,
                expands: true,
                autocorrect: false,
                enableSuggestions: false,
                style: TextStyle(
                  fontFamily: 'SF Mono',
                  fontFamilyFallback: const ['Consolas', 'Menlo', 'monospace'],
                  fontSize: 11.5,
                  height: 1.45,
                  color: tokens.text,
                ),
                decoration: _transparentBareDecoration(
                  hint: 'flowchart TD\n  A --> B',
                  hintColor: tokens.textMuted,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Inline AI Flow editor rendered directly inside the AI Flow card.
class AiFlowNodeInlineEditor extends StatefulWidget {
  const AiFlowNodeInlineEditor({
    super.key,
    required this.payload,
    required this.onSave,
    required this.onRun,
    required this.onCancel,
  });

  final AiFlowNodePayload payload;
  final ValueChanged<AiFlowNodePayload> onSave;
  final ValueChanged<AiFlowNodePayload> onRun;
  final VoidCallback onCancel;

  @override
  State<AiFlowNodeInlineEditor> createState() => _AiFlowNodeInlineEditorState();
}

class _AiFlowNodeInlineEditorState extends State<AiFlowNodeInlineEditor> {
  late final TextEditingController _title = TextEditingController(
    text: widget.payload.title,
  );
  late final TextEditingController _prompt = TextEditingController(
    text: widget.payload.prompt,
  );
  late String _format = widget.payload.outputFormat;

  @override
  void dispose() {
    _title.dispose();
    _prompt.dispose();
    super.dispose();
  }

  AiFlowNodePayload _draft() => widget.payload.copyWith(
    title: _title.text.trim().isEmpty ? 'AI Flow' : _title.text.trim(),
    prompt: _prompt.text.trim(),
    outputFormat: _format,
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.accent, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _title,
              style: TextStyle(
                color: tokens.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
              decoration: _transparentBareDecoration(
                hint: 'Flow title',
                hintColor: tokens.textMuted,
              ),
            ),
            Divider(height: 10, color: tokens.panelBorder),
            Expanded(
              child: TextField(
                controller: _prompt,
                autofocus: true,
                maxLines: null,
                expands: true,
                style: TextStyle(color: tokens.text, fontSize: 11.5),
                decoration: _transparentBareDecoration(
                  hint: 'Describe prompt...',
                  hintColor: tokens.textMuted,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final (id, label) in const [
                  ('stickyNotes', 'Sticky'),
                  ('document', 'Doc'),
                  ('summary', 'Summary'),
                ])
                  TactileKeycapButton(
                    label: label,
                    active: _format == id,
                    ledColor: tokens.accent,
                    height: 20,
                    horizontalPadding: 6,
                    fontSize: 9.5,
                    onPressed: () => setState(() => _format = id),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TactileKeycapButton(
                  label: 'Cancel',
                  height: 22,
                  horizontalPadding: 7,
                  fontSize: 10,
                  onPressed: widget.onCancel,
                ),
                const SizedBox(width: 4),
                TactileKeycapButton(
                  label: 'Save',
                  height: 22,
                  horizontalPadding: 7,
                  fontSize: 10,
                  onPressed: () => widget.onSave(_draft()),
                ),
                const SizedBox(width: 4),
                TactileKeycapButton(
                  label: 'Run',
                  accent: true,
                  height: 22,
                  horizontalPadding: 9,
                  fontSize: 10,
                  onPressed: () => widget.onRun(_draft()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Inline Document editor directly inside the Document card on canvas.
class DocumentInlineEditor extends StatefulWidget {
  const DocumentInlineEditor({
    super.key,
    required this.payload,
    required this.onSave,
    required this.onCancel,
  });

  final DocumentPayload payload;
  final ValueChanged<DocumentPayload> onSave;
  final VoidCallback onCancel;

  @override
  State<DocumentInlineEditor> createState() => _DocumentInlineEditorState();
}

class _DocumentInlineEditorState extends State<DocumentInlineEditor> {
  late final TextEditingController _title = TextEditingController(
    text: widget.payload.title,
  );
  late final TextEditingController _body = TextEditingController(
    text: widget.payload.blocks.map((b) => b.plainText).join('\n'),
  );

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _save() {
    final trimmedTitle = _title.text.trim();
    final lines = _body.text.split('\n');
    final nextBlocks = lines
        .map((line) => RichTextBlock(spans: [RichTextSpan(text: line)]))
        .toList(growable: false);
    widget.onSave(
      widget.payload.copyWith(
        title: trimmedTitle.isEmpty ? 'Document' : trimmedTitle,
        blocks: nextBlocks,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.accent, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _title,
                    style: TextStyle(
                      color: tokens.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: _transparentBareDecoration(
                      hint: 'Document title',
                      hintColor: tokens.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                TactileKeycapButton(
                  label: 'Cancel',
                  height: 22,
                  horizontalPadding: 7,
                  fontSize: 10,
                  onPressed: widget.onCancel,
                ),
                const SizedBox(width: 4),
                TactileKeycapButton(
                  label: 'Save',
                  accent: true,
                  height: 22,
                  horizontalPadding: 9,
                  fontSize: 10,
                  onPressed: _save,
                ),
              ],
            ),
            Divider(height: 10, color: tokens.panelBorder),
            Expanded(
              child: TextField(
                controller: _body,
                autofocus: true,
                maxLines: null,
                expands: true,
                style: TextStyle(
                  color: tokens.text,
                  fontSize: 12,
                  height: 1.45,
                ),
                decoration: _transparentBareDecoration(
                  hint: 'Write directly on this document card...',
                  hintColor: tokens.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
