import 'package:flutter/foundation.dart';

/// Semantic token category emitted by [CodeBlockHighlighter].
enum CodeTokenKind { keyword, string, comment, number, plain }

/// Single highlighted slice of a line of source code.
@immutable
class CodeToken {
  final String text;
  final CodeTokenKind kind;

  const CodeToken(this.text, this.kind);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CodeToken &&
          runtimeType == other.runtimeType &&
          text == other.text &&
          kind == other.kind;

  @override
  int get hashCode => Object.hash(text, kind);

  @override
  String toString() => 'CodeToken($kind, "$text")';
}

/// Lightweight, zero-dependency syntax tokenizer for canvas code blocks.
///
/// Designed for fast, allocation-lean per-line tokenization during canvas
/// painting across `dart`, `typescript`/`js`, `python`, `sql`, `json`, and
/// `yaml`.
abstract final class CodeBlockHighlighter {
  static const Set<String> _dartKeywords = {
    'abstract',
    'as',
    'assert',
    'async',
    'await',
    'base',
    'break',
    'case',
    'catch',
    'class',
    'const',
    'continue',
    'covariant',
    'default',
    'deferred',
    'do',
    'dynamic',
    'else',
    'enum',
    'export',
    'extends',
    'extension',
    'external',
    'factory',
    'false',
    'final',
    'finally',
    'for',
    'Function',
    'get',
    'hide',
    'if',
    'implements',
    'import',
    'in',
    'interface',
    'is',
    'late',
    'library',
    'mixin',
    'new',
    'null',
    'of',
    'on',
    'operator',
    'part',
    'required',
    'rethrow',
    'return',
    'sealed',
    'set',
    'show',
    'static',
    'super',
    'switch',
    'sync',
    'this',
    'throw',
    'true',
    'try',
    'typedef',
    'var',
    'void',
    'when',
    'while',
    'with',
    'yield',
  };

  static const Set<String> _tsJsKeywords = {
    'as',
    'async',
    'await',
    'break',
    'case',
    'catch',
    'class',
    'const',
    'continue',
    'debugger',
    'default',
    'delete',
    'do',
    'else',
    'enum',
    'export',
    'extends',
    'false',
    'finally',
    'for',
    'from',
    'function',
    'get',
    'if',
    'implements',
    'import',
    'in',
    'instanceof',
    'interface',
    'let',
    'new',
    'null',
    'of',
    'package',
    'private',
    'protected',
    'public',
    'readonly',
    'return',
    'set',
    'static',
    'super',
    'switch',
    'this',
    'throw',
    'true',
    'try',
    'type',
    'typeof',
    'undefined',
    'var',
    'void',
    'while',
    'with',
    'yield',
  };

  static const Set<String> _pythonKeywords = {
    'False',
    'None',
    'True',
    'and',
    'as',
    'assert',
    'async',
    'await',
    'break',
    'class',
    'continue',
    'def',
    'del',
    'elif',
    'else',
    'except',
    'finally',
    'for',
    'from',
    'global',
    'if',
    'import',
    'in',
    'is',
    'lambda',
    'nonlocal',
    'not',
    'or',
    'pass',
    'raise',
    'return',
    'try',
    'while',
    'with',
    'yield',
  };

  static const Set<String> _sqlKeywords = {
    'add',
    'all',
    'alter',
    'and',
    'as',
    'asc',
    'between',
    'by',
    'case',
    'create',
    'default',
    'delete',
    'desc',
    'distinct',
    'drop',
    'else',
    'end',
    'exists',
    'false',
    'from',
    'full',
    'group',
    'having',
    'in',
    'index',
    'inner',
    'insert',
    'into',
    'is',
    'join',
    'left',
    'like',
    'limit',
    'not',
    'null',
    'offset',
    'on',
    'or',
    'order',
    'outer',
    'primary',
    'references',
    'returning',
    'right',
    'select',
    'set',
    'table',
    'then',
    'true',
    'union',
    'unique',
    'update',
    'values',
    'view',
    'when',
    'where',
    'with',
  };

  static const Set<String> _jsonKeywords = {'true', 'false', 'null'};

  static const Set<String> _yamlKeywords = {
    'true',
    'false',
    'null',
    'yes',
    'no',
    'on',
    'off',
  };

  /// Normalizes common language aliases to a canonical key.
  static String normalizeLanguage(String language) {
    final lower = language.trim().toLowerCase();
    return switch (lower) {
      'ts' || 'tsx' || 'typescript' => 'typescript',
      'js' || 'jsx' || 'javascript' => 'javascript',
      'py' || 'python' => 'python',
      'yml' || 'yaml' => 'yaml',
      'sql' || 'postgres' || 'postgresql' || 'sqlite' => 'sql',
      'json' || 'jsonc' => 'json',
      'dart' => 'dart',
      _ => lower,
    };
  }

  /// Tokenizes a single line of source code for [language].
  static List<CodeToken> tokenizeLine(String line, String language) {
    if (line.isEmpty) return const [];

    final lang = normalizeLanguage(language);
    final keywords = _keywordsFor(lang);
    final caseInsensitiveKeywords = lang == 'sql';
    final allowSlashComment =
        lang == 'dart' ||
        lang == 'typescript' ||
        lang == 'javascript' ||
        lang == 'json';
    final allowHashComment = lang == 'python' || lang == 'yaml';
    final allowDashComment = lang == 'sql';
    final allowBacktickString = lang == 'typescript' || lang == 'javascript';

    final tokens = <CodeToken>[];
    final plainBuffer = StringBuffer();

    void flushPlain() {
      if (plainBuffer.isNotEmpty) {
        tokens.add(CodeToken(plainBuffer.toString(), CodeTokenKind.plain));
        plainBuffer.clear();
      }
    }

    var i = 0;
    final n = line.length;

    while (i < n) {
      final ch = line.codeUnitAt(i);

      // 1. Line comments
      if (allowSlashComment &&
          ch == 0x2F /* / */ &&
          i + 1 < n &&
          line.codeUnitAt(i + 1) == 0x2F /* / */ ) {
        flushPlain();
        tokens.add(CodeToken(line.substring(i), CodeTokenKind.comment));
        break;
      }
      if (allowHashComment && ch == 0x23 /* # */ ) {
        flushPlain();
        tokens.add(CodeToken(line.substring(i), CodeTokenKind.comment));
        break;
      }
      if (allowDashComment &&
          ch == 0x2D /* - */ &&
          i + 1 < n &&
          line.codeUnitAt(i + 1) == 0x2D /* - */ ) {
        flushPlain();
        tokens.add(CodeToken(line.substring(i), CodeTokenKind.comment));
        break;
      }

      // 2. Quoted strings (", ', or ` for TS/JS)
      if (ch == 0x22 /* " */ ||
          ch == 0x27 /* ' */ ||
          (allowBacktickString && ch == 0x60 /* ` */ )) {
        flushPlain();
        final quote = ch;
        final start = i;
        i++;
        while (i < n) {
          final current = line.codeUnitAt(i);
          if (current == 0x5C /* \ */ && i + 1 < n) {
            i += 2;
            continue;
          }
          i++;
          if (current == quote) break;
        }
        tokens.add(CodeToken(line.substring(start, i), CodeTokenKind.string));
        continue;
      }

      // 3. Numbers (not immediately preceded by an identifier character)
      if (_isDigit(ch) &&
          (i == 0 || !_isIdentifierPart(line.codeUnitAt(i - 1)))) {
        flushPlain();
        final start = i;
        if (ch == 0x30 /* 0 */ &&
            i + 1 < n &&
            (line.codeUnitAt(i + 1) == 0x78 /* x */ ||
                line.codeUnitAt(i + 1) == 0x58 /* X */ )) {
          i += 2;
          while (i < n && _isHexDigit(line.codeUnitAt(i))) {
            i++;
          }
        } else {
          while (i < n && _isDigit(line.codeUnitAt(i))) {
            i++;
          }
          if (i < n &&
              line.codeUnitAt(i) == 0x2E /* . */ &&
              i + 1 < n &&
              _isDigit(line.codeUnitAt(i + 1))) {
            i++;
            while (i < n && _isDigit(line.codeUnitAt(i))) {
              i++;
            }
          }
        }
        tokens.add(CodeToken(line.substring(start, i), CodeTokenKind.number));
        continue;
      }

      // 4. Identifiers & keywords
      if (_isIdentifierStart(ch)) {
        final start = i;
        i++;
        while (i < n && _isIdentifierPart(line.codeUnitAt(i))) {
          i++;
        }
        final word = line.substring(start, i);
        final lookup = caseInsensitiveKeywords ? word.toLowerCase() : word;
        if (keywords.contains(lookup)) {
          flushPlain();
          tokens.add(CodeToken(word, CodeTokenKind.keyword));
        } else {
          plainBuffer.write(word);
        }
        continue;
      }

      // 5. Plain punctuation / whitespace
      plainBuffer.writeCharCode(ch);
      i++;
    }

    flushPlain();
    return tokens;
  }

  static Set<String> _keywordsFor(String lang) {
    return switch (lang) {
      'dart' => _dartKeywords,
      'typescript' || 'javascript' => _tsJsKeywords,
      'python' => _pythonKeywords,
      'sql' => _sqlKeywords,
      'json' => _jsonKeywords,
      'yaml' => _yamlKeywords,
      _ => const {},
    };
  }

  static bool _isDigit(int code) => code >= 0x30 && code <= 0x39;

  static bool _isHexDigit(int code) =>
      _isDigit(code) ||
      (code >= 0x41 && code <= 0x46) ||
      (code >= 0x61 && code <= 0x66);

  static bool _isIdentifierStart(int code) =>
      (code >= 0x41 && code <= 0x5A) ||
      (code >= 0x61 && code <= 0x7A) ||
      code == 0x5F /* _ */ ||
      code == 0x24 /* $ */;

  static bool _isIdentifierPart(int code) =>
      _isIdentifierStart(code) || _isDigit(code);
}
