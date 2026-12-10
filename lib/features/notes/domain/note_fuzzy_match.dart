/// Subsequence fuzzy scoring shared by the Quick Switcher and the
/// Command Palette, mirroring Obsidian's fuzzy matcher behaviour:
/// a query matches when its characters appear in order in the target.
///
/// Returns `null` when the query does not match. Higher is better.
/// Word-boundary and consecutive-character matches score higher, and
/// shorter targets are preferred for the same query.
int? fuzzyMatchScore(String query, String target) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return 0;
  final t = target.toLowerCase();
  if (t.isEmpty) return null;

  var score = 0;
  var qi = 0;
  var prevMatched = -2;
  for (var ti = 0; ti < t.length && qi < q.length; ti++) {
    if (t[ti] != q[qi]) continue;
    var bonus = 1;
    if (ti == 0 || !_isAlphanumeric(t[ti - 1])) {
      bonus += 2; // word boundary (space, dash, slash, ...)
    }
    if (prevMatched == ti - 1) bonus += 1; // consecutive run
    score += bonus;
    prevMatched = ti;
    qi++;
  }
  if (qi < q.length) return null;
  // Prefer tighter matches in shorter targets.
  score -= (t.length - q.length) ~/ 8;
  return score;
}

bool _isAlphanumeric(String ch) {
  final code = ch.codeUnitAt(0);
  return (code >= 48 && code <= 57) ||
      (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122);
}

/// Splits [query] into whitespace-separated terms that must each match.
List<String> fuzzyTerms(String query) => query
    .trim()
    .toLowerCase()
    .split(RegExp(r'\s+'))
    .where((t) => t.isNotEmpty)
    .toList();

/// Scores [target] against every term of [query]; `null` if any term fails.
int? fuzzyTermsScore(String query, String target) {
  final terms = fuzzyTerms(query);
  if (terms.isEmpty) return 0;
  var total = 0;
  for (final term in terms) {
    final part = fuzzyMatchScore(term, target);
    if (part == null) return null;
    total += part;
  }
  return total;
}
