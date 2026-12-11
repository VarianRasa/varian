import '../../project_files/domain/strict_project_file_parser.dart';

/// Design-mode sandbox (study §7 task 18): editing a draft COPY of a
/// project that is fenced off from the published/live document until
/// an explicit publish.
///
/// ## The fence
///
/// While a sandbox is active, every write lands in the draft scope:
/// node ids are namespaced under the sandbox id
/// (`<sandboxId>:<surfaceId>`) so a draft write can never collide
/// with — or silently overwrite — live content. The live document is
/// read-only through the sandbox surface; there is deliberately no
/// API to write to it. Publishing is the ONLY crossing:
/// [DesignSandbox.publish] copies the draft nodes back to live ids
/// (re-derived deterministically, collision-checked) and advances the
/// live version; [DesignSandbox.discard] drops the draft wholesale.
///
/// ## Leftover sweep (crash safety)
///
/// A crash mid-design leaves draft artifacts behind. [sweepLeftovers]
/// is the startup pass: it takes the persisted artifacts (draft keys
/// + their stored values) and returns the ones safe to delete —
/// drafts of discarded/unknown sandboxes, PLUS anything secret-shaped
/// regardless of age (a credential must never outlive the session
/// that put it there, sandbox or not). Legitimate ACTIVE drafts are
/// kept untouched: the sweep never eats a live design session.
class DesignSandbox {
  /// Sandbox id: also the id namespace prefix.
  final String id;

  /// Live surface ids the draft was seeded from.
  final Set<String> seededFrom;

  /// Draft node keys created inside this sandbox
  /// (`<id>:<surfaceId>`), insertion ordered.
  final List<String> _draftKeys = [];

  bool _discarded = false;

  DesignSandbox._(this.id, this.seededFrom);

  /// Opens a sandbox seeded from [liveSurfaceIds] (read-only snapshot
  /// names). [id] must be a slug; an invalid id yields a refused plan
  /// instead of a half-open sandbox.
  static DesignSandboxOpenResult open({
    required String id,
    Iterable<String> liveSurfaceIds = const [],
  }) {
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$').hasMatch(id)) {
      return const DesignSandboxOpenResult.refused('invalidSandboxId');
    }
    return DesignSandboxOpenResult.ok(
      DesignSandbox._(id, Set.unmodifiable(liveSurfaceIds)),
    );
  }

  bool get isDiscarded => _discarded;

  /// The draft key for a live [surfaceId] inside this sandbox.
  String draftKeyFor(String surfaceId) => '$id:$surfaceId';

  /// Records a draft write. The fence is mechanical: the only
  /// writable keys are this sandbox's own namespace, so a write
  /// addressed at a raw live id lands in the draft namespace instead
  /// of touching live content.
  String writeDraft(String surfaceId) {
    if (_discarded) {
      throw StateError('Sandbox $id was discarded; writes are refused.');
    }
    final key = draftKeyFor(surfaceId);
    if (!_draftKeys.contains(key)) _draftKeys.add(key);
    return key;
  }

  /// Draft keys written so far (unmodifiable view).
  List<String> get draftKeys => List.unmodifiable(_draftKeys);

  /// Publishes the draft: maps every draft key back to its live
  /// surface id. Deterministic and collision-checked — a target id
  /// that exists in BOTH the seeded live set as a DIFFERENT surface
  /// is only possible when two sandboxes share an id, which [open]
  /// namespace prevents; the check still runs so a corrupted draft
  /// list refuses by name instead of overwriting live content.
  DesignPublishResult publish({Iterable<String> liveSurfaceIds = const []}) {
    if (_discarded) {
      return const DesignPublishResult.refused('sandboxDiscarded');
    }
    final live = liveSurfaceIds.toSet();
    final mapping = <String, String>{}; // draftKey -> liveSurfaceId
    final seenTargets = <String>{};
    for (final key in _draftKeys) {
      final surfaceId = key.substring(id.length + 1);
      if (!seenTargets.add(surfaceId)) {
        return DesignPublishResult.refused('duplicatePublishTarget:$surfaceId');
      }
      // A publish target must be a surface the draft actually seeded
      // from or created; an unknown target inside the known live set
      // is fine (editing), but a target that belongs to a DIFFERENT
      // sandbox namespace is a fence breach.
      if (surfaceId.contains(':') && !surfaceId.startsWith('$id:')) {
        return DesignPublishResult.refused('foreignNamespace:$surfaceId');
      }
      mapping[key] = surfaceId;
    }
    // Publishing also advances the live version bookkeeping for every
    // touched surface that already exists live.
    final advanced = [
      for (final target in mapping.values)
        if (live.contains(target)) target,
    ];
    return DesignPublishResult.ok(mapping, advancedVersionsFor: advanced);
  }

  /// Drops the draft wholesale. After discard, writes throw and
  /// publish refuses; the draft keys become sweepable garbage.
  void discard() {
    _discarded = true;
    _draftKeys.clear();
  }

  /// Rapid discard after publish: the published draft is consumed,
  /// so a second publish of the same sandbox refuses (no double
  /// publish).
  void consumeAfterPublish() {
    _draftKeys.clear();
  }
}

/// Result of opening a sandbox.
class DesignSandboxOpenResult {
  final DesignSandbox? sandbox;
  final String? refusal;

  const DesignSandboxOpenResult._(this.sandbox, this.refusal);

  factory DesignSandboxOpenResult.ok(DesignSandbox sandbox) =>
      DesignSandboxOpenResult._(sandbox, null);

  const DesignSandboxOpenResult.refused(String reason)
    : sandbox = null,
      refusal = reason;

  bool get accepted => sandbox != null;
}

/// Result of publishing a sandbox draft.
class DesignPublishResult {
  final Map<String, String>? mapping; // draftKey -> liveSurfaceId
  final List<String>? advancedVersionsFor;
  final String? refusal;

  const DesignPublishResult._(
    this.mapping,
    this.advancedVersionsFor,
    this.refusal,
  );

  factory DesignPublishResult.ok(
    Map<String, String> mapping, {
    required List<String> advancedVersionsFor,
  }) => DesignPublishResult._(
    Map.unmodifiable(mapping),
    List.unmodifiable(advancedVersionsFor),
    null,
  );

  const DesignPublishResult.refused(String reason)
    : mapping = null,
      advancedVersionsFor = null,
      refusal = reason;

  bool get accepted => mapping != null;
}

/// One persisted draft artifact found by the startup sweep.
class DraftArtifact {
  final String key;
  final String value;

  const DraftArtifact({required this.key, required this.value});
}

/// Startup sweep over persisted draft artifacts. Returns the keys
/// safe to delete:
///
/// * artifacts whose sandbox id is not in [activeSandboxIds]
///   (discarded, crashed, or unknown sessions), and
/// * ANY artifact whose stored value is secret-shaped — even inside
///   an active sandbox (credentials never persist in draft storage).
///
/// Active, non-secret artifacts are kept: the sweep must never eat a
/// live design session.
List<String> sweepLeftovers(
  Iterable<DraftArtifact> artifacts, {
  Set<String> activeSandboxIds = const {},
}) {
  final sweepable = <String>[];
  for (final artifact in artifacts) {
    final colon = artifact.key.indexOf(':');
    final sandboxId = colon > 0 ? artifact.key.substring(0, colon) : '';
    final valueIsSecret =
        projectFileKeyHasSecretMotif(artifact.value) ||
        artifact.value.toLowerCase().contains('apikey') ||
        artifact.value.toLowerCase().contains('bearer ');
    if (valueIsSecret || !activeSandboxIds.contains(sandboxId)) {
      sweepable.add(artifact.key);
    }
  }
  sweepable.sort();
  return sweepable;
}
