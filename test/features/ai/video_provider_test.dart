import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varian/features/ai/data/video_provider.dart';

Uint8List _minimalMp4() => Uint8List.fromList([
  0,
  0,
  0,
  16,
  102,
  116,
  121,
  112,
  105,
  115,
  111,
  109,
  0,
  0,
  0,
  0,
  16,
]);

const _minimalPngBytes = <int>[
  137,
  80,
  78,
  71,
  13,
  10,
  26,
  10,
  0,
  0,
  0,
  13,
  73,
  72,
  68,
  82,
  0,
  0,
  0,
  1,
  0,
  0,
  0,
  1,
  8,
  4,
  0,
  0,
  0,
  181,
  28,
  12,
  2,
  0,
  0,
  0,
  11,
  73,
  68,
  65,
  84,
  120,
  218,
  99,
  100,
  248,
  15,
  0,
  1,
  5,
  1,
  1,
  39,
  24,
  227,
  102,
  0,
  0,
  0,
  0,
  73,
  69,
  78,
  68,
  174,
  66,
  96,
  130,
];

Uint8List _minimalPng() => Uint8List.fromList(_minimalPngBytes);

String _testApiKey() =>
    String.fromCharCodes(const [118, 105, 100, 101, 111, 45, 107, 101, 121]);

void main() {
  test('parses queued create response', () {
    final job = VideoProviderJob.fromJson({'id': 'v1', 'status': 'queued'});
    expect(job.requestId, 'v1');
    expect(job.status, 'queued');
  });

  test('rejects an unknown provider status', () {
    expect(
      () => VideoProviderJob.fromJson({'id': 'v1', 'status': 'waiting'}),
      throwsA(isA<VideoProviderException>()),
    );
  });

  test('submits image reference with its media type', () async {
    String? requestMethod;
    Uri? requestUri;
    String? authorization;
    Map<String, String>? fields;
    String? uploadedField;
    String? uploadedMediaType;
    String? uploadedFileName;
    int? uploadedLength;
    final client = MockClient.streaming((request, body) async {
      requestMethod = request.method;
      requestUri = request.url;
      authorization = request.headers['authorization'];
      final multipart = request as http.MultipartRequest;
      fields = Map<String, String>.from(multipart.fields);
      uploadedField = multipart.files.single.field;
      uploadedMediaType = multipart.files.single.contentType.mimeType;
      uploadedFileName = multipart.files.single.filename;
      uploadedLength = multipart.files.single.length;
      await body.toBytes();
      return http.StreamedResponse(
        http.ByteStream.fromBytes(
          utf8.encode(jsonEncode({'id': 'v1', 'status': 'queued'})),
        ),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    final provider = OpenAiVideosProviderClient(
      baseUrl: 'https://provider.test/v1',
      apiKey: _testApiKey(),
      model: 'video-model',
      client: client,
    );

    final job = await provider.createImageToVideo(
      imageBytes: _minimalPng(),
      imageMimeType: 'image/png',
      prompt: 'animate the image',
      duration: '4',
      aspectRatio: '16:9',
    );

    expect(job.requestId, 'v1');
    expect(requestMethod, 'POST');
    expect(requestUri, Uri.parse('https://provider.test/v1/videos'));
    expect(authorization, ['Bearer', _testApiKey()].join(' '));
    expect(fields, {
      'model': 'video-model',
      'prompt': 'animate the image',
      'seconds': '4',
      'size': '1280x720',
    });
    expect(uploadedField, 'input_reference');
    expect(uploadedMediaType, 'image/png');
    expect(uploadedFileName, 'input.png');
    expect(uploadedLength, greaterThan(0));
  });

  test('includes a safe provider error message for HTTP 500', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'error': {
            'code': 'server_error',
            'message': 'The selected video model is unavailable.',
          },
        }),
        500,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(client.close);

    final provider = OpenAiVideosProviderClient(
      baseUrl: 'https://provider.test/v1',
      apiKey: _testApiKey(),
      model: 'video-model',
      client: client,
    );

    expect(
      () => provider.createImageToVideo(
        imageBytes: _minimalPng(),
        imageMimeType: 'image/png',
        prompt: 'animate',
        duration: '4',
        aspectRatio: '16:9',
      ),
      throwsA(
        isA<VideoProviderException>()
            .having((error) => error.code, 'code', 'VIDEO_GENERATION_FAILED')
            .having(
              (error) => error.message,
              'message',
              contains('The selected video model is unavailable.'),
            ),
      ),
    );
  });

  test(
    'extracts a provider request ID from an error response header',
    () async {
      final client = MockClient(
        (_) async => http.Response(
          'Internal Server Error',
          500,
          headers: {
            'content-type': 'text/plain',
            'x-request-id': 'req_header_123',
          },
        ),
      );
      addTearDown(client.close);

      final provider = OpenAiVideosProviderClient(
        baseUrl: 'https://provider.test/v1',
        apiKey: _testApiKey(),
        model: 'video-model',
        client: client,
      );

      try {
        await provider.createImageToVideo(
          imageBytes: _minimalPng(),
          imageMimeType: 'image/png',
          prompt: 'animate',
          duration: '4',
          aspectRatio: '16:9',
        );
        fail('Expected VideoProviderException');
      } on VideoProviderException catch (error) {
        expect(error.providerRequestId, 'req_header_123');
        expect(error.message, contains('Internal Server Error'));
        expect(error.message, contains('req_header_123'));
      }
    },
  );

  test('extracts a top-level provider request ID from an error body', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'request_id': 'req_body_456',
          'error': {'message': 'backend unavailable'},
        }),
        500,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(client.close);

    final provider = OpenAiVideosProviderClient(
      baseUrl: 'https://provider.test/v1',
      apiKey: _testApiKey(),
      model: 'video-model',
      client: client,
    );

    try {
      await provider.createImageToVideo(
        imageBytes: _minimalPng(),
        imageMimeType: 'image/png',
        prompt: 'animate',
        duration: '4',
        aspectRatio: '16:9',
      );
      fail('Expected VideoProviderException');
    } on VideoProviderException catch (error) {
      expect(error.providerRequestId, 'req_body_456');
      expect(error.message, contains('backend unavailable'));
    }
  });

  test('keeps request ID and safe detail on an HTTP 500 response', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'request_id': 'req_500',
          'error': {'message': 'backend unavailable'},
        }),
        500,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(client.close);

    final provider = OpenAiVideosProviderClient(
      baseUrl: 'https://provider.test/v1',
      apiKey: _testApiKey(),
      model: 'video-model',
      client: client,
    );

    try {
      await provider.poll('video-1');
      fail('Expected VideoProviderException');
    } on VideoProviderException catch (error) {
      expect(error.code, 'VIDEO_GENERATION_FAILED');
      expect(error.statusCode, 500);
      expect(error.providerRequestId, 'req_500');
      expect(error.message, contains('HTTP 500'));
      expect(error.message, contains('backend unavailable'));
      expect(error.message, isNot(contains(_testApiKey())));
    }
  });

  test('maps provider auth errors without exposing response details', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({'error': 'fixture provider detail'}),
        401,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(client.close);

    final provider = OpenAiVideosProviderClient(
      baseUrl: 'https://provider.test/v1',
      apiKey: _testApiKey(),
      model: 'video-model',
      client: client,
    );

    try {
      await provider.createImageToVideo(
        imageBytes: _minimalPng(),
        imageMimeType: 'image/png',
        prompt: 'animate',
        duration: '4',
        aspectRatio: '16:9',
      );
      fail('Expected VideoProviderException');
    } on VideoProviderException catch (error) {
      expect(error.code, 'VIDEO_AUTH_ERROR');
      expect(error.message, isNot(contains('fixture provider detail')));
      expect(error.message, isNot(contains(_testApiKey())));
    }
  });

  test('tests provider capability without creating a video job', () async {
    final paths = <String>[];
    final methods = <String>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      methods.add(request.method);
      return http.Response(
        jsonEncode({'data': []}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    final provider = OpenAiVideosProviderClient(
      baseUrl: 'https://provider.test/v1',
      apiKey: _testApiKey(),
      model: 'video-model',
      client: client,
    );

    final result = await provider.testConnection();
    expect(result.$1, isTrue);
    expect(result.$2, contains('verify video support'));
    expect(paths, ['/v1/models']);
    expect(methods, ['GET']);
  });

  test(
    'reports a configured model missing from the provider model list',
    () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'data': [
              {'id': 'another-video-model'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      addTearDown(client.close);

      final provider = OpenAiVideosProviderClient(
        baseUrl: 'https://provider.test/v1',
        apiKey: _testApiKey(),
        model: 'video-model',
        client: client,
      );

      final result = await provider.testConnection();
      expect(result.$1, isFalse);
      expect(result.$2, contains('video-model'));
    },
  );

  test(
    'reports malformed model-list responses as a failed connection test',
    () async {
      final client = MockClient(
        (_) async => http.Response(
          'not json',
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      addTearDown(client.close);

      final provider = OpenAiVideosProviderClient(
        baseUrl: 'https://provider.test/v1',
        apiKey: _testApiKey(),
        model: 'video-model',
        client: client,
      );

      final result = await provider.testConnection();
      expect(result.$1, isFalse);
      expect(result.$2, contains('malformed'));
    },
  );

  test('maps a provider contract rejection to a configuration error', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'error': {
            'code': 'invalid_request',
            'message': 'seconds is not supported',
          },
        }),
        422,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(client.close);

    final provider = OpenAiVideosProviderClient(
      baseUrl: 'https://provider.test/v1',
      apiKey: _testApiKey(),
      model: 'video-model',
      client: client,
    );

    expect(
      () => provider.createImageToVideo(
        imageBytes: _minimalPng(),
        imageMimeType: 'image/png',
        prompt: 'animate',
        duration: '4',
        aspectRatio: '16:9',
      ),
      throwsA(
        isA<VideoProviderException>()
            .having((error) => error.code, 'code', 'VIDEO_CONFIGURATION_ERROR')
            .having(
              (error) => error.message,
              'message',
              contains('seconds is not supported'),
            ),
      ),
    );
  });

  test(
    'maps provider server errors without exposing full response bodies',
    () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'error': {
              'code': 'server_error',
              'message': 'backend unavailable',
              'debug': 'do not expose this body',
            },
          }),
          500,
          headers: {'content-type': 'application/json'},
        ),
      );
      addTearDown(client.close);

      final provider = OpenAiVideosProviderClient(
        baseUrl: 'https://provider.test/v1',
        apiKey: _testApiKey(),
        model: 'video-model',
        client: client,
      );

      try {
        await provider.createImageToVideo(
          imageBytes: _minimalPng(),
          imageMimeType: 'image/png',
          prompt: 'animate',
          duration: '4',
          aspectRatio: '16:9',
        );
        fail('Expected VideoProviderException');
      } on VideoProviderException catch (error) {
        expect(error.code, 'VIDEO_GENERATION_FAILED');
        expect(error.message, contains('HTTP 500'));
        expect(error.message, contains('server_error'));
        expect(error.message, contains('backend unavailable'));
        expect(error.message, isNot(contains('do not expose this body')));
      }
    },
  );

  test('polls and downloads using authenticated provider paths', () async {
    final requests = <http.BaseRequest>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/content')) {
        return http.Response.bytes(
          _minimalMp4(),
          200,
          headers: {'content-type': 'video/mp4'},
        );
      }
      return http.Response(
        jsonEncode({'id': 'job_123', 'status': 'completed'}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    final provider = OpenAiVideosProviderClient(
      baseUrl: 'https://provider.test/v1/',
      apiKey: _testApiKey(),
      model: 'video-model',
      client: client,
    );

    final job = await provider.poll('job_123');
    final content = await provider.downloadContent(job.requestId);

    expect(job.status, 'completed');
    expect(content, _minimalMp4());
    expect(requests.map((request) => request.method), ['GET', 'GET']);
    expect(requests.map((request) => request.url.toString()), [
      'https://provider.test/v1/videos/job_123',
      'https://provider.test/v1/videos/job_123/content',
    ]);
    expect(requests.map((request) => request.headers['authorization']), [
      ['Bearer', _testApiKey()].join(' '),
      ['Bearer', _testApiKey()].join(' '),
    ]);
  });

  test('accepts the British cancelled status spelling', () {
    final job = VideoProviderJob.fromJson({'id': 'v1', 'status': 'cancelled'});

    expect(job.status, 'cancelled');
  });

  test('rejects base URLs containing userinfo', () async {
    final provider = OpenAiVideosProviderClient(
      baseUrl: 'https://user@provider.test/v1',
      apiKey: _testApiKey(),
      model: 'video-model',
      client: MockClient((_) async => http.Response('{}', 200)),
    );

    final result = await provider.testConnection();
    expect(result.$1, isFalse);
    expect(result.$2, contains('valid HTTP(S) URL'));
  });

  test(
    'treats a provider without models as reachable but unverified',
    () async {
      final client = MockClient((_) async => http.Response('not found', 404));
      addTearDown(client.close);

      final provider = OpenAiVideosProviderClient(
        baseUrl: 'https://provider.test/v1',
        apiKey: _testApiKey(),
        model: 'video-model',
        client: client,
      );

      final result = await provider.testConnection();
      expect(result.$1, isTrue);
      expect(result.$2, contains('unavailable'));
    },
  );

  test(
    'maps provider auth and rate-limit failures during connection test',
    () async {
      for (final status in [401, 429, 500]) {
        final client = MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {'message': 'provider detail'},
            }),
            status,
          ),
        );
        addTearDown(client.close);

        final provider = OpenAiVideosProviderClient(
          baseUrl: 'https://provider.test/v1',
          apiKey: _testApiKey(),
          model: 'video-model',
          client: client,
        );

        final result = await provider.testConnection();
        expect(result.$1, isFalse);
        expect(result.$2, isNot(contains(_testApiKey())));
      }
    },
  );

  test('rejects invalid prompt and aspect before creating a request', () async {
    var requests = 0;
    final provider = OpenAiVideosProviderClient(
      baseUrl: 'https://provider.test/v1',
      apiKey: _testApiKey(),
      model: 'video-model',
      client: MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      }),
    );

    expect(
      () => provider.createImageToVideo(
        imageBytes: _minimalPng(),
        imageMimeType: 'image/png',
        prompt: ' ',
        duration: '4',
        aspectRatio: '16:9',
      ),
      throwsA(isA<VideoProviderException>()),
    );
    expect(
      () => provider.createImageToVideo(
        imageBytes: _minimalPng(),
        imageMimeType: 'image/png',
        prompt: 'animate',
        duration: '4',
        aspectRatio: '1:1',
      ),
      throwsA(isA<VideoProviderException>()),
    );
    expect(requests, 0);
  });

  test('rejects invalid source bytes before creating a request', () async {
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      return http.Response('{}', 200);
    });
    addTearDown(client.close);

    final provider = OpenAiVideosProviderClient(
      baseUrl: 'https://provider.test/v1',
      apiKey: _testApiKey(),
      model: 'video-model',
      client: client,
    );

    expect(
      () => provider.createImageToVideo(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        imageMimeType: 'image/png',
        prompt: 'animate',
        duration: '4',
        aspectRatio: '16:9',
      ),
      throwsA(
        isA<VideoProviderException>()
            .having((error) => error.code, 'code', 'VIDEO_SOURCE_ERROR')
            .having(
              (error) => error.message,
              'message',
              'The selected image bytes are not a valid PNG, JPEG, or WebP image.',
            ),
      ),
    );
    expect(requests, 0);
  });

  test('validates downloaded MP4 content', () async {
    final client = MockClient(
      (_) async => http.Response.bytes(
        _minimalMp4(),
        200,
        headers: {'content-type': 'video/mp4'},
      ),
    );
    addTearDown(client.close);

    final provider = OpenAiVideosProviderClient(
      baseUrl: 'https://provider.test/v1',
      apiKey: _testApiKey(),
      model: 'video-model',
      client: client,
    );

    expect(await provider.downloadContent('v1'), _minimalMp4());
  });
}
