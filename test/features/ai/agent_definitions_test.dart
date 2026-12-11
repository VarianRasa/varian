import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/ai/domain/agent_definitions.dart';

VarianAgentDefinition fixture({
  String slug = 'reviewer',
  String instructions = 'Review the canvas and report issues.',
  List<String> tools = const ['canvas_read', 'canvas_search'],
  VarianAgentMode mode = VarianAgentMode.ask,
}) => VarianAgentDefinition(
  slug: slug,
  name: 'Reviewer',
  description: 'Reviews canvas quality.',
  instructions: instructions,
  tools: tools,
  mode: mode,
);

void main() {
  group('generation', () {
    test('one definition renders both paired files deterministically', () {
      final definition = fixture(tools: ['canvas_search', 'canvas_read']);
      final files = generateAgentDefinitionFiles(definition);

      expect(files.claudePath, '.claude/agents/reviewer.md');
      expect(files.codexPath, '.codex/agents/reviewer.toml');
      expect(files.claudeContent, contains('name: Reviewer'));
      expect(files.claudeContent, contains('Review the canvas'));
      // Tools sorted in both renders (no drift between runtimes).
      expect(files.claudeContent, contains('canvas_read, canvas_search'));
      expect(files.codexContent, contains('"canvas_read", "canvas_search"'));
      expect(files.codexContent, contains('mode = "ask"'));

      final again = generateAgentDefinitionFiles(definition);
      expect(again.claudeContent, files.claudeContent);
      expect(again.codexContent, files.codexContent);
    });

    test('toml escaping keeps quotes and backslashes inside basic strings', () {
      final definition = fixture(instructions: 'Say "hi" \\ now\nline two.');
      final files = generateAgentDefinitionFiles(definition);
      expect(
        files.codexContent,
        contains(r'instructions = "Say \"hi\" \\ now\nline two."'),
      );
    });
  });

  group('validation', () {
    test('valid definition has no errors and fingerprints stably', () {
      final definition = fixture();
      expect(definition.validate(), isEmpty);
      expect(definition.fingerprint, definition.fingerprint);
      expect(definition.fingerprint.length, 64);
    });

    test('invalid slug, empty instructions, duplicate tools are named', () {
      final bad = VarianAgentDefinition(
        slug: '../escape',
        name: '',
        description: '',
        instructions: '',
        tools: const ['a', 'a'],
      );
      final errors = bad.validate();
      expect(errors.length, greaterThanOrEqualTo(4));
      expect(errors.join(' '), contains('slug'));
    });

    test('secret-shaped metadata keys are refused by name', () {
      final errors = fixture().validateMetadataKeys({
        'nested': {'apiKey': 'sk-live'},
      });
      expect(errors, hasLength(1));
      expect(errors.single, contains('apiKey'));
    });

    test('json round-trip preserves the fingerprint', () {
      final definition = fixture(mode: VarianAgentMode.readOnly);
      final restored = VarianAgentDefinition.fromJson(definition.toJson());
      expect(restored.fingerprint, definition.fingerprint);
      expect(restored.mode, VarianAgentMode.readOnly);
    });
  });

  group('trust before run', () {
    final at = DateTime.utc(2026, 12, 11);

    test('untrusted definition is denied by name', () {
      const trust = VarianAgentTrust();
      final decision = trust.decisionFor(fixture());
      expect(decision.allowed, isFalse);
      expect(decision.denial, VarianAgentRunDenial.untrustedDefinition);
    });

    test('trusted definition is allowed; an edit after trust is refused', () {
      var trust = const VarianAgentTrust().trust(fixture(), at: at);
      expect(trust.decisionFor(fixture()).allowed, isTrue);

      final edited = fixture(instructions: 'Now do something else.');
      final decision = trust.decisionFor(edited);
      expect(decision.allowed, isFalse);
      expect(decision.denial, VarianAgentRunDenial.changedSinceTrust);

      // Re-trust the edited definition: allowed again.
      trust = trust.trust(edited, at: at);
      expect(trust.decisionFor(edited).allowed, isTrue);
    });

    test('blocked slug is denied even when fingerprint matches history', () {
      var trust = const VarianAgentTrust().trust(fixture(), at: at);
      trust = trust.block('reviewer', at: at);
      final decision = trust.decisionFor(fixture());
      expect(decision.denial, VarianAgentRunDenial.explicitlyBlocked);
    });

    test('invalid definition is denied as invalid, never allowed', () {
      final trust = const VarianAgentTrust().trust(
        VarianAgentDefinition(
          slug: 'broken',
          name: 'Broken',
          description: 'Broken one.',
          instructions: '',
        ),
        at: at,
      );
      final decision = trust.decisionFor(
        VarianAgentDefinition(
          slug: 'broken',
          name: 'Broken',
          description: 'Broken one.',
          instructions: '',
        ),
      );
      expect(decision.allowed, isFalse);
      expect(decision.denial, VarianAgentRunDenial.invalidDefinition);
      expect(trust.ledger.map((e) => e.event), contains('trusted'));
    });

    test('run decisions append to the ledger and json round-trips', () {
      var trust = const VarianAgentTrust().trust(fixture(), at: at);
      final allowed = trust.decisionFor(fixture());
      trust = trust.recordRun(allowed, 'reviewer', at: at);
      final denied = trust.decisionFor(fixture(slug: 'other'));
      trust = trust.recordRun(denied, 'other', at: at);

      expect(trust.ledger.map((e) => e.event), [
        'trusted',
        'runAllowed',
        'runDenied',
      ]);
      expect(trust.ledger.last.denialName, 'untrustedDefinition');

      final restored = VarianAgentTrust.fromJson(trust.toJson());
      expect(restored.trustedFingerprints, trust.trustedFingerprints);
      expect(restored.ledger, hasLength(3));
      expect(restored.ledger.first.fingerprint, fixture().fingerprint);
    });
  });
}
