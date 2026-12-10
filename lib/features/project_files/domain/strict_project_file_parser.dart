import 'dart:convert';

import '../../settings/domain/settings_models.dart';
import 'feature_registry.dart';
import 'project_file_models.dart';

/// Hard limits for strict parsing (spec §3.2). Named constants, not
/// magic numbers scattered per call site.
abstract final class StrictProjectFileLimits {
  /// 1 MiB per file, aligned with the repo pre-commit new-file limit.
  static const int maxFileBytes = 1024 * 1024;

  /// The only schema version this build can parse.
  static const int supportedSchemaVersion = 1;
}

/// Secret-motif key detection (defense-in-depth, spec §3.2): a key whose
/// normalized form contains one of these substrings is rejected before
/// the unknown-key check so the reason is the more specific one.
bool projectFileKeyHasSecretMotif(String key) {
  final normalized = key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  const motifs = ['token', 'secret', 'password', 'apikey', 'credential'];
  return motifs.any(normalized.contains);
}

/// Strict parser for tracked `.varian/*.json` files (spec §3.2).
///
/// This is an *additional* module: `SettingsEnvelope.fromJson` keeps its
/// lenient fallback behavior for app settings and is never routed through
/// here. Unknown keys are rejected, never silently dropped — a typo in a
/// git-reviewed file must fail visibly.
abstract final class StrictProjectFileParser {
  static const _envelopeKeys = <String>{
    'schemaVersion',
    'scope',
    'subjectId',
    'revision',
    'updatedAt',
    'value',
    'extensions',
  };

  static const _valueKeys = <String>{'name', 'settings'};

  /// Parses [source] as a `project.json` document.
  ///
  /// Required scope for this kind is `project` (spec §6.2 illustration).
  static StrictParseResult<ProjectFileValue> parseProject(String source) {
    final sizeCheck = _sizeRejection(source);
    if (sizeCheck != null) return StrictParseResult.rejected(sizeCheck);

    Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      return StrictParseResult.rejected(
        const ProjectFileRejection(ProjectFileRejectionKind.malformedJson),
      );
    }
    if (decoded is! Map) {
      return StrictParseResult.rejected(
        const ProjectFileRejection(ProjectFileRejectionKind.notAnObject),
      );
    }
    final doc = decoded.map((key, value) => MapEntry(key.toString(), value));

    final envelopeRejection = _checkEnvelope(doc);
    if (envelopeRejection != null) {
      return StrictParseResult.rejected(envelopeRejection);
    }

    final scope = doc['scope'];
    // Spec §6.2 writes the file scope literal as 'project'; the shared
    // SettingsScope enum calls the same scope 'projectView'. Accept both
    // spellings, normalize to the enum value on the parsed envelope.
    if (scope != 'project' && scope != 'projectView') {
      return StrictParseResult.rejected(
        ProjectFileRejection(
          ProjectFileRejectionKind.scopeMismatch,
          detail: 'scope=$scope, expected project',
        ),
      );
    }

    final rawValue = doc['value'];
    if (rawValue is! Map) {
      return StrictParseResult.rejected(
        const ProjectFileRejection(
          ProjectFileRejectionKind.wrongType,
          detail: 'value',
        ),
      );
    }
    final valueMap = rawValue.map(
      (key, value) => MapEntry(key.toString(), value),
    );

    final valueRejection = _checkValueKeys(valueMap);
    if (valueRejection != null) {
      return StrictParseResult.rejected(valueRejection);
    }

    final name = valueMap['name'];
    if (name is! String) {
      return StrictParseResult.rejected(
        ProjectFileRejection(
          ProjectFileRejectionKind.wrongType,
          detail: 'value.name',
        ),
      );
    }
    if (name.trim().isEmpty) {
      return StrictParseResult.rejected(
        ProjectFileRejection(
          ProjectFileRejectionKind.missingField,
          detail: 'value.name',
        ),
      );
    }

    final rawSettings = valueMap['settings'];
    final settings = <String, dynamic>{};
    if (rawSettings != null) {
      if (rawSettings is! Map) {
        return StrictParseResult.rejected(
          ProjectFileRejection(
            ProjectFileRejectionKind.wrongType,
            detail: 'value.settings',
          ),
        );
      }
      for (final entry in rawSettings.entries) {
        final key = entry.key.toString();
        if (projectFileKeyHasSecretMotif(key)) {
          return StrictParseResult.rejected(
            ProjectFileRejection(
              ProjectFileRejectionKind.secretMotif,
              detail: 'value.settings.$key',
            ),
          );
        }
        settings[key] = entry.value;
      }
    }

    return StrictParseResult.valid(
      _buildEnvelope<ProjectFileValue>(
        doc,
        ProjectFileValue(name: name, settings: settings),
      ),
    );
  }

  /// Parses [source] as a `roles.json` document (spec §6.4, task 9).
  ///
  /// `value` may contain only `roles`: a map from built-in role names
  /// (`WorkspaceRole` names — custom free-form roles are a non-goal of
  /// Fase 3) to `{features: [feature keys]}`. Membership-shaped fields
  /// (`members`, emails) are rejected like any unknown key.
  static StrictParseResult<RolesFileValue> parseRoles(String source) {
    final sizeCheck = _sizeRejection(source);
    if (sizeCheck != null) return StrictParseResult.rejected(sizeCheck);

    Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      return StrictParseResult.rejected(
        const ProjectFileRejection(ProjectFileRejectionKind.malformedJson),
      );
    }
    if (decoded is! Map) {
      return StrictParseResult.rejected(
        const ProjectFileRejection(ProjectFileRejectionKind.notAnObject),
      );
    }
    final doc = decoded.map((key, value) => MapEntry(key.toString(), value));

    final envelopeRejection = _checkEnvelope(doc);
    if (envelopeRejection != null) {
      return StrictParseResult.rejected(envelopeRejection);
    }

    final scope = doc['scope'];
    if (scope != 'project' && scope != 'projectView') {
      return StrictParseResult.rejected(
        ProjectFileRejection(
          ProjectFileRejectionKind.scopeMismatch,
          detail: 'scope=$scope, expected project',
        ),
      );
    }

    final rawValue = doc['value'];
    if (rawValue is! Map) {
      return StrictParseResult.rejected(
        const ProjectFileRejection(
          ProjectFileRejectionKind.wrongType,
          detail: 'value',
        ),
      );
    }
    final valueMap = rawValue.map(
      (key, value) => MapEntry(key.toString(), value),
    );
    for (final key in valueMap.keys) {
      if (projectFileKeyHasSecretMotif(key)) {
        return StrictParseResult.rejected(
          ProjectFileRejection(
            ProjectFileRejectionKind.secretMotif,
            detail: 'value.$key',
          ),
        );
      }
      if (key != 'roles') {
        return StrictParseResult.rejected(
          ProjectFileRejection(
            ProjectFileRejectionKind.unknownValueKey,
            detail: key,
          ),
        );
      }
    }

    final rawRoles = valueMap['roles'];
    if (rawRoles is! Map) {
      return StrictParseResult.rejected(
        ProjectFileRejection(
          ProjectFileRejectionKind.wrongType,
          detail: 'value.roles',
        ),
      );
    }

    const builtinRoles = {
      'owner',
      'admin',
      'editor',
      'commenter',
      'viewer',
      'guest',
    };
    final grants = <String, List<String>>{};
    for (final entry in rawRoles.entries) {
      final roleName = entry.key.toString();
      if (!builtinRoles.contains(roleName)) {
        return StrictParseResult.rejected(
          ProjectFileRejection(
            ProjectFileRejectionKind.unknownValueKey,
            detail: 'value.roles.$roleName',
          ),
        );
      }
      final roleValue = entry.value;
      if (roleValue is! Map) {
        return StrictParseResult.rejected(
          ProjectFileRejection(
            ProjectFileRejectionKind.wrongType,
            detail: 'value.roles.$roleName',
          ),
        );
      }
      for (final nestedKey in roleValue.keys) {
        if (nestedKey.toString() != 'features') {
          return StrictParseResult.rejected(
            ProjectFileRejection(
              ProjectFileRejectionKind.unknownValueKey,
              detail: 'value.roles.$roleName.$nestedKey',
            ),
          );
        }
      }
      final rawFeatures = roleValue['features'];
      if (rawFeatures is! List) {
        return StrictParseResult.rejected(
          ProjectFileRejection(
            ProjectFileRejectionKind.wrongType,
            detail: 'value.roles.$roleName.features',
          ),
        );
      }
      final features = <String>[];
      for (final feature in rawFeatures) {
        if (feature is! String || !FeatureKey.isRegistered(feature)) {
          return StrictParseResult.rejected(
            ProjectFileRejection(
              ProjectFileRejectionKind.unknownValueKey,
              detail: 'value.roles.$roleName.features contains $feature',
            ),
          );
        }
        features.add(feature);
      }
      grants[roleName] = features;
    }

    return StrictParseResult.valid(
      _buildEnvelope<RolesFileValue>(doc, RolesFileValue(grantsByRole: grants)),
    );
  }

  static SettingsEnvelope<T> _buildEnvelope<T>(
    Map<String, dynamic> doc,
    T value,
  ) => SettingsEnvelope<T>(
    schemaVersion: doc['schemaVersion'] as int,
    scope: SettingsScope.projectView,
    subjectId: doc['subjectId'] as String,
    revision: doc['revision'] as int,
    updatedAt: DateTime.parse(doc['updatedAt'] as String),
    value: value,
    extensions: (doc['extensions'] as Map?) == null
        ? const {}
        : (doc['extensions'] as Map).map(
            (key, value) => MapEntry(key.toString(), value),
          ),
  );

  static ProjectFileRejection? _sizeRejection(String source) {
    // Source length in UTF-16 code units is an upper bound check on the
    // byte size for ASCII JSON; the limit is a guard rail, and counting
    // code units keeps the pure-Dart parser free of dart:io/utf8 encode
    // of potentially huge input. Non-ASCII content only makes the check
    // stricter (fewer multi-byte chars fit), never looser beyond chars
    // that are >1 byte each — still bounded by code-unit length.
    if (source.length > StrictProjectFileLimits.maxFileBytes) {
      return const ProjectFileRejection(ProjectFileRejectionKind.tooLarge);
    }
    return null;
  }

  /// Validates envelope-level shape; returns the rejection on failure,
  /// null when the envelope shape is sound.
  static ProjectFileRejection? _checkEnvelope(Map<String, dynamic> doc) {
    for (final key in doc.keys) {
      if (!_envelopeKeys.contains(key)) {
        return ProjectFileRejection(
          ProjectFileRejectionKind.unknownTopLevelKey,
          detail: key,
        );
      }
    }

    final version = doc['schemaVersion'];
    if (version is! int) {
      return const ProjectFileRejection(
        ProjectFileRejectionKind.wrongType,
        detail: 'schemaVersion',
      );
    }
    if (version < 1 ||
        version > StrictProjectFileLimits.supportedSchemaVersion) {
      return ProjectFileRejection(
        ProjectFileRejectionKind.unsupportedVersion,
        detail: 'schemaVersion=$version',
      );
    }

    final subjectId = doc['subjectId'];
    if (subjectId is! String || subjectId.trim().isEmpty) {
      return const ProjectFileRejection(
        ProjectFileRejectionKind.missingField,
        detail: 'subjectId',
      );
    }

    final revision = doc['revision'];
    if (revision is! int) {
      return const ProjectFileRejection(
        ProjectFileRejectionKind.wrongType,
        detail: 'revision',
      );
    }

    final updatedAt = doc['updatedAt'];
    if (updatedAt is! String || DateTime.tryParse(updatedAt) == null) {
      return const ProjectFileRejection(
        ProjectFileRejectionKind.wrongType,
        detail: 'updatedAt',
      );
    }

    final extensions = doc['extensions'];
    if (extensions != null && extensions is! Map) {
      return const ProjectFileRejection(
        ProjectFileRejectionKind.wrongType,
        detail: 'extensions',
      );
    }

    final scope = doc['scope'];
    final knownScope =
        SettingsScope.values.any((candidate) => candidate.name == scope) ||
        scope == 'project';
    if (!knownScope) {
      return ProjectFileRejection(
        ProjectFileRejectionKind.scopeMismatch,
        detail: 'scope=$scope',
      );
    }

    return null;
  }

  static ProjectFileRejection? _checkValueKeys(Map<String, dynamic> value) {
    for (final key in value.keys) {
      if (projectFileKeyHasSecretMotif(key)) {
        return ProjectFileRejection(
          ProjectFileRejectionKind.secretMotif,
          detail: 'value.$key',
        );
      }
      if (!_valueKeys.contains(key)) {
        return ProjectFileRejection(
          ProjectFileRejectionKind.unknownValueKey,
          detail: key,
        );
      }
    }
    return null;
  }
}
