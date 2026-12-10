import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/features/publishing/domain/published_snapshot.dart';
import 'package:varian/features/publishing/domain/publishing_destination.dart';

PublishedSnapshot _snapshot(
  String projectId,
  String id, {
  PublishingDestinationId? destinationId,
  int version = 1,
}) {
  return PublishedSnapshot.publish(
    CanvasDocument(projectId: projectId, updatedAt: DateTime.utc(2026, 9, 11)),
    id: id,
    version: version,
    publishedBy: 'owner',
    destinationId: destinationId ?? PublishingDestinationId.production,
    publishedAt: DateTime.utc(2026, 9, 11),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'production and custom destinations keep separate local copies',
    () async {
      final storage = LocalStorageService();
      await storage.savePublishedSnapshot(
        _snapshot('proj-a', 'prod-1', version: 3),
      );
      await storage.savePublishedSnapshot(
        _snapshot(
          'proj-a',
          'staging-1',
          destinationId: PublishingDestinationId.validated('staging'),
          version: 1,
        ),
      );

      final production = await storage.loadPublishedSnapshot(
        'proj-a',
        destinationId: PublishingDestinationId.production,
      );
      final staging = await storage.loadPublishedSnapshot(
        'proj-a',
        destinationId: PublishingDestinationId.validated('staging'),
      );
      expect(production?.id, 'prod-1');
      expect(production?.version, 3);
      expect(staging?.id, 'staging-1');
      expect(staging?.version, 1);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('ccs_published_snapshot_proj-a_production'),
        isNotNull,
      );
      expect(
        prefs.getString('ccs_published_snapshot_proj-a_staging'),
        isNotNull,
      );
    },
  );

  test('loadPublishedSnapshot without destination reads production', () async {
    final storage = LocalStorageService();
    await storage.savePublishedSnapshot(_snapshot('proj-b', 'prod-1'));
    await storage.savePublishedSnapshot(
      _snapshot(
        'proj-b',
        'staging-1',
        destinationId: PublishingDestinationId.validated('staging'),
      ),
    );

    final restored = await storage.loadPublishedSnapshot('proj-b');
    expect(restored?.id, 'prod-1');
    expect(restored?.destinationId, PublishingDestinationId.production);
  });

  test(
    'legacy single-slot key is read as production and left untouched',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final legacy = _snapshot('proj-c', 'legacy-1');
      await prefs.setString(
        'ccs_published_snapshot_proj-c',
        // Simulate a pre-destination payload: no destinationId field.
        _legacyJson(legacy),
      );

      final storage = LocalStorageService();
      final restored = await storage.loadPublishedSnapshot('proj-c');
      expect(restored?.id, 'legacy-1');
      expect(restored?.destinationId, PublishingDestinationId.production);

      // Reading the legacy slot must not migrate or delete it.
      expect(prefs.getString('ccs_published_snapshot_proj-c'), isNotNull);
    },
  );

  test('clearPublishedSnapshot only clears the named destination', () async {
    final storage = LocalStorageService();
    await storage.savePublishedSnapshot(_snapshot('proj-d', 'prod-1'));
    await storage.savePublishedSnapshot(
      _snapshot(
        'proj-d',
        'staging-1',
        destinationId: PublishingDestinationId.validated('staging'),
      ),
    );
    await storage.savePublishedSnapshot(
      _snapshot(
        'proj-d',
        'qa-1',
        destinationId: PublishingDestinationId.validated('qa'),
      ),
    );

    await storage.clearPublishedSnapshot(
      'proj-d',
      destinationId: PublishingDestinationId.validated('staging'),
    );

    expect(await storage.loadPublishedSnapshot('proj-d'), isNotNull);
    expect(
      await storage.loadPublishedSnapshot(
        'proj-d',
        destinationId: PublishingDestinationId.validated('staging'),
      ),
      isNull,
    );
    expect(
      await storage.loadPublishedSnapshot(
        'proj-d',
        destinationId: PublishingDestinationId.validated('qa'),
      ),
      isNotNull,
    );
  });

  test(
    'clearPublishedSnapshot without destination clears production only',
    () async {
      final storage = LocalStorageService();
      await storage.savePublishedSnapshot(_snapshot('proj-e', 'prod-1'));
      await storage.savePublishedSnapshot(
        _snapshot(
          'proj-e',
          'staging-1',
          destinationId: PublishingDestinationId.validated('staging'),
        ),
      );

      await storage.clearPublishedSnapshot('proj-e');

      expect(await storage.loadPublishedSnapshot('proj-e'), isNull);
      expect(
        await storage.loadPublishedSnapshot(
          'proj-e',
          destinationId: PublishingDestinationId.validated('staging'),
        ),
        isNotNull,
      );
    },
  );

  test(
    'stored snapshot with mismatched destinationId is corrupt (item 9)',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final staging = _snapshot(
        'proj-g',
        'staging-1',
        destinationId: PublishingDestinationId.validated('staging'),
      );
      // Simulate a tampered/mis-keyed slot: staging payload under the
      // per-destination production key.
      await prefs.setString(
        'ccs_published_snapshot_proj-g_production',
        jsonEncode(staging.toJson()),
      );

      final storage = LocalStorageService();
      await expectLater(
        storage.loadPublishedSnapshot('proj-g'),
        throwsA(isA<LocalStorageException>()),
      );
    },
  );

  test(
    'stored snapshot with mismatched projectId is corrupt (item 9)',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final other = _snapshot('proj-other', 'prod-1');
      await prefs.setString(
        'ccs_published_snapshot_proj-h_production',
        jsonEncode(other.toJson()),
      );

      final storage = LocalStorageService();
      await expectLater(
        storage.loadPublishedSnapshot('proj-h'),
        throwsA(isA<LocalStorageException>()),
      );
    },
  );

  test('purgeProject removes every destination slot of the project', () async {
    final storage = LocalStorageService();
    await storage.savePublishedSnapshot(_snapshot('proj-f', 'prod-1'));
    await storage.savePublishedSnapshot(
      _snapshot(
        'proj-f',
        'staging-1',
        destinationId: PublishingDestinationId.validated('staging'),
      ),
    );
    // A sibling project whose id shares the prefix must survive the purge.
    await storage.savePublishedSnapshot(_snapshot('proj-f2', 'prod-2'));

    await storage.purgeProject('proj-f');

    expect(await storage.loadPublishedSnapshot('proj-f'), isNull);
    expect(
      await storage.loadPublishedSnapshot(
        'proj-f',
        destinationId: PublishingDestinationId.validated('staging'),
      ),
      isNull,
    );
    expect(await storage.loadPublishedSnapshot('proj-f2'), isNotNull);

    final prefs = await SharedPreferences.getInstance();
    final leftovers = prefs
        .getKeys()
        .where((key) => key.startsWith('ccs_published_snapshot_proj-f_'))
        .toList();
    expect(leftovers, isEmpty);
  });
}

String _legacyJson(PublishedSnapshot snapshot) {
  final json = Map<String, dynamic>.from(snapshot.toJson())
    ..remove('destinationId');
  return jsonEncode(json);
}
