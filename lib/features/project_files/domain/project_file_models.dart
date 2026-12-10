import '../../settings/domain/settings_models.dart';

/// Named rejection reasons for a strict project file (spec §3.2).
///
/// Every rejection is a value: callers render [ProjectFileRejection.detail]
/// or map [ProjectFileRejection.kind] to an exit code instead of catching
/// exceptions. Distinct kinds matter because the CLI exit-code table
/// (§3.3) maps parser rejections to code 2 with the reason printed.
enum ProjectFileRejectionKind {
  /// The document is valid JSON but not a JSON object.
  notAnObject,

  /// The document is not valid JSON at all.
  malformedJson,

  /// A top-level key outside the seven envelope fields was present.
  unknownTopLevelKey,

  /// A key inside `value` outside the file kind's schema was present.
  unknownValueKey,

  /// `schemaVersion` is newer than this build supports (or below 1).
  unsupportedVersion,

  /// A field has the wrong JSON type (checked before value rules).
  wrongType,

  /// A required field is absent or blank.
  missingField,

  /// `scope` does not match the file kind's required scope.
  scopeMismatch,

  /// A key looks like secret material (token/secret/password/apiKey/
  /// credential motif). Defense-in-depth above unknown-key rejection.
  secretMotif,

  /// The raw source exceeds the per-file size limit.
  tooLarge,
}

/// One named rejection of a strict parse.
class ProjectFileRejection {
  final ProjectFileRejectionKind kind;

  /// The offending key or field name, when applicable.
  final String? detail;

  const ProjectFileRejection(this.kind, {this.detail});

  @override
  String toString() =>
      'ProjectFileRejection(${kind.name}${detail == null ? '' : ', $detail'})';
}

/// Result of a strict parse: exactly one of envelope / rejection.
class StrictParseResult<T> {
  final SettingsEnvelope<T>? envelope;
  final ProjectFileRejection? rejection;

  const StrictParseResult._({this.envelope, this.rejection});

  factory StrictParseResult.valid(SettingsEnvelope<T> envelope) =>
      StrictParseResult<T>._(envelope: envelope);

  factory StrictParseResult.rejected(ProjectFileRejection rejection) =>
      StrictParseResult<T>._(rejection: rejection);

  bool get isValid => envelope != null;
}

/// Parsed `value` of `.varian/project.json` (spec §6.2).
///
/// [settings] holds only registered project-scope settings keys declared
/// by the parser's schema; unknown keys are rejected, never copied.
class ProjectFileValue {
  final String name;
  final Map<String, dynamic> settings;

  const ProjectFileValue({required this.name, this.settings = const {}});

  Map<String, dynamic> toJson() => {
    'name': name,
    'settings': Map<String, dynamic>.from(settings),
  };
}

/// Parsed `value` of `.varian/roles.json` (spec §6.4, task 9):
/// built-in role references + feature grants per role. Membership is
/// never part of this value.
class RolesFileValue {
  /// role name -> feature keys (built-in roles only, parser-enforced).
  final Map<String, List<String>> grantsByRole;

  const RolesFileValue({required this.grantsByRole});

  Map<String, dynamic> toJson() => {
    'roles': {
      for (final entry in grantsByRole.entries)
        entry.key: {'features': List<String>.from(entry.value)},
    },
  };
}

/// An upcaster transforms a parsed-but-older schema document into the
/// current schema before strict validation of `value`. The chain is
/// deliberately empty for v1 and exists so a future v2 does not need a
/// second parser; a document newer than supported is always rejected.
typedef ProjectFileUpcaster =
    Map<String, dynamic> Function(Map<String, dynamic> document);

/// Registered upcasters keyed by the version they upgrade FROM.
const Map<int, ProjectFileUpcaster> projectFileUpcasters = {};
