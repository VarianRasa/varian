import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/features/publishing/domain/published_snapshot.dart';
import 'package:varian/features/publishing/domain/publish_failure.dart';
import 'package:varian/features/publishing/domain/publishing_destination.dart';

void main() {
  group('PublishFailureKind.fromServerError', () {
    PostgrestException pg(String message, {String code = '42501'}) =>
        PostgrestException(message: message, code: code);

    test('maps the owner check to notOwner', () {
      expect(
        PublishFailureKind.fromServerError(
          pg('Only the project owner can publish a canvas snapshot'),
        ),
        PublishFailureKind.notOwner,
      );
    });

    test('maps destination limit and invalid destination messages', () {
      expect(
        PublishFailureKind.fromServerError(
          pg('Publishing destination limit reached for this project'),
        ),
        PublishFailureKind.destinationLimitExceeded,
      );
      expect(
        PublishFailureKind.fromServerError(
          pg('Published snapshot destination is invalid', code: '22023'),
        ),
        PublishFailureKind.invalidDestination,
      );
    });

    test('maps unique violations to versionConflict', () {
      expect(
        PublishFailureKind.fromServerError(
          pg(
            'duplicate key value violates unique constraint '
            '"published_snapshots_project_destination_version_key"',
            code: '23505',
          ),
        ),
        PublishFailureKind.versionConflict,
      );
    });

    test('falls back to generic for unknown server errors', () {
      expect(
        PublishFailureKind.fromServerError(pg('some internal detail')),
        PublishFailureKind.generic,
      );
      expect(
        PublishFailureKind.fromServerError(StateError('boom')),
        PublishFailureKind.generic,
      );
      expect(
        PublishFailureKind.fromServerError('not an exception at all'),
        PublishFailureKind.generic,
      );
    });
  });

  group('PublishFailure', () {
    test('is an Exception carrying the named kind', () {
      const failure = PublishFailure(PublishFailureKind.notOwner);
      expect(failure, isA<Exception>());
      expect(failure.kind, PublishFailureKind.notOwner);
      expect(failure.toString(), contains('notOwner'));
    });

    test('human-readable messages exist for every kind', () {
      for (final kind in PublishFailureKind.values) {
        expect(PublishFailure(kind).message, isNotEmpty, reason: '$kind');
      }
    });
  });

  group('destination forwarding contract', () {
    test('production is the default destination sent to the RPC', () {
      // The forwarding itself is proven by the backend_sync_test RPC
      // capture; here we pin the domain default it relies on.
      final snapshot = PublishedSnapshot.publish(
        CanvasDocument(
          projectId: 'project-1',
          updatedAt: DateTime.utc(2026, 9, 25),
        ),
        publishedBy: 'owner',
      );
      expect(snapshot.destinationId, PublishingDestinationId.production);
    });
  });
}
