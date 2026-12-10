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

  /// A JSON object repeated a key (items 7/15): decoding would collapse
  /// it last-wins, so the strict path rejects it by name instead.
  duplicateKey,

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

/// Sanitizes a rejection [detail] at construction (item 6): strips
/// control characters (C0/C1/DEL), collapses whitespace runs, and caps
/// the result at 64 characters so a hostile key/scope can never inject
/// log or terminal control sequences through a rendered detail.
///
/// Wave-final C: EVERY unpaired surrogate code unit in the whole
/// string is dropped — not only a high surrogate at cut position 63.
/// A lone low surrogate at the cut, a lone surrogate mid-string, and
/// a lone surrogate in a short (<=64) detail all previously survived
/// verbatim. The scan walks UTF-16 code units once: valid pairs pass
/// through untouched, every unpaired high/low unit is removed, then
/// the existing control-strip / collapse / 64-cap applies, and the
/// cut itself re-checks for a split pair at the boundary.
String sanitizeRejectionDetail(String detail) {
  final wellFormed = _dropUnpairedSurrogates(detail);
  final stripped = wellFormed.replaceAll(RegExp(r'[\x00-\x1F\x7F-\x9F]'), ' ');
  final collapsed = stripped.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (collapsed.length <= 64) return collapsed;
  // Item 6 detail: cut on a CODE-POINT boundary, never mid-pair. A
  // naive UTF-16 substring(0, 64) can split a surrogate pair and
  // leave a lone surrogate at the tail of the rendered detail.
  var end = 64;
  final unit = collapsed.codeUnitAt(end - 1);
  if (unit >= 0xD800 && unit <= 0xDBFF) {
    // Position 63 is a high surrogate: drop it rather than emit a
    // dangling half-pair.
    end -= 1;
  }
  return collapsed.substring(0, end);
}

/// Removes every unpaired surrogate code unit from [value]
/// (wave-final C): a high surrogate not followed by a low surrogate
/// and a low surrogate not preceded by one are both dropped; valid
/// pairs (astral characters) pass through byte-identical.
String _dropUnpairedSurrogates(String value) {
  final units = value.codeUnits;
  final out = <int>[];
  var removedAny = false;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      if (i + 1 < units.length &&
          units[i + 1] >= 0xDC00 &&
          units[i + 1] <= 0xDFFF) {
        out
          ..add(unit)
          ..add(units[i + 1]);
        i++;
      } else {
        removedAny = true;
      }
    } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
      removedAny = true;
    } else {
      out.add(unit);
    }
  }
  if (!removedAny) return value;
  return String.fromCharCodes(out);
}

/// One named rejection of a strict parse.
class ProjectFileRejection {
  final ProjectFileRejectionKind kind;

  /// The offending key or field name, when applicable. Always sanitized
  /// at construction (item 6): control characters stripped, length capped.
  final String? detail;

  ProjectFileRejection(this.kind, {String? detail})
    : detail = detail == null ? null : sanitizeRejectionDetail(detail);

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

  /// Converts a result over one value type to another with the same
  /// verdict — used by the path-routed parser entry point so the
  /// service works over `dynamic` envelopes without unsafe casts.
  factory StrictParseResult.fromOther(StrictParseResult<dynamic> other) =>
      StrictParseResult<T>._(
        envelope: other.envelope as SettingsEnvelope<T>?,
        rejection: other.rejection,
      );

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
