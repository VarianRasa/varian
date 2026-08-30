import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/features/ai/data/ai_service.dart';

const _sourceImageBytes = <int>[1, 2, 3];

String _testKey() =>
    String.fromCharCodes(const [116, 101, 115, 116, 45, 107, 101, 121]);

void main() {
  test(
    'falls back to Responses image generation when edits route is absent',
    () async {
      final requests = <http.BaseRequest>[];
      final client = MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/images/edits')) {
          return http.Response('Internal Server Error', 500);
        }
        if (request.url.path.endsWith('/responses')) {
          return http.Response(
            jsonEncode({
              'output': [
                {
                  'type': 'image_generation_call',
                  'result': base64Encode(_sourceImageBytes),
                },
              ],
            }),
            200,
          );
        }
        return http.Response('not found', 404);
      });
      final service = AIService(
        BackendConfig(
          openAiApiKey: _testKey(),
          openAiBaseUrl: 'https://example.test/v1',
          openAiModel: 'wither',
          openAiImageModel: 'dall-e-3',
        ),

        client,
      );
      final now = DateTime.now();
      final job = AIJob(
        id: 'job1',
        projectId: 'project1',
        capability: AICapability.imageToImage,
        prompt: 'modern facade',
        creativeParams: AICreativeParams(
          sourceImageBase64: base64Encode(_sourceImageBytes),
        ),
        status: AIJobStatus.processing,
        createdAt: now,
        updatedAt: now,
      );

      final result = await service.executeJob(job, const []);

      expect(result.status, AIJobStatus.completed);
      expect(result.resultAssetUrl, startsWith('data:image/png;base64,'));
      expect(requests.map((request) => request.url.path), [
        '/v1/images/edits',
        '/v1/responses',
      ]);
      final editRequest = requests.first as http.Request;
      expect(editRequest.body, contains('dall-e-3'));
    },
  );
}
