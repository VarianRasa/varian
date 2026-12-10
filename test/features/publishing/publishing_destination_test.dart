import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/features/publishing/domain/published_snapshot.dart';
import 'package:varian/features/publishing/domain/publishing_destination.dart';

void main() {
  group('PublishingDestinationId', () {
    test('normalizes case and surrounding whitespace', () {
      expect(PublishingDestinationId.normalize('  Staging-1  '), 'staging-1');
      expect(
        PublishingDestinationId.validated('  Staging-1  ').value,
        'staging-1',
      );
    });

    test('accepts the production default and valid custom ids', () {
      expect(PublishingDestinationId.production.value, 'production');
      expect(PublishingDestinationId.tryParse('production'), isNotNull);
      expect(PublishingDestinationId.tryParse('staging'), isNotNull);
      expect(PublishingDestinationId.tryParse('a'), isNotNull);
      expect(PublishingDestinationId.tryParse('a' * 64), isNotNull);
      expect(PublishingDestinationId.tryParse('my-dest_1'), isNotNull);
    });

    test('returns a named failure for invalid ids instead of throwing', () {
      expect(
        PublishingDestinationId.tryParse(''),
        isA<PublishingDestinationParseFailure>().having(
          (f) => f.failure,
          'failure',
          PublishingDestinationFailure.empty,
        ),
      );
      expect(
        PublishingDestinationId.tryParse('Bad Space!'),
        isA<PublishingDestinationParseFailure>().having(
          (f) => f.failure,
          'failure',
          PublishingDestinationFailure.invalidCharacters,
        ),
      );
      expect(
        PublishingDestinationId.tryParse('a' * 65),
        isA<PublishingDestinationParseFailure>().having(
          (f) => f.failure,
          'failure',
          PublishingDestinationFailure.tooLong,
        ),
      );
      expect(
        PublishingDestinationId.tryParse('-leading-dash'),
        isA<PublishingDestinationParseFailure>().having(
          (f) => f.failure,
          'failure',
          PublishingDestinationFailure.invalidCharacters,
        ),
      );
    });

    test('equality and hash code are by normalized value', () {
      expect(
        PublishingDestinationId.validated('Staging'),
        PublishingDestinationId.validated('staging'),
      );
      expect(
        PublishingDestinationId.validated('staging').hashCode,
        PublishingDestinationId.validated('STAGING').hashCode,
      );
      expect(
        PublishingDestinationId.validated('staging'),
        isNot(PublishingDestinationId.validated('production')),
      );
    });

    test('offered destinations cannot exceed the per-project maximum', () {
      const max = PublishingDestinationLimits.maxDestinationsPerProject;
      expect(max, 10);

      final ten = [
        PublishingDestinationId.production,
        for (var i = 1; i < 10; i++)
          PublishingDestinationId.validated('custom-$i'),
      ];
      expect(ten.length, max);
      expect(
        PublishingDestinationLimits.validateOffered(ten),
        isNull,
        reason: 'exactly 10 destinations including production is accepted',
      );

      final eleven = [...ten, PublishingDestinationId.validated('custom-10')];
      expect(
        PublishingDestinationLimits.validateOffered(eleven),
        PublishingDestinationFailure.limitExceeded,
        reason: 'the 11th destination fails with a named reason',
      );
    });

    test('duplicate destinations are a named failure, not a silent merge', () {
      expect(
        PublishingDestinationLimits.validateOffered([
          PublishingDestinationId.production,
          PublishingDestinationId.validated('PRODUCTION'),
        ]),
        PublishingDestinationFailure.duplicate,
      );
    });
  });

  group('PublishedSnapshot destinationId', () {
    final document = CanvasDocument(
      projectId: 'publish-project',
      updatedAt: DateTime.utc(2026, 9, 11),
    );

    test('defaults to production when not specified', () {
      final snapshot = PublishedSnapshot.publish(
        document,
        publishedBy: 'owner',
        publishedAt: DateTime.utc(2026, 9, 11),
      );
      expect(snapshot.destinationId, PublishingDestinationId.production);
      expect(snapshot.destinationId.value, 'production');
    });

    test('legacy JSON without destinationId reads back as production', () {
      final snapshot = PublishedSnapshot.publish(
        document,
        id: 'legacy-1',
        publishedBy: 'owner',
        publishedAt: DateTime.utc(2026, 9, 11),
      );
      final legacy = Map<String, dynamic>.from(snapshot.toJson())
        ..remove('destinationId');
      final restored = PublishedSnapshot.fromJson(legacy);
      expect(restored.destinationId, PublishingDestinationId.production);
    });

    test('destinationId round-trips through toJson/fromJson', () {
      final staging = PublishingDestinationId.validated('staging');
      final snapshot = PublishedSnapshot.publish(
        document,
        id: 'staging-1',
        publishedBy: 'owner',
        destinationId: staging,
        publishedAt: DateTime.utc(2026, 9, 11),
      );
      expect(snapshot.toJson()['destinationId'], 'staging');
      expect(
        PublishedSnapshot.fromJson(snapshot.toJson()).destinationId,
        staging,
      );
    });

    test('present-but-malformed destinationId in JSON is rejected, '
        'never promoted to production', () {
      final snapshot = PublishedSnapshot.publish(
        document,
        publishedBy: 'owner',
        publishedAt: DateTime.utc(2026, 9, 11),
      );
      final corrupted = Map<String, dynamic>.from(snapshot.toJson())
        ..['destinationId'] = 'Not A Valid Id!';
      expect(
        () => PublishedSnapshot.fromJson(corrupted),
        throwsFormatException,
      );
    });

    test('destination does not change the content hash', () {
      final production = PublishedSnapshot.publish(
        document,
        id: 'same-id',
        publishedBy: 'owner',
        publishedAt: DateTime.utc(2026, 9, 11),
      );
      final staging = PublishedSnapshot.publish(
        document,
        id: 'same-id',
        publishedBy: 'owner',
        destinationId: PublishingDestinationId.validated('staging'),
        publishedAt: DateTime.utc(2026, 9, 11),
      );
      expect(staging.contentHash, production.contentHash);
    });

    test('a non-production snapshot can never look like production', () {
      final staging = PublishedSnapshot.publish(
        document,
        publishedBy: 'owner',
        destinationId: PublishingDestinationId.validated('staging'),
        publishedAt: DateTime.utc(2026, 9, 11),
      );
      expect(staging.destinationId.isProduction, isFalse);
      expect(PublishingDestinationId.production.isProduction, isTrue);
    });
  });
}
