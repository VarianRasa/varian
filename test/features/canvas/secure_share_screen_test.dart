import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/supabase_bootstrap.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/features/canvas/presentation/secure_share_screen.dart';
import 'package:varian/features/publishing/domain/published_snapshot.dart';

void main() {
  testWidgets('password-protected share retries with the snapshot digest', (
    tester,
  ) async {
    const projectId = 'secure-project';
    const token = 'fixture-share-token';
    const snapshotId = 'snapshot-1';
    var attempts = 0;
    String? receivedDigest;

    await tester.pumpWidget(
      MaterialApp(
        home: SecureShareScreen(
          projectId: projectId,
          token: token,
          reader:
              ({
                required projectId,
                required token,
                String? passwordDigest,
              }) async {
                attempts++;
                receivedDigest = passwordDigest;
                throw SharedCanvasPasswordRequired(
                  snapshotId: snapshotId,
                  rejected: passwordDigest != null,
                );
              },
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Password-protected canvas'), findsOneWidget);
    expect(find.byKey(const ValueKey('secure-share-password')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('secure-share-password')),
      'correct horse',
    );
    await tester.tap(
      find.byKey(const ValueKey('secure-share-password-submit')),
    );
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(
      receivedDigest,
      PublishedSnapshot.passwordDigestFor(snapshotId, 'correct horse'),
    );
    expect(find.text('Incorrect password. Try again.'), findsOneWidget);
  });

  testWidgets('waits for cloud bootstrap before a cold share read', (
    tester,
  ) async {
    var bootstrapAttempts = 0;
    var readerAttempts = 0;
    final bootstrap = SupabaseBootstrapController(
      initialize: () async {
        bootstrapAttempts++;
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: SecureShareScreen(
          projectId: 'cold-share-project',
          token: 'fixture-share-token',
          bootstrap: bootstrap,
          reader:
              ({
                required projectId,
                required token,
                String? passwordDigest,
              }) async {
                readerAttempts++;
                throw const SyncException('Share unavailable in fixture.');
              },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(bootstrapAttempts, 1);
    expect(readerAttempts, 1);
    expect(find.text('Share unavailable in fixture.'), findsOneWidget);
    bootstrap.dispose();
  });

  test(
    'shared download policy disables exports only when explicitly disabled',
    () {
      final document = CanvasDocument(
        projectId: 'policy-project',
        updatedAt: DateTime.utc(2026, 9, 14),
      );

      expect(
        SharedCanvasData(
          document: document,
          downloadPolicy: PublishedDownloadPolicy.disabled,
        ).canExport,
        isFalse,
      );
      expect(
        SharedCanvasData(
          document: document,
          downloadPolicy: PublishedDownloadPolicy.exportOnly,
        ).canExport,
        isTrue,
      );
    },
  );
}
