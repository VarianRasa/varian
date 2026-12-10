import 'dart:io';

import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

/// Keeps the Hermes profile launched by Varian separate from the user's CLI
/// profile and limits ACP sessions to tools supplied for the current canvas.
class HermesAcpProfile {
  static const _disabledToolsets = <String>[
    'browser',
    'code_execution',
    'delegation',
    'file',
    'memory',
    'search',
    'session_search',
    'skills',
    'terminal',
    'todo',
    'vision',
    'web',
  ];

  static const _hostEnvironmentKeys = <String>{
    'APPDATA',
    'COMSPEC',
    'HOMEDRIVE',
    'HOMEPATH',
    'HTTPS_PROXY',
    'HTTP_PROXY',
    'LANG',
    'LC_ALL',
    'LOCALAPPDATA',
    'NO_PROXY',
    'NUMBER_OF_PROCESSORS',
    'PATH',
    'PATHEXT',
    'PROCESSOR_ARCHITECTURE',
    'PROCESSOR_IDENTIFIER',
    'PROCESSOR_LEVEL',
    'PROCESSOR_REVISION',
    'SYSTEMROOT',
    'TEMP',
    'TMP',
    'USERPROFILE',
    'WINDIR',
  };

  final Directory directory;

  const HermesAcpProfile._(this.directory);

  static Future<HermesAcpProfile> prepare({
    required Directory hermesRootDirectory,
    String profileName = 'canvas-agent',
  }) async {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(profileName)) {
      throw const FormatException('The Hermes profile name is invalid.');
    }
    final separator = Platform.pathSeparator;
    final profile = Directory(
      [hermesRootDirectory.path, 'profiles', profileName].join(separator),
    );
    await profile.create(recursive: true);

    final configFile = File('${profile.path}${separator}config.yaml');
    final source = await configFile.exists()
        ? await configFile.readAsString()
        : '{}\n';
    final decoded = source.trim().isEmpty
        ? <Object?, Object?>{}
        : loadYaml(source);
    if (decoded is! Map) {
      throw const FormatException(
        'The Varian Hermes profile config must be a YAML map.',
      );
    }

    final plugins = decoded['plugins'];
    if (plugins != null && plugins is! Map) {
      throw const FormatException('Hermes plugins setting must be a YAML map.');
    }
    final enabledPlugins = plugins is Map ? plugins['enabled'] : null;
    if (enabledPlugins != null &&
        (enabledPlugins is! List || enabledPlugins.isNotEmpty)) {
      throw const FormatException(
        'Disable enabled plugins in the Varian Hermes profile before connecting.',
      );
    }
    final mcpServers = decoded['mcp_servers'];
    if (mcpServers != null && (mcpServers is! Map || mcpServers.isNotEmpty)) {
      throw const FormatException(
        'Remove configured MCP servers from the Varian Hermes profile before connecting.',
      );
    }

    final platformToolsets = decoded['platform_toolsets'];
    if (platformToolsets != null && platformToolsets is! Map) {
      throw const FormatException(
        'The Hermes platform_toolsets setting must be a YAML map.',
      );
    }
    final agent = decoded['agent'];
    if (agent != null && agent is! Map) {
      throw const FormatException(
        'The Hermes agent setting must be a YAML map.',
      );
    }

    final disabledToolsets = _readStringList(
      agent is Map ? agent['disabled_toolsets'] : null,
    ).toSet();
    disabledToolsets.addAll(_disabledToolsets);

    final editor = YamlEditor(source.trim().isEmpty ? '{}\n' : source);
    if (platformToolsets == null) {
      editor.update(['platform_toolsets'], <String, Object?>{});
    }
    if (agent == null) editor.update(['agent'], <String, Object?>{});
    editor.update(['platform_toolsets', 'acp'], const <String>[]);
    editor.update([
      'agent',
      'disabled_toolsets',
    ], disabledToolsets.toList()..sort());

    final updatedConfig = editor.toString();
    if (updatedConfig != source) {
      await configFile.writeAsString(updatedConfig, flush: true);
    }
    return HermesAcpProfile._(profile);
  }

  /// Copies only the host variables needed to launch Hermes and its ACP setup
  /// terminal. API keys and other provider credentials must be added to this
  /// app-managed Hermes profile, not inherited from the parent environment.
  Map<String, String> buildProcessEnvironment({
    required Map<String, String> parentEnvironment,
    required Directory workspaceDirectory,
  }) {
    final environment = <String, String>{
      for (final entry in parentEnvironment.entries)
        if (_hostEnvironmentKeys.contains(entry.key.toUpperCase()))
          entry.key: entry.value,
    };
    environment['HERMES_HOME'] = directory.path;
    environment['HERMES_WRITE_SAFE_ROOT'] = workspaceDirectory.path;
    environment['HOME'] = directory.path;
    if (Platform.isWindows) environment['USERPROFILE'] = directory.path;
    return Map.unmodifiable(environment);
  }

  static List<String> _readStringList(Object? raw) {
    if (raw == null) return <String>[];
    if (raw is List) {
      if (raw.every((value) => value is String)) return raw.cast<String>();
      throw const FormatException(
        'Hermes agent.disabled_toolsets must contain only strings.',
      );
    }
    if (raw is String) {
      final parsed = loadYaml(raw);
      if (parsed is List && parsed.every((value) => value is String)) {
        return parsed.cast<String>();
      }
      if (parsed is String && parsed.trim().isNotEmpty) return [parsed.trim()];
    }
    throw const FormatException(
      'Hermes agent.disabled_toolsets must be a list of strings.',
    );
  }
}
