import '../state/workspace_studio_provider.dart';

/// Durable studio preferences persisted under `CanvasDocument.metadata['studio']`.
///
/// Keys are intentionally flat (depth 2 inside document metadata) and safe under
/// `CanvasDocument._durableMetadata` hygiene rules (no path/url/bytes/token/secret).
class StudioDocumentPreferences {
  static const String metadataKey = 'studio';

  final WorkspaceStudioMode activeMode;
  final WorkspaceDevFramework devFramework;
  final WorkspaceDeckFormat deckFormat;
  final String deckThemeId;

  const StudioDocumentPreferences({
    this.activeMode = WorkspaceStudioMode.canvas,
    this.devFramework = WorkspaceDevFramework.flutter,
    this.deckFormat = WorkspaceDeckFormat.slide16x9,
    this.deckThemeId = 'midnight',
  });

  /// Resolves [deckThemeId] to a built-in [WorkspaceDeckTheme], falling back
  /// to [WorkspaceDeckTheme.midnight] for custom or unknown IDs.
  WorkspaceDeckTheme get deckTheme => deckThemeFromId(deckThemeId);

  /// Whether [deckThemeId] matches one of the built-in [WorkspaceDeckTheme]
  /// preset names (rather than a custom brand kit ID).
  bool get hasPresetDeckTheme => deckThemeIdMatchesPreset(deckThemeId);

  static bool deckThemeIdMatchesPreset(String? id) {
    final normalized = id?.trim();
    if (normalized == null || normalized.isEmpty) return false;
    for (final theme in WorkspaceDeckTheme.values) {
      if (theme.name == normalized) return true;
    }
    return false;
  }

  /// Parses an explicit studio mode identifier (such as from a deep-link query
  /// parameter). Returns `null` when [id] is empty or unrecognized so invalid
  /// query values never clobber a document's saved studio mode.
  static WorkspaceStudioMode? parseExplicitStudioMode(String? id) {
    final normalized = id?.trim();
    if (normalized == null || normalized.isEmpty) return null;
    if (normalized == 'stacki') return WorkspaceStudioMode.atelier;
    for (final mode in WorkspaceStudioMode.values) {
      if (mode.id == normalized) return mode;
    }
    return null;
  }

  static WorkspaceDevFramework devFrameworkFromId(String? id) {
    final normalized = id?.trim();
    if (normalized != null && normalized.isNotEmpty) {
      for (final framework in WorkspaceDevFramework.values) {
        if (framework.name == normalized) return framework;
      }
    }
    return WorkspaceDevFramework.flutter;
  }

  static WorkspaceDeckFormat deckFormatFromId(String? id) {
    final normalized = id?.trim();
    if (normalized != null && normalized.isNotEmpty) {
      for (final format in WorkspaceDeckFormat.values) {
        if (format.name == normalized) return format;
      }
    }
    return WorkspaceDeckFormat.slide16x9;
  }

  static WorkspaceDeckTheme deckThemeFromId(String? id) {
    final normalized = id?.trim();
    if (normalized != null && normalized.isNotEmpty) {
      for (final theme in WorkspaceDeckTheme.values) {
        if (theme.name == normalized) return theme;
      }
    }
    return WorkspaceDeckTheme.midnight;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'activeMode': activeMode.id,
    'devFramework': devFramework.name,
    'deckFormat': deckFormat.name,
    'deckThemeId': deckThemeId,
  };

  static StudioDocumentPreferences fromJson(Object? raw) {
    if (raw is! Map) return const StudioDocumentPreferences();
    final activeModeRaw = raw['activeMode'];
    final devFrameworkRaw = raw['devFramework'];
    final deckFormatRaw = raw['deckFormat'];
    final deckThemeIdRaw = raw['deckThemeId'];
    final normalizedThemeId =
        deckThemeIdRaw is String && deckThemeIdRaw.trim().isNotEmpty
        ? deckThemeIdRaw.trim()
        : WorkspaceDeckTheme.midnight.name;
    return StudioDocumentPreferences(
      activeMode: WorkspaceStudioMode.fromId(
        activeModeRaw is String ? activeModeRaw.trim() : null,
      ),
      devFramework: devFrameworkFromId(
        devFrameworkRaw is String ? devFrameworkRaw : null,
      ),
      deckFormat: deckFormatFromId(
        deckFormatRaw is String ? deckFormatRaw : null,
      ),
      deckThemeId: normalizedThemeId,
    );
  }

  static StudioDocumentPreferences fromDocumentMetadata(
    Map<String, dynamic> metadata,
  ) => fromJson(metadata[metadataKey]);

  StudioDocumentPreferences copyWith({
    WorkspaceStudioMode? activeMode,
    WorkspaceDevFramework? devFramework,
    WorkspaceDeckFormat? deckFormat,
    String? deckThemeId,
  }) {
    return StudioDocumentPreferences(
      activeMode: activeMode ?? this.activeMode,
      devFramework: devFramework ?? this.devFramework,
      deckFormat: deckFormat ?? this.deckFormat,
      deckThemeId: deckThemeId ?? this.deckThemeId,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is StudioDocumentPreferences &&
            other.activeMode == activeMode &&
            other.devFramework == devFramework &&
            other.deckFormat == deckFormat &&
            other.deckThemeId == deckThemeId;
  }

  @override
  int get hashCode =>
      Object.hash(activeMode, devFramework, deckFormat, deckThemeId);

  @override
  String toString() =>
      'StudioDocumentPreferences(activeMode: ${activeMode.id}, '
      'devFramework: ${devFramework.name}, deckFormat: ${deckFormat.name}, '
      'deckThemeId: $deckThemeId)';
}
