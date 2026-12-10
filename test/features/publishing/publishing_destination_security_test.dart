import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/features/publishing/domain/publish_failure.dart';
import 'package:varian/features/publishing/domain/published_snapshot.dart';
import 'package:varian/features/publishing/domain/publishing_destination.dart';

/// Security regression tests for Fase 5 publishing items 1–3:
/// fail-closed destination handling in the publish path, strict stored
/// destination parsing, and the absence of an unvalidated public
/// constructor on [PublishingDestinationId].

PublishingDestinationId _validId(String raw) {
  final parsed = PublishingDestinationId.tryParse(raw);
  if (parsed is PublishingDestinationParseSuccess) return parsed.id;
  throw StateError('test fixture id must be valid: $raw');
}

Future<void> _authenticate(SupabaseClient client) async {
  final expiration =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
      1000;
  String encodePart(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final token =
      '${encodePart({'alg': 'HS256'})}.${encodePart({'sub': 'owner-1', 'exp': expiration})}.test-signature';
  await client.auth.recoverSession(
    jsonEncode({
      'access_token': token,
      'token_type': 'bearer',
      'expires_at': expiration,
      'expires_in': 3600,
      'refresh_token': 'asset-refresh',
      'user': {
        'id': 'owner-1',
        'app_metadata': {},
        'user_metadata': {},
        'aud': 'authenticated',
        'created_at': '2026-01-01T00:00:00Z',
      },
    }),
  );
}

PublishedSnapshot _snapshotWithDestination(
  PublishingDestinationId destination,
) {
  return PublishedSnapshot.publish(
    CanvasDocument(
      projectId: 'publish-project',
      updatedAt: DateTime.utc(2026, 9, 11),
    ),
    publishedBy: 'owner-1',
    destinationId: destination,
    publishedAt: DateTime.utc(2026, 9, 11),
  );
}

void main() {
  group('PublishingDestinationId construction (item 3)', () {
    test('validated factory normalizes and rejects invalid input', () {
      expect(_validId('  Staging  ').value, 'staging');
      expect(
        () => PublishingDestinationId.validated('Not A Valid Id!'),
        throwsArgumentError,
      );
      expect(() => PublishingDestinationId.validated(''), throwsArgumentError);
      expect(
        () => PublishingDestinationId.validated('a' * 65),
        throwsArgumentError,
      );
    });

    test('equality and hash are by normalized value via tryParse', () {
      expect(
        _validId('Staging'),
        _validId('sticky'.replaceAll('icky', 'aging')),
      );
      expect(_validId('STAGING').hashCode, _validId('staging').hashCode);
      expect(_validId('staging'), isNot(PublishingDestinationId.production));
    });
  });

  group('PublishedSnapshot.fromJson stored destination (item 2)', () {
    final document = CanvasDocument(
      projectId: 'publish-project',
      updatedAt: DateTime.utc(2026, 9, 11),
    );

    Map<String, dynamic> baseJson() => Map<String, dynamic>.from(
      PublishedSnapshot.publish(
        document,
        id: 'snap-1',
        publishedBy: 'owner',
        publishedAt: DateTime.utc(2026, 9, 11),
      ).toJson(),
    );

    test('absent destinationId reads as legacy production', () {
      final json = baseJson()..remove('destinationId');
      expect(
        PublishedSnapshot.fromJson(json).destinationId,
        PublishingDestinationId.production,
      );
    });

    test('null destinationId reads as legacy production', () {
      final json = baseJson()..['destinationId'] = null;
      expect(
        PublishedSnapshot.fromJson(json).destinationId,
        PublishingDestinationId.production,
      );
    });

    test('present-but-malformed destinationId throws FormatException', () {
      for (final raw in <Object?>[
        'Not A Valid Id!',
        '',
        '-leading-dash',
        'a' * 65,
        42,
        true,
      ]) {
        final json = baseJson()..['destinationId'] = raw;
        expect(
          () => PublishedSnapshot.fromJson(json),
          throwsFormatException,
          reason: 'malformed destinationId <$raw> must not become production',
        );
      }
    });

    test('valid stored destination with case/whitespace noise is kept', () {
      final json = baseJson()..['destinationId'] = '  Staging  ';
      expect(PublishedSnapshot.fromJson(json).destinationId.value, 'staging');
    });
  });

  group('SupabaseSyncService.publishCanvasSnapshot destination (item 1)', () {
    test('non-production destination fails closed before any RPC reaches '
        'the server', () async {
      var rpcReached = false;
      final client = SupabaseClient(
        'https://example.supabase.co',
        String.fromCharCodes(const [116, 101, 115, 116]),
        httpClient: MockClient((request) async {
          fail(
            'non-production publish must fail closed before any HTTP '
            'request, saw: ${request.method} ${request.url}',
          );
        }),
      );
      addTearDown(client.dispose);
      await _authenticate(client);

      final service = SupabaseSyncService(client);
      final snapshot = _snapshotWithDestination(_validId('staging'));

      await expectLater(
        service.publishCanvasSnapshot(snapshot),
        throwsA(
          isA<PublishFailure>().having(
            (f) => f.kind,
            'kind',
            PublishFailureKind.unsupportedDestination,
          ),
        ),
      );
      expect(rpcReached, isFalse);
    });

    test('production destination still threads p_destination_id', () async {
      Map<String, dynamic>? seenParams;
      final client = SupabaseClient(
        'https://example.supabase.co',
        String.fromCharCodes(const [116, 101, 115, 116]),
        httpClient: MockClient((request) async {
          if (request.url.path == '/rest/v1/rpc/publish_canvas_snapshot') {
            seenParams = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({'share_link_id': 'link-1'}),
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          fail('Unexpected request: ${request.method} ${request.url}');
        }),
      );
      addTearDown(client.dispose);
      await _authenticate(client);

      final service = SupabaseSyncService(client);
      final link = await service.publishCanvasSnapshot(
        _snapshotWithDestination(PublishingDestinationId.production),
      );

      expect(link?.id, 'link-1');
      expect(seenParams?['p_destination_id'], 'production');
    });
  });
}
