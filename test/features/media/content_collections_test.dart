import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/media/domain/content_collections.dart';

VarianCollection postsCollection({
  VarianCollectionSource? source,
  Map<String, dynamic> metadata = const {},
}) => VarianCollection(
  slug: 'posts',
  title: 'Posts',
  fields: const [
    VarianCollectionField(name: 'title', type: 'string', required: true),
    VarianCollectionField(name: 'body', type: 'richText'),
    VarianCollectionField(name: 'cover', type: 'image'),
  ],
  source:
      source ??
      const VarianCollectionSource(
        kind: VarianCollectionSourceKind.hosted,
        endpoint: 'https://cms.example.com/api/posts',
        credential: VarianSecretRef(provider: 'env', name: 'cms-token'),
      ),
  metadata: metadata,
);

void main() {
  group('collection validation', () {
    test('hosted collection with secret REF validates clean', () {
      expect(postsCollection().validate(), isEmpty);
    });

    test('credential VALUE in metadata is refused by name', () {
      final errors = postsCollection(
        metadata: {
          'nested': {'apiKey': 'sk-live-123'},
        },
      ).validate();
      expect(errors.any((e) => e.contains('apiKey')), isTrue);
    });

    test('rest source requires absolute https endpoint', () {
      final bad = postsCollection(
        source: const VarianCollectionSource(
          kind: VarianCollectionSourceKind.rest,
          endpoint: 'http://insecure.example.com/feed',
        ),
      );
      expect(bad.validate().any((e) => e.contains('https')), isTrue);
    });

    test('local source needs no endpoint; loopback http is allowed', () {
      final local = postsCollection(
        source: const VarianCollectionSource(
          kind: VarianCollectionSourceKind.local,
        ),
      );
      expect(local.validate(), isEmpty);

      final loopback = postsCollection(
        source: const VarianCollectionSource(
          kind: VarianCollectionSourceKind.rest,
          endpoint: 'http://localhost:8787/api',
        ),
      );
      expect(loopback.validate(), isEmpty);
    });

    test('duplicate field names and unknown types are named', () {
      final bad = VarianCollection(
        slug: 'posts',
        title: 'Posts',
        fields: const [
          VarianCollectionField(name: 'title', type: 'string'),
          VarianCollectionField(name: 'title', type: 'blob'),
        ],
        source: const VarianCollectionSource(
          kind: VarianCollectionSourceKind.local,
        ),
      );
      final errors = bad.validate();
      expect(errors.any((e) => e.contains('unique')), isTrue);
      expect(errors.any((e) => e.contains('blob')), isTrue);
    });
  });

  group('secret refs', () {
    test('unknown provider and value-shaped names are refused', () {
      const badProvider = VarianSecretRef(provider: 'pastebin', name: 'cms');
      expect(badProvider.validate(), isNotEmpty);

      const valueShaped = VarianSecretRef(
        provider: 'env',
        name: 'tokenabc12345',
      );
      expect(
        valueShaped.validate().any((e) => e.contains('credential value')),
        isTrue,
      );

      const good = VarianSecretRef(provider: 'env', name: 'cms-token');
      // 'cms-token' NAMES the slot (a handle), it does not embed a
      // value: allowed.
      expect(good.validate(), isEmpty);
    });

    test('neutral handle names validate clean', () {
      const good = VarianSecretRef(provider: 'ci', name: 'cms-main');
      expect(good.validate(), isEmpty);
    });
  });

  group('entries', () {
    test('schema validation names missing required and unknown fields', () {
      final collection = postsCollection();
      final missing = validateCollectionEntry(
        collection,
        const VarianCollectionEntry(id: 'p1', values: {'body': 'x'}),
      );
      expect(missing.any((e) => e.contains('title')), isTrue);

      final unknown = validateCollectionEntry(
        collection,
        const VarianCollectionEntry(
          id: 'p1',
          values: {'title': 'Hi', 'hack': 1},
        ),
      );
      expect(unknown.any((e) => e.contains('hack')), isTrue);

      final good = validateCollectionEntry(
        collection,
        const VarianCollectionEntry(id: 'p1', values: {'title': 'Hi'}),
      );
      expect(good, isEmpty);
    });

    test('bounded read caps entries and reports truncation as data', () {
      final all = [
        for (var i = 0; i < 5; i++)
          VarianCollectionEntry(id: 'p$i', values: const {}),
      ];
      final read = VarianCollectionRead.bounded(all, limit: 3);
      expect(read.entries, hasLength(3));
      expect(read.truncated, isTrue);
      expect(read.totalAvailable, 5);

      final full = VarianCollectionRead.bounded(all.skip(4), limit: 3);
      expect(full.truncated, isFalse);
    });

    test('collection json round-trips including the secret ref', () {
      final collection = postsCollection();
      final restored = VarianCollection.fromJson(collection.toJson());
      expect(restored.validate(), collection.validate());
      expect(restored.source.credential?.name, 'cms-token');
      expect(restored.write, VarianCollectionWrite.draft);
      // Draft-only: the wire form never says publish.
      expect(collection.toJson()['write'], 'draft');
    });
  });

  group('media connections', () {
    test('r2 connection with refs validates; raw key metadata refused', () {
      const good = VarianMediaConnection(
        slug: 'media-main',
        kind: VarianMediaConnectionKind.r2,
        publicBaseUrl: 'https://cdn.example.com/assets',
        accessKey: VarianSecretRef(provider: 'keychain', name: 'r2-access'),
        secretKey: VarianSecretRef(provider: 'keychain', name: 'r2-secret'),
      );
      expect(good.validate(), isEmpty);

      const smuggled = VarianMediaConnection(
        slug: 'media-main',
        kind: VarianMediaConnectionKind.s3,
        publicBaseUrl: 'https://s3.example.com/b',
        metadata: {'accessKeyId': 'AKIAIOSFODNN7EXAMPLE'},
      );
      expect(smuggled.validate().any((e) => e.contains('accessKeyId')), isTrue);
    });

    test('media connection json round-trips', () {
      const connection = VarianMediaConnection(
        slug: 'media-main',
        kind: VarianMediaConnectionKind.bunny,
        publicBaseUrl: 'https://bunny.example.com/varian',
      );
      final restored = VarianMediaConnection.fromJson(connection.toJson());
      expect(restored.kind, VarianMediaConnectionKind.bunny);
      expect(restored.validate(), isEmpty);
    });
  });
}
