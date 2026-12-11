import '../../project_files/domain/canonical_json.dart';
import '../../project_files/domain/strict_project_file_parser.dart';

/// Paired agent definitions (study §7 task 14, Stacki ACP discipline):
/// ONE source definition generates BOTH the Claude Code subagent file
/// (`.claude/agents/<name>.md`) and the Codex agent file
/// (`.codex/agents/<name>.toml`), so the two runtimes never drift.
///
/// ## Trust model (the security core)
///
/// A generated definition is never runnable by virtue of existing on
/// disk. [VarianAgentTrust] records the canonical fingerprint of each
/// trusted definition; [VarianAgentTrust.decisionFor] allows a run
/// only when the CURRENT definition fingerprints exactly to the trusted
/// value. Editing instructions, tools, or mode after trust changes the
/// fingerprint and the next run is refused by name
/// (`changedSinceTrust`) until a human re-trusts — the same
/// compare-then-confirm discipline as the roles mirror.
///
/// ## Secrets
///
/// A definition carries NO credentials: no environment map, no API keys.
/// Credentials stay in each agent runtime's own configuration. A
/// metadata map that mentions a secret-shaped key is refused via the
/// shared [projectFileKeyHasSecretMotif] scan (single motif source).
///
/// ## Mode
///
/// The default mode is [VarianAgentMode.ask]: the runtime broker asks
/// before mutations. `readOnly` and `editAutomatically` are explicit
/// opt-ins recorded in the definition (and therefore in its fingerprint).
enum VarianAgentMode { ask, readOnly, editAutomatically }

extension VarianAgentModeName on VarianAgentMode {
  String get wireName => switch (this) {
    VarianAgentMode.ask => 'ask',
    VarianAgentMode.readOnly => 'read-only',
    VarianAgentMode.editAutomatically => 'edit-automatically',
  };

  static VarianAgentMode? fromWireName(String? value) => switch (value) {
    'ask' => VarianAgentMode.ask,
    'read-only' => VarianAgentMode.readOnly,
    'edit-automatically' => VarianAgentMode.editAutomatically,
    _ => null,
  };
}

/// Maximum instructions length (chars) for one agent definition.
const int varianAgentMaxInstructionsLength = 20000;

/// Maximum declared tools per definition.
const int varianAgentMaxTools = 64;

/// Agent slug: the filename stem for both paired files.
final RegExp _slugPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$');

final RegExp _toolNamePattern = RegExp(r'^[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}$');

/// One paired agent definition — the single source both files render
/// from. Pure value: generation is deterministic (sorted tools,
/// canonical fingerprint), so two renders of the same definition are
/// byte-identical.
class VarianAgentDefinition {
  /// Slug used as the filename stem (`<slug>.md` / `<slug>.toml`).
  final String slug;
  final String name;
  final String description;
  final String instructions;
  final List<String> tools;
  final VarianAgentMode mode;

  const VarianAgentDefinition({
    required this.slug,
    required this.name,
    required this.description,
    required this.instructions,
    this.tools = const [],
    this.mode = VarianAgentMode.ask,
  });

  List<String> validate() {
    final errors = <String>[];
    if (!_slugPattern.hasMatch(slug)) {
      errors.add('Agent slug is invalid.');
    }
    if (name.trim().isEmpty || name.length > 200) {
      errors.add('Agent name must be 1-200 characters.');
    }
    if (description.trim().isEmpty || description.length > 1000) {
      errors.add('Agent description must be 1-1000 characters.');
    }
    if (instructions.trim().isEmpty) {
      errors.add('Agent instructions are required.');
    }
    if (instructions.length > varianAgentMaxInstructionsLength) {
      errors.add(
        'Agent instructions exceed $varianAgentMaxInstructionsLength '
        'characters.',
      );
    }
    if (hasUnpairedSurrogate(instructions) ||
        hasUnpairedSurrogate(name) ||
        hasUnpairedSurrogate(description)) {
      errors.add('Agent text contains unpaired surrogates.');
    }
    if (tools.length > varianAgentMaxTools) {
      errors.add('Agent declares more than $varianAgentMaxTools tools.');
    }
    if (tools.any((tool) => !_toolNamePattern.hasMatch(tool))) {
      errors.add('Agent tool names are invalid.');
    }
    if (tools.toSet().length != tools.length) {
      errors.add('Agent tool names must be unique.');
    }
    return errors;
  }

  /// Refuses secret-shaped metadata keys (single motif source shared
  /// with the strict project-file parser).
  List<String> validateMetadataKeys(Map<String, dynamic> metadata) {
    final errors = <String>[];
    void walk(Object? value, String path) {
      if (value is Map) {
        for (final entry in value.entries) {
          final key = entry.key.toString();
          if (projectFileKeyHasSecretMotif(key)) {
            errors.add('Secret-shaped key refused: $path.$key');
          }
          walk(entry.value, '$path.$key');
        }
      } else if (value is List) {
        for (var i = 0; i < value.length; i++) {
          walk(value[i], '$path[$i]');
        }
      }
    }

    walk(metadata, 'metadata');
    return errors;
  }

  Map<String, dynamic> toCanonicalJson() => {
    'slug': slug,
    'name': name,
    'description': description,
    'instructions': instructions,
    'tools': [...tools]..sort(),
    'mode': mode.wireName,
  };

  /// Canonical SHA-256 fingerprint (same frozen rules as project files:
  /// code-point key order, parsed-value hashing).
  String get fingerprint => canonicalFingerprint(toCanonicalJson());

  Map<String, dynamic> toJson() => {
    'slug': slug,
    'name': name,
    'description': description,
    'instructions': instructions,
    'tools': tools,
    'mode': mode.wireName,
  };

  factory VarianAgentDefinition.fromJson(Map<String, dynamic> json) {
    return VarianAgentDefinition(
      slug: json['slug']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      instructions: json['instructions']?.toString() ?? '',
      tools: [
        for (final tool in (json['tools'] as List<dynamic>? ?? const []))
          tool.toString(),
      ],
      mode:
          VarianAgentModeName.fromWireName(json['mode']?.toString()) ??
          VarianAgentMode.ask,
    );
  }

  VarianAgentDefinition copyWith({
    String? name,
    String? description,
    String? instructions,
    List<String>? tools,
    VarianAgentMode? mode,
  }) => VarianAgentDefinition(
    slug: slug,
    name: name ?? this.name,
    description: description ?? this.description,
    instructions: instructions ?? this.instructions,
    tools: tools ?? this.tools,
    mode: mode ?? this.mode,
  );
}

/// The two paired file payloads for one definition.
class VarianAgentFiles {
  final String claudePath;
  final String claudeContent;
  final String codexPath;
  final String codexContent;

  const VarianAgentFiles({
    required this.claudePath,
    required this.claudeContent,
    required this.codexPath,
    required this.codexContent,
  });
}

/// Renders the paired files. Assumes [VarianAgentDefinition.validate]
/// is empty (callers surface validation errors first); rendering never
/// throws on validated input.
VarianAgentFiles generateAgentDefinitionFiles(
  VarianAgentDefinition definition,
) {
  final sortedTools = [...definition.tools]..sort();
  return VarianAgentFiles(
    claudePath: '.claude/agents/${definition.slug}.md',
    claudeContent: _renderClaude(definition, sortedTools),
    codexPath: '.codex/agents/${definition.slug}.toml',
    codexContent: _renderCodex(definition, sortedTools),
  );
}

String _renderClaude(VarianAgentDefinition definition, List<String> tools) {
  final frontmatter = [
    '---',
    'name: ${definition.name}',
    'description: ${definition.description}',
    if (tools.isNotEmpty) 'tools: ${tools.join(', ')}',
    '---',
  ].join('\n');
  return '$frontmatter\n\n${definition.instructions.trim()}\n';
}

String _tomlBasicString(String value) {
  final buffer = StringBuffer('"');
  for (final rune in value.runes) {
    switch (rune) {
      case 0x22: // "
        buffer.write(r'\"');
      case 0x5C: // \
        buffer.write(r'\\');
      case 0x08:
        buffer.write(r'\b');
      case 0x09:
        buffer.write(r'\t');
      case 0x0A:
        buffer.write(r'\n');
      case 0x0C:
        buffer.write(r'\f');
      case 0x0D:
        buffer.write(r'\r');
      default:
        if (rune < 0x20 || rune == 0x7F) {
          buffer.write('\\u${rune.toRadixString(16).padLeft(4, '0')}');
        } else {
          buffer.writeCharCode(rune);
        }
    }
  }
  buffer.write('"');
  return buffer.toString();
}

String _renderCodex(VarianAgentDefinition definition, List<String> tools) {
  final lines = <String>[
    'name = ${_tomlBasicString(definition.name)}',
    'description = ${_tomlBasicString(definition.description)}',
    'mode = ${_tomlBasicString(definition.mode.wireName)}',
    'instructions = ${_tomlBasicString(definition.instructions.trim())}',
  ];
  if (tools.isNotEmpty) {
    final rendered = tools.map(_tomlBasicString).join(', ');
    lines.add('tools = [$rendered]');
  }
  return '${lines.join('\n')}\n';
}

/// Why a run was allowed or refused. Named values only — a refusal is
/// data the caller shows, never a throw and never a silent no-op.
enum VarianAgentRunDenial {
  /// No trust record exists for this slug.
  untrustedDefinition,

  /// A trust record exists, but the definition changed since.
  changedSinceTrust,

  /// The definition was explicitly blocked.
  explicitlyBlocked,

  /// The definition itself is invalid.
  invalidDefinition,
}

/// Result of a trust check.
class VarianAgentRunDecision {
  final bool allowed;
  final VarianAgentRunDenial? denial;
  final String fingerprint;

  const VarianAgentRunDecision({
    required this.allowed,
    this.denial,
    required this.fingerprint,
  });

  const VarianAgentRunDecision.denied(this.denial, this.fingerprint)
    : allowed = false;
}

/// One ledger entry: every trust/block/run decision is recorded with
/// the fingerprint it decided on, so a later audit can replay exactly
/// what was trusted at any moment.
class VarianAgentLedgerEntry {
  final String slug;
  final String fingerprint;
  final String
  event; // 'trusted' | 'blocked' | 'unblocked' | 'runAllowed' | 'runDenied'
  final String? denialName;
  final DateTime at;

  const VarianAgentLedgerEntry({
    required this.slug,
    required this.fingerprint,
    required this.event,
    this.denialName,
    required this.at,
  });

  Map<String, dynamic> toJson() => {
    'slug': slug,
    'fingerprint': fingerprint,
    'event': event,
    if (denialName != null) 'denial': denialName,
    'at': at.toUtc().toIso8601String(),
  };

  factory VarianAgentLedgerEntry.fromJson(Map<String, dynamic> json) {
    return VarianAgentLedgerEntry(
      slug: json['slug']?.toString() ?? '',
      fingerprint: json['fingerprint']?.toString() ?? '',
      event: json['event']?.toString() ?? '',
      denialName: json['denial']?.toString(),
      at: DateTime.tryParse(json['at']?.toString() ?? '') ?? DateTime.utc(1970),
    );
  }
}

/// Trust-before-run state + change ledger for paired agent definitions.
///
/// Persisting [trustedFingerprints]/[blockedSlugs]/[ledger] is the
/// caller's job (project settings with review-before-write); this
/// class is the pure decision core.
class VarianAgentTrust {
  final Map<String, String> trustedFingerprints;
  final Set<String> blockedSlugs;
  final List<VarianAgentLedgerEntry> ledger;

  const VarianAgentTrust({
    this.trustedFingerprints = const {},
    this.blockedSlugs = const {},
    this.ledger = const [],
  });

  VarianAgentRunDecision decisionFor(VarianAgentDefinition definition) {
    final fingerprint = definition.fingerprint;
    if (definition.validate().isNotEmpty) {
      return VarianAgentRunDecision.denied(
        VarianAgentRunDenial.invalidDefinition,
        fingerprint,
      );
    }
    if (blockedSlugs.contains(definition.slug)) {
      return VarianAgentRunDecision.denied(
        VarianAgentRunDenial.explicitlyBlocked,
        fingerprint,
      );
    }
    final trusted = trustedFingerprints[definition.slug];
    if (trusted == null) {
      return VarianAgentRunDecision.denied(
        VarianAgentRunDenial.untrustedDefinition,
        fingerprint,
      );
    }
    if (trusted != fingerprint) {
      return VarianAgentRunDecision.denied(
        VarianAgentRunDenial.changedSinceTrust,
        fingerprint,
      );
    }
    return VarianAgentRunDecision(allowed: true, fingerprint: fingerprint);
  }

  /// Trusts the CURRENT definition (records its fingerprint). Any
  /// earlier trust for the slug is replaced.
  VarianAgentTrust trust(VarianAgentDefinition definition, {DateTime? at}) {
    final stamp = at ?? DateTime.now().toUtc();
    return VarianAgentTrust(
      trustedFingerprints: {
        ...trustedFingerprints,
        definition.slug: definition.fingerprint,
      },
      blockedSlugs: {...blockedSlugs}..remove(definition.slug),
      ledger: [
        ...ledger,
        VarianAgentLedgerEntry(
          slug: definition.slug,
          fingerprint: definition.fingerprint,
          event: 'trusted',
          at: stamp,
        ),
      ],
    );
  }

  /// Blocks a slug outright (overrides any trust record).
  VarianAgentTrust block(String slug, {DateTime? at}) {
    final stamp = at ?? DateTime.now().toUtc();
    final known = trustedFingerprints[slug] ?? '';
    return VarianAgentTrust(
      trustedFingerprints: Map.of(trustedFingerprints)..remove(slug),
      blockedSlugs: {...blockedSlugs, slug},
      ledger: [
        ...ledger,
        VarianAgentLedgerEntry(
          slug: slug,
          fingerprint: known,
          event: 'blocked',
          at: stamp,
        ),
      ],
    );
  }

  /// Records a run attempt decision (allowed or denied) in the ledger.
  VarianAgentTrust recordRun(
    VarianAgentRunDecision decision,
    String slug, {
    DateTime? at,
  }) {
    final stamp = at ?? DateTime.now().toUtc();
    return VarianAgentTrust(
      trustedFingerprints: trustedFingerprints,
      blockedSlugs: blockedSlugs,
      ledger: [
        ...ledger,
        VarianAgentLedgerEntry(
          slug: slug,
          fingerprint: decision.fingerprint,
          event: decision.allowed ? 'runAllowed' : 'runDenied',
          denialName: decision.denial?.name,
          at: stamp,
        ),
      ],
    );
  }

  Map<String, dynamic> toJson() => {
    'trustedFingerprints': trustedFingerprints,
    'blockedSlugs': blockedSlugs.toList()..sort(),
    'ledger': [for (final entry in ledger) entry.toJson()],
  };

  factory VarianAgentTrust.fromJson(Map<String, dynamic> json) {
    final trustedRaw = json['trustedFingerprints'];
    final blockedRaw = json['blockedSlugs'];
    final ledgerRaw = json['ledger'];
    return VarianAgentTrust(
      trustedFingerprints: {
        if (trustedRaw is Map)
          for (final entry in trustedRaw.entries)
            entry.key.toString(): entry.value.toString(),
      },
      blockedSlugs: {
        if (blockedRaw is List)
          for (final slug in blockedRaw) slug.toString(),
      },
      ledger: [
        if (ledgerRaw is List)
          for (final entry in ledgerRaw)
            if (entry is Map)
              VarianAgentLedgerEntry.fromJson(
                entry.map((k, v) => MapEntry(k.toString(), v)),
              ),
      ],
    );
  }
}
