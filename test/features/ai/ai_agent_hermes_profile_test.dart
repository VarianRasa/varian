import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/ai/data/ai_agent_hermes_profile_io.dart';
import 'package:yaml/yaml.dart';

void main() {
  test(
    'Hermes profile preserves model settings and restricts ACP tools',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'varian-hermes-profile-test-',
      );
      addTearDown(() => root.delete(recursive: true));
      final profileDirectory = Directory(
        '${root.path}${Platform.pathSeparator}profiles${Platform.pathSeparator}canvas-agent',
      );
      await profileDirectory.create(recursive: true);
      final configFile = File(
        '${profileDirectory.path}${Platform.pathSeparator}config.yaml',
      );
      await configFile.writeAsString('''
model:
  provider: openrouter
  name: test/model
platform_toolsets:
  acp: [terminal, file]
agent:
  disabled_toolsets: [custom_toolset]
''');

      final profile = await HermesAcpProfile.prepare(hermesRootDirectory: root);
      final config = loadYaml(await configFile.readAsString()) as YamlMap;
      final model = config['model'] as YamlMap;
      final platformToolsets = config['platform_toolsets'] as YamlMap;
      final agent = config['agent'] as YamlMap;
      final disabledToolsets = (agent['disabled_toolsets'] as YamlList)
          .cast<String>();

      expect(model['provider'], 'openrouter');
      expect(model['name'], 'test/model');
      expect(platformToolsets['acp'], isEmpty);
      expect(disabledToolsets, contains('custom_toolset'));
      expect(disabledToolsets, contains('terminal'));
      expect(disabledToolsets, contains('code_execution'));
      expect(disabledToolsets, contains('file'));
      expect(
        profile.directory.path,
        endsWith('profiles${Platform.pathSeparator}canvas-agent'),
      );
    },
  );

  test(
    'Hermes process environment excludes inherited provider credentials',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'varian-hermes-environment-test-',
      );
      addTearDown(() => root.delete(recursive: true));
      final profile = await HermesAcpProfile.prepare(hermesRootDirectory: root);
      final workspace = Directory(
        '${root.path}${Platform.pathSeparator}workspace',
      );
      await workspace.create();

      final environment = profile.buildProcessEnvironment(
        parentEnvironment: {
          'PATH': r'C:\tools',
          'HTTPS_PROXY': 'https://proxy.example.test:8443',
          'HERMES_HOME': r'C:\Users\example\.hermes',
          'OPENAI_API_KEY': 'must-not-be-inherited',
          'NOUS_TOKEN': 'must-not-be-inherited',
        },
        workspaceDirectory: workspace,
      );

      expect(environment['PATH'], r'C:\tools');
      expect(environment['HTTPS_PROXY'], 'https://proxy.example.test:8443');
      expect(environment['HERMES_HOME'], profile.directory.path);
      expect(environment['HERMES_WRITE_SAFE_ROOT'], workspace.path);
      expect(environment['OPENAI_API_KEY'], isNull);
      expect(environment['NOUS_TOKEN'], isNull);
    },
  );

  test('invalid existing Hermes profile config is not overwritten', () async {
    final root = await Directory.systemTemp.createTemp(
      'varian-hermes-invalid-profile-test-',
    );
    addTearDown(() => root.delete(recursive: true));
    final profileDirectory = Directory(
      '${root.path}${Platform.pathSeparator}profiles${Platform.pathSeparator}canvas-agent',
    );
    await profileDirectory.create(recursive: true);
    final configFile = File(
      '${profileDirectory.path}${Platform.pathSeparator}config.yaml',
    );
    const invalidConfig = 'agent: [not, a, map]';
    await configFile.writeAsString(invalidConfig);

    await expectLater(
      HermesAcpProfile.prepare(hermesRootDirectory: root),
      throwsFormatException,
    );
    expect(await configFile.readAsString(), invalidConfig);
  });

  test(
    'profile refuses extra plugins and MCP servers without changing config',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'varian-hermes-extra-tools-',
      );
      addTearDown(() => root.delete(recursive: true));
      final profile = Directory(
        '${root.path}${Platform.pathSeparator}profiles${Platform.pathSeparator}canvas-agent',
      );
      await profile.create(recursive: true);
      final config = File(
        '${profile.path}${Platform.pathSeparator}config.yaml',
      );
      for (final source in [
        'plugins:\n  enabled: [extra]\n',
        'mcp_servers:\n  extra: {}\n',
      ]) {
        await config.writeAsString(source);
        await expectLater(
          HermesAcpProfile.prepare(hermesRootDirectory: root),
          throwsFormatException,
        );
        expect(await config.readAsString(), source);
      }
    },
  );
}
