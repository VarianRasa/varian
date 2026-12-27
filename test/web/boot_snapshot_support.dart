import 'dart:io';

/// Shared boot-snapshot parsing support for the Fase 5 Jalur C contract
/// and security tests (security queue items 12+15+16).
///
/// Why real parsing instead of substring search: the old extraction used
/// `indexOf('id="varian-boot-snapshot"')` + `indexOf('</div>')`, which
/// (a) truncates at the first INNER `</div>`, (b) happily selects a decoy
/// or duplicate id, and (c) treats `aria-hidden` appearing in a comment
/// or child as if it were on the snapshot element itself. This helper
/// tokenizes the document, strips comments and raw-text elements
/// (script/style/textarea/title) before searching, requires EXACTLY ONE
/// element carrying the id, and extracts its subtree by depth-counting
/// that respects quoted attribute values and case-insensitive tags.

const bootSnapshotId = 'varian-boot-snapshot';

final _rawTextTags = {'script', 'style', 'textarea', 'title'};

final _voidTags = {
  'area',
  'base',
  'br',
  'col',
  'embed',
  'hr',
  'img',
  'input',
  'link',
  'meta',
  'param',
  'source',
  'track',
  'wbr',
};

class ParsedTag {
  final String name;
  final bool isClosing;
  final bool isSelfClosing;
  final Map<String, String> attributes;
  final int start;
  final int end;

  const ParsedTag({
    required this.name,
    required this.isClosing,
    required this.isSelfClosing,
    required this.attributes,
    required this.start,
    required this.end,
  });
}

class BootSnapshot {
  final ParsedTag root;
  final String markup;
  final List<ParsedTag> descendants;
  final String text;

  const BootSnapshot({
    required this.root,
    required this.markup,
    required this.descendants,
    required this.text,
  });
}

/// Replaces comment and raw-text contents with spaces (preserving
/// offsets) so decoy ids/substrings inside them cannot be selected and
/// cannot be mistaken for real markup. Tags themselves are kept so the
/// allowlist check still sees that a `<script>` exists at all.
String stripCommentsAndRawText(String html) {
  final out = StringBuffer();
  var i = 0;
  while (i < html.length) {
    if (html.startsWith('<!--', i)) {
      final close = html.indexOf('-->', i + 4);
      final end = close < 0 ? html.length : close + 3;
      out.write(' ' * (end - i));
      i = end;
      continue;
    }
    if (html[i] == '<') {
      final tag = _readTag(html, i);
      if (tag != null && !tag.isClosing && _rawTextTags.contains(tag.name)) {
        out.write(html.substring(i, tag.end));
        final closeStart = _findRawTextClose(html, tag.end, tag.name);
        final contentEnd = closeStart ?? html.length;
        out.write(' ' * (contentEnd - tag.end));
        i = contentEnd;
        continue;
      }
      if (tag != null) {
        out.write(html.substring(i, tag.end));
        i = tag.end;
        continue;
      }
    }
    out.write(html[i]);
    i++;
  }
  return out.toString();
}

int? _findRawTextClose(String html, int from, String tagName) {
  final lower = html.toLowerCase();
  final needle = '</$tagName';
  var i = from;
  while (true) {
    final idx = lower.indexOf(needle, i);
    if (idx < 0) return null;
    final after = idx + needle.length;
    if (after >= html.length || _rawCloseFollow.hasMatch(html[after])) {
      return idx;
    }
    i = idx + 1;
  }
}

final _nameChar = RegExp(r'[A-Za-z0-9:_-]');
final _letter = RegExp(r'[A-Za-z]');
final _space = RegExp(r'\s');
final _rawCloseFollow = RegExp(r'[\s>/]');
final _attrNameEnd = RegExp(r'[\s=/>"]');
final _unquotedValueEnd = RegExp(r'[\s>]');

bool _isNameChar(String ch) => _nameChar.hasMatch(ch);

/// Reads one tag starting at [start] (which must point at `<`), handling
/// quoted attribute values so a `>` inside quotes does not end the tag.
/// Returns null when `[start]` does not begin a well-formed tag.
ParsedTag? _readTag(String html, int start) {
  var i = start + 1;
  var isClosing = false;
  if (i < html.length && html[i] == '/') {
    isClosing = true;
    i++;
  }
  if (i >= html.length || !_letter.hasMatch(html[i])) return null;
  final nameStart = i;
  while (i < html.length && _isNameChar(html[i])) {
    i++;
  }
  final name = html.substring(nameStart, i).toLowerCase();
  final attributes = <String, String>{};
  var isSelfClosing = false;
  while (i < html.length) {
    while (i < html.length && _space.hasMatch(html[i])) {
      i++;
    }
    if (i >= html.length) return null;
    if (html[i] == '>') {
      return ParsedTag(
        name: name,
        isClosing: isClosing,
        isSelfClosing: isSelfClosing || html[i - 1] == '/',
        attributes: attributes,
        start: start,
        end: i + 1,
      );
    }
    if (html[i] == '/') {
      // Possible self-closing marker; confirmed when '>' follows.
      var j = i + 1;
      while (j < html.length && _space.hasMatch(html[j])) {
        j++;
      }
      if (j < html.length && html[j] == '>') {
        return ParsedTag(
          name: name,
          isClosing: isClosing,
          isSelfClosing: true,
          attributes: attributes,
          start: start,
          end: j + 1,
        );
      }
      i++;
      continue;
    }
    // Attribute name.
    final attrStart = i;
    while (i < html.length && !_attrNameEnd.hasMatch(html[i])) {
      i++;
    }
    if (i == attrStart) return null;
    final attrName = html.substring(attrStart, i).toLowerCase();
    while (i < html.length && _space.hasMatch(html[i])) {
      i++;
    }
    var value = '';
    if (i < html.length && html[i] == '=') {
      i++;
      while (i < html.length && _space.hasMatch(html[i])) {
        i++;
      }
      if (i < html.length && (html[i] == '"' || html[i] == "'")) {
        final quote = html[i];
        i++;
        final valueStart = i;
        while (i < html.length && html[i] != quote) {
          i++;
        }
        value = html.substring(valueStart, i);
        if (i < html.length) i++;
      } else {
        final valueStart = i;
        while (i < html.length && !_unquotedValueEnd.hasMatch(html[i])) {
          i++;
        }
        value = html.substring(valueStart, i);
      }
    }
    attributes[attrName] = value;
  }
  return null;
}

/// All tags in [html] (already stripped of comments/raw-text) in
/// document order.
List<ParsedTag> parseTags(String html) {
  final tags = <ParsedTag>[];
  var i = 0;
  while (i < html.length) {
    if (html[i] == '<') {
      final tag = _readTag(html, i);
      if (tag != null) {
        tags.add(tag);
        i = tag.end;
        continue;
      }
    }
    i++;
  }
  return tags;
}

/// Finds the single `#varian-boot-snapshot` element after stripping
/// comments/raw-text, and extracts its subtree by depth-counting to the
/// MATCHING close tag (case-insensitive, nested divs respected, void
/// elements do not change depth). Throws [StateError] unless exactly
/// one such element exists and its subtree is well-closed.
BootSnapshot extractBootSnapshot(String html) {
  final stripped = stripCommentsAndRawText(html);
  final tags = parseTags(stripped);
  final roots = [
    for (final tag in tags)
      if (!tag.isClosing && tag.attributes['id'] == bootSnapshotId) tag,
  ];
  if (roots.length != 1) {
    throw StateError(
      'expected exactly one #$bootSnapshotId element, found ${roots.length}',
    );
  }
  final root = roots.single;
  final rootIndex = tags.indexOf(root);
  final descendants = <ParsedTag>[];
  var depth = 1;
  var end = root.end;
  var text = '';
  var cursor = root.end;
  for (var k = rootIndex + 1; k < tags.length; k++) {
    final tag = tags[k];
    text += stripped.substring(cursor, tag.start);
    cursor = tag.end;
    if (tag.isClosing) {
      depth--;
      if (depth == 0) {
        end = tag.end;
        return BootSnapshot(
          root: root,
          markup: stripped.substring(root.start, end),
          descendants: descendants,
          text: _decodeEntities(text),
        );
      }
      continue;
    }
    descendants.add(tag);
    if (!tag.isSelfClosing && !_voidTags.contains(tag.name)) {
      depth++;
    }
    if (_rawTextTags.contains(tag.name)) {
      // Content was blanked by stripping; skip to its close so depth
      // accounting lands on the matching close tag.
      final closeStart = _findRawTextClose(stripped, tag.end, tag.name);
      if (closeStart != null) {
        final closeTag = _readTag(stripped, closeStart);
        if (closeTag != null) {
          k = tags.indexWhere((t) => t.start == closeStart);
          if (!tag.isSelfClosing) {
            depth--;
          }
          cursor = closeTag.end;
          continue;
        }
      }
    }
  }
  throw StateError('boot snapshot subtree is not closed');
}

/// The allowlist for anything inside the snapshot subtree (queue item
/// 16): only `div`/`p` elements, only `id`/`class`/`aria-hidden`
/// attributes, no style element/attribute, no URL-bearing attributes at
/// all. Returns the list of violations (empty = clean).
List<String> snapshotAllowlistViolations(BootSnapshot snapshot) {
  final violations = <String>[];
  bool check(ParsedTag tag) {
    if (tag.name != 'div' && tag.name != 'p') {
      violations.add('disallowed element <${tag.name}> in snapshot subtree');
      return false;
    }
    for (final attr in tag.attributes.keys) {
      if (attr != 'id' && attr != 'class' && attr != 'aria-hidden') {
        violations.add('disallowed attribute "$attr" on <${tag.name}>');
      }
    }
    return true;
  }

  check(snapshot.root);
  for (final tag in snapshot.descendants) {
    check(tag);
  }
  return violations;
}

/// Decodes the HTML entities that matter for secret scanning (queue
/// item 14): named basics plus decimal/hex numeric references, so
/// `api&#95;key` cannot dodge a denylist that only sees raw text.
String decodeHtmlEntities(String input) => _decodeEntities(input);

String _decodeEntities(String input) {
  return input.replaceAllMapped(
    RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|amp|lt|gt|quot|apos|nbsp);'),
    (match) {
      final entity = match.group(1)!;
      switch (entity) {
        case 'amp':
          return '&';
        case 'lt':
          return '<';
        case 'gt':
          return '>';
        case 'quot':
          return '"';
        case 'apos':
          return "'";
        case 'nbsp':
          return ' ';
      }
      int? code;
      if (entity.startsWith('#x')) {
        code = int.tryParse(entity.substring(2), radix: 16);
      } else if (entity.startsWith('#')) {
        code = int.tryParse(entity.substring(1));
      }
      if (code == null || code < 0 || code > 0x10ffff) return match.group(0)!;
      return String.fromCharCode(code);
    },
  );
}

/// Separator-tolerant secret-key patterns (queue item 14): key names
/// followed by any mix of separators — so `api_key`, `api-key`,
/// `api key`, `APIKEY`, `api:=key` all match after entity decoding.
final secretKeyPatterns = <RegExp>[
  RegExp(r'api[-_=\s:.]*key', caseSensitive: false),
  RegExp(r'access[-_=\s:.]*token', caseSensitive: false),
  RegExp(r'service[-_=\s:.]*role', caseSensitive: false),
  RegExp(r'private[-_=\s:.]*key', caseSensitive: false),
  RegExp(r'passw(?:or)?d', caseSensitive: false),
  RegExp(r'\bsecret\b', caseSensitive: false),
  RegExp(r'\bauthorization\b', caseSensitive: false),
  RegExp(r'\bbearer\b', caseSensitive: false),
  RegExp(r'\bcredential', caseSensitive: false),
  RegExp(r'\bsupabase\b', caseSensitive: false),
  RegExp(r'\btoken\s*[:=]', caseSensitive: false),
];

/// Credential-shaped values (queue item 14): JWTs (`eyJ…`), Supabase
/// keys (the long base64url `eyJ…` JWT form and legacy anon/service
/// keys), and high-entropy `key = value` assignments.
final credentialShapePatterns = <RegExp>[
  RegExp(r'eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}'),
  RegExp(r'sb_publishable_[A-Za-z0-9_-]{10,}'),
  RegExp(r'sb_secret_[A-Za-z0-9_-]{10,}'),
  RegExp(
    r'[\w-]*[-_=\s:.]*(?:key|token|secret|password)\s*[:=]\s*['
    r'"'
    r'][A-Za-z0-9_\-]{16,}['
    r'"'
    r']',
    caseSensitive: false,
  ),
];

/// True when [haystack] (already entity-decoded by callers where
/// relevant) contains any secret-key name or credential shape.
bool containsSecretPattern(String haystack) {
  for (final pattern in secretKeyPatterns) {
    if (pattern.hasMatch(haystack)) return true;
  }
  for (final pattern in credentialShapePatterns) {
    if (pattern.hasMatch(haystack)) return true;
  }
  return false;
}

/// URL-bearing / executable attribute names that must never appear in a
/// parsed snapshot subtree (defense in depth behind the allowlist).
const urlBearingAttributes = {
  'src',
  'href',
  'srcset',
  'action',
  'formaction',
  'poster',
  'ping',
  'data',
  'xlink:href',
  'style',
};

/// Whole-file remote-reference patterns (queue item 13): `src`/`href`
/// pointing at `http(s)://`, protocol-relative `//`, backslash variants,
/// scheme-without-slashes (`data:`, `javascript:`), and entity-encoded
/// scheme beginnings. Applied to entity-decoded text.
final remoteRefPatterns = <RegExp>[
  RegExp(
    r'''\b(?:src|href)\s*=\s*['"]?\s*(?:https?:)?//''',
    caseSensitive: false,
  ),
  RegExp(r'''\b(?:src|href)\s*=\s*['"]?\s*\\\\''', caseSensitive: false),
  RegExp(
    r'''\b(?:src|href|action|formaction|poster)\s*=\s*['"]?\s*(?:data|javascript|vbscript)\s*:''',
    caseSensitive: false,
  ),
];

/// Known same-origin assets `web/index.html` may reference (queue item
/// 13 allowlist): the app shell script, icons, and the manifest.
const knownSameOriginAssets = {
  'app_shell.js',
  'engines/brush_engines_runtime.js',
  'favicon.png',
  'favicon.svg',
  'icons/Icon-192.png',
  'icons/Icon-512.png',
  'icons/Icon-maskable-192.png',
  'icons/Icon-maskable-512.png',
  'manifest.json',
};

/// Throws unless every `src`/`href` in [html] (entity-decoded) is either
/// a known same-origin asset or the Flutter base-href placeholder.
/// Remote/executable references anywhere in the file fail (item 13).
void assertOnlyKnownSameOriginRefs(String html) {
  final decoded = decodeHtmlEntities(html);
  for (final tag in parseTags(stripCommentsAndRawText(decoded))) {
    for (final attr in const ['src', 'href']) {
      final value = tag.attributes[attr];
      if (value == null) continue;
      final normalized = value.trim().replaceAll(r'\', '/');
      if (normalized == r'$FLUTTER_BASE_HREF') continue;
      if (RegExp(
        r'^(?:[a-z][a-z0-9+.-]*:)?//',
        caseSensitive: false,
      ).hasMatch(normalized)) {
        throw StateError('remote $attr reference in index.html: $value');
      }
      if (RegExp(
        r'^[a-z][a-z0-9+.-]*:',
        caseSensitive: false,
      ).hasMatch(normalized)) {
        throw StateError('scheme $attr reference in index.html: $value');
      }
      if (!knownSameOriginAssets.contains(normalized)) {
        throw StateError('unknown $attr asset in index.html: $value');
      }
    }
  }
  for (final pattern in remoteRefPatterns) {
    if (pattern.hasMatch(decoded)) {
      throw StateError('remote executable/embedding reference in index.html');
    }
  }
}

/// Reads `web/index.html` from the repo root (tests run there).
String readIndexHtml() => File('web/index.html').readAsStringSync();
