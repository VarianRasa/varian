import 'dart:math' as math;

import '../../../domain/models/node_payload.dart';
import 'math_node_engine.dart';

class MathEvaluationResult {
  final double value;
  final String formatted;
  final Map<String, double> variables;

  const MathEvaluationResult({
    required this.value,
    required this.formatted,
    this.variables = const {},
  });
}

class MathTemplateItem {
  final String id;
  final String category;
  final String title;
  final String expression;
  final MathSyntaxFormat syntax;

  const MathTemplateItem({
    required this.id,
    required this.category,
    required this.title,
    required this.expression,
    this.syntax = MathSyntaxFormat.asciiMath,
  });
}

class MathSymbolSnippet {
  final String label;
  final String tooltip;
  final String insertText;
  final int cursorBackOffset;

  const MathSymbolSnippet({
    required this.label,
    required this.tooltip,
    required this.insertText,
    this.cursorBackOffset = 0,
  });
}

/// Converts AsciiMath / LaTeX expressions to crisp LaTeX for `flutter_math_fork`,
/// evaluates scientific & variable-bound arithmetic expressions, and provides
/// curated formula templates & quick-insert symbol snippets.
class MathFormulaEngine {
  static const List<MathSymbolSnippet> quickSymbols = [
    MathSymbolSnippet(
      label: 'a/b',
      tooltip: 'Fraction',
      insertText: '()/()',
      cursorBackOffset: 4,
    ),
    MathSymbolSnippet(
      label: '√',
      tooltip: 'Square Root',
      insertText: 'sqrt()',
      cursorBackOffset: 1,
    ),
    MathSymbolSnippet(
      label: 'xⁿ',
      tooltip: 'Exponent',
      insertText: '^()',
      cursorBackOffset: 1,
    ),
    MathSymbolSnippet(
      label: 'xₙ',
      tooltip: 'Subscript',
      insertText: '_()',
      cursorBackOffset: 1,
    ),
    MathSymbolSnippet(label: '±', tooltip: 'Plus-Minus', insertText: ' +- '),
    MathSymbolSnippet(label: 'π', tooltip: 'Pi', insertText: 'pi'),
    MathSymbolSnippet(label: 'θ', tooltip: 'Theta', insertText: 'theta'),
    MathSymbolSnippet(label: 'α', tooltip: 'Alpha', insertText: 'alpha'),
    MathSymbolSnippet(
      label: 'Σ',
      tooltip: 'Summation',
      insertText: 'sum_(i=1)^n ',
    ),
    MathSymbolSnippet(label: '∫', tooltip: 'Integral', insertText: 'int_a^b '),
    MathSymbolSnippet(
      label: 'lim',
      tooltip: 'Limit',
      insertText: 'lim_(x->0) ',
    ),
    MathSymbolSnippet(
      label: '[ ]',
      tooltip: '2x2 Matrix',
      insertText: '[[a, b], [c, d]]',
    ),
    MathSymbolSnippet(label: '∞', tooltip: 'Infinity', insertText: 'oo'),
    MathSymbolSnippet(label: '≤', tooltip: 'Less or equal', insertText: ' <= '),
    MathSymbolSnippet(
      label: '≥',
      tooltip: 'Greater or equal',
      insertText: ' >= ',
    ),
    MathSymbolSnippet(label: '≠', tooltip: 'Not equal', insertText: ' != '),
    MathSymbolSnippet(label: '≈', tooltip: 'Approximately', insertText: ' ~= '),
    MathSymbolSnippet(label: '→', tooltip: 'Arrow', insertText: ' -> '),
  ];

  static const List<MathTemplateItem> templates = [
    MathTemplateItem(
      id: 'quadratic',
      category: 'Algebra',
      title: 'Quadratic Formula',
      expression: 'x = (-b +- sqrt(b^2 - 4ac))/(2a)',
    ),
    MathTemplateItem(
      id: 'pythagorean',
      category: 'Algebra',
      title: 'Pythagorean Theorem',
      expression: 'c = sqrt(a^2 + b^2)',
    ),
    MathTemplateItem(
      id: 'euler',
      category: 'Algebra',
      title: "Euler's Identity",
      expression: 'e^(i pi) + 1 = 0',
    ),
    MathTemplateItem(
      id: 'gaussian',
      category: 'Calculus',
      title: 'Gaussian Integral',
      expression: 'int_(-oo)^oo e^(-x^2) dx = sqrt(pi)',
    ),
    MathTemplateItem(
      id: 'derivative',
      category: 'Calculus',
      title: 'Derivative Definition',
      expression: "f'(x) = lim_(h->0) (f(x + h) - f(x))/h",
    ),
    MathTemplateItem(
      id: 'taylor',
      category: 'Calculus',
      title: 'Taylor Series',
      expression: 'e^x = sum_(n=0)^oo (x^n)/(n!)',
    ),
    MathTemplateItem(
      id: 'matrix2x2',
      category: 'Linear Algebra',
      title: '2×2 Matrix Inverse',
      expression: 'A^(-1) = 1/(ad - bc) [[d, -b], [-c, a]]',
    ),
    MathTemplateItem(
      id: 'stddev',
      category: 'Statistics',
      title: 'Standard Deviation',
      expression: 'sigma = sqrt(1/N sum_(i=1)^N (x_i - mu)^2)',
    ),
    MathTemplateItem(
      id: 'bayes',
      category: 'Statistics',
      title: "Bayes' Theorem",
      expression: 'P(A|B) = (P(B|A) P(A))/(P(B))',
    ),
    MathTemplateItem(
      id: 'kinetic',
      category: 'Physics',
      title: 'Kinetic Energy',
      expression: 'E_k = 1/2 m v^2',
    ),
    MathTemplateItem(
      id: 'calc_eval',
      category: 'Calculator',
      title: 'Circle Area (Evaluated)',
      expression: 'r = 5\npi * r^2',
    ),
  ];

  static bool looksLikeLatex(String source) {
    final trimmed = source.trim();
    if (trimmed.isEmpty) return false;
    return RegExp(
      r'\\(?:frac|dfrac|tfrac|sqrt|sum|prod|int|iint|oint|lim|begin|end|left|right|pm|mp|cdot|times|div|neq|leq|geq|approx|equiv|to|rightarrow|Rightarrow|infty|alpha|beta|gamma|delta|epsilon|theta|lambda|mu|pi|sigma|omega|phi|psi|partial|nabla|mathbb|mathcal|text|hat|bar|vec|underline|overline|sin|cos|tan|ln|log)\b|\\\\',
    ).hasMatch(trimmed);
  }

  /// Converts [input] (either AsciiMath or LaTeX according to [syntax])
  /// into valid LaTeX suitable for `Math.tex`.
  static String toLatex(
    String input, {
    MathSyntaxFormat syntax = MathSyntaxFormat.auto,
  }) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return '';

    final useLatexDirectly = switch (syntax) {
      MathSyntaxFormat.latex => true,
      MathSyntaxFormat.asciiMath => false,
      MathSyntaxFormat.auto => looksLikeLatex(trimmed),
    };
    if (useLatexDirectly) {
      return _normalizeLatexMultiline(trimmed);
    }

    final lines = trimmed
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    if (lines.isEmpty) return '';
    if (lines.length == 1) {
      return _asciiMathLineToLatex(lines.first);
    }

    final convertedLines = [
      for (final line in lines) _formatAlignedLine(_asciiMathLineToLatex(line)),
    ];
    return '\\begin{aligned}${convertedLines.join(r' \\ ')}\\end{aligned}';
  }

  static String _normalizeLatexMultiline(String input) {
    if (!input.contains('\n') || input.contains(r'\begin{')) {
      return input;
    }
    final lines = input
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    if (lines.length <= 1) return input;
    final aligned = [for (final line in lines) _formatAlignedLine(line)];
    return '\\begin{aligned}${aligned.join(r' \\ ')}\\end{aligned}';
  }

  static String _formatAlignedLine(String latexLine) {
    if (latexLine.contains('&')) return latexLine;
    final eqIdx = _findTopLevelEquals(latexLine);
    if (eqIdx >= 0) {
      return '${latexLine.substring(0, eqIdx)}&=${latexLine.substring(eqIdx + 1)}';
    }
    return latexLine;
  }

  static int _findTopLevelEquals(String text) {
    var depth = 0;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch == '{') {
        depth++;
      } else if (ch == '}') {
        if (depth > 0) depth--;
      } else if (ch == '=' && depth == 0) {
        final prev = i > 0 ? text[i - 1] : '';
        final next = i + 1 < text.length ? text[i + 1] : '';
        if (prev != '<' && prev != '>' && prev != '!' && next != '=') {
          return i;
        }
      }
    }
    return -1;
  }

  static String _asciiMathLineToLatex(String line) {
    final tokens = _tokenizeAsciiMath(line);
    if (tokens.isEmpty) return '';
    final parser = _AsciiMathParser(tokens);
    return parser.parseAll();
  }

  /// Evaluates arithmetic or multi-line variable-bound formulas numerically.
  /// Returns `null` when the formula contains unresolved symbolic variables
  /// (e.g. quadratic equation `x = (-b +- sqrt(b^2 - 4ac))/(2a)`) or is empty.
  static MathEvaluationResult? evaluate(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    final env = <String, double>{
      'pi': math.pi,
      'e': math.e,
      'tau': math.pi * 2.0,
      'phi': (1.0 + math.sqrt(5.0)) / 2.0,
    };

    final rawLines = trimmed
        .split('\n')
        .expand((line) => line.split(';'))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    if (rawLines.isEmpty) return null;

    double? lastValue;
    final userVars = <String, double>{};

    for (final rawLine in rawLines) {
      final normalized = _normalizeForEval(rawLine);
      if (normalized.isEmpty) continue;

      final assignMatch = RegExp(
        r'^([A-Za-z][A-Za-z0-9_]*)\s*=\s*(.+)$',
      ).firstMatch(normalized);
      if (assignMatch != null) {
        final varName = assignMatch.group(1)!;
        final rhs = assignMatch.group(2)!;
        // Skip function definitions like f(x) = ... or symbolic equations using += / +-
        final value = _evaluateSingleExpression(rhs, env);
        if (value == null || !value.isFinite) return null;
        env[varName] = value;
        userVars[varName] = value;
        lastValue = value;
      } else {
        final value = _evaluateSingleExpression(normalized, env);
        if (value == null || !value.isFinite) return null;
        lastValue = value;
      }
    }

    if (lastValue == null || !lastValue.isFinite) return null;
    // Normalize -0.0 to 0.0
    final cleanValue = lastValue.abs() < 1e-12 ? 0.0 : lastValue;
    return MathEvaluationResult(
      value: cleanValue,
      formatted: MathNodeEngine.formatNumber(cleanValue),
      variables: Map<String, double>.unmodifiable(userVars),
    );
  }

  static String _normalizeForEval(String expr) {
    var out = expr.trim();
    // Bail out quickly if plus-minus or relational operators appear (symbolic equation, not single scalar)
    if (out.contains('+-') ||
        out.contains('-+') ||
        out.contains(r'\pm') ||
        out.contains(r'\mp')) {
      return '';
    }
    // Convert basic LaTeX fractions & roots & constants so LaTeX arithmetic evaluates too
    var changed = true;
    var guard = 0;
    while (changed && guard < 8) {
      guard++;
      changed = false;
      final fracReplaced = out.replaceAllMapped(
        RegExp(r'\\(?:d|t)?frac\{([^{}]+)\}\{([^{}]+)\}'),
        (m) {
          changed = true;
          return '((${m.group(1)})/(${m.group(2)}))';
        },
      );
      out = fracReplaced;
      final sqrtReplaced = out.replaceAllMapped(RegExp(r'\\sqrt\{([^{}]+)\}'), (
        m,
      ) {
        changed = true;
        return 'sqrt(${m.group(1)})';
      });
      out = sqrtReplaced;
    }
    out = out
        .replaceAll(r'\cdot', '*')
        .replaceAll(r'\times', '*')
        .replaceAll(r'\div', '/')
        .replaceAll(r'\pi', 'pi')
        .replaceAll(r'\left(', '(')
        .replaceAll(r'\right)', ')')
        .replaceAll(r'\left|', 'abs(')
        .replaceAll(r'\right|', ')')
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll('−', '-')
        .replaceAll('π', 'pi');
    return out;
  }

  static double? _evaluateSingleExpression(
    String source,
    Map<String, double> env,
  ) {
    final parser = _NumericEvalParser(source, env);
    return parser.parse();
  }
}

enum _AsciiTokenKind { number, ident, symbol, op, textLiteral }

class _AsciiToken {
  final _AsciiTokenKind kind;
  final String text;

  const _AsciiToken(this.kind, this.text);
}

const Map<String, String> _asciiOperators = {
  '+-': r'\pm',
  '+/-': r'\pm',
  '-+': r'\mp',
  '<=': r'\leq',
  '>=': r'\geq',
  '!=': r'\neq',
  '~=': r'\approx',
  '===': r'\equiv',
  '<=>': r'\Leftrightarrow',
  '=>': r'\Rightarrow',
  '->': r'\to',
  '<-': r'\leftarrow',
  '|->': r'\mapsto',
  '**': r'\times',
  '//': '/',
  '-:': r'\div',
  'O/': r'\emptyset',
  '...': r'\dots',
  '..': r'\dots',
};

const Map<String, String> _asciiSymbols = {
  'alpha': r'\alpha',
  'beta': r'\beta',
  'gamma': r'\gamma',
  'Gamma': r'\Gamma',
  'delta': r'\delta',
  'Delta': r'\Delta',
  'epsilon': r'\epsilon',
  'varepsilon': r'\varepsilon',
  'zeta': r'\zeta',
  'eta': r'\eta',
  'theta': r'\theta',
  'Theta': r'\Theta',
  'vartheta': r'\vartheta',
  'iota': r'\iota',
  'kappa': r'\kappa',
  'lambda': r'\lambda',
  'Lambda': r'\Lambda',
  'mu': r'\mu',
  'nu': r'\nu',
  'xi': r'\xi',
  'Xi': r'\Xi',
  'pi': r'\pi',
  'Pi': r'\Pi',
  'rho': r'\rho',
  'sigma': r'\sigma',
  'Sigma': r'\Sigma',
  'tau': r'\tau',
  'upsilon': r'\upsilon',
  'phi': r'\phi',
  'Phi': r'\Phi',
  'varphi': r'\varphi',
  'chi': r'\chi',
  'psi': r'\psi',
  'Psi': r'\Psi',
  'omega': r'\omega',
  'Omega': r'\Omega',
  'oo': r'\infty',
  'inf': r'\infty',
  'infty': r'\infty',
  'sum': r'\sum',
  'prod': r'\prod',
  'int': r'\int',
  'iint': r'\iint',
  'oint': r'\oint',
  'del': r'\partial',
  'partial': r'\partial',
  'grad': r'\nabla',
  'nabla': r'\nabla',
  'AA': r'\forall',
  'forall': r'\forall',
  'EE': r'\exists',
  'exists': r'\exists',
  'in': r'\in',
  'notin': r'\notin',
  'sub': r'\subset',
  'sube': r'\subseteq',
  'sup': r'\supset',
  'supe': r'\supseteq',
  'cup': r'\cup',
  'cap': r'\cap',
  'approx': r'\approx',
  'neq': r'\neq',
  'leq': r'\leq',
  'geq': r'\geq',
  'xx': r'\times',
  'cdot': r'\cdot',
  'times': r'\times',
  'therefore': r'\therefore',
  'because': r'\because',
  'ddots': r'\ddots',
  'vdots': r'\vdots',
  'cdots': r'\cdots',
  'RR': r'\mathbb{R}',
  'NN': r'\mathbb{N}',
  'ZZ': r'\mathbb{Z}',
  'QQ': r'\mathbb{Q}',
  'CC': r'\mathbb{C}',
};

const Set<String> _asciiNamedFunctions = {
  'sin',
  'cos',
  'tan',
  'csc',
  'sec',
  'cot',
  'arcsin',
  'arccos',
  'arctan',
  'sinh',
  'cosh',
  'tanh',
  'ln',
  'log',
  'exp',
  'lim',
  'max',
  'min',
  'det',
  'dim',
  'gcd',
  'arg',
  'deg',
  'mod',
};

const Set<String> _asciiUnaryWrappers = {
  'sqrt',
  'root',
  'abs',
  'hat',
  'bar',
  'vec',
  'dot',
  'ddot',
  'tilde',
  'ul',
  'text',
  'bb',
  'cal',
};

List<_AsciiToken> _tokenizeAsciiMath(String input) {
  final tokens = <_AsciiToken>[];
  var i = 0;

  while (i < input.length) {
    final ch = input[i];
    if (ch.trim().isEmpty) {
      i++;
      continue;
    }

    // Quoted text literal "..."
    if (ch == '"') {
      final end = input.indexOf('"', i + 1);
      if (end > i) {
        tokens.add(
          _AsciiToken(_AsciiTokenKind.textLiteral, input.substring(i + 1, end)),
        );
        i = end + 1;
        continue;
      }
    }

    // Multi-character operators (longest first)
    String? matchedOp;
    for (final opLen in const [3, 2]) {
      if (i + opLen <= input.length) {
        final candidate = input.substring(i, i + opLen);
        if (_asciiOperators.containsKey(candidate)) {
          matchedOp = candidate;
          break;
        }
      }
    }
    if (matchedOp != null) {
      tokens.add(_AsciiToken(_AsciiTokenKind.op, matchedOp));
      i += matchedOp.length;
      continue;
    }

    // Number literal
    if (RegExp(r'[0-9]').hasMatch(ch)) {
      var end = i + 1;
      while (end < input.length &&
          (RegExp(r'[0-9]').hasMatch(input[end]) ||
              (input[end] == '.' &&
                  end + 1 < input.length &&
                  RegExp(r'[0-9]').hasMatch(input[end + 1])))) {
        end++;
      }
      tokens.add(_AsciiToken(_AsciiTokenKind.number, input.substring(i, end)));
      i = end;
      continue;
    }

    // Identifier / keyword
    if (RegExp(r'[A-Za-z]').hasMatch(ch)) {
      var end = i + 1;
      while (end < input.length && RegExp(r'[A-Za-z]').hasMatch(input[end])) {
        end++;
      }
      final word = input.substring(i, end);
      tokens.add(_AsciiToken(_AsciiTokenKind.ident, word));
      i = end;
      continue;
    }

    // Single character punctuation / operators
    tokens.add(_AsciiToken(_AsciiTokenKind.symbol, ch));
    i++;
  }

  return tokens;
}

class _ParsedExpr {
  final String latex;
  final String? strippedGroupLatex;
  final List<_ParsedExpr>? matrixRows;
  final bool isLeftParenGroup;
  final bool isLeftBracketGroup;

  const _ParsedExpr({
    required this.latex,
    this.strippedGroupLatex,
    this.matrixRows,
    this.isLeftParenGroup = false,
    this.isLeftBracketGroup = false,
  });

  String get ungrouped => strippedGroupLatex ?? latex;
}

class _AsciiMathParser {
  final List<_AsciiToken> tokens;
  int pos = 0;

  _AsciiMathParser(this.tokens);

  bool get isAtEnd => pos >= tokens.length;
  _AsciiToken get peek => tokens[pos];

  String parseAll() {
    final parts = <String>[];
    while (!isAtEnd) {
      final before = pos;
      final expr = _parseExpression();
      if (expr.latex.isNotEmpty) {
        parts.add(expr.latex);
      }
      if (pos == before && !isAtEnd) {
        // Consume stray delimiter gracefully so partial edits never loop
        parts.add(_escapeLiteral(tokens[pos].text));
        pos++;
      }
    }
    return parts.join(' ');
  }

  _ParsedExpr _parseExpression({Set<String> stopSymbols = const {}}) {
    final items = <_ParsedExpr>[];
    while (!isAtEnd) {
      final token = peek;
      if (token.kind == _AsciiTokenKind.symbol &&
          stopSymbols.contains(token.text)) {
        break;
      }
      final before = pos;
      final item = _parseFractionOrPower(stopSymbols: stopSymbols);
      if (item.latex.isNotEmpty) {
        items.add(item);
      }
      if (pos == before) break;
    }
    if (items.length == 1) return items.first;
    return _ParsedExpr(latex: items.map((e) => e.latex).join(' '));
  }

  _ParsedExpr _parseFractionOrPower({Set<String> stopSymbols = const {}}) {
    var left = _parseSubSup(stopSymbols: stopSymbols);
    while (!isAtEnd) {
      final token = peek;
      if (token.kind == _AsciiTokenKind.symbol &&
          stopSymbols.contains(token.text)) {
        break;
      }
      if (token.kind == _AsciiTokenKind.symbol && token.text == '/') {
        pos++; // consume '/'
        if (isAtEnd ||
            (peek.kind == _AsciiTokenKind.symbol &&
                stopSymbols.contains(peek.text))) {
          left = _ParsedExpr(latex: '${left.latex}/');
          break;
        }
        final right = _parseSubSup(stopSymbols: stopSymbols);
        left = _ParsedExpr(
          latex: '\\frac{${left.ungrouped}}{${right.ungrouped}}',
        );
      } else {
        break;
      }
    }
    return left;
  }

  _ParsedExpr _parseSubSup({Set<String> stopSymbols = const {}}) {
    var base = _parsePrimary(stopSymbols: stopSymbols);
    String? sub;
    String? sup;
    var primeSuffix = '';

    while (!isAtEnd) {
      final token = peek;
      if (token.kind == _AsciiTokenKind.symbol &&
          stopSymbols.contains(token.text)) {
        break;
      }
      if (token.kind == _AsciiTokenKind.symbol && token.text == "'") {
        pos++;
        primeSuffix += "'";
        continue;
      }
      if (token.kind == _AsciiTokenKind.symbol &&
          token.text == '_' &&
          sub == null) {
        pos++;
        if (isAtEnd) break;
        final subExpr = _parsePrimary(stopSymbols: stopSymbols);
        sub = subExpr.ungrouped;
        continue;
      }
      if (token.kind == _AsciiTokenKind.symbol &&
          token.text == '^' &&
          sup == null) {
        pos++;
        if (isAtEnd) break;
        final supExpr = _parsePrimary(stopSymbols: stopSymbols);
        sup = supExpr.ungrouped;
        continue;
      }
      break;
    }

    if (primeSuffix.isNotEmpty || sub != null || sup != null) {
      final buffer = StringBuffer(base.latex);
      if (primeSuffix.isNotEmpty) buffer.write(primeSuffix);
      if (sub != null) buffer.write('_{$sub}');
      if (sup != null) buffer.write('^{$sup}');
      return _ParsedExpr(latex: buffer.toString());
    }
    return base;
  }

  _ParsedExpr _parsePrimary({Set<String> stopSymbols = const {}}) {
    if (isAtEnd) return const _ParsedExpr(latex: '');
    final token = peek;

    if (token.kind == _AsciiTokenKind.symbol &&
        stopSymbols.contains(token.text)) {
      return const _ParsedExpr(latex: '');
    }

    // Quoted text
    if (token.kind == _AsciiTokenKind.textLiteral) {
      pos++;
      return _ParsedExpr(latex: '\\text{${_escapeText(token.text)}}');
    }

    // Number
    if (token.kind == _AsciiTokenKind.number) {
      pos++;
      return _ParsedExpr(latex: token.text);
    }

    // Multi-char operators
    if (token.kind == _AsciiTokenKind.op) {
      pos++;
      return _ParsedExpr(latex: _asciiOperators[token.text] ?? token.text);
    }

    // Parenthesized group or matrix
    if (token.kind == _AsciiTokenKind.symbol &&
        (token.text == '(' || token.text == '[' || token.text == '{')) {
      return _parseDelimitedGroup(token.text);
    }

    // Identifier: wrapper / named function / symbol / plain variable
    if (token.kind == _AsciiTokenKind.ident) {
      pos++;
      final word = token.text;

      if (_asciiUnaryWrappers.contains(word)) {
        return _parseUnaryWrapper(word);
      }

      if (_asciiNamedFunctions.contains(word)) {
        return _ParsedExpr(latex: '\\$word');
      }

      if (_asciiSymbols.containsKey(word)) {
        return _ParsedExpr(latex: _asciiSymbols[word]!);
      }

      return _ParsedExpr(latex: word);
    }

    // Single symbol
    pos++;
    return _ParsedExpr(
      latex: switch (token.text) {
        '*' => r'\cdot',
        '<' => '<',
        '>' => '>',
        ',' => ',',
        '!' => '!',
        '|' => r'\mid',
        '\\' => r'\backslash',
        '%' => r'\%',
        '&' => r'\&',
        _ => token.text,
      },
    );
  }

  _ParsedExpr _parseUnaryWrapper(String funcName) {
    if (funcName == 'root') {
      final indexExpr = _parsePrimary();
      final radicandExpr = _parsePrimary();
      return _ParsedExpr(
        latex: '\\sqrt[${indexExpr.ungrouped}]{${radicandExpr.ungrouped}}',
      );
    }
    final argExpr = _parsePrimary();
    final inner = argExpr.ungrouped;
    return switch (funcName) {
      'sqrt' => _ParsedExpr(latex: '\\sqrt{$inner}'),
      'abs' => _ParsedExpr(latex: '\\left|$inner\\right|'),
      'hat' => _ParsedExpr(latex: '\\hat{$inner}'),
      'bar' => _ParsedExpr(latex: '\\bar{$inner}'),
      'vec' => _ParsedExpr(latex: '\\vec{$inner}'),
      'dot' => _ParsedExpr(latex: '\\dot{$inner}'),
      'ddot' => _ParsedExpr(latex: '\\ddot{$inner}'),
      'tilde' => _ParsedExpr(latex: '\\tilde{$inner}'),
      'ul' => _ParsedExpr(latex: '\\underline{$inner}'),
      'bb' => _ParsedExpr(latex: '\\mathbb{$inner}'),
      'cal' => _ParsedExpr(latex: '\\mathcal{$inner}'),
      'text' => _ParsedExpr(latex: '\\text{$inner}'),
      _ => _ParsedExpr(latex: '\\text{$funcName}($inner)'),
    };
  }

  _ParsedExpr _parseDelimitedGroup(String open) {
    final close = switch (open) {
      '(' => ')',
      '[' => ']',
      '{' => '}',
      _ => ')',
    };
    pos++; // consume opener

    final items = <_ParsedExpr>[];
    var closed = false;
    while (!isAtEnd) {
      if (peek.kind == _AsciiTokenKind.symbol && peek.text == close) {
        pos++;
        closed = true;
        break;
      }
      final item = _parseExpression(stopSymbols: {close, ','});
      items.add(item);
      if (!isAtEnd && peek.kind == _AsciiTokenKind.symbol && peek.text == ',') {
        pos++; // consume comma
        continue;
      }
      if (!isAtEnd &&
          peek.kind == _AsciiTokenKind.symbol &&
          peek.text == close) {
        pos++;
        closed = true;
        break;
      }
      if (item.latex.isEmpty && !isAtEnd) {
        // Unexpected closer of outer bracket, stop cleanly
        break;
      }
    }

    // Matrix check: [[a, b], [c, d]] or ((a, b), (c, d))
    if (closed && items.length >= 2) {
      final allBracketRows =
          open == '[' && items.every((e) => e.isLeftBracketGroup);
      final allParenRows =
          open == '(' && items.every((e) => e.isLeftParenGroup);
      if (allBracketRows || allParenRows) {
        final env = allBracketRows ? 'bmatrix' : 'pmatrix';
        final rowsLatex = items
            .map((row) {
              final cols = row.matrixRows;
              if (cols == null || cols.isEmpty) return row.ungrouped;
              return cols.map((c) => c.latex).join(' & ');
            })
            .join(r' \\ ');
        return _ParsedExpr(latex: '\\begin{$env}$rowsLatex\\end{$env}');
      }
    }

    final joined = items.map((e) => e.latex).join(', ');
    if (open == '{') {
      final rendered = closed ? '\\left\\{$joined\\right\\}' : '\\{$joined';
      return _ParsedExpr(latex: rendered, strippedGroupLatex: joined);
    }
    if (open == '[') {
      final rendered = closed ? '\\left[$joined\\right]' : '[$joined';
      return _ParsedExpr(
        latex: rendered,
        strippedGroupLatex: joined,
        matrixRows: items,
        isLeftBracketGroup: closed,
      );
    }
    // '('
    final rendered = closed ? '\\left($joined\\right)' : '($joined';
    return _ParsedExpr(
      latex: rendered,
      strippedGroupLatex: joined,
      matrixRows: items,
      isLeftParenGroup: closed,
    );
  }

  static String _escapeLiteral(String s) => switch (s) {
    '{' => r'\{',
    '}' => r'\}',
    '%' => r'\%',
    '&' => r'\&',
    '#' => r'\#',
    _ => s,
  };

  static String _escapeText(String s) => s
      .replaceAll(r'\', r'\textbackslash ')
      .replaceAll('{', r'\{')
      .replaceAll('}', r'\}');
}

class _NumericEvalParser {
  final String input;
  final Map<String, double> env;
  int pos = 0;

  _NumericEvalParser(this.input, this.env);

  void _skipWs() {
    while (pos < input.length && input[pos].trim().isEmpty) {
      pos++;
    }
  }

  double? parse() {
    final val = _parseAddSub();
    _skipWs();
    if (pos != input.length) return null;
    return val;
  }

  double? _parseAddSub() {
    var left = _parseMulDiv();
    if (left == null) return null;
    var acc = left;
    while (true) {
      _skipWs();
      if (pos >= input.length) break;
      final ch = input[pos];
      if (ch == '+' || ch == '-') {
        pos++;
        final right = _parseMulDiv();
        if (right == null) return null;
        acc = ch == '+' ? acc + right : acc - right;
      } else {
        break;
      }
    }
    return acc;
  }

  double? _parseMulDiv() {
    var left = _parsePower();
    if (left == null) return null;
    var acc = left;
    while (true) {
      _skipWs();
      if (pos >= input.length) break;
      final ch = input[pos];
      if (ch == '*' || ch == '/' || ch == '%') {
        pos++;
        final right = _parsePower();
        if (right == null) return null;
        if (ch == '*') {
          acc = acc * right;
        } else if (ch == '/') {
          if (right == 0) return double.nan;
          acc = acc / right;
        } else {
          if (right == 0) return double.nan;
          acc = acc % right;
        }
      } else if (_startsImplicitMultiplicationFactor(ch)) {
        final right = _parsePower();
        if (right == null) return null;
        acc = acc * right;
      } else {
        break;
      }
    }
    return acc;
  }

  bool _startsImplicitMultiplicationFactor(String ch) {
    return ch == '(' || RegExp(r'[A-Za-z]').hasMatch(ch);
  }

  double? _parsePower() {
    final base = _parseUnary();
    if (base == null) return null;
    _skipWs();
    if (pos < input.length && input[pos] == '^') {
      pos++;
      final exp = _parsePower();
      if (exp == null) return null;
      return math.pow(base, exp).toDouble();
    }
    return base;
  }

  double? _parseUnary() {
    _skipWs();
    if (pos >= input.length) return null;
    final ch = input[pos];
    if (ch == '+') {
      pos++;
      return _parseUnary();
    }
    if (ch == '-') {
      pos++;
      final val = _parseUnary();
      return val == null ? null : -val;
    }
    return _parsePostfix();
  }

  double? _parsePostfix() {
    final initial = _parsePrimary();
    if (initial == null) return null;
    var value = initial;
    while (true) {
      _skipWs();
      if (pos < input.length && input[pos] == '!') {
        pos++;
        final intVal = value.round();
        if ((value - intVal).abs() > 1e-9 || intVal < 0 || intVal > 20) {
          return null;
        }
        var fact = 1.0;
        for (var k = 2; k <= intVal; k++) {
          fact *= k;
        }
        value = fact;
      } else {
        break;
      }
    }
    return value;
  }

  double? _parsePrimary() {
    _skipWs();
    if (pos >= input.length) return null;
    final ch = input[pos];

    if (ch == '(') {
      pos++;
      final val = _parseAddSub();
      _skipWs();
      if (pos >= input.length || input[pos] != ')') return null;
      pos++;
      return val;
    }

    if (RegExp(r'[0-9.]').hasMatch(ch)) {
      final start = pos;
      var hasDigit = false;
      var hasDot = false;
      while (pos < input.length) {
        final c = input[pos];
        if (RegExp(r'[0-9]').hasMatch(c)) {
          hasDigit = true;
          pos++;
        } else if (c == '.' && !hasDot) {
          hasDot = true;
          pos++;
        } else {
          break;
        }
      }
      if (!hasDigit) return null;
      return double.tryParse(input.substring(start, pos));
    }

    if (RegExp(r'[A-Za-z_]').hasMatch(ch)) {
      final start = pos;
      while (pos < input.length &&
          RegExp(r'[A-Za-z0-9_]').hasMatch(input[pos])) {
        pos++;
      }
      final name = input.substring(start, pos);
      _skipWs();
      if (pos < input.length && input[pos] == '(') {
        pos++; // consume '('
        final args = <double>[];
        _skipWs();
        if (pos < input.length && input[pos] != ')') {
          while (true) {
            final arg = _parseAddSub();
            if (arg == null) return null;
            args.add(arg);
            _skipWs();
            if (pos < input.length && input[pos] == ',') {
              pos++;
              continue;
            }
            break;
          }
        }
        _skipWs();
        if (pos >= input.length || input[pos] != ')') return null;
        pos++;
        return _evalFunction(name, args);
      }

      if (env.containsKey(name)) return env[name];
      final lower = name.toLowerCase();
      if (env.containsKey(lower)) return env[lower];
      return null;
    }

    return null;
  }

  double? _evalFunction(String name, List<double> args) {
    final lower = name.toLowerCase();
    return switch (lower) {
      'sqrt' when args.length == 1 => math.sqrt(args[0]),
      'cbrt' when args.length == 1 =>
        args[0] < 0
            ? -math.pow(-args[0], 1.0 / 3.0).toDouble()
            : math.pow(args[0], 1.0 / 3.0).toDouble(),
      'abs' when args.length == 1 => args[0].abs(),
      'sin' when args.length == 1 => math.sin(args[0]),
      'cos' when args.length == 1 => math.cos(args[0]),
      'tan' when args.length == 1 => math.tan(args[0]),
      'asin' || 'arcsin' when args.length == 1 => math.asin(args[0]),
      'acos' || 'arccos' when args.length == 1 => math.acos(args[0]),
      'atan' || 'arctan' when args.length == 1 => math.atan(args[0]),
      'sinh' when args.length == 1 =>
        (math.exp(args[0]) - math.exp(-args[0])) / 2.0,
      'cosh' when args.length == 1 =>
        (math.exp(args[0]) + math.exp(-args[0])) / 2.0,
      'tanh' when args.length == 1 => () {
        final ep = math.exp(args[0]);
        final em = math.exp(-args[0]);
        return (ep - em) / (ep + em);
      }(),
      'ln' when args.length == 1 => math.log(args[0]),
      'log' || 'log10' when args.length == 1 => math.log(args[0]) / math.ln10,
      'log2' when args.length == 1 => math.log(args[0]) / math.ln2,
      'exp' when args.length == 1 => math.exp(args[0]),
      'floor' when args.length == 1 => args[0].floorToDouble(),
      'ceil' when args.length == 1 => args[0].ceilToDouble(),
      'round' when args.length == 1 => args[0].roundToDouble(),
      'pow' when args.length == 2 => math.pow(args[0], args[1]).toDouble(),
      'root' when args.length == 2 =>
        math.pow(args[1], 1.0 / args[0]).toDouble(),
      'min' when args.isNotEmpty => args.reduce(math.min),
      'max' when args.isNotEmpty => args.reduce(math.max),
      'clamp' when args.length == 3 =>
        args[0].clamp(args[1], args[2]).toDouble(),
      _ => null,
    };
  }
}
