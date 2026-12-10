import 'dart:convert';

import '../../settings/domain/settings_models.dart';
import 'canonical_json.dart';
import 'feature_registry.dart';
import 'project_file_models.dart';

/// Hard limits for strict parsing (spec §3.2). Named constants, not
/// magic numbers scattered per call site.
abstract final class StrictProjectFileLimits {
  /// 1 MiB per file, aligned with the repo pre-commit new-file limit.
  /// Enforced on the UTF-8 *byte* length of the source (item 4), never
  /// the UTF-16 code-unit length.
  static const int maxFileBytes = 1024 * 1024;

  /// The only schema version this build can parse.
  static const int supportedSchemaVersion = 1;

  /// Maximum `value.name` length in characters (item 5/34).
  static const int maxNameLength = 200;
}

/// Expected JSON type for a registered settings key (item 1).
enum ProjectSettingValueType { boolean, integer, number, string, stringList }

/// Registry of project-scope settings keys the strict parser accepts
/// (item 1, spec §6.2: `value.settings` holds *only* registered
/// project-scope key/value pairs). A key absent from this registry is
/// rejected as [ProjectFileRejectionKind.unknownValueKey]; a present
/// key with the wrong JSON type is rejected as
/// [ProjectFileRejectionKind.wrongType]. Until a key is registered
/// here it cannot appear in a tracked file — rejection is the safe
/// default, never silent copying.
///
/// `canvasGridVisible` is the one project-scope boolean this build
/// declares; feature tasks register their keys here with their
/// expected type when they ship.
const Map<String, ProjectSettingValueType> projectScopeSettingsRegistry =
    <String, ProjectSettingValueType>{
      'canvasGridVisible': ProjectSettingValueType.boolean,
    };

/// Whether [value] has the JSON type [expected] declares (item 1).
bool _matchesExpectedType(Object? value, ProjectSettingValueType expected) =>
    switch (expected) {
      ProjectSettingValueType.boolean => value is bool,
      ProjectSettingValueType.integer => value is int,
      ProjectSettingValueType.number => value is num,
      ProjectSettingValueType.string => value is String,
      ProjectSettingValueType.stringList =>
        value is List && value.every((item) => item is String),
    };

/// Secret-motif key detection (defense-in-depth, spec §3.2): a key whose
/// normalized form contains one of these substrings is rejected before
/// the unknown-key check so the reason is the more specific one.
/// Motifs (items 2): the original five plus privatekey, passwd,
/// passphrase, accesskey, signingkey, servicekey, bearertoken,
/// seed, mnemonic.
bool projectFileKeyHasSecretMotif(String key) {
  final normalized = key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  const motifs = [
    'token',
    'secret',
    'password',
    'passwd',
    'passphrase',
    'apikey',
    'credential',
    'privatekey',
    'accesskey',
    'signingkey',
    'servicekey',
    'bearertoken',
    'seed',
    'mnemonic',
  ];
  return motifs.any(normalized.contains);
}

/// Identifier shape every envelope `subjectId` must match (item 5) —
/// the same allowlist the deep-link parser applies to project ids.
final RegExp _subjectIdPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$');

bool _isValidSubjectId(String value) => _subjectIdPattern.hasMatch(value);

/// `value.name` may not carry control characters (items 5/34): LF, CR,
/// ESC and every other C0/C1 control makes a rendered diff/show line
/// injectable, so the parser refuses the file instead.
bool _nameHasForbiddenChars(String name) =>
    name.contains(RegExp(r'[\x00-\x1F\x7F-\x9F]'));

/// Recursive lone-surrogate scan (item 12): any string key or value at
/// any depth that is not well-formed UTF-16 is a named rejection,
/// matching what [canonicalizeJsonValue] would throw downstream.
bool _containsUnpairedSurrogate(Object? value, {int depth = 0}) {
  if (depth > canonicalMaxDepth) return false;
  if (value is String) return hasUnpairedSurrogate(value);
  if (value is Map) {
    return value.entries.any(
      (e) =>
          (e.key is String && hasUnpairedSurrogate(e.key as String)) ||
          _containsUnpairedSurrogate(e.value, depth: depth + 1),
    );
  }
  if (value is List) {
    return value.any((v) => _containsUnpairedSurrogate(v, depth: depth + 1));
  }
  return false;
}

/// Recursive secret-motif scan (item 2): walks [value] at every depth;
/// any map key matching [projectFileKeyHasSecretMotif] is a rejection.
/// Bounded by the canonical depth cap so hostile nesting cannot
/// overflow the stack here either (item 13's guard re-applied).
ProjectFileRejection? _secretMotifRejectionIn(
  Object? value,
  String path, {
  int depth = 0,
}) {
  if (depth > canonicalMaxDepth) {
    return ProjectFileRejection(ProjectFileRejectionKind.malformedJson);
  }
  if (value is Map) {
    for (final entry in value.entries) {
      final key = entry.key.toString();
      if (projectFileKeyHasSecretMotif(key)) {
        return ProjectFileRejection(
          ProjectFileRejectionKind.secretMotif,
          detail: '$path.$key',
        );
      }
      final nested = _secretMotifRejectionIn(
        entry.value,
        '$path.$key',
        depth: depth + 1,
      );
      if (nested != null) return nested;
    }
    return null;
  }
  if (value is List) {
    for (var i = 0; i < value.length; i++) {
      final nested = _secretMotifRejectionIn(
        value[i],
        '$path[$i]',
        depth: depth + 1,
      );
      if (nested != null) return nested;
    }
  }
  return null;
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

  /// Parses [source] with the parser for the file kind [path] names:
  /// `.varian/roles.json` routes to the roles parser, everything else
  /// (including `.varian/project.json`) to the project parser. Used by
  /// the service undo/apply gates so a journal image is always checked
  /// against the kind of the file it would restore.
  static StrictParseResult<dynamic> parseForPath(String path, String source) {
    final result = path.endsWith('roles.json')
        ? parseRoles(source)
        : parseProject(source);
    return StrictParseResult<dynamic>.fromOther(result);
  }

  /// Parses [source] as a `project.json` document.
  ///
  /// Required scope for this kind is `project` (spec §6.2 illustration).
  static StrictParseResult<ProjectFileValue> parseProject(String source) {
    final sizeCheck = _sizeRejection(source);
    if (sizeCheck != null) return StrictParseResult.rejected(sizeCheck);

    final Object? decoded;
    try {
      decoded = canonicalJsonDecode(source);
    } on FormatException catch (error) {
      // Item 7/15: the duplicate-key-aware scanner reports repeats as
      // a named FormatException; map them to duplicateKey so callers
      // (and exit-code rendering) see the specific kind.
      final kind = error.message.contains('duplicate')
          ? ProjectFileRejectionKind.duplicateKey
          : ProjectFileRejectionKind.malformedJson;
      return StrictParseResult.rejected(ProjectFileRejection(kind));
    }
    if (decoded is! Map) {
      return StrictParseResult.rejected(
        ProjectFileRejection(ProjectFileRejectionKind.notAnObject),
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
          detail: 'scope mismatch',
        ),
      );
    }

    final rawValue = doc['value'];
    if (rawValue is! Map) {
      return StrictParseResult.rejected(
        ProjectFileRejection(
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
    // Item 5/34: control characters (LF/CR/ESC/C0/C1) in the name make
    // diff/show output injectable; over-length names are refused too.
    // Item 12: a lone-surrogate name has no UTF-8/canonical form and
    // must die here by name, not as an uncaught FormatException inside
    // canonicalFingerprint downstream in the service.
    if (_nameHasForbiddenChars(name) ||
        hasUnpairedSurrogate(name) ||
        name.length > StrictProjectFileLimits.maxNameLength) {
      return StrictParseResult.rejected(
        ProjectFileRejection(
          ProjectFileRejectionKind.wrongType,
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
      // Item 12: lone surrogates anywhere in settings die by name here.
      if (_containsUnpairedSurrogate(rawSettings)) {
        return StrictParseResult.rejected(
          ProjectFileRejection(
            ProjectFileRejectionKind.wrongType,
            detail: 'value.settings',
          ),
        );
      }
      // Item 2: the recursive motif scan runs over every settings value
      // at every depth *before* the allowlist check, so a nested
      // secret-shaped key is named secretMotif, never merely unknown.
      final motif = _secretMotifRejectionIn(rawSettings, 'value.settings');
      if (motif != null) {
        return StrictParseResult.rejected(motif);
      }
      for (final entry in rawSettings.entries) {
        final key = entry.key.toString();
        // Item 1: only registered project-scope keys may appear;
        // anything else is an unknownValueKey rejection, never copied.
        final expected = projectScopeSettingsRegistry[key];
        if (expected == null) {
          return StrictParseResult.rejected(
            ProjectFileRejection(
              ProjectFileRejectionKind.unknownValueKey,
              detail: 'value.settings.$key',
            ),
          );
        }
        if (!_matchesExpectedType(entry.value, expected)) {
          return StrictParseResult.rejected(
            ProjectFileRejection(
              ProjectFileRejectionKind.wrongType,
              detail: 'value.settings.$key',
            ),
          );
        }
        settings[key] = entry.value;
      }
    }

    // Item 12: lone surrogates in extensions die by name here too.
    if (_containsUnpairedSurrogate(doc['extensions'])) {
      return StrictParseResult.rejected(
        ProjectFileRejection(
          ProjectFileRejectionKind.wrongType,
          detail: 'extensions',
        ),
      );
    }
    // Item 2: extensions keys/values are scanned with the same motif
    // gate at every depth before the envelope is built.
    final extensionsMotif = _secretMotifRejectionIn(
      doc['extensions'],
      'extensions',
    );
    if (extensionsMotif != null) {
      return StrictParseResult.rejected(extensionsMotif);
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

    final Object? decoded;
    try {
      decoded = canonicalJsonDecode(source);
    } on FormatException catch (error) {
      final kind = error.message.contains('duplicate')
          ? ProjectFileRejectionKind.duplicateKey
          : ProjectFileRejectionKind.malformedJson;
      return StrictParseResult.rejected(ProjectFileRejection(kind));
    }
    if (decoded is! Map) {
      return StrictParseResult.rejected(
        ProjectFileRejection(ProjectFileRejectionKind.notAnObject),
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
          detail: 'scope mismatch',
        ),
      );
    }

    final rawValue = doc['value'];
    if (rawValue is! Map) {
      return StrictParseResult.rejected(
        ProjectFileRejection(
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

    // Item 12: lone surrogates in extensions die by name here too.
    if (_containsUnpairedSurrogate(doc['extensions'])) {
      return StrictParseResult.rejected(
        ProjectFileRejection(
          ProjectFileRejectionKind.wrongType,
          detail: 'extensions',
        ),
      );
    }
    // Item 2: extensions scanned recursively before building.
    final extensionsMotif = _secretMotifRejectionIn(
      doc['extensions'],
      'extensions',
    );
    if (extensionsMotif != null) {
      return StrictParseResult.rejected(extensionsMotif);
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
              detail: 'value.roles.$roleName.features',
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
    subjectId: (doc['subjectId'] as String).trim(),
    revision: doc['revision'] as int,
    updatedAt: DateTime.parse(doc['updatedAt'] as String),
    value: value,
    // Item 3: absent/null extensions normalize to {} (mirrors the
    // lenient envelope) instead of throwing on the cast.
    extensions: (doc['extensions'] as Map?) == null
        ? const {}
        : (doc['extensions'] as Map).map(
            (key, value) => MapEntry(key.toString(), value),
          ),
  );

  static ProjectFileRejection? _sizeRejection(String source) {
    // Item 4: the cap is on UTF-8 *bytes*. Multi-byte characters cost
    // more than one UTF-16 code unit, so counting code units would
    // under-count (an attacker could pad with € chars); encode and
    // compare the real byte length.
    if (utf8.encode(source).length > StrictProjectFileLimits.maxFileBytes) {
      return ProjectFileRejection(ProjectFileRejectionKind.tooLarge);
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
      return ProjectFileRejection(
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
    // Item 5: subjectId must match the identifier allowlist; the value
    // stored on the envelope is the normalized (trimmed) form.
    // Item 12: a lone-surrogate subjectId dies by name here as well.
    if (subjectId is! String ||
        hasUnpairedSurrogate(subjectId) ||
        !_isValidSubjectId(subjectId.trim())) {
      return ProjectFileRejection(
        ProjectFileRejectionKind.missingField,
        detail: 'subjectId',
      );
    }

    final revision = doc['revision'];
    if (revision is! int || revision < 0) {
      return ProjectFileRejection(
        ProjectFileRejectionKind.wrongType,
        detail: 'revision',
      );
    }

    final updatedAt = doc['updatedAt'];
    if (updatedAt is! String || DateTime.tryParse(updatedAt) == null) {
      return ProjectFileRejection(
        ProjectFileRejectionKind.wrongType,
        detail: 'updatedAt',
      );
    }

    final extensions = doc['extensions'];
    if (extensions != null && extensions is! Map) {
      return ProjectFileRejection(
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
        detail: 'scope mismatch',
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

/// Validates a caller-built [ProjectFileValue] through the strict
/// parser's rules (item 17) without a file round-trip: name shape,
/// settings allowlist + recursive motif scan, finite JSON values.
/// Returns the named rejection, or null when the value is writable.
///
/// The probe envelope reuses the parser itself as the single authority
/// so plan-time and on-disk validation can never diverge.
///
/// Encodability contract (wave final, A6/A20/B9): ANY non-encodable
/// leaf (`Object()`, `DateTime`, `Set`, a cyclic map/list, a
/// non-String map key, a non-finite double, an unpaired surrogate)
/// is a named [ProjectFileRejectionKind.wrongType] — never a thrown
/// `JsonUnsupportedObjectError`/`ArgumentError`/`FormatException`
/// escaping `buildPlan`/`apply`. The explicit DAG walk below checks
/// encodability + finiteness BEFORE any `jsonEncode` probe runs, and
/// the probe itself is wrapped so no `Error` can cross this boundary.
abstract final class StrictProjectFileValidation {
  static ProjectFileRejection? validateValue(ProjectFileValue value) {
    // Items 11/12/17 + wave-final A6/A20/B9: refuse every value that
    // has no canonical JSON encoding BY NAME before any probe encode.
    // A bare `jsonEncode` probe throws JsonUnsupportedObjectError (an
    // Error, not an Exception) on Object()/DateTime/Set leaves, and
    // canonicalizeJsonValue throws ArgumentError on non-JSON leaves
    // and FormatException on unpaired surrogates — all three must
    // become this named rejection, never escape buildPlan/apply.
    final Object? valueJson;
    try {
      valueJson = value.toJson();
    } on Object {
      return ProjectFileRejection(
        ProjectFileRejectionKind.wrongType,
        detail: 'value',
      );
    }
    if (!_isEncodableJsonDag(valueJson)) {
      return ProjectFileRejection(
        ProjectFileRejectionKind.wrongType,
        detail: 'value.settings',
      );
    }
    if (hasUnpairedSurrogate(value.name)) {
      return ProjectFileRejection(
        ProjectFileRejectionKind.wrongType,
        detail: 'value.name',
      );
    }
    try {
      // Belt-and-braces: canonicalize re-checks keys/surrogates/depth.
      canonicalizeJsonValue(valueJson);
    } on FormatException {
      return ProjectFileRejection(ProjectFileRejectionKind.wrongType);
    } on ArgumentError {
      return ProjectFileRejection(ProjectFileRejectionKind.wrongType);
    } on UnsupportedError {
      return ProjectFileRejection(ProjectFileRejectionKind.wrongType);
    } on Object {
      return ProjectFileRejection(ProjectFileRejectionKind.wrongType);
    }
    final String probe;
    try {
      probe = jsonEncode({
        'schemaVersion': 1,
        'scope': 'project',
        'subjectId': 'probe-1',
        'revision': 1,
        'updatedAt': '2026-12-10T00:00:00.000Z',
        'value': valueJson,
        'extensions': <String, dynamic>{},
      });
    } on Object {
      // JsonUnsupportedObjectError (an Error) and friends: the probe
      // must never be the throw site for hostile in-memory values.
      return ProjectFileRejection(
        ProjectFileRejectionKind.wrongType,
        detail: 'value.settings',
      );
    }
    final parsed = StrictProjectFileParser.parseProject(probe);
    return parsed.isValid ? null : parsed.rejection;
  }

  /// Explicit JSON-encodability walk (wave-final A6/A20/B9): only
  /// `null`/bool/int/finite-double/String/List/`Map<String, …>`
  /// leaves are encodable. Cycles, shared sub-DAG revisits, nesting past
  /// [canonicalMaxDepth], non-String keys, non-finite doubles, and
  /// unpaired surrogates are all refused here — before `jsonEncode`
  /// or the canonical encoder can throw on them.
  static bool _isEncodableJsonDag(Object? value) {
    final seen = <int>{};
    bool walk(Object? node, int depth) {
      if (node == null || node is bool || node is int) return true;
      if (node is double) return node.isFinite;
      if (node is String) return !hasUnpairedSurrogate(node);
      if (depth > canonicalMaxDepth) return false;
      if (node is Map) {
        final id = identityHashCode(node);
        if (!seen.add(id)) return false;
        try {
          for (final entry in node.entries) {
            if (entry.key is! String) return false;
            if (hasUnpairedSurrogate(entry.key as String)) return false;
            if (!walk(entry.value, depth + 1)) return false;
          }
          return true;
        } finally {
          seen.remove(id);
        }
      }
      if (node is List) {
        final id = identityHashCode(node);
        if (!seen.add(id)) return false;
        try {
          for (final item in node) {
            if (!walk(item, depth + 1)) return false;
          }
          return true;
        } finally {
          seen.remove(id);
        }
      }
      // Object(), DateTime, Set, and every other non-JSON leaf type.
      return false;
    }

    return walk(value, 0);
  }
}
