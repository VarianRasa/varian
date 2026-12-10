import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/ai/data/ai_agent_runtime_contract.dart';
import 'package:varian/features/ai/data/ai_agent_runtime_io.dart';
import 'package:varian/features/ai/domain/ai_agent_registry.dart';

const _runLocalAgentSmoke =
    String.fromEnvironment('VARIAN_RUN_LOCAL_AGENT_SMOKE') == '1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'installed OpenCode ACP creates a project session without a model prompt',
    () async {
      final isolatedData = await Directory.systemTemp.createTemp(
        'varian-opencode-acp-smoke-',
      );
      final runtime = createAIAgentRuntime();
      addTearDown(() async {
        await runtime.dispose();
        if (await isolatedData.exists()) {
          await isolatedData.delete(recursive: true);
        }
      });

      final connection = await runtime.connect(
        aiAgentDefinitionById('opencode')!,
        environment: {
          'XDG_DATA_HOME': isolatedData.path,
          // OpenCode supports an in-memory database for isolated CLI work.
          'OPENCODE_DB': ':memory:',
        },
      );
      expect(connection.agentName.toLowerCase(), contains('opencode'));
      expect(connection.supportsCanvasTools, isTrue);
      final loginMethod = connection.authMethods
          .where((method) => method.id == 'opencode-login')
          .single;
      expect(loginMethod.type, 'terminal');
      expect(loginMethod.arguments, contains('--login'));

      final options = await runtime.prepareSession(
        'opencode',
        'opencode-live-smoke-project',
        canvasToolHandler: (toolName, arguments) async => {
          'ok': true,
          'toolName': toolName,
        },
      );
      expect(options, isNotEmpty);
      expect(options.any((option) => option.category == 'mode'), isTrue);
      final modelOption = options
          .where((option) => option.category == 'model')
          .firstOrNull;
      if (modelOption != null) {
        final updatedOptions = await runtime.setSessionConfigOption(
          'opencode',
          'opencode-live-smoke-project',
          modelOption.id,
          modelOption.currentValue,
          canvasToolHandler: (toolName, arguments) async => {
            'ok': true,
            'toolName': toolName,
          },
        );
        expect(
          updatedOptions
              .where((option) => option.id == modelOption.id)
              .single
              .currentValue,
          modelOption.currentValue,
        );
      }
      // Deliberately stop after session setup: this smoke test never sends a
      // model prompt or uses a provider account.
      await runtime.disconnect('opencode');
    },
    skip: !_runLocalAgentSmoke,
  );

  test(
    'installed Hermes ACP initializes in the isolated Varian profile',
    () async {
      final hermesRoot = _platformDefaultHermesRootDirectory();
      final profileName =
          'varian-smoke-${DateTime.now().microsecondsSinceEpoch}';
      final isolatedHermesProfile = Directory(
        '${hermesRoot.path}${Platform.pathSeparator}profiles'
        '${Platform.pathSeparator}$profileName',
      );
      final runtime = createAIAgentRuntime(
        hermesProfileNameOverride: profileName,
      );
      addTearDown(() async {
        // dispose() can hang waiting for the Hermes process to exit
        // (multiplexer parks the profile instead of exiting); the test
        // body already disconnected. Bound the wait so teardown cannot
        // consume the whole test timeout.
        try {
          await runtime.dispose().timeout(const Duration(seconds: 10));
        } catch (_) {
          // Fall through to lock/profile cleanup below.
        }
        if (await isolatedHermesProfile.exists()) {
          // Hermes' host multiplexer parks exited profiles but leaves a
          // stale gateway.lock behind (the lock PID is the shared host
          // gateway, which still serves user's other profiles). Deleting
          // the lock file of a parked profile is safe: `hermes gateway
          // list` already reports it as not running. Only refuse cleanup
          // if the lock PID is a live, dedicated gateway for THIS profile
          // (argv contains the profile path).
          final gatewayLock = File(
            '${isolatedHermesProfile.path}${Platform.pathSeparator}gateway.lock',
          );
          if (await gatewayLock.exists()) {
            final content = await gatewayLock.readAsString();
            final isLiveDedicatedGateway =
                content.contains(isolatedHermesProfile.path) &&
                await _pidIsAlive(_pidFromLockContent(content));
            if (isLiveDedicatedGateway) {
              throw StateError(
                'Hermes created a gateway lock in the smoke profile. '
                'The profile was retained because the gateway may still use it: '
                '${isolatedHermesProfile.path}',
              );
            }
          }
          // The host multiplexer holds gateway.lock open until its ~30s
          // rescan parks/drops this profile (Windows sharing violation
          // errno 32 meanwhile). Poll-delete lock + dir; if the handle
          // is still held after the window, leave the uniquely named
          // smoke dir behind instead of failing an otherwise-passing
          // test in teardown. The dir is disposable test state.
          for (var attempt = 0; attempt < 18; attempt++) {
            try {
              if (await gatewayLock.exists()) {
                await gatewayLock.delete();
              }
              await isolatedHermesProfile.delete(recursive: true);
              break;
            } on FileSystemException {
              if (attempt == 17) break;
              await Future<void>.delayed(const Duration(seconds: 2));
            }
          }
        }
      });

      final connection = await runtime.connect(
        aiAgentDefinitionById('hermes')!,
      );
      expect(connection.agentName.toLowerCase(), contains('hermes'));
      expect(connection.supportsCanvasTools, isTrue);

      final options = await runtime.prepareSession(
        'hermes',
        'hermes-live-smoke-project',
        canvasToolHandler: (toolName, arguments) async => {
          'ok': true,
          'toolName': toolName,
        },
      );
      expect(options, isA<List<AIAgentSessionConfigOption>>());
      // Deliberately stop after session setup: this smoke test never sends a
      // model prompt or uses a provider account.
      await runtime.disconnect('hermes');
    },
    skip: !_runLocalAgentSmoke,
  );
}

int? _pidFromLockContent(String content) {
  final match = RegExp(r'"pid"\s*:\s*(\d+)').firstMatch(content);
  return match == null ? null : int.tryParse(match.group(1)!);
}

Future<bool> _pidIsAlive(int? pid) async {
  if (pid == null) return false;
  try {
    final result = await Process.run('tasklist', [
      '/FI',
      'PID eq $pid',
      '/NH',
    ], runInShell: false);
    return result.stdout.toString().contains(pid.toString());
  } catch (_) {
    return false;
  }
}

Directory _platformDefaultHermesRootDirectory() {
  String? environmentValue(String name) {
    for (final entry in Platform.environment.entries) {
      if (entry.key.toUpperCase() == name) return entry.value.trim();
    }
    return null;
  }

  final separator = Platform.pathSeparator;
  if (Platform.isWindows) {
    final localAppData = environmentValue('LOCALAPPDATA');
    if (localAppData != null && localAppData.isNotEmpty) {
      return Directory('$localAppData${separator}hermes');
    }
    final userProfile = environmentValue('USERPROFILE');
    if (userProfile != null && userProfile.isNotEmpty) {
      return Directory(
        [userProfile, 'AppData', 'Local', 'hermes'].join(separator),
      );
    }
  } else {
    final home = environmentValue('HOME');
    if (home != null && home.isNotEmpty) {
      return Directory('$home$separator.hermes');
    }
  }
  throw StateError('Could not find the Hermes data directory for this user.');
}
