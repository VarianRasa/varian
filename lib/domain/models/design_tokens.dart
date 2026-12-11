enum DesignTokenType { color, number, string, boolean }

class DesignToken {
  final String id;
  final String name;
  final DesignTokenType type;
  final Object value;
  final Map<String, Object> modeValues;
  final String? description;
  final DateTime updatedAt;

  const DesignToken({
    required this.id,
    required this.name,
    required this.type,
    required this.value,
    this.modeValues = const {},
    this.description,
    required this.updatedAt,
  });

  Object resolve([String? mode]) =>
      mode == null ? value : (modeValues[mode] ?? value);

  DesignToken copyWith({
    String? id,
    String? name,
    DesignTokenType? type,
    Object? value,
    Map<String, Object>? modeValues,
    Object? description = _sentinel,
    DateTime? updatedAt,
  }) => DesignToken(
    id: id ?? this.id,
    name: name ?? this.name,
    type: type ?? this.type,
    value: value ?? this.value,
    modeValues: modeValues ?? this.modeValues,
    description: description == _sentinel
        ? this.description
        : description as String?,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'value': value,
    if (modeValues.isNotEmpty) 'modeValues': modeValues,
    if (description != null) 'description': description,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory DesignToken.fromJson(Map<String, dynamic> json) {
    final id = _required(json['id'], 'id');
    final name = _required(json['name'], 'name');
    final rawValue = json['value'];
    if (rawValue is! String && rawValue is! num && rawValue is! bool) {
      throw FormatException('Design token $id has an invalid value.');
    }
    final type = DesignTokenType.values.firstWhere(
      (entry) => entry.name == json['type'],
      orElse: () => DesignTokenType.string,
    );
    final rawModes = json['modeValues'];
    final modes = <String, Object>{};
    if (rawModes is Map) {
      for (final entry in rawModes.entries) {
        final key = entry.key;
        final value = entry.value;
        if (key is! String ||
            (value is! String && value is! num && value is! bool)) {
          continue;
        }
        modes[key] = value as Object;
      }
    }
    return DesignToken(
      id: id,
      name: name,
      type: type,
      value: rawValue as Object,
      modeValues: modes,
      description: json['description'] as String?,
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  static String _required(Object? value, String field) {
    final text = value is String ? value.trim() : '';
    if (text.isEmpty) throw FormatException('Design token $field is required.');
    return text;
  }

  static const Object _sentinel = Object();
}

class DesignTokenSet {
  final int version;
  final List<String> modes;
  final Map<String, DesignToken> entries;

  /// Project-level Stacki infrastructure (batch 9 completion):
  /// stylesheet variables, selector keep-list, breakpoint config.
  /// Additive slot: absent in legacy payloads → [StackiProjectConfig.empty].
  final StackiProjectConfig stackiProject;

  const DesignTokenSet({
    this.version = 1,
    this.modes = const ['base'],
    this.entries = const {},
    this.stackiProject = StackiProjectConfig.empty,
  });

  DesignToken? operator [](String id) => entries[id];

  DesignTokenSet upsert(DesignToken token) => DesignTokenSet(
    version: version,
    modes: modes,
    entries: {...entries, token.id: token},
    stackiProject: stackiProject,
  );

  DesignTokenSet remove(String id) {
    if (!entries.containsKey(id)) return this;
    final next = Map<String, DesignToken>.from(entries)..remove(id);
    return DesignTokenSet(
      version: version,
      modes: modes,
      entries: next,
      stackiProject: stackiProject,
    );
  }

  Object? resolve(String id, [String? mode]) => entries[id]?.resolve(mode);

  /// Returns a copy with project Stacki config replaced (other
  /// slots preserved; version bumped by callers that persist).
  DesignTokenSet withStackiProject(StackiProjectConfig next) => DesignTokenSet(
    version: version,
    modes: modes,
    entries: entries,
    stackiProject: next,
  );

  Map<String, dynamic> toJson() => {
    'version': version,
    'modes': modes,
    'items': entries.values.map((token) => token.toJson()).toList(),
    if (!stackiProject.isEmpty) 'stackiProject': stackiProject.toJson(),
  };

  factory DesignTokenSet.fromJson(Object? raw) {
    if (raw == null) return const DesignTokenSet();
    if (raw is! Map) {
      throw const FormatException('Design tokens must be an object.');
    }
    final rawModes = raw['modes'];
    final modes = rawModes is List
        ? rawModes.whereType<String>().where((mode) => mode.isNotEmpty).toList()
        : <String>['base'];
    if (modes.isEmpty) modes.add('base');
    final entries = <String, DesignToken>{};
    final rawItems = raw['items'];
    if (rawItems is List) {
      for (final item in rawItems) {
        if (item is! Map) continue;
        final token = DesignToken.fromJson(Map<String, dynamic>.from(item));
        entries[token.id] = token;
      }
    }
    return DesignTokenSet(
      version: (raw['version'] as num?)?.toInt() ?? 1,
      modes: List<String>.unmodifiable(modes),
      entries: entries,
      stackiProject: StackiProjectConfig.fromJson(raw['stackiProject']),
    );
  }
}

/// One project breakpoint override (batch 9 completion): a
/// user-renamed/re-thresholded breakpoint beside Stacki's built-in
/// table. [key] is the enum NAME (`'large'`, `'medium'`...) — the
/// serialization key `StackiStyleContext.key` never changes, so
/// stored `contextOverrides` stay valid across renames.
/// [label] is the display name; [minWidthPx]/[maxWidthPx] override
/// the built-in bounds when non-null (null = keep built-in).
final class StackiBreakpointConfigEntry {
  final String key;
  final String? label;
  final double? minWidthPx;
  final double? maxWidthPx;

  const StackiBreakpointConfigEntry({
    required this.key,
    this.label,
    this.minWidthPx,
    this.maxWidthPx,
  });

  Map<String, dynamic> toJson() => {
    'key': key,
    if (label != null) 'label': label,
    if (minWidthPx != null) 'minWidthPx': minWidthPx,
    if (maxWidthPx != null) 'maxWidthPx': maxWidthPx,
  };

  factory StackiBreakpointConfigEntry.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Breakpoint config entry must be an object.');
    }
    final key = raw['key'];
    if (key is! String || key.trim().isEmpty || key.length > 32) {
      throw const FormatException('Breakpoint config entry needs a key.');
    }
    double? bound(Object? v) =>
        v is num && v.isFinite && v >= 0 && v <= 100000 ? v.toDouble() : null;
    final label = raw['label'];
    return StackiBreakpointConfigEntry(
      key: key.trim(),
      label: label is String && label.trim().isNotEmpty && label.length <= 64
          ? label.trim()
          : null,
      minWidthPx: bound(raw['minWidthPx']),
      maxWidthPx: bound(raw['maxWidthPx']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StackiBreakpointConfigEntry &&
      other.key == key &&
      other.label == label &&
      other.minWidthPx == minWidthPx &&
      other.maxWidthPx == maxWidthPx;

  @override
  int get hashCode => Object.hash(key, label, minWidthPx, maxWidthPx);
}

/// Project-level Stacki infrastructure (batch 9 completion):
/// the pieces Stacki keeps per-project instead of per-node —
/// stylesheet-sourced CSS variables, the selector keep-list, and
/// breakpoint configuration. Persisted inside [DesignTokenSet]
/// (its `stackiProject` JSON slot) so the existing document/token
/// sync carries it with no migration.
final class StackiProjectConfig {
  /// CSS custom properties imported from stylesheets (`--brand`
  /// → `#3366FF`). Keys keep the `--` prefix (CSS spelling).
  final Map<String, String> stylesheetVariables;

  /// Selector strings the project always keeps visible in the
  /// panel's Base chips even under Hide-global-selectors (the
  /// project keep-list). Display labels are the selectors
  /// themselves.
  final List<String> selectorKeepList;

  /// Breakpoint label/threshold overrides by enum-name key.
  final List<StackiBreakpointConfigEntry> breakpointOverrides;

  const StackiProjectConfig({
    this.stylesheetVariables = const {},
    this.selectorKeepList = const [],
    this.breakpointOverrides = const [],
  });

  static const empty = StackiProjectConfig();

  bool get isEmpty =>
      stylesheetVariables.isEmpty &&
      selectorKeepList.isEmpty &&
      breakpointOverrides.isEmpty;

  StackiProjectConfig copyWith({
    Map<String, String>? stylesheetVariables,
    List<String>? selectorKeepList,
    List<StackiBreakpointConfigEntry>? breakpointOverrides,
  }) => StackiProjectConfig(
    stylesheetVariables: stylesheetVariables ?? this.stylesheetVariables,
    selectorKeepList: selectorKeepList ?? this.selectorKeepList,
    breakpointOverrides: breakpointOverrides ?? this.breakpointOverrides,
  );

  /// Display label for a breakpoint key under project config:
  /// the override label when set, else null (caller falls back
  /// to the built-in enum label).
  String? breakpointLabelOf(String key) {
    for (final e in breakpointOverrides) {
      if (e.key == key) return e.label;
    }
    return null;
  }

  /// Merges `:root { --x: v; ... }` declarations from stylesheet
  /// [css] into [stylesheetVariables] (batch 9 completion):
  /// existing keys are overwritten by later declarations (CSS
  /// cascade order). Only custom-property declarations inside
  /// `:root` blocks are read; comments are stripped first and
  /// values pass a breakout probe (no `;`, braces, `expression(`,
  /// `javascript:`, unquoted `url(`). Malformed input yields the
  /// unchanged config. Bounded: at most 512 variables, values
  /// ≤ 1024 chars.
  StackiProjectConfig importStylesheetVariables(String css) {
    final parsed = parseStylesheetRootVariables(css);
    if (parsed.isEmpty) return this;
    final merged = <String, String>{...stylesheetVariables};
    for (final entry in parsed.entries) {
      if (merged.length >= 512 && !merged.containsKey(entry.key)) break;
      merged[entry.key] = entry.value;
    }
    return copyWith(stylesheetVariables: merged);
  }

  /// Resolves a `var(--x)` / `var(--x, fallback)` reference (or a
  /// bare `--x` token id) against imported stylesheet variables:
  /// exact key first, then the fallback when present, else null.
  /// Pure lookup — callers decide what a miss means.
  String? resolveStylesheetVariable(String? raw) {
    if (raw == null) return null;
    final text = raw.trim();
    final match = RegExp(
      r'^var\(\s*(--[A-Za-z0-9_-]+)\s*(?:,\s*([^)]*))?\)$',
    ).firstMatch(text);
    if (match != null) {
      final hit = stylesheetVariables[match.group(1)!];
      if (hit != null) return hit;
      final fallback = match.group(2)?.trim();
      return (fallback == null || fallback.isEmpty) ? null : fallback;
    }
    if (RegExp(r'^--[A-Za-z0-9_-]+$').hasMatch(text)) {
      return stylesheetVariables[text];
    }
    return null;
  }

  /// Whether [selector] is on the project keep-list (exact string
  /// match, trimmed) — pinned-visible under Hide-global-selectors.
  bool keepsSelector(String? selector) {
    final s = selector?.trim();
    if (s == null || s.isEmpty) return false;
    return selectorKeepList.contains(s);
  }

  Map<String, dynamic> toJson() => {
    'variables': stylesheetVariables,
    'selectorKeepList': selectorKeepList,
    'breakpoints': breakpointOverrides.map((e) => e.toJson()).toList(),
  };

  /// Total parser (project infra is additive: malformed slots
  /// fall back to empty rather than failing the whole token set).
  factory StackiProjectConfig.fromJson(Object? raw) {
    if (raw is! Map) return empty;
    final vars = <String, String>{};
    final rawVars = raw['variables'];
    if (rawVars is Map) {
      for (final entry in rawVars.entries) {
        final key = entry.key.toString().trim();
        final value = entry.value?.toString().trim() ?? '';
        if (!RegExp(r'^--[A-Za-z0-9_-]+$').hasMatch(key)) continue;
        if (value.isEmpty || value.length > 1024) continue;
        if (_hasStylesheetBreakout(value)) continue;
        vars[key] = value;
        if (vars.length >= 512) break;
      }
    }
    final keep = <String>[];
    final rawKeep = raw['selectorKeepList'];
    if (rawKeep is List) {
      for (final v in rawKeep) {
        if (v is! String) continue;
        final t = v.trim();
        if (t.isEmpty || t.length > 256 || keep.contains(t)) continue;
        if (_hasStylesheetBreakout(t)) continue;
        keep.add(t);
        if (keep.length >= 256) break;
      }
    }
    final bps = <StackiBreakpointConfigEntry>[];
    final rawBps = raw['breakpoints'];
    if (rawBps is List) {
      for (final v in rawBps) {
        StackiBreakpointConfigEntry? entry;
        try {
          entry = StackiBreakpointConfigEntry.fromJson(v);
        } catch (_) {
          entry = null; // total: skip malformed rows
        }
        if (entry != null && !bps.any((e) => e.key == entry!.key)) {
          bps.add(entry);
        }
        if (bps.length >= 32) break;
      }
    }
    return StackiProjectConfig(
      stylesheetVariables: vars,
      selectorKeepList: keep,
      breakpointOverrides: bps,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StackiProjectConfig &&
      _stringMapEquals(other.stylesheetVariables, stylesheetVariables) &&
      _stringListEquals(other.selectorKeepList, selectorKeepList) &&
      _entryListEquals(other.breakpointOverrides, breakpointOverrides);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(
      stylesheetVariables.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAll(selectorKeepList),
    Object.hashAll(breakpointOverrides),
  );
}

bool _stringMapEquals(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (b[e.key] != e.value) return false;
  }
  return true;
}

bool _stringListEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _entryListEquals(
  List<StackiBreakpointConfigEntry> a,
  List<StackiBreakpointConfigEntry> b,
) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Breakout probe for stylesheet values (batch 9 completion):
/// declaration terminators, braces, script schemes, expression(),
/// and unquoted url( are refused (same family as the stored-CSS
/// probe in stacki_style.dart, re-implemented here to keep this
/// model dependency-free).
bool _hasStylesheetBreakout(String value) {
  final v = value.toLowerCase();
  if (v.contains('{') ||
      v.contains('}') ||
      v.contains('expression(') ||
      v.contains('javascript:') ||
      v.contains('vbscript:') ||
      v.contains('@import') ||
      v.contains('<')) {
    return true;
  }
  // Unquoted url( is refused; url("...")/url('...') is allowed.
  var idx = v.indexOf('url(');
  while (idx >= 0) {
    final rest = v.substring(idx + 4).trimLeft();
    if (!rest.startsWith('"') && !rest.startsWith("'")) return true;
    idx = v.indexOf('url(', idx + 4);
  }
  return false;
}

/// Parses `--custom-property: value` declarations from `:root`
/// blocks in [css] (batch 9 completion). Comments are stripped
/// first; multiple `:root` blocks merge in source order (later
/// wins). Values are refused by [_hasStylesheetBreakout] and
/// capped at 1024 chars; at most 512 variables are returned.
/// Pure and total: malformed CSS yields fewer/zero entries,
/// never a throw.
Map<String, String> parseStylesheetRootVariables(String css) {
  var text = css.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), ' ');
  final cut = text.indexOf('/*');
  if (cut >= 0) text = text.substring(0, cut);
  final out = <String, String>{};
  final blockRe = RegExp(r':root\s*\{([^}]*)\}');
  for (final block in blockRe.allMatches(text)) {
    final body = block.group(1)!;
    for (final decl in body.split(';')) {
      final colon = decl.indexOf(':');
      if (colon <= 0) continue;
      final name = decl.substring(0, colon).trim();
      if (!RegExp(r'^--[A-Za-z0-9_-]+$').hasMatch(name)) continue;
      final value = decl.substring(colon + 1).trim();
      if (value.isEmpty || value.length > 1024) continue;
      if (_hasStylesheetBreakout(value)) continue;
      out[name] = value;
      if (out.length >= 512) return out;
    }
  }
  return out;
}
