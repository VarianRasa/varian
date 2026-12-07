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
        await runtime.dispose();
        if (await isolatedHermesProfile.exists()) {
          final gatewayLock = File(
            '${isolatedHermesProfile.path}${Platform.pathSeparator}gateway.lock',
          );
          if (await gatewayLock.exists()) {
            throw StateError(
              'Hermes created a gateway lock in the smoke profile. '
              'The profile was retained because the gateway may still use it: '
              '${isolatedHermesProfile.path}',
            );
          }
          await isolatedHermesProfile.delete(recursive: true);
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
