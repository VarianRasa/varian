import 'stacki_style.dart'
    show
        stackiCssNormalizeProbe,
        stackiCssProbeHasBreakout,
        stackiSafeSelectorText;

enum DesignTokenType {
  color,
  number,
  string,
  boolean,
  size,
  percentage,
  fontFamily,
}

class DesignToken {
  static final RegExp _numericOnlyPattern = RegExp(
    r'^[+-]?(?:\d+(?:\.\d+)?|\.\d+)$',
  );

  final String id;
  final String name;
  final DesignTokenType type;
  final Object value;
  final Map<String, Object> modeValues;
  final String? description;
  final String? unit;
  final String collectionId;
  final DateTime updatedAt;

  const DesignToken({
    required this.id,
    required this.name,
    required this.type,
    required this.value,
    this.modeValues = const {},
    this.description,
    this.unit,
    this.collectionId = 'default',
    required this.updatedAt,
  });

  Object resolve([String? mode]) =>
      mode == null ? value : (modeValues[mode] ?? value);

  String cssValue([String? mode]) {
    final resolved = resolve(mode);
    if (type == DesignTokenType.size || type == DesignTokenType.percentage) {
      final trimmedUnit = unit?.trim();
      final effectiveUnit = (trimmedUnit != null && trimmedUnit.isNotEmpty)
          ? trimmedUnit
          : (type == DesignTokenType.percentage ? '%' : null);
      if (resolved is num) {
        return effectiveUnit != null ? '$resolved$effectiveUnit' : '$resolved';
      }
      final text = resolved.toString().trim();
      if (_numericOnlyPattern.hasMatch(text) && effectiveUnit != null) {
        return '$text$effectiveUnit';
      }
      return text;
    }
    return '$resolved';
  }

  DesignToken copyWith({
    String? id,
    String? name,
    DesignTokenType? type,
    Object? value,
    Map<String, Object>? modeValues,
    Object? description = _sentinel,
    Object? unit = _sentinel,
    String? collectionId,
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
    unit: unit == _sentinel ? this.unit : unit as String?,
    collectionId: collectionId ?? this.collectionId,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'value': value,
    if (modeValues.isNotEmpty) 'modeValues': modeValues,
    if (description != null) 'description': description,
    if (unit != null && unit!.isNotEmpty) 'unit': unit,
    if (collectionId.isNotEmpty && collectionId != 'default')
      'collectionId': collectionId,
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
    final rawUnit = json['unit'];
    final unit = rawUnit is String && rawUnit.trim().isNotEmpty
        ? rawUnit.trim()
        : null;
    final rawCollectionId = json['collectionId'];
    final collectionId =
        rawCollectionId is String && rawCollectionId.trim().isNotEmpty
        ? rawCollectionId.trim()
        : 'default';
    return DesignToken(
      id: id,
      name: name,
      type: type,
      value: rawValue as Object,
      modeValues: modes,
      description: json['description'] as String?,
      unit: unit,
      collectionId: collectionId,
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

final class DesignTokenCollection {
  static final RegExp _safeIdPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  final String id;
  final String name;
  final int order;
  final List<String> modes;
  final Map<String, String> breakpointModes;

  const DesignTokenCollection({
    required this.id,
    required this.name,
    this.order = 0,
    this.modes = const ['base'],
    this.breakpointModes = const {},
  });

  DesignTokenCollection copyWith({
    String? id,
    String? name,
    int? order,
    List<String>? modes,
    Map<String, String>? breakpointModes,
  }) => DesignTokenCollection(
    id: id ?? this.id,
    name: name ?? this.name,
    order: order ?? this.order,
    modes: modes ?? this.modes,
    breakpointModes: breakpointModes ?? this.breakpointModes,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'order': order,
    'modes': modes,
    if (breakpointModes.isNotEmpty) 'breakpointModes': breakpointModes,
  };

  factory DesignTokenCollection.fromJson(Map<String, dynamic> json) {
    final id = DesignToken._required(json['id'], 'collection id');
    final name = DesignToken._required(json['name'], 'collection name');
    final order = (json['order'] as num?)?.toInt() ?? 0;
    final rawModes = json['modes'];
    final modes = <String>[];
    if (rawModes is List) {
      for (final item in rawModes) {
        if (item is! String) continue;
        final trimmed = item.trim();
        if (trimmed.isEmpty || trimmed.length > 64 || modes.contains(trimmed)) {
          continue;
        }
        modes.add(trimmed);
      }
    }
    if (modes.isEmpty) modes.add('base');
    final rawBpModes = json['breakpointModes'];
    final bpModes = <String, String>{};
    if (rawBpModes is Map) {
      for (final entry in rawBpModes.entries) {
        final key = entry.key is String ? (entry.key as String).trim() : '';
        final val = entry.value is String ? (entry.value as String).trim() : '';
        if (!_safeIdPattern.hasMatch(key) || !_safeIdPattern.hasMatch(val)) {
          continue;
        }
        bpModes[key] = val;
        if (bpModes.length >= 32) break;
      }
    }
    return DesignTokenCollection(
      id: id,
      name: name,
      order: order,
      modes: List<String>.unmodifiable(modes),
      breakpointModes: Map<String, String>.unmodifiable(bpModes),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DesignTokenCollection &&
      other.id == id &&
      other.name == name &&
      other.order == order &&
      _stringListEquals(other.modes, modes) &&
      _stringMapEquals(other.breakpointModes, breakpointModes);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    order,
    Object.hashAll(modes),
    Object.hashAllUnordered(
      breakpointModes.entries.map((e) => Object.hash(e.key, e.value)),
    ),
  );
}

class DesignTokenSet {
  final int version;
  final List<String> modes;
  final Map<String, DesignToken> entries;
  final List<DesignTokenCollection> collections;
  final String activeMode;

  /// Project-level Stacki infrastructure (batch 9 completion):
  /// stylesheet variables, selector keep-list, breakpoint config.
  /// Additive slot: absent in legacy payloads → [StackiProjectConfig.empty].
  final StackiProjectConfig stackiProject;

  const DesignTokenSet({
    this.version = 1,
    this.modes = const ['base'],
    this.entries = const {},
    this.collections = const [],
    this.activeMode = 'base',
    this.stackiProject = StackiProjectConfig.empty,
  });

  DesignToken? operator [](String id) => entries[id];

  DesignTokenSet copyWith({
    int? version,
    List<String>? modes,
    Map<String, DesignToken>? entries,
    List<DesignTokenCollection>? collections,
    String? activeMode,
    StackiProjectConfig? stackiProject,
  }) => DesignTokenSet(
    version: version ?? this.version,
    modes: modes ?? this.modes,
    entries: entries ?? this.entries,
    collections: collections ?? this.collections,
    activeMode: activeMode ?? this.activeMode,
    stackiProject: stackiProject ?? this.stackiProject,
  );

  DesignTokenSet upsert(DesignToken token) =>
      copyWith(entries: {...entries, token.id: token});

  DesignTokenSet remove(String id) {
    if (!entries.containsKey(id)) return this;
    final next = Map<String, DesignToken>.from(entries)..remove(id);
    return copyWith(entries: next);
  }

  Object? resolve(String id, [String? mode]) => entries[id]?.resolve(mode);

  /// Returns a copy with project Stacki config replaced (other
  /// slots preserved; version bumped by callers that persist).
  DesignTokenSet withStackiProject(StackiProjectConfig next) =>
      copyWith(stackiProject: next);

  Map<String, dynamic> toJson() => {
    'version': version,
    'modes': modes,
    'items': entries.values.map((token) => token.toJson()).toList(),
    if (collections.isNotEmpty)
      'collections': collections.map((c) => c.toJson()).toList(),
    if (activeMode.isNotEmpty && activeMode != 'base') 'activeMode': activeMode,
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
    final collections = <DesignTokenCollection>[];
    final rawCollections = raw['collections'];
    if (rawCollections is List) {
      for (final item in rawCollections) {
        if (item is! Map) continue;
        try {
          final collection = DesignTokenCollection.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (!collections.any((c) => c.id == collection.id)) {
            collections.add(collection);
          }
        } catch (_) {
          // Total parser: skip malformed collection entries.
        }
      }
    }
    final rawActiveMode = raw['activeMode'];
    final activeMode =
        rawActiveMode is String && rawActiveMode.trim().isNotEmpty
        ? rawActiveMode.trim()
        : 'base';
    return DesignTokenSet(
      version: (raw['version'] as num?)?.toInt() ?? 1,
      modes: List<String>.unmodifiable(modes),
      entries: entries,
      collections: List<DesignTokenCollection>.unmodifiable(collections),
      activeMode: activeMode,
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

/// Project-level custom font entry (`@font-face`) stored inside [StackiProjectConfig].
final class StackiCustomFont {
  static final RegExp _disallowedFamilyChars = RegExp(r'''[;{}<>"'\\]''');
  static final RegExp _weightRangePattern = RegExp(r'^(\d{3})(?:\s+(\d{3}))?$');
  static const Set<String> _allowedStyles = {'normal', 'italic', 'oblique'};
  static const Set<String> _allowedFormats = {
    'woff2',
    'woff',
    'truetype',
    'opentype',
  };

  final String family;
  final String sourceUrl;
  final String weight;
  final String style;
  final String format;

  const StackiCustomFont({
    required this.family,
    required this.sourceUrl,
    this.weight = '400',
    this.style = 'normal',
    this.format = 'woff2',
  });

  /// Validates and trims a CSS font-family name (1..80 chars, no CSS breakout chars).
  static String? sanitizeFamily(String raw) {
    final t = raw.trim();
    if (t.isEmpty || t.length > 80) return null;
    if (t.codeUnits.any((c) => c < 0x20 || c == 0x7F)) return null;
    if (_disallowedFamilyChars.hasMatch(t)) return null;
    return t;
  }

  /// Validates a custom font source URL (`https://...` with non-empty host and no
  /// userInfo, or a single-slash `/...` path). Rejects whitespace, control chars,
  /// quotes, angle brackets, backslashes, `//` protocol-relative URLs, and
  /// `javascript:` / `vbscript:` / `data:` schemes.
  static String? sanitizeSourceUrl(String raw) {
    final t = raw.trim();
    if (t.isEmpty || t.length > 2048) return null;
    if (t.codeUnits.any((c) => c < 0x20 || c == 0x7F)) return null;
    if (RegExp(r'\s').hasMatch(t)) return null;
    if (t.contains('"') ||
        t.contains("'") ||
        t.contains('<') ||
        t.contains('>') ||
        t.contains(r'\')) {
      return null;
    }
    if (t.startsWith('//')) return null;
    final lower = t.toLowerCase();
    if (lower.startsWith('javascript:') ||
        lower.startsWith('vbscript:') ||
        lower.startsWith('data:')) {
      return null;
    }
    if (t.startsWith('/')) {
      return Uri.tryParse(t) != null ? t : null;
    }
    if (lower.startsWith('https://')) {
      final uri = Uri.tryParse(t);
      if (uri == null || uri.scheme.toLowerCase() != 'https') return null;
      if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
      return t;
    }
    return null;
  }

  /// Validates a CSS font-weight descriptor (`100`–`900`, `normal`, `bold`, or `100 900`).
  static String? sanitizeWeight(String raw) {
    final t = raw.trim().toLowerCase();
    if (t == 'normal' || t == 'bold') return t;
    final m = _weightRangePattern.firstMatch(t);
    if (m == null) return null;
    final w1 = int.parse(m.group(1)!);
    if (w1 < 100 || w1 > 900) return null;
    final second = m.group(2);
    if (second == null) return '$w1';
    final w2 = int.parse(second);
    if (w2 < w1 || w2 > 900) return null;
    return '$w1 $w2';
  }

  /// Validates a CSS font-style descriptor (`normal`, `italic`, or `oblique`).
  static String? sanitizeStyle(String raw) {
    final t = raw.trim().toLowerCase();
    return _allowedStyles.contains(t) ? t : null;
  }

  /// Validates a CSS `@font-face` format hint (`woff2`, `woff`, `truetype`, `opentype`).
  static String? sanitizeFormat(String raw) {
    final t = raw.trim().toLowerCase();
    return _allowedFormats.contains(t) ? t : null;
  }

  StackiCustomFont copyWith({
    String? family,
    String? sourceUrl,
    String? weight,
    String? style,
    String? format,
  }) => StackiCustomFont(
    family: family ?? this.family,
    sourceUrl: sourceUrl ?? this.sourceUrl,
    weight: weight ?? this.weight,
    style: style ?? this.style,
    format: format ?? this.format,
  );

  Map<String, dynamic> toJson() => {
    'family': family,
    'sourceUrl': sourceUrl,
    'weight': weight,
    'style': style,
    'format': format,
  };

  factory StackiCustomFont.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Custom font entry must be an object.');
    }
    final rawFamily = raw['family'];
    final family = rawFamily is String ? sanitizeFamily(rawFamily) : null;
    if (family == null) {
      throw const FormatException('Custom font family is invalid.');
    }
    final rawUrl = raw['sourceUrl'];
    final sourceUrl = rawUrl is String ? sanitizeSourceUrl(rawUrl) : null;
    if (sourceUrl == null) {
      throw const FormatException('Custom font sourceUrl is invalid.');
    }
    final rawWeight = raw['weight'];
    final String? weight;
    if (rawWeight == null) {
      weight = '400';
    } else if (rawWeight is String) {
      weight = sanitizeWeight(rawWeight);
    } else {
      weight = null;
    }
    if (weight == null) {
      throw const FormatException('Custom font weight is invalid.');
    }
    final rawStyle = raw['style'];
    final String? style;
    if (rawStyle == null) {
      style = 'normal';
    } else if (rawStyle is String) {
      style = sanitizeStyle(rawStyle);
    } else {
      style = null;
    }
    if (style == null) {
      throw const FormatException('Custom font style is invalid.');
    }
    final rawFormat = raw['format'];
    final String? format;
    if (rawFormat == null) {
      format = 'woff2';
    } else if (rawFormat is String) {
      format = sanitizeFormat(rawFormat);
    } else {
      format = null;
    }
    if (format == null) {
      throw const FormatException('Custom font format is invalid.');
    }
    return StackiCustomFont(
      family: family,
      sourceUrl: sourceUrl,
      weight: weight,
      style: style,
      format: format,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StackiCustomFont &&
      other.family == family &&
      other.sourceUrl == sourceUrl &&
      other.weight == weight &&
      other.style == style &&
      other.format == format;

  @override
  int get hashCode => Object.hash(family, sourceUrl, weight, style, format);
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

  /// Project-registered custom `@font-face` entries.
  final List<StackiCustomFont> customFonts;

  const StackiProjectConfig({
    this.stylesheetVariables = const {},
    this.selectorKeepList = const [],
    this.breakpointOverrides = const [],
    this.customFonts = const [],
  });

  static const empty = StackiProjectConfig();

  bool get isEmpty =>
      stylesheetVariables.isEmpty &&
      selectorKeepList.isEmpty &&
      breakpointOverrides.isEmpty &&
      customFonts.isEmpty;

  StackiProjectConfig copyWith({
    Map<String, String>? stylesheetVariables,
    List<String>? selectorKeepList,
    List<StackiBreakpointConfigEntry>? breakpointOverrides,
    List<StackiCustomFont>? customFonts,
  }) => StackiProjectConfig(
    stylesheetVariables: stylesheetVariables ?? this.stylesheetVariables,
    selectorKeepList: selectorKeepList ?? this.selectorKeepList,
    breakpointOverrides: breakpointOverrides ?? this.breakpointOverrides,
    customFonts: customFonts ?? this.customFonts,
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
    if (customFonts.isNotEmpty)
      'customFonts': customFonts.map((f) => f.toJson()).toList(),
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
        // Restore parity with the write path (keepSelector): the
        // same allowlist admits both sets of values — the breakout
        // probe alone accepted punctuation the write path refuses.
        if (stackiSafeSelectorText(t) == null) continue;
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
    final fonts = <StackiCustomFont>[];
    final rawFonts = raw['customFonts'];
    if (rawFonts is List) {
      for (final v in rawFonts) {
        StackiCustomFont? font;
        try {
          font = StackiCustomFont.fromJson(v);
        } catch (_) {
          font = null; // total: skip malformed rows
        }
        if (font != null &&
            !fonts.any(
              (f) =>
                  f.family.toLowerCase() == font!.family.toLowerCase() &&
                  f.weight == font.weight &&
                  f.style == font.style,
            )) {
          fonts.add(font);
        }
        if (fonts.length >= 64) break;
      }
    }
    return StackiProjectConfig(
      stylesheetVariables: vars,
      selectorKeepList: keep,
      breakpointOverrides: bps,
      customFonts: List<StackiCustomFont>.unmodifiable(fonts),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StackiProjectConfig &&
      _stringMapEquals(other.stylesheetVariables, stylesheetVariables) &&
      _stringListEquals(other.selectorKeepList, selectorKeepList) &&
      _entryListEquals(other.breakpointOverrides, breakpointOverrides) &&
      _customFontListEquals(other.customFonts, customFonts);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(
      stylesheetVariables.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAll(selectorKeepList),
    Object.hashAll(breakpointOverrides),
    Object.hashAll(customFonts),
  );
}

bool _customFontListEquals(List<StackiCustomFont> a, List<StackiCustomFont> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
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

/// Breakout probe for stylesheet values (security review, batch 9
/// round 7): delegates to the shared normalized probe in
/// `stacki_style.dart` so the differential rules (comment/escape
/// folding, terminators, script schemes, quoted-url policy) can
/// never drift between the two models. A ';' anywhere in a single
/// variable value is a breakout (values are single declarations).
bool _hasStylesheetBreakout(String value) {
  if (value.contains(';')) return true;
  return stackiCssProbeHasBreakout(stackiCssNormalizeProbe(value));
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
