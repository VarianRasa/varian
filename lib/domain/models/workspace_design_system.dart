import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:uuid/uuid.dart';

import '../../features/canvas/state/workspace_studio_provider.dart'
    show WorkspaceDeckTheme;
import '../../features/components/domain/component_library.dart';
import 'component_payload.dart';
import 'design_tokens.dart';
import 'durable_asset_reference.dart';
import 'node.dart';
import 'node_payload.dart';

export 'component_payload.dart' show ComponentLibrarySourceRef;

/// A durable, bucket-relative reference to a private Storage asset (for
/// example a Brand Kit logo under `design-systems/<design_system_id>/...`).
///
/// Transient delivery URLs, signed query strings, `data:`/`blob:` URIs, and
/// path traversal segments are rejected at parse/construction boundaries.
class DurableAssetReference {
  static final RegExp _bucketPattern = RegExp(r'^[A-Za-z0-9._-]{1,64}$');

  final String bucket;
  final String path;
  final String? mimeType;

  const DurableAssetReference({
    this.bucket = 'assets',
    required this.path,
    this.mimeType,
  });

  static DurableAssetReference? tryParse({
    String bucket = 'assets',
    required String? path,
    String? mimeType,
  }) {
    final normalizedBucket = bucket.trim();
    if (normalizedBucket != bucket ||
        !_bucketPattern.hasMatch(normalizedBucket)) {
      return null;
    }
    final safePath = durableAssetReference(path);
    if (safePath == null || safePath.length > 512) return null;
    final normalizedMime = mimeType?.trim();
    return DurableAssetReference(
      bucket: normalizedBucket,
      path: safePath,
      mimeType: (normalizedMime == null || normalizedMime.isEmpty)
          ? null
          : normalizedMime,
    );
  }

  factory DurableAssetReference.fromJson(Map<String, dynamic> json) {
    final parsed = tryParse(
      bucket: json['bucket'] as String? ?? 'assets',
      path: json['path'] as String?,
      mimeType: json['mimeType'] as String?,
    );
    if (parsed == null) {
      throw const FormatException('DurableAssetReference is invalid.');
    }
    return parsed;
  }

  static DurableAssetReference? tryFromJson(Object? raw) {
    if (raw is String) {
      return tryParse(path: raw);
    }
    if (raw is! Map) return null;
    try {
      return DurableAssetReference.fromJson(Map<String, dynamic>.from(raw));
    } on FormatException {
      return null;
    }
  }

  Map<String, dynamic> toJson() => {
    'bucket': bucket,
    'path': path,
    if (mimeType != null) 'mimeType': mimeType,
  };

  @override
  bool operator ==(Object other) =>
      other is DurableAssetReference &&
      other.bucket == bucket &&
      other.path == path &&
      other.mimeType == mimeType;

  @override
  int get hashCode => Object.hash(bucket, path, mimeType);
}

/// Shared workspace Brand Kit unifying Decks themes, Canvas tokens, Atelier
/// variables, and Dev Studio exports.
class WorkspaceBrandKit {
  static const String brandCollectionId = 'brand';
  static const String brandCollectionName = 'Brand';

  final String id;
  final String name;
  final Map<String, int> paletteArgb;
  final String displayFont;
  final String bodyFont;
  final String monoFont;
  final Map<String, DurableAssetReference> logoAssetRefs;
  final bool isBuiltInStarter;
  final DateTime updatedAt;

  const WorkspaceBrandKit({
    required this.id,
    required this.name,
    required this.paletteArgb,
    this.displayFont = 'Inter',
    this.bodyFont = 'Inter',
    this.monoFont = 'JetBrains Mono',
    this.logoAssetRefs = const {},
    this.isBuiltInStarter = false,
    required this.updatedAt,
  });

  static String starterIdForDeckTheme(WorkspaceDeckTheme theme) =>
      'starter.${theme.name}';

  static WorkspaceBrandKit fromDeckTheme(WorkspaceDeckTheme theme) =>
      WorkspaceBrandKit(
        id: starterIdForDeckTheme(theme),
        name: theme.label,
        paletteArgb: Map<String, int>.unmodifiable({
          'background': theme.backgroundArgb,
          'surface': theme.surfaceArgb,
          'accent': theme.accentArgb,
          'ink': theme.inkArgb,
          'mutedInk': theme.mutedInkArgb,
        }),
        displayFont: 'Inter',
        bodyFont: 'Inter',
        monoFont: 'JetBrains Mono',
        isBuiltInStarter: true,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );

  /// Read-only starter Brand Kits matching every [WorkspaceDeckTheme.values]
  /// entry 1:1 so existing Decks themes remain 100% compatible.
  static List<WorkspaceBrandKit> builtInStarterKits() =>
      List.unmodifiable(WorkspaceDeckTheme.values.map(fromDeckTheme));

  /// Resolves a built-in starter kit by either raw [WorkspaceDeckTheme.name]
  /// (e.g. `'midnight'`) or full starter id (`'starter.midnight'`).
  static WorkspaceBrandKit? starterById(String? id) {
    final normalized = id?.trim();
    if (normalized == null || normalized.isEmpty) return null;
    for (final theme in WorkspaceDeckTheme.values) {
      if (theme.name == normalized ||
          starterIdForDeckTheme(theme) == normalized) {
        return fromDeckTheme(theme);
      }
    }
    return null;
  }

  /// Projects this Brand Kit's palette and typography into standard
  /// [DesignToken] entries under the `brand` collection.
  List<DesignToken> toDesignTokens() {
    final tokens = <DesignToken>[];
    final sortedKeys = paletteArgb.keys.toList()..sort();
    for (final key in sortedKeys) {
      final argb = paletteArgb[key]!;
      tokens.add(
        DesignToken(
          id: 'brand.color.$key',
          name: 'brand.color.$key',
          type: DesignTokenType.color,
          value: _argbToCssHex(argb),
          description: '$name brand color ($key)',
          collectionId: brandCollectionId,
          updatedAt: updatedAt,
        ),
      );
    }
    if (displayFont.trim().isNotEmpty) {
      tokens.add(
        DesignToken(
          id: 'brand.font.display',
          name: 'brand.font.display',
          type: DesignTokenType.fontFamily,
          value: displayFont.trim(),
          description: '$name display font family',
          collectionId: brandCollectionId,
          updatedAt: updatedAt,
        ),
      );
    }
    if (bodyFont.trim().isNotEmpty) {
      tokens.add(
        DesignToken(
          id: 'brand.font.body',
          name: 'brand.font.body',
          type: DesignTokenType.fontFamily,
          value: bodyFont.trim(),
          description: '$name body font family',
          collectionId: brandCollectionId,
          updatedAt: updatedAt,
        ),
      );
    }
    if (monoFont.trim().isNotEmpty) {
      tokens.add(
        DesignToken(
          id: 'brand.font.mono',
          name: 'brand.font.mono',
          type: DesignTokenType.fontFamily,
          value: monoFont.trim(),
          description: '$name monospace font family',
          collectionId: brandCollectionId,
          updatedAt: updatedAt,
        ),
      );
    }
    return List<DesignToken>.unmodifiable(tokens);
  }

  static String _argbToCssHex(int argb) {
    final a = (argb >> 24) & 0xFF;
    final r = (argb >> 16) & 0xFF;
    final g = (argb >> 8) & 0xFF;
    final b = argb & 0xFF;
    String byteHex(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();
    if (a == 0xFF) {
      return '#${byteHex(r)}${byteHex(g)}${byteHex(b)}';
    }
    return '#${byteHex(r)}${byteHex(g)}${byteHex(b)}${byteHex(a)}';
  }

  WorkspaceBrandKit copyWith({
    String? id,
    String? name,
    Map<String, int>? paletteArgb,
    String? displayFont,
    String? bodyFont,
    String? monoFont,
    Map<String, DurableAssetReference>? logoAssetRefs,
    bool? isBuiltInStarter,
    DateTime? updatedAt,
  }) => WorkspaceBrandKit(
    id: id ?? this.id,
    name: name ?? this.name,
    paletteArgb: paletteArgb ?? this.paletteArgb,
    displayFont: displayFont ?? this.displayFont,
    bodyFont: bodyFont ?? this.bodyFont,
    monoFont: monoFont ?? this.monoFont,
    logoAssetRefs: logoAssetRefs ?? this.logoAssetRefs,
    isBuiltInStarter: isBuiltInStarter ?? this.isBuiltInStarter,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'paletteArgb': paletteArgb,
    'displayFont': displayFont,
    'bodyFont': bodyFont,
    'monoFont': monoFont,
    if (logoAssetRefs.isNotEmpty)
      'logoAssetRefs': {
        for (final entry in logoAssetRefs.entries)
          entry.key: entry.value.toJson(),
      },
    if (isBuiltInStarter) 'isBuiltInStarter': true,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory WorkspaceBrandKit.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String? ?? '').trim();
    final name = (json['name'] as String? ?? '').trim();
    if (id.isEmpty || name.isEmpty) {
      throw const FormatException('WorkspaceBrandKit requires id and name.');
    }
    final rawPalette = json['paletteArgb'];
    final palette = <String, int>{};
    if (rawPalette is Map) {
      for (final entry in rawPalette.entries) {
        final key = entry.key.toString().trim();
        final value = entry.value;
        if (key.isEmpty || value is! num) continue;
        palette[key] = value.toInt();
      }
    }
    final rawLogos = json['logoAssetRefs'];
    final logos = <String, DurableAssetReference>{};
    if (rawLogos is Map) {
      for (final entry in rawLogos.entries) {
        final key = entry.key.toString().trim();
        if (key.isEmpty) continue;
        final ref = DurableAssetReference.tryFromJson(entry.value);
        if (ref != null) {
          logos[key] = ref;
        }
      }
    }
    return WorkspaceBrandKit(
      id: id,
      name: name,
      paletteArgb: Map<String, int>.unmodifiable(palette),
      displayFont: (json['displayFont'] as String?)?.trim().isNotEmpty == true
          ? (json['displayFont'] as String).trim()
          : 'Inter',
      bodyFont: (json['bodyFont'] as String?)?.trim().isNotEmpty == true
          ? (json['bodyFont'] as String).trim()
          : 'Inter',
      monoFont: (json['monoFont'] as String?)?.trim().isNotEmpty == true
          ? (json['monoFont'] as String).trim()
          : 'JetBrains Mono',
      logoAssetRefs: Map<String, DurableAssetReference>.unmodifiable(logos),
      isBuiltInStarter: json['isBuiltInStarter'] as bool? ?? false,
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WorkspaceBrandKit &&
      other.id == id &&
      other.name == name &&
      _intMapEquals(other.paletteArgb, paletteArgb) &&
      other.displayFont == displayFont &&
      other.bodyFont == bodyFont &&
      other.monoFont == monoFont &&
      _assetRefMapEquals(other.logoAssetRefs, logoAssetRefs) &&
      other.isBuiltInStarter == isBuiltInStarter &&
      other.updatedAt.toUtc() == updatedAt.toUtc();

  @override
  int get hashCode => Object.hash(
    id,
    name,
    Object.hashAllUnordered(
      paletteArgb.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    displayFont,
    bodyFont,
    monoFont,
    Object.hashAllUnordered(
      logoAssetRefs.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    isBuiltInStarter,
    updatedAt.toUtc(),
  );
}

/// Persisted workspace-level Design System holding shared Design Tokens,
/// Brand Kits, and cross-project publishable Components with serialized master
/// node subtrees.
class WorkspaceDesignSystem {
  /// Matches the server-side `pg_column_size(payload_json) <= 2097152` cap.
  static const int maxPayloadBytes = 2 * 1024 * 1024;
  static const int maxNameLength = 120;

  final String id;
  final String ownerId;
  final String? sourceProjectId;
  final String name;
  final int version;
  final DesignTokenSet tokens;
  final List<WorkspaceBrandKit> brandKits;
  final String? activeBrandKitId;
  final ComponentLibrary components;
  final Map<String, List<CanvasNode>> componentMasterSubtrees;
  final DateTime updatedAt;

  const WorkspaceDesignSystem({
    required this.id,
    required this.ownerId,
    this.sourceProjectId,
    required this.name,
    this.version = 1,
    this.tokens = const DesignTokenSet(),
    this.brandKits = const [],
    this.activeBrandKitId,
    this.components = const ComponentLibrary(),
    this.componentMasterSubtrees = const {},
    required this.updatedAt,
  });

  WorkspaceBrandKit? get activeBrandKit {
    if (brandKits.isEmpty) return null;
    final targetId = activeBrandKitId?.trim();
    if (targetId != null && targetId.isNotEmpty) {
      for (final kit in brandKits) {
        if (kit.id == targetId) return kit;
      }
    }
    return brandKits.first;
  }

  /// Returns a [DesignTokenSet] combining the active [WorkspaceBrandKit]'s
  /// generated brand tokens (if any) with explicit [tokens]. Explicit entries
  /// in [tokens] override generated brand tokens of the same ID.
  DesignTokenSet effectiveTokens() {
    final kit = activeBrandKit;
    if (kit == null) return tokens;
    final brandTokens = kit.toDesignTokens();
    if (brandTokens.isEmpty) return tokens;

    final mergedEntries = <String, DesignToken>{
      for (final token in brandTokens) token.id: token,
      ...tokens.entries,
    };
    final hasBrandCollection = tokens.collections.any(
      (collection) => collection.id == WorkspaceBrandKit.brandCollectionId,
    );
    final mergedCollections = hasBrandCollection
        ? tokens.collections
        : [
            ...tokens.collections,
            const DesignTokenCollection(
              id: WorkspaceBrandKit.brandCollectionId,
              name: WorkspaceBrandKit.brandCollectionName,
            ),
          ];
    return tokens.copyWith(
      entries: mergedEntries,
      collections: mergedCollections,
    );
  }

  /// Encodes the JSONB payload persisted in `workspace_design_systems.payload_json`.
  Map<String, dynamic> toPayloadJson() => {
    'tokens': tokens.toJson(),
    'brandKits': brandKits.map((kit) => kit.toJson()).toList(growable: false),
    if (activeBrandKitId != null && activeBrandKitId!.isNotEmpty)
      'activeBrandKitId': activeBrandKitId,
    'components': components.toJson(),
    if (componentMasterSubtrees.isNotEmpty)
      'componentMasterSubtrees': {
        for (final entry in componentMasterSubtrees.entries)
          entry.key: entry.value
              .map((node) => node.toPersistenceJson())
              .toList(growable: false),
      },
  };

  int encodedPayloadByteLength() =>
      utf8.encode(jsonEncode(toPayloadJson())).length;

  Map<String, dynamic> toJson() => {
    'id': id,
    'ownerId': ownerId,
    if (sourceProjectId != null) 'sourceProjectId': sourceProjectId,
    'name': name,
    'version': version,
    ...toPayloadJson(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory WorkspaceDesignSystem.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['payload_json'];
    final payload = rawPayload is Map
        ? Map<String, dynamic>.from(rawPayload)
        : json;

    final id = (json['id'] as String? ?? '').trim();
    final name = (json['name'] as String? ?? '').trim();
    if (id.isEmpty || name.isEmpty) {
      throw const FormatException(
        'WorkspaceDesignSystem requires id and name.',
      );
    }
    final ownerId = ((json['ownerId'] ?? json['owner_id']) as String? ?? '')
        .trim();
    final sourceProjectIdRaw =
        (json['sourceProjectId'] ?? json['source_project_id']) as String?;
    final sourceProjectId = sourceProjectIdRaw?.trim().isNotEmpty == true
        ? sourceProjectIdRaw!.trim()
        : null;
    final rawVersion = (json['version'] as num?)?.toInt() ?? 1;
    final version = rawVersion < 1 ? 1 : rawVersion;

    final tokens = DesignTokenSet.fromJson(payload['tokens']);
    final brandKits = <WorkspaceBrandKit>[];
    final rawBrandKits = payload['brandKits'];
    if (rawBrandKits is List) {
      for (final item in rawBrandKits) {
        if (item is! Map) continue;
        try {
          brandKits.add(
            WorkspaceBrandKit.fromJson(Map<String, dynamic>.from(item)),
          );
        } on FormatException {
          // Skip malformed brand kit entries cleanly.
        }
      }
    }
    final activeBrandKitIdRaw = payload['activeBrandKitId'] as String?;
    final activeBrandKitId = activeBrandKitIdRaw?.trim().isNotEmpty == true
        ? activeBrandKitIdRaw!.trim()
        : null;
    final components = ComponentLibrary.fromJson(payload['components']);

    final subtrees = <String, List<CanvasNode>>{};
    final rawSubtrees = payload['componentMasterSubtrees'];
    if (rawSubtrees is Map) {
      for (final entry in rawSubtrees.entries) {
        final key = entry.key.toString().trim();
        final value = entry.value;
        if (key.isEmpty || value is! List) continue;
        final nodes = <CanvasNode>[];
        for (final item in value) {
          if (item is! Map) continue;
          nodes.add(CanvasNode.fromJson(Map<String, dynamic>.from(item)));
        }
        subtrees[key] = List<CanvasNode>.unmodifiable(nodes);
      }
    }

    final updatedAtRaw = (json['updatedAt'] ?? json['updated_at']) as String?;
    final updatedAt =
        DateTime.tryParse(updatedAtRaw ?? '')?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

    return WorkspaceDesignSystem(
      id: id,
      ownerId: ownerId,
      sourceProjectId: sourceProjectId,
      name: name,
      version: version,
      tokens: tokens,
      brandKits: List<WorkspaceBrandKit>.unmodifiable(brandKits),
      activeBrandKitId: activeBrandKitId,
      components: components,
      componentMasterSubtrees: Map<String, List<CanvasNode>>.unmodifiable(
        subtrees,
      ),
      updatedAt: updatedAt,
    );
  }

  factory WorkspaceDesignSystem.fromSupabaseRow(Map<String, dynamic> row) =>
      WorkspaceDesignSystem.fromJson(row);

  WorkspaceDesignSystem copyWith({
    String? id,
    String? ownerId,
    Object? sourceProjectId = _sentinel,
    String? name,
    int? version,
    DesignTokenSet? tokens,
    List<WorkspaceBrandKit>? brandKits,
    Object? activeBrandKitId = _sentinel,
    ComponentLibrary? components,
    Map<String, List<CanvasNode>>? componentMasterSubtrees,
    DateTime? updatedAt,
  }) => WorkspaceDesignSystem(
    id: id ?? this.id,
    ownerId: ownerId ?? this.ownerId,
    sourceProjectId: sourceProjectId == _sentinel
        ? this.sourceProjectId
        : sourceProjectId as String?,
    name: name ?? this.name,
    version: version ?? this.version,
    tokens: tokens ?? this.tokens,
    brandKits: brandKits ?? this.brandKits,
    activeBrandKitId: activeBrandKitId == _sentinel
        ? this.activeBrandKitId
        : activeBrandKitId as String?,
    components: components ?? this.components,
    componentMasterSubtrees:
        componentMasterSubtrees ?? this.componentMasterSubtrees,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  static const Object _sentinel = Object();
}

/// Durable project-level subscription record stored in
/// `CanvasDocument.metadata['designSystemRef']`.
///
/// Key names intentionally avoid `path|url|bytes|base64|token|secret` so they
/// pass `CanvasDocument._durableMetadata()` untouched.
class DesignSystemSubscription {
  static const String metadataKey = 'designSystemRef';

  final String designSystemId;
  final String name;
  final int syncedVersion;
  final DateTime syncedAt;

  const DesignSystemSubscription({
    required this.designSystemId,
    required this.name,
    required this.syncedVersion,
    required this.syncedAt,
  });

  Map<String, dynamic> toJson() => {
    'designSystemId': designSystemId,
    'name': name,
    'syncedVersion': syncedVersion,
    'syncedAt': syncedAt.toUtc().toIso8601String(),
  };

  factory DesignSystemSubscription.fromJson(Map<String, dynamic> json) {
    final designSystemId = (json['designSystemId'] as String? ?? '').trim();
    final name = (json['name'] as String? ?? '').trim();
    final syncedVersion = (json['syncedVersion'] as num?)?.toInt() ?? 0;
    if (designSystemId.isEmpty || name.isEmpty || syncedVersion < 1) {
      throw const FormatException(
        'DesignSystemSubscription requires designSystemId, name, and syncedVersion >= 1.',
      );
    }
    final syncedAt =
        DateTime.tryParse(json['syncedAt'] as String? ?? '')?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return DesignSystemSubscription(
      designSystemId: designSystemId,
      name: name,
      syncedVersion: syncedVersion,
      syncedAt: syncedAt,
    );
  }

  static List<DesignSystemSubscription> listFromDocumentMetadata(
    Map<String, dynamic> metadata,
  ) {
    final raw = metadata[metadataKey];
    final items = raw is Map ? raw['subscriptions'] : raw;
    if (items is! List) return const [];
    final result = <DesignSystemSubscription>[];
    final seen = <String>{};
    for (final item in items) {
      if (item is! Map) continue;
      try {
        final sub = DesignSystemSubscription.fromJson(
          Map<String, dynamic>.from(item),
        );
        if (seen.add(sub.designSystemId)) {
          result.add(sub);
        }
      } on FormatException {
        // Skip malformed subscription entries.
      }
    }
    return List<DesignSystemSubscription>.unmodifiable(result);
  }

  static Map<String, dynamic> toMetadataEntry(
    List<DesignSystemSubscription> subscriptions,
  ) => {
    'subscriptions': subscriptions
        .map((sub) => sub.toJson())
        .toList(growable: false),
  };

  DesignSystemSubscription copyWith({
    String? designSystemId,
    String? name,
    int? syncedVersion,
    DateTime? syncedAt,
  }) => DesignSystemSubscription(
    designSystemId: designSystemId ?? this.designSystemId,
    name: name ?? this.name,
    syncedVersion: syncedVersion ?? this.syncedVersion,
    syncedAt: syncedAt ?? this.syncedAt,
  );

  @override
  bool operator ==(Object other) =>
      other is DesignSystemSubscription &&
      other.designSystemId == designSystemId &&
      other.name == name &&
      other.syncedVersion == syncedVersion &&
      other.syncedAt.toUtc() == syncedAt.toUtc();

  @override
  int get hashCode =>
      Object.hash(designSystemId, name, syncedVersion, syncedAt.toUtc());
}

class DesignSystemPullResult {
  final DesignTokenSet mergedTokens;
  final Set<String> updatedTokenIds;
  final Set<String> preservedOverrideTokenIds;
  final Set<String> resetOverrideTokenIds;

  const DesignSystemPullResult({
    required this.mergedTokens,
    required this.updatedTokenIds,
    required this.preservedOverrideTokenIds,
    required this.resetOverrideTokenIds,
  });

  bool get hasChanges => updatedTokenIds.isNotEmpty;
}

class ComponentPullInsertion {
  final CanvasNode cachedMaster;
  final CanvasNode instance;
  final ComponentLibrarySourceRef sourceRef;

  const ComponentPullInsertion({
    required this.cachedMaster,
    required this.instance,
    required this.sourceRef,
  });
}

/// Pure domain planner for pulling tokens/brand kits and inserting cross-project
/// components from subscribed [WorkspaceDesignSystem] libraries into a local
/// document.
class DesignSystemPullPlanner {
  const DesignSystemPullPlanner._();

  /// Merges tokens (and active Brand Kit tokens) from [subscribedSystems] into
  /// [currentTokens] using explicit Pull semantics:
  /// - [subscribedSystems] order resolves conflicts deterministically (earlier
  ///   library in the list wins when multiple libraries define the same token
  ///   ID or case-insensitive token name).
  /// - Local user overrides listed in [locallyOverriddenTokenIds] are preserved
  ///   by default unless [resetLocalOverrides] is `true`.
  /// - Local document-only tokens not defined by any subscribed library remain
  ///   untouched.
  static DesignSystemPullResult planTokenPull({
    required DesignTokenSet currentTokens,
    required List<WorkspaceDesignSystem> subscribedSystems,
    required Set<String> locallyOverriddenTokenIds,
    bool resetLocalOverrides = false,
  }) {
    final winningTokensById = <String, DesignToken>{};
    final claimedNormalizedNames = <String, String>{};
    final mergedModes = <String>[...currentTokens.modes];
    final mergedCollections = <DesignTokenCollection>[
      ...currentTokens.collections,
    ];
    final existingCollectionIds = mergedCollections
        .map((collection) => collection.id)
        .toSet();

    for (final system in subscribedSystems) {
      final effective = system.effectiveTokens();
      for (final mode in effective.modes) {
        if (!mergedModes.contains(mode)) {
          mergedModes.add(mode);
        }
      }
      for (final collection in effective.collections) {
        if (existingCollectionIds.add(collection.id)) {
          mergedCollections.add(collection);
        }
      }

      final sortedTokenIds = effective.entries.keys.toList()..sort();
      for (final tokenId in sortedTokenIds) {
        final token = effective.entries[tokenId]!;
        final normalizedName = token.name.trim().toLowerCase();
        if (winningTokensById.containsKey(token.id)) continue;
        if (claimedNormalizedNames.containsKey(normalizedName)) continue;
        winningTokensById[token.id] = token;
        claimedNormalizedNames[normalizedName] = token.id;
      }
    }

    final mergedEntries = Map<String, DesignToken>.from(currentTokens.entries);
    final updatedTokenIds = <String>{};
    final preservedOverrideTokenIds = <String>{};
    final resetOverrideTokenIds = <String>{};

    for (final entry in winningTokensById.entries) {
      final tokenId = entry.key;
      final incoming = entry.value;
      final existing = currentTokens.entries[tokenId];
      final isLocallyOverridden =
          existing != null && locallyOverriddenTokenIds.contains(tokenId);

      if (isLocallyOverridden && !resetLocalOverrides) {
        preservedOverrideTokenIds.add(tokenId);
        continue;
      }

      if (isLocallyOverridden && resetLocalOverrides) {
        resetOverrideTokenIds.add(tokenId);
      }

      if (existing == null || !_tokenContentEquals(existing, incoming)) {
        mergedEntries[tokenId] = incoming;
        updatedTokenIds.add(tokenId);
      }
    }

    final nextVersion = updatedTokenIds.isNotEmpty
        ? currentTokens.version + 1
        : currentTokens.version;
    final mergedTokens = currentTokens.copyWith(
      version: nextVersion,
      modes: List<String>.unmodifiable(mergedModes),
      entries: mergedEntries,
      collections: List<DesignTokenCollection>.unmodifiable(mergedCollections),
    );

    return DesignSystemPullResult(
      mergedTokens: mergedTokens,
      updatedTokenIds: Set<String>.unmodifiable(updatedTokenIds),
      preservedOverrideTokenIds: Set<String>.unmodifiable(
        preservedOverrideTokenIds,
      ),
      resetOverrideTokenIds: Set<String>.unmodifiable(resetOverrideTokenIds),
    );
  }

  /// Creates a self-contained local cached master + instance pair for a
  /// component published in [system], attaching [ComponentLibrarySourceRef] to
  /// both so instances work offline, in exports, and over CRDT while remaining
  /// eligible for explicit Pull updates.
  static ComponentPullInsertion buildCachedMasterAndInstance({
    required WorkspaceDesignSystem system,
    required String componentId,
    required Offset position,
    String? cachedMasterId,
    String? instanceId,
    String Function()? idFactory,
  }) {
    final entry = system.components.entries[componentId];
    final subtree = system.componentMasterSubtrees[componentId];
    if (entry == null && (subtree == null || subtree.isEmpty)) {
      throw ArgumentError.value(
        componentId,
        'componentId',
        'Component $componentId was not found in design system ${system.id}.',
      );
    }

    final makeId = idFactory ?? () => const Uuid().v4();
    final sourceRef = ComponentLibrarySourceRef(
      designSystemId: system.id,
      componentId: componentId,
      syncedVersion: system.version,
    );

    final CanvasNode cachedMaster;
    if (subtree != null &&
        subtree.isNotEmpty &&
        subtree.first.type == NodeType.component &&
        subtree.first.payload is ComponentPayload) {
      final rawMaster = subtree.first;
      final rawPayload = rawMaster.payload as ComponentPayload;
      cachedMaster = rawMaster.copyWith(
        id: cachedMasterId ?? makeId(),
        name: rawMaster.name ?? entry?.name ?? rawPayload.componentName,
        payload: rawPayload.clone().copyWith(
          masterComponentId: componentId,
          componentName: rawPayload.componentName.isNotEmpty
              ? rawPayload.componentName
              : (entry?.name ?? componentId),
          isMaster: true,
          librarySourceRef: sourceRef,
        ),
      );
    } else {
      final clonedChildren = (subtree ?? const <CanvasNode>[])
          .map((node) => node.copyWith(payload: node.payload.clone()))
          .toList(growable: false);
      final bounds = _computeSubtreeSize(clonedChildren);
      final componentName = entry?.name ?? componentId;
      cachedMaster = CanvasNode(
        id: cachedMasterId ?? makeId(),
        type: NodeType.component,
        x: 0,
        y: 0,
        width: bounds.width,
        height: bounds.height,
        name: componentName,
        payload: ComponentPayload(
          masterComponentId: componentId,
          componentName: componentName,
          description: entry?.description ?? '',
          isMaster: true,
          librarySourceRef: sourceRef,
          templateChildren: clonedChildren,
        ),
      );
    }

    final rawInstance = ComponentInstanceFactory.createInstance(
      cachedMaster,
      origin: position,
      instanceId: instanceId,
      idFactory: makeId,
    );
    final instancePayload = (rawInstance.payload as ComponentPayload).copyWith(
      isMaster: false,
      librarySourceRef: sourceRef,
    );
    final instance = rawInstance.copyWith(payload: instancePayload);

    return ComponentPullInsertion(
      cachedMaster: cachedMaster,
      instance: instance,
      sourceRef: sourceRef,
    );
  }

  static ({double width, double height}) _computeSubtreeSize(
    List<CanvasNode> children,
  ) {
    if (children.isEmpty) {
      return (width: 200, height: 80);
    }
    var maxRight = 0.0;
    var maxBottom = 0.0;
    for (final child in children) {
      maxRight = math.max(maxRight, child.x + child.width);
      maxBottom = math.max(maxBottom, child.y + child.height);
    }
    return (width: math.max(maxRight, 40.0), height: math.max(maxBottom, 24.0));
  }

  static bool _tokenContentEquals(DesignToken left, DesignToken right) {
    if (left.id != right.id ||
        left.name != right.name ||
        left.type != right.type ||
        left.value != right.value ||
        left.description != right.description ||
        left.unit != right.unit ||
        left.collectionId != right.collectionId ||
        left.modeValues.length != right.modeValues.length) {
      return false;
    }
    for (final entry in left.modeValues.entries) {
      if (right.modeValues[entry.key] != entry.value) return false;
    }
    return true;
  }
}

bool _intMapEquals(Map<String, int> a, Map<String, int> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

bool _assetRefMapEquals(
  Map<String, DurableAssetReference> a,
  Map<String, DurableAssetReference> b,
) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}
