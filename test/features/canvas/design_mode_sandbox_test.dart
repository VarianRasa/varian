import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/canvas/domain/design_mode_sandbox.dart';

void main() {
  group('fence', () {
    test('draft writes land in the sandbox namespace, never live ids', () {
      final opened = DesignSandbox.open(
        id: 'design-1',
        liveSurfaceIds: ['home'],
      );
      expect(opened.accepted, isTrue);
      final sandbox = opened.sandbox!;

      final key = sandbox.writeDraft('home');
      expect(key, 'design-1:home');
      expect(sandbox.draftKeys, ['design-1:home']);
      // Idempotent: writing the same surface twice keeps one key.
      sandbox.writeDraft('home');
      expect(sandbox.draftKeys, hasLength(1));
    });

    test('invalid sandbox id is a named refusal', () {
      final opened = DesignSandbox.open(id: '../escape');
      expect(opened.accepted, isFalse);
      expect(opened.refusal, 'invalidSandboxId');
    });

    test('writes after discard throw (fence stays shut)', () {
      final sandbox = DesignSandbox.open(id: 'design-1').sandbox!;
      sandbox.discard();
      expect(() => sandbox.writeDraft('home'), throwsStateError);
      expect(sandbox.publish().refusal, 'sandboxDiscarded');
    });
  });

  group('publish', () {
    test('publish maps draft keys back to live ids and advances versions', () {
      final sandbox = DesignSandbox.open(
        id: 'design-1',
        liveSurfaceIds: ['home', 'about'],
      ).sandbox!;
      sandbox.writeDraft('home');
      sandbox.writeDraft('new-page');

      final result = sandbox.publish(liveSurfaceIds: ['home', 'about']);
      expect(result.accepted, isTrue, reason: result.refusal);
      expect(result.mapping, {
        'design-1:home': 'home',
        'design-1:new-page': 'new-page',
      });
      expect(result.advancedVersionsFor, ['home']);
    });

    test('publishing twice after consume does not re-map (draft consumed)', () {
      final sandbox = DesignSandbox.open(id: 'design-1').sandbox!;
      sandbox.writeDraft('home');
      final first = sandbox.publish();
      expect(first.accepted, isTrue);
      sandbox.consumeAfterPublish();
      final second = sandbox.publish();
      expect(second.accepted, isTrue);
      expect(second.mapping, isEmpty);
    });

    test('foreign-namespace surface is refused by name', () {
      final sandbox = DesignSandbox.open(id: 'design-1').sandbox!;
      sandbox.writeDraft('other-9:home');
      final result = sandbox.publish();
      expect(result.accepted, isFalse);
      expect(result.refusal, contains('foreignNamespace'));
    });
  });

  group('leftover sweep', () {
    test('crashed-session artifacts are sweepable; active drafts kept', () {
      const artifacts = [
        DraftArtifact(key: 'design-1:home', value: 'node payload'),
        DraftArtifact(key: 'design-2:home', value: 'node payload'),
        DraftArtifact(key: 'legacy:scratch', value: 'junk'),
      ];
      final swept = sweepLeftovers(artifacts, activeSandboxIds: {'design-1'});
      expect(swept, ['design-2:home', 'legacy:scratch']);
    });

    test('secret-shaped values are swept even inside an active sandbox', () {
      const artifacts = [
        DraftArtifact(key: 'design-1:token', value: 'apiKey=sk-live'),
        DraftArtifact(key: 'design-1:home', value: 'plain node'),
      ];
      final swept = sweepLeftovers(artifacts, activeSandboxIds: {'design-1'});
      expect(swept, ['design-1:token']);
    });

    test('discarded sandbox artifacts are all sweepable', () {
      final sandbox = DesignSandbox.open(id: 'gone').sandbox!;
      sandbox.writeDraft('home');
      sandbox.writeDraft('about');
      final keys = sandbox.draftKeys;
      sandbox.discard();

      final artifacts = [
        for (final k in keys) DraftArtifact(key: k, value: 'v'),
      ];
      final swept = sweepLeftovers(artifacts); // no active sandboxes
      expect(swept, containsAll(['gone:home', 'gone:about']));
    });
  });
}
