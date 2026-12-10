import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/features/ai/data/ai_agent_runtime_contract.dart';
import 'package:varian/features/ai/data/agent_cli_tools.dart';
import 'package:varian/features/ai/data/ai_service.dart';
import 'package:varian/features/ai/domain/ai_canvas_agent_tools.dart';
import 'package:varian/features/ai/domain/ai_provider_executor.dart';

String _testKey() =>
    String.fromCharCodes(const [116, 101, 115, 116, 45, 107, 101, 121]);

void main() {
  group('AIService canvas function calling', () {
    test(
      'dispatches a bounded canvas tool and returns its result to the model',
      () async {
        final requests = <Map<String, dynamic>>[];
        var handledTool = '';
        Map<String, dynamic>? handledArguments;
        final client = MockClient((request) async {
          expect(request.url.path, '/v1/chat/completions');
          expect(request.headers['authorization'], 'Bearer ${_testKey()}');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          requests.add(body);

          if (requests.length == 1) {
            final tools = body['tools'] as List;
            expect(tools, hasLength(aiCanvasAgentTools.length));
            expect(body['tool_choice'], 'auto');
            return http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'role': 'assistant',
                      'content': null,
                      'tool_calls': [
                        {
                          'id': 'call-create-objects-1',
                          'type': 'function',
                          'function': {
                            'name': 'varian_canvas_create_canvas_objects',
                            'arguments': jsonEncode({
                              'objects': [
                                {
                                  'type': 'sticky_note',
                                  'text': 'Start here',
                                  'x': 120,
                                  'y': 80,
                                },
                              ],
                            }),
                          },
                        },
                      ],
                    },
                  },
                ],
              }),
              200,
            );
          }

          final messages = body['messages'] as List;
          final toolReply = messages.last as Map<String, dynamic>;
          expect(toolReply['role'], 'tool');
          expect(toolReply['tool_call_id'], 'call-create-objects-1');
          expect(
            jsonDecode(toolReply['content'] as String),
            containsPair('status', 'preview_pending'),
          );
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'role': 'assistant',
                    'content': 'I prepared an onboarding flow preview.',
                  },
                },
              ],
            }),
            200,
          );
        });
        final service =
            AIService(
              BackendConfig(
                openAiApiKey: _testKey(),
                openAiBaseUrl: 'https://example.test/v1',
                openAiModel: 'test-chat',
              ),
              client,
              true,
            )..setCanvasToolHandler('project-1', (name, arguments) async {
              handledTool = name;
              handledArguments = arguments;
              return {
                'ok': true,
                'status': 'preview_pending',
                'transactionId': 'preview-1',
              };
            });
        final now = DateTime.utc(2026, 1, 1);

        final result = await service.executeJob(
          AIJob(
            id: 'agent-job-1',
            projectId: 'project-1',
            capability: AICapability.understandCanvas,
            prompt: 'Create an onboarding flow diagram.',
            status: AIJobStatus.processing,
            createdAt: now,
            updatedAt: now,
          ),
          const [],
        );

        expect(result.status, AIJobStatus.completed);
        expect(result.resultText, 'I prepared an onboarding flow preview.');
        expect(result.proposedActions, isEmpty);
        expect(requests, hasLength(2));
        expect(handledTool, 'create_canvas_objects');
        expect(handledArguments, {
          'objects': [
            {'type': 'sticky_note', 'text': 'Start here', 'x': 120, 'y': 80},
          ],
        });
      },
    );

    test(
      'does not expose canvas tools unless the app supplies a handler',
      () async {
        final client = MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body.containsKey('tools'), isFalse);
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'role': 'assistant',
                    'content': 'Canvas summary.',
                  },
                },
              ],
            }),
            200,
          );
        });
        final service = AIService(
          BackendConfig(
            openAiApiKey: _testKey(),
            openAiBaseUrl: 'https://example.test/v1',
            openAiModel: 'test-chat',
          ),
          client,
          true,
        );
        final now = DateTime.utc(2026, 1, 1);

        final result = await service.executeJob(
          AIJob(
            id: 'assistant-job-1',
            projectId: 'project-1',
            capability: AICapability.understandCanvas,
            prompt: 'Summarize the canvas.',
            status: AIJobStatus.processing,
            createdAt: now,
            updatedAt: now,
          ),
          const [],
        );

        expect(result.status, AIJobStatus.completed);
        expect(result.resultText, 'Canvas summary.');
      },
    );

    test('preserves actionable errors from ACP agents', () async {
      final executor = CallbackAIProviderExecutor(
        provider: 'hermes',
        callback: (_, _) async => throw const AIAgentRuntimeException(
          'Authentication required. Configure a Hermes provider and retry.',
        ),
      );
      final service = AIService(
        const BackendConfig(),
        null,
        true,
        null,
        null,
        null,
        null,
        null,
        null,
        null,
        null,
        {'hermes': executor},
      );
      final now = DateTime.utc(2026, 1, 1);

      final result = await service.executeJob(
        AIJob(
          id: 'hermes-auth-error-job',
          projectId: 'project-1',
          capability: AICapability.understandCanvas,
          prompt: 'Reply exactly OK.',
          status: AIJobStatus.processing,
          provider: 'hermes',
          createdAt: now,
          updatedAt: now,
        ),
        const [],
      );

      expect(result.status, AIJobStatus.failed);
      expect(
        result.errorMessage,
        'Authentication required. Configure a Hermes provider and retry.',
      );
    });

    test('shows safe details for unexpected ACP agent failures', () async {
      final executor = CallbackAIProviderExecutor(
        provider: 'hermes',
        callback: (_, _) async => throw StateError(
          'api_key=private-value at C:\\Users\\Alice\\Hermes\\config.yaml',
        ),
      );
      final service = AIService(
        const BackendConfig(),
        null,
        true,
        null,
        null,
        null,
        null,
        null,
        null,
        null,
        null,
        {'hermes': executor},
      );
      final now = DateTime.utc(2026, 1, 1);

      final result = await service.executeJob(
        AIJob(
          id: 'hermes-unexpected-error-job',
          projectId: 'project-1',
          capability: AICapability.understandCanvas,
          prompt: 'Reply exactly OK.',
          status: AIJobStatus.processing,
          provider: 'hermes',
          createdAt: now,
          updatedAt: now,
        ),
        const [],
      );

      expect(result.status, AIJobStatus.failed);
      expect(result.errorMessage, contains('Bad state'));
      expect(result.errorMessage, contains('[redacted credential]'));
      expect(result.errorMessage, contains('[redacted path]'));
      expect(result.errorMessage, isNot(contains('private-value')));
      expect(result.errorMessage, isNot(contains('Alice')));
    });

    test(
      'cancellation stops a pending chat response before canvas tools run',
      () async {
        final requestStarted = Completer<void>();
        final pendingResponse = Completer<http.Response>();
        var handlerCalls = 0;
        final client = MockClient((_) {
          if (!requestStarted.isCompleted) requestStarted.complete();
          return pendingResponse.future;
        });
        final job = AIJob(
          id: 'cancel-pending-chat-job',
          projectId: 'cancel-pending-chat-project',
          capability: AICapability.understandCanvas,
          prompt: 'Create a note.',
          status: AIJobStatus.processing,
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 1),
        );
        final service =
            AIService(
              BackendConfig(
                openAiApiKey: _testKey(),
                openAiBaseUrl: 'https://example.test/v1',
                openAiModel: 'test-chat',
              ),
              client,
              true,
            )..setCanvasToolHandler(job.projectId, (_, _) async {
              handlerCalls++;
              return {'ok': true};
            });

        final execution = service.executeJob(job, const []);
        await requestStarted.future;
        await service.cancelJob(job);
        pendingResponse.complete(
          http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'tool_calls': [
                      {
                        'id': 'call-after-cancel',
                        'type': 'function',
                        'function': {
                          'name': 'varian_canvas_create_canvas_objects',
                          'arguments': jsonEncode({
                            'objects': [
                              {
                                'type': 'sticky_note',
                                'text': 'Do not create',
                                'x': 0,
                                'y': 0,
                              },
                            ],
                          }),
                        },
                      },
                    ],
                  },
                },
              ],
            }),
            200,
          ),
        );

        final result = await execution;
        expect(result.status, AIJobStatus.failed);
        expect(result.errorMessage, contains('canceled'));
        expect(handlerCalls, 0);
        service.completeJob(job.id);
      },
    );

    test(
      'rejects an unregistered function name without calling the handler',
      () async {
        var handlerCalls = 0;
        final requests = <Map<String, dynamic>>[];
        final client = MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          requests.add(body);
          if (requests.length == 1) {
            return http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'role': 'assistant',
                      'tool_calls': [
                        {
                          'id': 'call-untrusted-1',
                          'type': 'function',
                          'function': {
                            'name': 'varian_canvas_delete_all_nodes',
                            'arguments': '{}',
                          },
                        },
                      ],
                    },
                  },
                ],
              }),
              200,
            );
          }

          final toolReply = (body['messages'] as List).last as Map;
          expect(toolReply['role'], 'tool');
          expect(
            jsonDecode(toolReply['content'] as String),
            containsPair('ok', false),
          );
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'role': 'assistant',
                    'content': 'That canvas operation is unavailable.',
                  },
                },
              ],
            }),
            200,
          );
        });
        final service =
            AIService(
              BackendConfig(
                openAiApiKey: _testKey(),
                openAiBaseUrl: 'https://example.test/v1',
                openAiModel: 'test-chat',
              ),
              client,
              true,
            )..setCanvasToolHandler('project-1', (_, _) async {
              handlerCalls++;
              return {'ok': true};
            });
        final now = DateTime.utc(2026, 1, 1);

        final result = await service.executeJob(
          AIJob(
            id: 'agent-job-untrusted',
            projectId: 'project-1',
            capability: AICapability.understandCanvas,
            prompt: 'Remove everything.',
            status: AIJobStatus.processing,
            createdAt: now,
            updatedAt: now,
          ),
          const [],
        );

        expect(result.status, AIJobStatus.completed);
        expect(handlerCalls, 0);
        expect(result.resultText, 'That canvas operation is unavailable.');
      },
    );
  });

  group('AIService streamed Agent CLI turns', () {
    test(
      'streams ordered deltas and keeps conversation history in memory',
      () async {
        final requests = <Map<String, dynamic>>[];
        final client = MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          requests.add(body);
          expect(body['stream'], isTrue);
          expect(body['model'], 'test-chat');
          expect(
            (body['tools'] as List),
            hasLength(agentCliToolDefinitions.length),
          );
          expect(request.headers['authorization'], 'Bearer ${_testKey()}');
          return http.Response(
            'data: {"choices":[{"delta":{"content":"Hello"}}]}\n\n'
            'data: {"choices":[{"delta":{"content":" world"},"finish_reason":"stop"}]}\n\n'
            'data: [DONE]\n\n',
            200,
            headers: const {'content-type': 'text/event-stream'},
          );
        });
        final service = AIService(
          BackendConfig(
            openAiApiKey: _testKey(),
            openAiBaseUrl: 'https://example.test/v1',
            openAiModel: 'test-chat',
          ),
          client,
          true,
        );
        final deltas = <String>[];

        final result = await service.runAgentCliTurn(
          prompt: 'Summarize the canvas.',
          contextPrompt: 'One project canvas note is present.',
          onDelta: deltas.add,
          onToolCall: (_, _) async => {'ok': false, 'error': 'unused'},
        );

        expect(deltas, ['Hello', ' world']);
        expect(result.text, 'Hello world');
        expect(result.conversationHistory, hasLength(2));
        expect(result.conversationHistory.first['role'], 'user');
        expect(result.conversationHistory.last['role'], 'assistant');
        expect(requests, hasLength(1));
      },
    );

    test(
      'dispatches only registered tools and continues after the result',
      () async {
        var callCount = 0;
        final client = MockClient((request) async {
          callCount++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (callCount == 1) {
            return http.Response(
              'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call-1","type":"function","function":{"name":"varian_canvas_generate_image","arguments":"{\\"prompt\\":\\"A blue room\\"}"}}]},"finish_reason":"tool_calls"}]}\n\n'
              'data: [DONE]\n\n',
              200,
              headers: const {'content-type': 'text/event-stream'},
            );
          }
          final messages = body['messages'] as List;
          if (callCount == 3) {
            final roles = messages
                .skip(1)
                .map((message) => (message as Map<String, dynamic>)['role'])
                .toList();
            expect(roles, ['user', 'assistant', 'user']);
            expect(
              (messages[1] as Map<String, dynamic>)['content'],
              'Generate a blue room image.',
            );
            expect(
              (messages[2] as Map<String, dynamic>)['content'],
              'Generated after confirmation.',
            );
          } else {
            final toolReply = messages.last as Map<String, dynamic>;
            expect(toolReply['role'], 'tool');
            expect(toolReply['tool_call_id'], 'call-1');
            expect(jsonDecode(toolReply['content'] as String)['ok'], isTrue);
          }
          final content = callCount == 3
              ? 'Follow-up response.'
              : 'Generated after confirmation.';
          return http.Response(
            'data: ${jsonEncode({
              'choices': [
                {
                  'delta': {'content': content},
                  'finish_reason': 'stop',
                },
              ],
            })}\n\n'
            'data: [DONE]\n\n',
            200,
            headers: const {'content-type': 'text/event-stream'},
          );
        });
        final service = AIService(
          BackendConfig(
            openAiApiKey: _testKey(),
            openAiBaseUrl: 'https://example.test/v1',
            openAiModel: 'test-chat',
          ),
          client,
          true,
        );
        final toolCalls = <String>[];

        final result = await service.runAgentCliTurn(
          prompt: 'Generate a blue room image.',
          contextPrompt: 'The canvas is empty.',
          onDelta: (_) {},
          onToolCall: (name, arguments) async {
            toolCalls.add(name);
            expect(arguments, {'prompt': 'A blue room'});
            return {'ok': true, 'status': 'submitted'};
          },
        );

        expect(result.text, 'Generated after confirmation.');
        expect(toolCalls, ['generate_image']);
        expect(result.conversationHistory.map((message) => message['role']), [
          'user',
          'assistant',
        ]);
        final followUp = await service.runAgentCliTurn(
          prompt: 'What happened in the previous operation?',
          contextPrompt: '',
          conversationHistory: result.conversationHistory,
          onDelta: (_) {},
          onToolCall: (_, _) async => const {},
        );
        expect(followUp.text, 'Follow-up response.');
        expect(callCount, 3);
      },
    );

    test('accepts a valid empty object tool request with whitespace', () async {
      var callCount = 0;
      final client = MockClient((request) async {
        callCount++;
        if (callCount == 1) {
          return http.Response(
            'data: ${jsonEncode({
              'choices': [
                {
                  'delta': {
                    'tool_calls': [
                      {
                        'index': 0,
                        'id': 'call-context',
                        'type': 'function',
                        'function': {'name': 'varian_canvas_get_context', 'arguments': ' { } '},
                      },
                    ],
                  },
                  'finish_reason': 'tool_calls',
                },
              ],
            })}\n\n'
            'data: [DONE]\n\n',
            200,
            headers: const {'content-type': 'text/event-stream'},
          );
        }
        return http.Response(
          'data: {"choices":[{"delta":{"content":"Context returned."},"finish_reason":"stop"}]}\n\n'
          'data: [DONE]\n\n',
          200,
          headers: const {'content-type': 'text/event-stream'},
        );
      });
      final service = AIService(
        BackendConfig(
          openAiApiKey: _testKey(),
          openAiBaseUrl: 'https://example.test/v1',
          openAiModel: 'test-chat',
        ),
        client,
        true,
      );

      final result = await service.runAgentCliTurn(
        prompt: 'Read the canvas context.',
        contextPrompt: '',
        onDelta: (_) {},
        onToolCall: (name, arguments) async {
          expect(name, 'get_context');
          expect(arguments, isEmpty);
          return {'ok': true};
        },
      );

      expect(result.text, 'Context returned.');
      expect(callCount, 2);
    });

    test('stops a streamed turn when cancellation is requested', () async {
      var cancelled = false;
      final client = MockClient(
        (request) async => http.Response(
          'data: {"choices":[{"delta":{"content":"First"}}]}\n\n'
          'data: {"choices":[{"delta":{"content":"Second"},"finish_reason":"stop"}]}\n\n'
          'data: [DONE]\n\n',
          200,
          headers: const {'content-type': 'text/event-stream'},
        ),
      );
      final service = AIService(
        BackendConfig(
          openAiApiKey: _testKey(),
          openAiBaseUrl: 'https://example.test/v1',
          openAiModel: 'test-chat',
        ),
        client,
        true,
      );

      await expectLater(
        service.runAgentCliTurn(
          prompt: 'Summarize.',
          contextPrompt: 'Context.',
          onDelta: (_) => cancelled = true,
          onToolCall: (_, _) async => const {},
          isCancelled: () => cancelled,
        ),
        throwsA(
          isA<AgentCliModelException>().having(
            (error) => error.message,
            'message',
            contains('canceled'),
          ),
        ),
      );
    });

    test('sanitizes provider failures and reports a model timeout', () async {
      final errorService = AIService(
        BackendConfig(
          openAiApiKey: _testKey(),
          openAiBaseUrl: 'https://example.test/v1',
          openAiModel: 'test-chat',
        ),
        MockClient(
          (request) async => http.Response(
            jsonEncode({
              'error': {
                'message':
                    'api_key=private-value at C:\\Users\\Alice\\provider.json',
              },
            }),
            401,
          ),
        ),
        true,
      );
      final providerError = await _captureAgentCliError(
        errorService.runAgentCliTurn(
          prompt: 'Hi',
          contextPrompt: '',
          onDelta: (_) {},
          onToolCall: (_, _) async => const {},
        ),
      );
      expect(providerError.message, contains('[redacted credential]'));
      expect(providerError.message, isNot(contains('private-value')));
      expect(providerError.message, isNot(contains('Alice')));

      final timeoutService = AIService(
        BackendConfig(
          openAiApiKey: _testKey(),
          openAiBaseUrl: 'https://example.test/v1',
          openAiModel: 'test-chat',
        ),
        MockClient((request) async {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          return http.Response('unused', 200);
        }),
        true,
      );
      final timeoutError = await _captureAgentCliError(
        timeoutService.runAgentCliTurn(
          prompt: 'Hi',
          contextPrompt: '',
          onDelta: (_) {},
          onToolCall: (_, _) async => const {},
          timeout: const Duration(milliseconds: 10),
        ),
      );
      expect(timeoutError.message, contains('timed out'));
    });

    test(
      'normalizes Bearer prefix, strips /chat/completions base suffix, adapts proxy role/token params, and handles Map tool arguments',
      () async {
        expect(
          BackendConfig.normalizeOpenAiBaseUrl(
            'https://proxy.example/v1/chat/completions',
          ),
          'https://proxy.example/v1',
        );
        expect(
          BackendConfig.normalizeApiKey('  Bearer sk-demo-123  '),
          'sk-demo-123',
        );
        expect(
          BackendConfig.usesReasoningTokenParameters('cx/gpt-6-luna[1m]'),
          isTrue,
        );

        var attempts = 0;
        final progressEvents = <String>[];
        final client = MockClient((request) async {
          attempts++;
          expect(
            request.url.toString(),
            'https://proxy.example/v1/chat/completions',
          );
          expect(request.headers['Authorization'], 'Bearer sk-demo-123');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final messages = body['messages'] as List;
          if (attempts == 1) {
            expect((messages.first as Map)['role'], 'developer');
            expect(body['max_completion_tokens'], 4096);
            return http.Response(
              jsonEncode({
                'error': {
                  'message':
                      'Unsupported role "developer" and unknown parameter max_completion_tokens',
                },
              }),
              400,
            );
          }
          if (attempts == 2) {
            expect((messages.first as Map)['role'], 'system');
            expect(body['max_tokens'], 4096);
            return http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'role': 'assistant',
                      'content': null,
                      'tool_calls': [
                        {
                          'type': 'function',
                          'function': {
                            'name': 'varian_canvas_get_context',
                            'arguments': {'offset': 0, 'limit': 10},
                          },
                        },
                      ],
                    },
                  },
                ],
              }),
              200,
            );
          }
          final toolReply = messages.last as Map<String, dynamic>;
          expect(toolReply['role'], 'tool');
          expect(toolReply['tool_call_id'], 'call_0_0');
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'role': 'assistant',
                    'content': 'Canvas inspected and ready.',
                  },
                },
              ],
            }),
            200,
          );
        });

        final service = AIService(
          const BackendConfig(
            openAiApiKey: 'Bearer sk-demo-123',
            openAiBaseUrl: 'https://proxy.example/v1/chat/completions',
            openAiModel: 'cx/gpt-6-luna[1m]',
          ),
          client,
          true,
        );
        service.setCanvasToolHandler('proj-proxy', (toolName, args) async {
          expect(toolName, 'get_context');
          expect(args, {'offset': 0, 'limit': 10});
          return {
            'ok': true,
            'context': {'nodes': []},
          };
        });
        service.setCanvasToolProgressListener('proj-proxy', progressEvents.add);

        final now = DateTime(2026, 12, 2);
        final job = await service.executeJob(
          AIJob(
            id: 'job-proxy-1',
            projectId: 'proj-proxy',
            capability: AICapability.understandCanvas,
            prompt: 'Inspect canvas',
            createdAt: now,
            updatedAt: now,
          ),
          const [],
        );

        expect(job.status, AIJobStatus.completed, reason: job.errorMessage);
        expect(job.resultText, 'Canvas inspected and ready.');
        expect(attempts, 3);
        expect(progressEvents, contains('Running reading canvas context…'));
      },
    );
  });
}

Future<AgentCliModelException> _captureAgentCliError(
  Future<AgentCliModelTurnResult> operation,
) async {
  try {
    await operation;
  } on AgentCliModelException catch (error) {
    return error;
  }
  throw StateError('Expected the Agent CLI model request to fail.');
}
