import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/features/publishing/domain/publish_failure.dart';
import 'package:varian/features/publishing/domain/published_snapshot.dart';
import 'package:varian/features/publishing/domain/publishing_destination.dart';
import 'package:varian/features/publishing/presentation/published_snapshot_dialog.dart';

import '../../test_app.dart';

CanvasDocument _doc() => CanvasDocument(
  projectId: 'dialog-project',
  updatedAt: DateTime.utc(2026, 9, 11),
);

PublishedSnapshot _existing(
  String id,
  PublishingDestinationId destination, {
  int version = 1,
  PublishedAccess access = PublishedAccess.link,
  bool embedEnabled = false,
}) {
  return PublishedSnapshot.publish(
    _doc(),
    id: id,
    version: version,
    publishedBy: 'owner',
    destinationId: destination,
    access: access,
    embedEnabled: embedEnabled,
    publishedAt: DateTime.utc(2026, 9, 11),
  );
}

PublishingDestinationId _dest(String raw) =>
    PublishingDestinationId.validated(raw);

void main() {
  testWidgets('destination picker offers production as the default', (
    tester,
  ) async {
    PublishedSnapshot? published;
    await tester.pumpWidget(
      testApp(
        PublishedSnapshotDialog(
          document: _doc(),
          publishedBy: 'owner',
          onPublish: (snapshot) async {
            published = snapshot;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('published-destination')), findsOneWidget);
    expect(find.text('Production (default)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
    await tester.pumpAndSettle();
    expect(published?.destinationId, PublishingDestinationId.production);
    expect(published?.version, 1);
  });

  testWidgets('publishing to a custom destination keeps its own version', (
    tester,
  ) async {
    PublishedSnapshot? published;
    await tester.pumpWidget(
      testApp(
        PublishedSnapshotDialog(
          document: _doc(),
          publishedBy: 'owner',
          existingSnapshot: _existing(
            'staging-4',
            _dest('staging'),
            version: 4,
          ),
          onPublish: (snapshot) async {
            published = snapshot;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The existing staging v4 seeds the picker and the next version.
    expect(find.text('Staging (staging)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
    await tester.pumpAndSettle();
    expect(published?.destinationId, _dest('staging'));
    expect(published?.version, 5);
  });

  testWidgets('switching destination resets version to that destination', (
    tester,
  ) async {
    PublishedSnapshot? published;
    await tester.pumpWidget(
      testApp(
        PublishedSnapshotDialog(
          document: _doc(),
          publishedBy: 'owner',
          existingSnapshots: {
            PublishingDestinationId.production: _existing(
              'prod-7',
              PublishingDestinationId.production,
              version: 7,
            ),
            _dest('staging'): _existing(
              'staging-2',
              _dest('staging'),
              version: 2,
            ),
          },
          onPublish: (snapshot) async {
            published = snapshot;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('published-destination')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Staging (staging)').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
    await tester.pumpAndSettle();
    expect(published?.destinationId, _dest('staging'));
    expect(published?.version, 3);
  });

  testWidgets('the 11th destination is refused with a named reason', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final eleven = <PublishingDestinationId, PublishedSnapshot>{
      for (var i = 0; i < 10; i++)
        _dest('custom-$i'): _existing('snap-$i', _dest('custom-$i')),
    };
    var publishCalled = false;
    await tester.pumpWidget(
      testApp(
        PublishedSnapshotDialog(
          document: _doc(),
          publishedBy: 'owner',
          existingSnapshots: eleven,
          onPublish: (snapshot) async {
            publishCalled = true;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Custom destination name field appears when explicitly offered.
    await tester.tap(find.byKey(const ValueKey('published-destination')));
    await tester.pumpAndSettle();
    expect(find.text('Custom 0 (custom-0)'), findsWidgets);
    final newDestinationItem = find.text('New destination…');
    await tester.ensureVisible(newDestinationItem.last);
    await tester.pumpAndSettle();
    await tester.tap(newDestinationItem.last);
    await tester.pumpAndSettle();
    final nameField = find.byKey(const ValueKey('published-new-destination'));
    expect(nameField, findsOneWidget);
    await tester.enterText(nameField, 'one-too-many');
    await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
    await tester.pumpAndSettle();

    expect(publishCalled, isFalse);
    expect(
      find.textContaining('maximum of 10 publishing destinations'),
      findsOneWidget,
    );
  });

  testWidgets('map-key mismatch: snapshot under production key but destination '
      'staging seeds neither settings nor version (item 9)', (tester) async {
    PublishedSnapshot? published;
    await tester.pumpWidget(
      testApp(
        PublishedSnapshotDialog(
          document: _doc(),
          publishedBy: 'owner',
          existingSnapshots: {
            // Map key claims production, but the snapshot itself belongs
            // to staging (password access, v9). The dialog must trust
            // snapshot.destinationId, never the map key.
            PublishingDestinationId.production: _existing(
              'staging-9',
              _dest('staging'),
              version: 9,
              access: PublishedAccess.password,
              embedEnabled: false,
            ),
          },
          onPublish: (snapshot) async {
            published = snapshot;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The mismatched pair is quarantined: the form seeds from defaults
    // (link access, no password field) even though the snapshot
    // declares password access.
    expect(find.byKey(const ValueKey('published-password')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
    await tester.pumpAndSettle();
    expect(published?.destinationId, _dest('staging'));
    expect(published?.access, PublishedAccess.link);
    // Version starts at 1: the quarantined v9 must not inflate any
    // destination's counter.
    expect(published?.version, 1);

    // Switching to production must not inherit staging's password seed
    // nor its version counter: production starts from defaults at v1.
    await tester.tap(find.byKey(const ValueKey('published-destination')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Production (default)').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('published-password')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
    await tester.pumpAndSettle();
    expect(published?.destinationId, PublishingDestinationId.production);
    expect(published?.access, PublishedAccess.link);
    expect(published?.version, 1);
  });

  testWidgets(
    'settings seed only from the selected destination snapshot (no bleed)',
    (tester) async {
      PublishedSnapshot? published;
      await tester.pumpWidget(
        testApp(
          PublishedSnapshotDialog(
            document: _doc(),
            publishedBy: 'owner',
            existingSnapshots: {
              // Map iteration order deliberately puts staging first: the
              // dialog must not seed production's settings from it.
              _dest('staging'): _existing(
                'staging-9',
                _dest('staging'),
                access: PublishedAccess.password,
                embedEnabled: false,
              ),
              PublishingDestinationId.production: _existing(
                'prod-1',
                PublishingDestinationId.production,
                access: PublishedAccess.link,
                embedEnabled: true,
              ),
            },
            onPublish: (snapshot) async {
              published = snapshot;
              return null;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initial destination is staging, so its own password settings seed.
      expect(find.byKey(const ValueKey('published-password')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('published-destination')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Production (default)').last);
      await tester.pumpAndSettle();

      // Switching destinations re-seeds from production's snapshot:
      // public link access, embed on, and no password field.
      expect(find.byKey(const ValueKey('published-password')), findsNothing);
      final embed = tester.widget<UiSwitch>(
        find.byKey(const ValueKey('published-embed')),
      );
      expect(embed.value, isTrue);

      await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
      await tester.pumpAndSettle();
      expect(published?.destinationId, PublishingDestinationId.production);
      expect(published?.access, PublishedAccess.link);
      expect(published?.embedEnabled, isTrue);
      expect(published?.version, 2);
    },
  );

  testWidgets(
    'onPublish failure surfaces in the dialog instead of local-only success '
    '(item 11)',
    (tester) async {
      await tester.pumpWidget(
        testApp(
          PublishedSnapshotDialog(
            document: _doc(),
            publishedBy: 'owner',
            onPublish: (snapshot) async {
              throw StateError('named-publish-failure-sentinel');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
      await tester.pumpAndSettle();

      // Raw exception text must never reach the UI: only the static
      // generic message is shown, and it is NOT a local-only success.
      expect(
        find.textContaining('named-publish-failure-sentinel'),
        findsNothing,
      );
      expect(
        find.textContaining('Publishing failed unexpectedly'),
        findsOneWidget,
      );
      expect(find.textContaining('Snapshot saved locally'), findsNothing);
      expect(find.textContaining('Published v'), findsNothing);
    },
  );

  testWidgets('PublishFailure shows its kind message, never raw exception text '
      '(item tambahan: safe error text)', (tester) async {
    await tester.pumpWidget(
      testApp(
        PublishedSnapshotDialog(
          document: _doc(),
          publishedBy: 'owner',
          onPublish: (snapshot) async {
            throw PublishFailure(
              PublishFailureKind.unsupportedDestination,
              cause: StateError('raw-internal-detail-secret'),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
    await tester.pumpAndSettle();

    expect(
      find.textContaining(
        'Publishing to a non-production destination is not available yet',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('raw-internal-detail-secret'), findsNothing);
    expect(find.textContaining('PublishFailure.'), findsNothing);
    expect(find.textContaining('Snapshot saved locally'), findsNothing);
  });

  testWidgets('SyncException shows the static generic message, never its text '
      '(item tambahan: safe error text)', (tester) async {
    await tester.pumpWidget(
      testApp(
        PublishedSnapshotDialog(
          document: _doc(),
          publishedBy: 'owner',
          onPublish: (snapshot) async {
            throw SyncException(
              'Failed to publish canvas snapshot https://internal.example/x?token=ABC',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('publish-snapshot-button')));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Publishing failed unexpectedly'),
      findsOneWidget,
    );
    expect(find.textContaining('internal.example'), findsNothing);
    expect(find.textContaining('token=ABC'), findsNothing);
    expect(find.textContaining('SyncException'), findsNothing);
  });
}
