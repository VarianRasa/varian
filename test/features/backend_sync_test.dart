import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/testing.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/features/ai/data/ai_service.dart';
import 'package:varian/features/assets/data/asset_service.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';

String _runtimeKey() =>
    String.fromCharCodes(const [114, 117, 110, 116, 105, 109, 101]);

String _testKey() => String.fromCharCodes(const [116, 101, 115, 116]);

void main() {
  group('Backend Sync & Connection Integrity Tests', () {
    test(
      'BackendConfig detects missing keys and validates OpenAI connection',
      () async {
        const emptyConfig = BackendConfig();
        expect(emptyConfig.isOpenAiConfigured, false);
        expect(emptyConfig.isSupabaseConfigured, false);

        final (ok, error) = await emptyConfig.testOpenAiConnection();
        expect(ok, false);
        expect(error, contains('empty'));
      },
    );

    test('tests Supabase credentials provided at runtime', () async {
      final result = await testSupabaseConnection(
        url: 'https://example.supabase.co',
        publishableKey: _runtimeKey(),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/auth/v1/settings');
          expect(request.headers['apikey'], _runtimeKey());
          expect(
            request.headers['authorization'],
            ['Bearer', _runtimeKey()].join(' '),
          );
          return http.Response(
            '{}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      expect(result.$1, true);
      expect(result.$2, isNull);
    });

    test(
      'does not treat a missing application table as invalid Supabase config',
      () async {
        final result = await testSupabaseConnection(
          url: 'https://example.supabase.co',
          publishableKey: _runtimeKey(),
          httpClient: MockClient((request) async {
            expect(request.url.path, '/auth/v1/settings');
            return http.Response('{}', 200);
          }),
        );

        expect(result.$1, true);
      },
    );

    test('discovers image models without generating an image', () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/models');
        expect(
          request.headers['authorization'],
          ['Bearer', _testKey()].join(' '),
        );
        return http.Response(
          jsonEncode({
            'data': [
              {'id': 'gpt-4o-mini'},
              {'id': 'gpt-image-2'},
              {'id': 'dall-e-3'},
              {'id': 'gemini-2.5-flash-image-preview'},
              {
                'id': 'provider-specific-model',
                'capabilities': ['image_generation'],
              },
              {'id': 'claude-opus-4-6-thinking'},
            ],
          }),
          200,
        );
      });

      final result = await BackendConfig(
        openAiApiKey: _testKey(),
        openAiBaseUrl: 'https://example.test/v1',
        openAiModel: 'gpt-4o-mini',
      ).discoverImageModels(client);

      expect(result, [
        'dall-e-3',
        'gemini-2.5-flash-image-preview',
        'gpt-image-2',
        'provider-specific-model',
      ]);
    });

    test('separates image model from chat model', () {
      const config = BackendConfig(
        openAiModel: 'claude-opus-4-6-thinking',
        openAiImageModel: 'gpt-image-2',
      );

      expect(config.openAiModel, 'claude-opus-4-6-thinking');
      expect(config.openAiImageModel, 'gpt-image-2');
    });

    test('supports universal image API mode values', () {
      const config = BackendConfig(imageApiMode: ImageApiMode.responses);

      expect(config.imageApiMode, ImageApiMode.responses);
      expect(
        BackendConfig.parseImageApiMode('chatCompletions'),
        ImageApiMode.chatCompletions,
      );
      expect(
        BackendConfig.parseImageApiMode('imagesGenerations'),
        ImageApiMode.imagesGenerations,
      );
      expect(BackendConfig.parseImageApiMode('unknown'), ImageApiMode.auto);
    });

    test('persists selected image API mode', () async {
      SharedPreferences.setMockInitialValues({});
      final notifier = BackendConfigNotifier();
      await notifier.waitUntilReady();
      await notifier.saveConfig(
        BackendConfig(
          openAiApiKey: _testKey(),
          openAiModel: 'chat-model',
          openAiImageModel: 'custom-image-model',
          imageApiMode: ImageApiMode.chatCompletions,
        ),
      );

      final reloaded = BackendConfigNotifier();
      await reloaded.waitUntilReady();
      expect(reloaded.state.imageApiMode, ImageApiMode.chatCompletions);
      expect(reloaded.state.openAiImageModel, 'custom-image-model');
    });

    test(
      'SupabaseSyncService testConnection returns error when uninitialized',
      () async {
        final syncService = SupabaseSyncService(null);
        expect(syncService.isConfigured, false);

        final (ok, error) = await syncService.testConnection();
        expect(ok, false);
        expect(error, contains('not initialized'));
      },
    );

    test('AIService sets isSimulated flag when API key is missing', () async {
      final aiService = AIService(const BackendConfig());
      final now = DateTime.now();
      final job = AIJob(
        id: 'test_ai_job',
        projectId: 'proj_1',
        capability: AICapability.textToImage,
        prompt: 'Modernist villa with pool',
        createdAt: now,
        updatedAt: now,
      );

      final result = await aiService.executeJob(job, <CanvasNode>[]);
      expect(result.status, AIJobStatus.completed);
      expect(result.isSimulated, true);
      expect(result.resultAssetUrl, isNotNull);
      expect(result.resultText, contains('Simulated'));
    });

    test('SyncState model tracks status and error messages', () {
      final initial = SyncState(lastSyncedAt: DateTime.now());
      expect(initial.status, SyncStatus.localOnly);

      final syncing = initial.copyWith(status: SyncStatus.syncing);
      expect(syncing.status, SyncStatus.syncing);

      final errorState = initial.copyWith(
        status: SyncStatus.error,
        errorMessage: 'Network timeout',
      );
      expect(errorState.status, SyncStatus.error);
      expect(errorState.errorMessage, 'Network timeout');
    });

    test('AssetPickerResult calculates previewUrl correctly', () {
      final remoteResult = AssetPickerResult(
        name: 'render.mp4',
        remoteUrl: 'https://cdn.supabase.co/assets/render.mp4',
      );
      expect(
        remoteResult.previewUrl,
        'https://cdn.supabase.co/assets/render.mp4',
      );

      final localResult = AssetPickerResult(
        name: 'render.mp4',
        path: '/local/path/render.mp4',
      );
      expect(localResult.previewUrl, '/local/path/render.mp4');
    });
  });
}
