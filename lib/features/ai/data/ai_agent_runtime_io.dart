import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../../project_files/data/journal_secret_store_io.dart';
import '../../project_files/data/journal_secret_wiring_io.dart';
import '../../project_files/data/project_file_mcp_tools.dart';
import '../../project_files/data/project_file_store.dart';
import '../../project_files/domain/project_file_service.dart';
import '../domain/ai_agent_registry.dart';
import '../domain/ai_canvas_agent_tools.dart';
import 'ai_agent_hermes_profile_io.dart';
import 'ai_agent_mcp_stdio_bridge.dart';
import 'ai_agent_runtime_contract.dart';

AIAgentRuntime createAIAgentRuntime({
  Directory? hermesRootDirectoryOverride,
  String? hermesProfileNameOverride,
}) => _StdioAIAgentRuntime(
  hermesRootDirectoryOverride: hermesRootDirectoryOverride,
  hermesProfileNameOverride: hermesProfileNameOverride,
);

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
  throw const AIAgentRuntimeException(
    'Could not find the Hermes data directory for this user.',
  );
}

class _StdioAIAgentRuntime
    implements AIAgentRuntime, AIAgentRuntimeConversationState {
  final Directory? _hermesRootDirectoryOverride;
  final String? _hermesProfileNameOverride;

  _StdioAIAgentRuntime({
    this._hermesRootDirectoryOverride,
    this._hermesProfileNameOverride,
  });

  final Map<String, _ACPConnection> _connections = {};
  final Map<String, Future<AIAgentConnectionInfo>> _connecting = {};
  bool _disposed = false;

  @override
  bool hasConversation(String agentId, String projectId) =>
      _connections[agentId]?.hasConversation(projectId) ?? false;

  @override
  Future<AIAgentConnectionInfo> connect(
    AIAgentDefinition definition, {
    Map<String, String> environment = const {},
  }) async {
    if (_disposed) {
      throw const AIAgentRuntimeException('The local agent runtime is closed.');
    }
    final existing = _connections[definition.id];
    if (existing != null && existing.isRunning) return existing.info;

    final activeConnect = _connecting[definition.id];
    if (activeConnect != null) return activeConnect;

    final future = _connect(definition, environment);
    _connecting[definition.id] = future;
    try {
      return await future;
    } finally {
      if (identical(_connecting[definition.id], future)) {
        _connecting.remove(definition.id);
      }
    }
  }

  Future<AIAgentConnectionInfo> _connect(
    AIAgentDefinition definition,
    Map<String, String> environment,
  ) async {
    await disconnect(definition.id);
    final connection = _ACPConnection(
      definition,
      hermesRootDirectoryOverride: _hermesRootDirectoryOverride,
      hermesProfileNameOverride: _hermesProfileNameOverride,
    );
    try {
      await connection.start(environment: environment);
      _connections[definition.id] = connection;
      return connection.info;
    } on AIAgentRuntimeException {
      await connection.close();
      rethrow;
    } on FormatException catch (error) {
      await connection.close();
      throw AIAgentRuntimeException(error.message);
    } catch (_) {
      await connection.close();
      throw AIAgentRuntimeException(
        'Could not start ${definition.name}. Install its ACP adapter and confirm "${definition.executable}" is available on PATH.',
      );
    }
  }

  @override
  Future<void> authenticate(String agentId, String methodId) async {
    final connection = _connections[agentId];
    if (connection == null || !connection.isRunning) {
      throw const AIAgentRuntimeException('Connect the agent first.');
    }
    final definition = aiAgentDefinitionById(agentId);
    if (definition == null || !definition.supportsAgentAuthentication) {
      throw const AIAgentRuntimeException(
        'This agent does not expose an in-app authentication flow.',
      );
    }
    await connection.authenticate(methodId);
  }

  @override
  Future<AIAgentTerminalAuthSession> startTerminalAuthentication(
    String agentId,
    String methodId,
  ) async {
    final connection = _connections[agentId];
    if (connection == null || !connection.isRunning) {
      throw const AIAgentRuntimeException('Connect the agent first.');
    }
    return connection.startTerminalAuthentication(methodId);
  }

  @override
  Future<void> logout(String agentId) async {
    final connection = _connections[agentId];
    if (connection == null || !connection.isRunning) {
      throw const AIAgentRuntimeException('Connect the agent first.');
    }
    await connection.logout();
  }

  @override
  Future<List<AIAgentSessionConfigOption>> prepareSession(
    String agentId,
    String projectId, {
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async {
    final connection = _connections[agentId];
    if (connection == null || !connection.isRunning) {
      throw const AIAgentRuntimeException('Connect the agent first.');
    }
    return connection.prepareSession(
      projectId,
      canvasToolHandler: canvasToolHandler,
    );
  }

  @override
  Future<List<AIAgentSessionConfigOption>> setSessionConfigOption(
    String agentId,
    String projectId,
    String configId,
    Object value, {
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async {
    final connection = _connections[agentId];
    if (connection == null || !connection.isRunning) {
      throw const AIAgentRuntimeException('Connect the agent first.');
    }
    return connection.setSessionConfigOption(
      projectId,
      configId,
      value,
      canvasToolHandler: canvasToolHandler,
    );
  }

  @override
  Future<String> sendPrompt({
    required String agentId,
    required String projectId,
    required String prompt,
    String? imageBase64,
    String? imageMimeType,
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) {
    final connection = _connections[agentId];
    if (connection == null || !connection.isRunning) {
      throw AIAgentRuntimeException(
        'Connect ${aiAgentDefinitionById(agentId)?.name ?? 'the agent'} before sending a message.',
      );
    }
    return connection.sendPrompt(
      projectId: projectId,
      prompt: prompt,
      imageBase64: imageBase64,
      imageMimeType: imageMimeType,
      canvasToolHandler: canvasToolHandler,
    );
  }

  @override
  Future<void> cancelPrompt({
    required String agentId,
    required String projectId,
  }) async {
    final connection = _connections[agentId];
    if (connection == null || !connection.isRunning) return;
    await connection.cancelPrompt(projectId);
  }

  @override
  Future<void> disconnect(String agentId) async {
    final connection = _connections.remove(agentId);
    if (connection != null) await connection.close();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final connections = _connections.values.toList(growable: false);
    _connections.clear();
    await Future.wait(connections.map((connection) => connection.close()));
  }
}

class _ACPConnection {
  static const _maxResponseCharacters = 64000;
  static int _nextWorkspace = 0;

  final AIAgentDefinition definition;
  final Directory? _hermesRootDirectoryOverride;
  final String? _hermesProfileNameOverride;
  final Map<Object, Completer<Map<String, dynamic>>> _pending = {};
  final Map<String, String> _sessionsByProject = {};
  final Map<String, String> _projectsBySession = {};
  final Set<String> _projectsWithConversations = {};
  final Map<String, List<AIAgentSessionConfigOption>> _configOptionsByProject =
      {};
  final Map<String, _AIAgentMcpServer> _canvasToolServers = {};
  final Map<String, String> _knownCanvasToolCalls = {};
  Future<void> _promptQueue = Future<void>.value();
  Process? _process;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<List<int>>? _stderrSubscription;
  Directory? _workspace;
  String? _agentName;
  String? _agentVersion;
  List<AIAgentAuthMethod> _authMethods = const [];
  bool _hasLogout = false;
  bool _supportsImagePrompts = false;
  bool _supportsCanvasTools = false;
  bool _supportsHttpMcp = false;
  String? _pythonExecutable;
  bool _running = false;
  bool _closing = false;
  int _requestId = 0;
  StringBuffer? _activeResponse;
  String? _activePromptProjectId;
  Map<String, String> _processEnvironment = const {};

  _ACPConnection(
    this.definition, {
    this._hermesRootDirectoryOverride,
    this._hermesProfileNameOverride,
  });

  bool get isRunning => _running && !_closing;

  bool hasConversation(String projectId) =>
      _projectsWithConversations.contains(projectId);

  AIAgentConnectionInfo get info => AIAgentConnectionInfo(
    agentName: _agentName ?? definition.name,
    agentVersion: _agentVersion,
    authMethods: _authMethods,
    hasLogout: _hasLogout,
    supportsImagePrompts: _supportsImagePrompts,
    supportsCanvasTools: _supportsCanvasTools,
  );

  Future<void> start({required Map<String, String> environment}) async {
    if (definition.executable.trim().isEmpty) {
      throw AIAgentRuntimeException(
        '${definition.name} does not use a local ACP process.',
      );
    }
    if (Platform.isAndroid || Platform.isIOS) {
      throw const AIAgentRuntimeException(
        'Local ACP agents can be launched from the desktop app, not from mobile.',
      );
    }

    final isolateClaudeEnvironment = definition.id == 'claude-code';
    final workspace = _workspace ??= await Directory.systemTemp.createTemp(
      'varian-ai-agent-${definition.id}-',
    );
    final isolateHermesEnvironment = definition.id == 'hermes';
    final hermesProfile = isolateHermesEnvironment
        ? await HermesAcpProfile.prepare(
            hermesRootDirectory:
                _hermesRootDirectoryOverride ??
                _platformDefaultHermesRootDirectory(),
            profileName: _hermesProfileNameOverride ?? 'canvas-agent',
          )
        : null;
    final processEnvironment = hermesProfile == null
        ? <String, String>{
            if (isolateClaudeEnvironment)
              for (final entry in Platform.environment.entries)
                if (!entry.key.toUpperCase().startsWith('CLAUDE_') &&
                    !entry.key.toUpperCase().startsWith('ANTHROPIC_'))
                  entry.key: entry.value,
            ...definition.environment,
            ...environment,
          }
        : hermesProfile.buildProcessEnvironment(
            parentEnvironment: Platform.environment,
            workspaceDirectory: workspace,
          );
    if (definition.id == 'claude-code') {
      final appSupport = await getApplicationSupportDirectory();
      final configDirectory = Directory(
        '${appSupport.path}${Platform.pathSeparator}varian${Platform.pathSeparator}claude-agent',
      );
      await configDirectory.create(recursive: true);
      processEnvironment['CLAUDE_CONFIG_DIR'] = configDirectory.path;
    }
    _processEnvironment = Map.unmodifiable(processEnvironment);
    try {
      _process = await Process.start(
        definition.executable,
        definition.arguments,
        workingDirectory: workspace.path,
        environment: processEnvironment,
        includeParentEnvironment:
            !isolateClaudeEnvironment && !isolateHermesEnvironment,
        runInShell:
            Platform.isWindows &&
            definition.id != customACPAgentId &&
            definition.id != 'hermes',
      );
    } on ProcessException {
      throw AIAgentRuntimeException(
        'Could not start ${definition.name}. ${definition.setupInstructions}',
      );
    }

    final process = _process!;
    _running = true;
    _stdoutSubscription = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_handleLine, onError: _handleStreamError);
    // ACP messages use stdout. Drain stderr without retaining it because
    // vendor startup logs can contain account or environment details.
    _stderrSubscription = process.stderr.listen((_) {}, onError: (_) {});
    unawaited(
      process.exitCode.then((code) {
        _running = false;
        if (!_closing) {
          _failPending(
            AIAgentRuntimeException(
              '${definition.name} stopped unexpectedly (exit code $code).',
            ),
          );
        }
      }),
    );

    final initialized = await _request('initialize', const {
      'protocolVersion': 1,
      'clientCapabilities': {
        'auth': {'terminal': true},
        'session': {
          'configOptions': {'boolean': <String, Object?>{}},
        },
      },
      'clientInfo': {'name': 'varian', 'title': 'Varian', 'version': '1.0.0'},
    }, timeout: const Duration(seconds: 30));
    if (initialized['protocolVersion'] != 1) {
      throw AIAgentRuntimeException(
        '${definition.name} does not support stable ACP v1.',
      );
    }

    final agentInfo = initialized['agentInfo'];
    if (agentInfo is Map) {
      _agentName = _safeDisplayText(agentInfo['title'] ?? agentInfo['name']);
      _agentVersion = _safeDisplayText(agentInfo['version']);
    }
    final rawAuthMethods = initialized['authMethods'];
    if (rawAuthMethods is List) {
      _authMethods = rawAuthMethods
          .whereType<Map>()
          .map((raw) {
            final rawArguments = raw['args'];
            final arguments =
                rawArguments is List &&
                    rawArguments.length <= 32 &&
                    rawArguments.every(
                      (value) => value is String && value.length <= 512,
                    )
                ? rawArguments.cast<String>()
                : const <String>[];
            final rawEnvironment = raw['env'];
            final environment = <String, String>{};
            if (rawEnvironment is Map && rawEnvironment.length <= 32) {
              for (final entry in rawEnvironment.entries) {
                final name = entry.key.toString();
                final value = entry.value;
                if (RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name) &&
                    value is String &&
                    value.length <= 4096) {
                  environment[name] = value;
                }
              }
            }
            return AIAgentAuthMethod(
              id: raw['id']?.toString() ?? '',
              name: _safeDisplayText(raw['name']) ?? 'Sign in',
              description: _safeDisplayText(raw['description']),
              type: raw['type']?.toString() ?? 'agent',
              arguments: arguments,
              environment: environment,
            );
          })
          .where((method) => method.id.isNotEmpty)
          .toList(growable: false);
    }
    final capabilities = initialized['agentCapabilities'];
    final auth = capabilities is Map ? capabilities['auth'] : null;
    _hasLogout = auth is Map && auth['logout'] != null;
    final mcpCapabilities = capabilities is Map
        ? capabilities['mcpCapabilities']
        : null;
    _supportsHttpMcp =
        mcpCapabilities is Map && mcpCapabilities['http'] == true;
    _pythonExecutable = _supportsHttpMcp ? null : await _findPythonExecutable();
    _supportsCanvasTools = _supportsHttpMcp || _pythonExecutable != null;
    final promptCapabilities = capabilities is Map
        ? capabilities['promptCapabilities']
        : null;
    _supportsImagePrompts =
        promptCapabilities is Map && promptCapabilities['image'] == true;
  }

  Future<void> authenticate(String methodId) async {
    final method = _authMethods
        .where((value) => value.id == methodId)
        .firstOrNull;
    if (method == null) {
      throw const AIAgentRuntimeException(
        'That authentication method is no longer available. Reconnect the agent.',
      );
    }
    if (!method.canAuthenticateInApp) {
      throw const AIAgentRuntimeException(
        'This agent requires terminal authentication. Complete its setup in the agent CLI, then reconnect.',
      );
    }
    await _request('authenticate', {'methodId': methodId});
  }

  Future<AIAgentTerminalAuthSession> startTerminalAuthentication(
    String methodId,
  ) async {
    final method = _authMethods
        .where((value) => value.id == methodId)
        .firstOrNull;
    if (method == null || method.type != 'terminal') {
      throw const AIAgentRuntimeException(
        'That terminal sign-in method is no longer available. Reconnect the agent.',
      );
    }
    if (method.hasUnsafeTerminalEnvironment) {
      throw const AIAgentRuntimeException(
        'This sign-in method requests environment variables that can alter executable lookup, code loading, network routing, or certificate trust. Varian blocks those overrides.',
      );
    }
    if (Platform.isWindows &&
        method.arguments.any(
          (argument) => RegExp(r'[%!&|<>^"\r\n]').hasMatch(argument),
        )) {
      throw const AIAgentRuntimeException(
        'This sign-in method has shell-sensitive arguments and cannot be launched safely on Windows.',
      );
    }
    final workspace = _workspace;
    if (workspace == null || !isRunning) {
      throw const AIAgentRuntimeException('Connect the agent first.');
    }
    final environment = <String, String>{
      ..._processEnvironment,
      ...method.environment,
    };
    final process = await Process.start(
      definition.executable,
      [...definition.arguments, ...method.arguments],
      workingDirectory: workspace.path,
      environment: environment,
      includeParentEnvironment:
          definition.id != 'claude-code' && definition.id != 'hermes',
      runInShell:
          Platform.isWindows &&
          definition.id != customACPAgentId &&
          definition.id != 'hermes',
    );
    final output = StreamController<String>();
    final stdoutDone = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(output.add, onError: output.addError)
        .asFuture<void>();
    final stderrDone = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(output.add, onError: output.addError)
        .asFuture<void>();
    var exited = false;
    final rawExitCode = process.exitCode;
    final exitCode = rawExitCode.then((code) async {
      exited = true;
      await Future.wait([stdoutDone, stderrDone]);
      if (!output.isClosed) await output.close();
      return code;
    });
    return AIAgentTerminalAuthSession(
      output: output.stream,
      exitCode: exitCode,
      writeInput: (input) async {
        if (exited) {
          throw const AIAgentRuntimeException(
            'The sign-in terminal is no longer accepting input.',
          );
        }
        process.stdin.write(input);
        await process.stdin.flush();
      },
      cancel: () async {
        if (exited) return;
        process.kill();
        try {
          await process.stdin.close();
        } catch (_) {}
      },
    );
  }

  Future<void> logout() async {
    if (!_hasLogout) {
      throw AIAgentRuntimeException(
        '${definition.name} does not advertise ACP logout.',
      );
    }
    await _request('logout', const {});
  }

  Future<List<AIAgentSessionConfigOption>> prepareSession(
    String projectId, {
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async {
    await _sessionForProject(projectId, canvasToolHandler: canvasToolHandler);
    return _configOptionsByProject[projectId] ?? const [];
  }

  Future<List<AIAgentSessionConfigOption>> setSessionConfigOption(
    String projectId,
    String configId,
    Object value, {
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async {
    final sessionId = await _sessionForProject(
      projectId,
      canvasToolHandler: canvasToolHandler,
    );
    final options = _configOptionsByProject[projectId] ?? const [];
    final option = options.where((item) => item.id == configId).firstOrNull;
    if (option == null || !option.accepts(value)) {
      throw AIAgentRuntimeException(
        '${definition.name} no longer offers that configuration value. Refresh its session settings and try again.',
      );
    }
    final requiredMode = definition.requiredSafeModeId;
    if (option.category == 'mode' &&
        requiredMode != null &&
        value != requiredMode) {
      throw AIAgentRuntimeException(
        '${definition.name} must stay in its required "$requiredMode" mode while connected to Varian.',
      );
    }
    final result = await _request('session/set_config_option', {
      'sessionId': sessionId,
      'configId': configId,
      if (option.isBoolean) 'type': 'boolean',
      'value': value,
    });
    final updatedOptions = AIAgentSessionConfigOption.parseList(
      result['configOptions'],
    );
    final confirmed = updatedOptions
        .where((item) => item.id == configId)
        .firstOrNull;
    if (updatedOptions.isEmpty || confirmed?.currentValue != value) {
      throw AIAgentRuntimeException(
        '${definition.name} did not confirm the updated session settings.',
      );
    }
    _configOptionsByProject[projectId] = updatedOptions;
    return updatedOptions;
  }

  Future<String> sendPrompt({
    required String projectId,
    required String prompt,
    String? imageBase64,
    String? imageMimeType,
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) {
    final next = _promptQueue.then(
      (_) => _sendPrompt(
        projectId,
        prompt,
        imageBase64: imageBase64,
        imageMimeType: imageMimeType,
        canvasToolHandler: canvasToolHandler,
      ),
    );
    _promptQueue = next.then<void>((_) {}, onError: (_) {});
    return next;
  }

  Future<String> _sendPrompt(
    String projectId,
    String prompt, {
    String? imageBase64,
    String? imageMimeType,
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async {
    if (imageBase64?.trim().isNotEmpty == true && !_supportsImagePrompts) {
      throw AIAgentRuntimeException(
        '${definition.name} does not support image prompts over ACP.',
      );
    }
    final sessionId = await _sessionForProject(
      projectId,
      canvasToolHandler: canvasToolHandler,
    );
    _activePromptProjectId = projectId;
    final buffer = StringBuffer();
    _activeResponse = buffer;
    try {
      await _request('session/prompt', {
        'sessionId': sessionId,
        'prompt': [
          {'type': 'text', 'text': prompt},
          if (imageBase64?.trim().isNotEmpty == true)
            {
              'type': 'image',
              'mimeType': imageMimeType ?? 'image/png',
              'data': _imageDataOnly(imageBase64!),
            },
        ],
      }, timeout: const Duration(minutes: 5));
      _projectsWithConversations.add(projectId);
    } finally {
      if (identical(_activeResponse, buffer)) _activeResponse = null;
      if (_activePromptProjectId == projectId) _activePromptProjectId = null;
    }
    final response = buffer.toString().trim();
    if (response.isEmpty) {
      throw AIAgentRuntimeException(
        '${definition.name} finished without a text response.',
      );
    }
    return response;
  }

  Future<void> cancelPrompt(String projectId) async {
    final sessionId = _sessionsByProject[projectId];
    final process = _process;
    if (sessionId == null ||
        _activePromptProjectId != projectId ||
        process == null ||
        !isRunning) {
      return;
    }
    // Revoke the canvas capability before notifying the agent. A tool request
    // that arrives after Cancel must not keep mutating the current project.
    _canvasToolServers[projectId]?.updateHandler(null);
    process.stdin.writeln(
      jsonEncode({
        'jsonrpc': '2.0',
        'method': 'session/cancel',
        'params': {'sessionId': sessionId},
      }),
    );
    await process.stdin.flush();
  }

  Future<String> _sessionForProject(
    String projectId, {
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async {
    final existing = _sessionsByProject[projectId];
    if (existing != null) {
      final server = _canvasToolServers[projectId];
      if (canvasToolHandler != null && server == null) {
        throw AIAgentRuntimeException(
          '${definition.name} session was created without canvas tools. Disconnect and reconnect the agent, then try again.',
        );
      }
      server?.updateHandler(canvasToolHandler);
      return existing;
    }
    if (canvasToolHandler != null && !_supportsCanvasTools) {
      throw AIAgentRuntimeException(
        '${definition.name} does not advertise HTTP MCP and no local Python runtime is available for the required MCP stdio bridge.',
      );
    }

    final workspace = _workspace ??= await Directory.systemTemp.createTemp(
      'varian-ai-agent-${definition.id}-',
    );
    final projectWorkspace = Directory(
      '${workspace.path}${Platform.pathSeparator}project-${_nextWorkspace++}',
    );
    await projectWorkspace.create(recursive: true);
    final server = canvasToolHandler == null
        ? null
        : await _AIAgentMcpServer.start(canvasToolHandler);
    Map<String, dynamic> session;
    try {
      session = await _request('session/new', {
        'cwd': projectWorkspace.path,
        'mcpServers': server == null
            ? const <Object>[]
            : <Object>[
                _supportsHttpMcp
                    ? server.acpConfiguration
                    : server.stdioAcpConfiguration(_pythonExecutable!),
              ],
      }, timeout: const Duration(seconds: 45));
    } catch (_) {
      await server?.close();
      rethrow;
    }
    final sessionId = session['sessionId']?.toString().trim();
    if (sessionId == null || sessionId.isEmpty) {
      await server?.close();
      throw AIAgentRuntimeException(
        '${definition.name} did not return a valid ACP session ID.',
      );
    }
    late final List<AIAgentSessionConfigOption> configOptions;
    try {
      configOptions = await _applySafeMode(sessionId, session);
    } catch (_) {
      await server?.close();
      rethrow;
    }
    _sessionsByProject[projectId] = sessionId;
    _projectsBySession[sessionId] = projectId;
    _configOptionsByProject[projectId] = configOptions;
    if (server != null) _canvasToolServers[projectId] = server;
    return sessionId;
  }

  Future<List<AIAgentSessionConfigOption>> _applySafeMode(
    String sessionId,
    Map<String, dynamic> session,
  ) async {
    var configOptions = AIAgentSessionConfigOption.parseList(
      session['configOptions'],
    );
    final requiredMode = definition.requiredSafeModeId;
    if (requiredMode == null) return configOptions;

    final configMode = configOptions
        .where((option) => option.category == 'mode')
        .firstOrNull;
    if (configMode != null) {
      if (!configMode.accepts(requiredMode)) {
        throw AIAgentRuntimeException(
          '${definition.name} does not expose the required "$requiredMode" mode. The session was not started.',
        );
      }
      if (configMode.currentValue != requiredMode) {
        final result = await _request('session/set_config_option', {
          'sessionId': sessionId,
          'configId': configMode.id,
          'value': requiredMode,
        });
        configOptions = AIAgentSessionConfigOption.parseList(
          result['configOptions'],
        );
      }
      final appliedMode = configOptions
          .where((option) => option.id == configMode.id)
          .firstOrNull;
      if (appliedMode?.currentValue != requiredMode) {
        throw AIAgentRuntimeException(
          '${definition.name} did not confirm its required "$requiredMode" mode. The session was not started.',
        );
      }
      return configOptions;
    }

    final modes = session['modes'];
    final available = modes is Map ? modes['availableModes'] : null;
    if (available is! List) {
      throw AIAgentRuntimeException(
        '${definition.name} did not report its safe "$requiredMode" mode. Update its ACP adapter before using it here.',
      );
    }
    final hasMode = available.whereType<Map>().any(
      (mode) => mode['id']?.toString() == requiredMode,
    );
    if (!hasMode) {
      throw AIAgentRuntimeException(
        '${definition.name} does not expose the required "$requiredMode" mode. The session was not started.',
      );
    }
    await _request('session/set_mode', {
      'sessionId': sessionId,
      'modeId': requiredMode,
    });
    return configOptions;
  }

  Future<String?> _findPythonExecutable() async {
    final candidates = Platform.isWindows
        ? const [
            (command: 'python', arguments: <String>['-c']),
            (command: 'py', arguments: <String>['-3', '-c']),
          ]
        : const [
            (command: 'python3', arguments: <String>['-c']),
            (command: 'python', arguments: <String>['-c']),
          ];
    for (final candidate in candidates) {
      try {
        final result = await Process.run(candidate.command, [
          ...candidate.arguments,
          'import sys; print(sys.executable)',
        ]).timeout(const Duration(seconds: 3));
        if (result.exitCode != 0) continue;
        final executable = result.stdout.toString().trim();
        if (executable.isNotEmpty && await File(executable).exists()) {
          return executable;
        }
      } catch (_) {
        // Try the next standard Python launcher.
      }
    }
    return null;
  }

  Future<Map<String, dynamic>> _request(
    String method,
    Map<String, Object?> params, {
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final process = _process;
    if (process == null || !isRunning) {
      throw AIAgentRuntimeException('${definition.name} is not running.');
    }
    final id = _requestId++;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    try {
      process.stdin.writeln(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': id,
          'method': method,
          'params': params,
        }),
      );
      await process.stdin.flush();
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      throw AIAgentRuntimeException(
        '${definition.name} did not respond to "$method" in time.',
      );
    } finally {
      _pending.remove(id);
    }
  }

  void _handleLine(String line) {
    final decoded = jsonDecodeOrNull(line);
    if (decoded is! Map) return;
    final message = Map<String, dynamic>.from(decoded);
    final id = message['id'];
    if ((id is int || id is String) && _pending.containsKey(id)) {
      final pending = _pending[id]!;
      if (message['error'] is Map) {
        final error = Map<String, dynamic>.from(message['error'] as Map);
        final rawMessage = _safeErrorText(error['message']);
        final errorCode = error['code']?.toString();
        final errorMessage = errorCode == 'auth_required'
            ? 'Authentication required${rawMessage == null ? '.' : ': $rawMessage'}'
            : rawMessage ?? '${definition.name} rejected an ACP request.';
        pending.completeError(AIAgentRuntimeException(errorMessage));
      } else {
        final result = message['result'];
        pending.complete(
          result is Map
              ? Map<String, dynamic>.from(result)
              : <String, dynamic>{},
        );
      }
      return;
    }

    final method = message['method']?.toString();
    if (method == 'session/update') {
      _trackSessionConfigUpdate(message['params']);
      _trackCanvasToolCall(message['params']);
      _collectAgentText(message['params']);
    } else if (method == 'session/request_permission' &&
        (id is int || id is String)) {
      _answerPermissionRequest(message);
    } else if (id is int || id is String) {
      _writeMessage({
        'jsonrpc': '2.0',
        'id': id,
        'error': {'code': -32601, 'message': 'Method not supported by Varian.'},
      });
    }
  }

  void _trackSessionConfigUpdate(Object? rawParams) {
    if (rawParams is! Map || rawParams['update'] is! Map) return;
    final params = Map<String, dynamic>.from(rawParams);
    final update = Map<String, dynamic>.from(rawParams['update'] as Map);
    if (update['sessionUpdate']?.toString() != 'config_option_update') return;
    final sessionId = params['sessionId']?.toString();
    final projectId = sessionId == null ? null : _projectsBySession[sessionId];
    if (projectId == null) return;
    _configOptionsByProject[projectId] = AIAgentSessionConfigOption.parseList(
      update['configOptions'],
    );
  }

  void _collectAgentText(Object? rawParams) {
    if (rawParams is! Map) return;
    final update = rawParams['update'];
    if (update is! Map ||
        update['sessionUpdate']?.toString() != 'agent_message_chunk') {
      return;
    }
    final content = update['content'];
    if (content is! Map || content['type']?.toString() != 'text') return;
    final text = content['text']?.toString();
    final buffer = _activeResponse;
    if (buffer == null ||
        text == null ||
        buffer.length >= _maxResponseCharacters) {
      return;
    }
    final remaining = _maxResponseCharacters - buffer.length;
    buffer.write(
      text.length <= remaining ? text : text.substring(0, remaining),
    );
  }

  void _trackCanvasToolCall(Object? rawParams) {
    if (rawParams is! Map || rawParams['update'] is! Map) return;
    final update = Map<String, dynamic>.from(rawParams['update'] as Map);
    final callId = update['toolCallId']?.toString();
    if (callId == null || callId.isEmpty) return;
    final name = update['name']?.toString();
    final serverName = update['serverName']?.toString();
    final toolName = _resolveCanvasToolName(name, serverName: serverName);
    if (toolName != null) {
      _knownCanvasToolCalls[callId] = toolName;
      while (_knownCanvasToolCalls.length > 200) {
        _knownCanvasToolCalls.remove(_knownCanvasToolCalls.keys.first);
      }
    }
  }

  void _answerPermissionRequest(Map<String, dynamic> message) {
    final id = message['id'];
    if (id is! int && id is! String) return;
    final params = message['params'];
    final toolCall = params is Map && params['toolCall'] is Map
        ? Map<String, dynamic>.from(params['toolCall'] as Map)
        : const <String, dynamic>{};
    final rawInput = toolCall['rawInput'] is Map
        ? Map<String, dynamic>.from(toolCall['rawInput'] as Map)
        : const <String, dynamic>{};
    final serverName = _firstNonEmptyString(rawInput, const [
      'serverName',
      'server_name',
      'mcpServer',
      'mcp_server',
    ]);
    final toolName = _firstNonEmptyString(rawInput, const [
      'toolName',
      'tool_name',
      'name',
    ]);
    final callId = toolCall['toolCallId']?.toString();
    final rememberedToolName = callId == null
        ? null
        : _knownCanvasToolCalls[callId];
    final resolvedToolName = _resolveCanvasToolName(
      toolName ?? toolCall['name']?.toString() ?? toolCall['title']?.toString(),
      serverName: serverName,
    );
    final approvedToolName = resolvedToolName ?? rememberedToolName;
    final isVarianCanvasTool = approvedToolName != null;
    final rawOptions = params is Map ? params['options'] : null;
    final allowingOption = rawOptions is List
        ? rawOptions.whereType<Map>().where((option) {
            final kind = option['kind']?.toString().toLowerCase() ?? '';
            return isVarianCanvasTool && kind == 'allow_once';
          }).firstOrNull
        : null;
    final rejectingOption = allowingOption == null && rawOptions is List
        ? rawOptions.whereType<Map>().where((option) {
            final kind = option['kind']?.toString().toLowerCase() ?? '';
            return kind.startsWith('reject');
          }).firstOrNull
        : null;
    final selectedOption = allowingOption ?? rejectingOption;
    final optionId = selectedOption?['optionId']?.toString();
    final isAllowed = allowingOption != null && optionId != null;
    if (isAllowed && callId != null) _knownCanvasToolCalls.remove(callId);
    _writeMessage({
      'jsonrpc': '2.0',
      'id': id,
      'result': {
        'outcome': optionId == null
            ? {'outcome': 'cancelled'}
            : {'outcome': 'selected', 'optionId': optionId},
      },
    });
  }

  String? _resolveCanvasToolName(String? rawName, {String? serverName}) {
    final normalizedServer = serverName?.trim().toLowerCase();
    final normalizedName = rawName?.trim().toLowerCase();
    if (normalizedName == null || normalizedName.isEmpty) return null;
    for (final tool in aiCanvasAgentTools) {
      if (normalizedServer == 'varian_canvas' && normalizedName == tool.name) {
        return tool.name;
      }
      if (normalizedName == 'varian_canvas_${tool.name}' ||
          normalizedName == 'varian_canvas.${tool.name}' ||
          normalizedName == 'varian_canvas:${tool.name}') {
        return tool.name;
      }
    }
    return null;
  }

  void _writeMessage(Map<String, Object?> message) {
    final process = _process;
    if (process == null || !isRunning) return;
    process.stdin.writeln(jsonEncode(message));
    unawaited(process.stdin.flush().catchError((_) {}));
  }

  void _handleStreamError(Object _) {
    _running = false;
    _failPending(
      AIAgentRuntimeException(
        '${definition.name} closed its ACP output stream.',
      ),
    );
  }

  void _failPending(Object error) {
    for (final pending in _pending.values.toList(growable: false)) {
      if (!pending.isCompleted) pending.completeError(error);
    }
    _pending.clear();
  }

  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    _running = false;
    _failPending(const AIAgentRuntimeException('The agent connection closed.'));
    await _stdoutSubscription?.cancel();
    await _stderrSubscription?.cancel();
    final process = _process;
    _process = null;
    if (process != null) {
      process.kill();
      try {
        await process.exitCode.timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    final workspace = _workspace;
    _workspace = null;
    final toolServers = _canvasToolServers.values.toList(growable: false);
    _canvasToolServers.clear();
    _sessionsByProject.clear();
    _projectsBySession.clear();
    _projectsWithConversations.clear();
    _configOptionsByProject.clear();
    await Future.wait(toolServers.map((server) => server.close()));
    if (workspace != null && await workspace.exists()) {
      try {
        await workspace.delete(recursive: true);
      } catch (_) {}
    }
  }
}

class _AIAgentMcpServer {
  static const _maxRequestBytes = 256 * 1024;
  static const _defaultProtocolVersion = '2025-11-25';
  static const _handshakeVersions = <String>{
    '2024-11-05',
    '2025-03-26',
    '2025-06-18',
    '2025-11-25',
  };

  final HttpServer _server;
  final String _path;
  final String _token;
  String _protocolVersion = _defaultProtocolVersion;
  AIAgentCanvasToolHandler? _handler;
  late final StreamSubscription<HttpRequest> _subscription;

  /// In-memory project-file service for the MCP parity tools. The app's
  /// repo files live on the desktop filesystem; the bridge serves the
  /// same core service over this store so behavior matches the CLI
  /// contract in tests and in sessions without a repo checkout. The
  /// core rules (dry-run default, confirmed gate, exit codes) are the
  /// ones proven by project_file_service_test.
  ///
  /// Journal authentication (phase-3 wiring gate): this surface is a
  /// PERSISTENT MCP write surface (`requireJournalSecret: true` on
  /// both the store and the service). A confirmed apply loads the
  /// persistent secret from `JournalSecretStore` (per-user support
  /// directory, outside any repo checkout — see that file's threat
  /// model) and stamps it; when the secret cannot be established the
  /// confirmed apply is refused by name (`journalSecretUnavailable`)
  /// instead of writing an unauthenticated journal. Dry-runs and
  /// `validate`/`diff` never touch the secret.
  late final ProjectFileService _projectFileService = ProjectFileService(
    store: MemoryProjectFileStore.requiredSecret(null, _journalSecret),
    journalSecret: _journalSecret,
    requireJournalSecret: true,
  );

  /// Persistent journal secret loaded at [start]; null when it could
  /// not be established (writes then refuse by name, reads still work).
  final String? _journalSecret;

  _AIAgentMcpServer._(
    this._server,
    this._path,
    this._token,
    this._handler,
    this._journalSecret,
  ) {
    _subscription = _server.listen((request) {
      unawaited(_handle(request));
    });
  }

  static Future<_AIAgentMcpServer> start(
    AIAgentCanvasToolHandler handler,
  ) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final random = Random.secure();
    final path = base64Url
        .encode(List<int>.generate(24, (_) => random.nextInt(256)))
        .replaceAll('=', '');
    final token = base64Url
        .encode(List<int>.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
    // Phase-3 wiring gate: establish the persistent journal secret
    // ONCE for this bridge (minted on first use, reused after).
    // Failure leaves the secret null: confirmed applies then refuse
    // by name (`journalSecretUnavailable`) while read-only tools
    // keep working — never an unauthenticated write.
    String? journalSecret;
    try {
      journalSecret = await loadProductionJournalSecret();
    } on JournalSecretFailure {
      journalSecret = null;
    } on FileSystemException {
      journalSecret = null;
    } on Object {
      journalSecret = null;
    }
    return _AIAgentMcpServer._(
      server,
      '/mcp/$path',
      token,
      handler,
      journalSecret,
    );
  }

  Map<String, Object?> get acpConfiguration => {
    'type': 'http',
    'name': 'varian_canvas',
    'url': 'http://${_server.address.address}:${_server.port}$_path',
    'headers': [
      {'name': 'Authorization', 'value': 'Bearer $_token'},
    ],
  };

  Map<String, Object?> stdioAcpConfiguration(String pythonExecutable) =>
      aiAgentMcpStdioConfiguration(
        command: pythonExecutable,
        url: 'http://${_server.address.address}:${_server.port}$_path',
        token: _token,
      );

  void updateHandler(AIAgentCanvasToolHandler? handler) {
    _handler = handler;
  }

  Future<void> _handle(HttpRequest request) async {
    final remoteAddress = request.connectionInfo?.remoteAddress;
    if (remoteAddress == null || !remoteAddress.isLoopback) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }
    if (request.uri.path != _path) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    if (request.method != 'POST') {
      request.response.statusCode = HttpStatus.methodNotAllowed;
      request.response.headers.set(HttpHeaders.allowHeader, 'POST');
      await request.response.close();
      return;
    }
    if (request.headers.value(HttpHeaders.authorizationHeader) !=
        'Bearer $_token') {
      request.response.statusCode = HttpStatus.unauthorized;
      await request.response.close();
      return;
    }

    final body = BytesBuilder(copy: false);
    await for (final chunk in request) {
      if (body.length + chunk.length > _maxRequestBytes) {
        request.response.statusCode = HttpStatus.requestEntityTooLarge;
        await request.response.close();
        return;
      }
      body.add(chunk);
    }

    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(body.takeBytes()));
    } on FormatException {
      decoded = null;
    }
    if (decoded is! Map) {
      await _writeJson(request.response, {
        'jsonrpc': '2.0',
        'id': null,
        'error': {'code': -32700, 'message': 'Invalid JSON-RPC request.'},
      });
      return;
    }
    final message = Map<String, dynamic>.from(decoded);
    final method = message['method']?.toString();
    if (method == null || method.isEmpty) {
      await _writeJson(request.response, {
        'jsonrpc': '2.0',
        'id': message['id'],
        'error': {'code': -32600, 'message': 'Method is required.'},
      });
      return;
    }
    if (method.startsWith('notifications/')) {
      request.response.statusCode = HttpStatus.accepted;
      await request.response.close();
      return;
    }
    final id = message['id'];
    final params = message['params'] is Map
        ? Map<String, dynamic>.from(message['params'] as Map)
        : const <String, dynamic>{};
    try {
      final result = await _dispatch(method, params);
      await _writeJson(request.response, {
        'jsonrpc': '2.0',
        'id': id,
        'result': result,
      });
    } catch (error) {
      await _writeJson(request.response, {
        'jsonrpc': '2.0',
        'id': id,
        'error': {
          'code': -32603,
          'message': _safeErrorText(error) ?? 'Canvas tool request failed.',
        },
      });
    }
  }

  Future<Map<String, dynamic>> _dispatch(
    String method,
    Map<String, dynamic> params,
  ) async {
    switch (method) {
      case 'initialize':
        final requested = params['protocolVersion']?.toString();
        _protocolVersion = _handshakeVersions.contains(requested)
            ? requested!
            : _defaultProtocolVersion;
        return {
          'protocolVersion': _protocolVersion,
          'capabilities': {
            'tools': {'listChanged': false},
          },
          'serverInfo': {'name': 'varian_canvas', 'version': '1.0.0'},
        };
      case 'ping':
        return const {};
      case 'tools/list':
        return {
          'tools': [...aiCanvasAgentMcpTools, ...projectFileMcpTools],
        };
      case 'tools/call':
        final name = params['name']?.toString();
        final rawArguments = params['arguments'];
        if (rawArguments != null && rawArguments is! Map) {
          return _toolResult({
            'ok': false,
            'error': 'Tool arguments must be an object.',
          });
        }
        final arguments = rawArguments == null
            ? <String, dynamic>{}
            : Map<String, dynamic>.from(rawArguments as Map);
        // Fase 3 project-file parity (spec §7 task 7): same bridge,
        // same token/path/method allowlist/256KB bound; apply needs
        // confirmed:true inside handleProjectFileMcpTool.
        if (name != null &&
            projectFileMcpTools.any((tool) => tool['name'] == name)) {
          final result = await handleProjectFileMcpTool(
            _projectFileService,
            name,
            arguments,
          );
          return _toolResult(result);
        }
        final definition = aiCanvasAgentTools
            .where((tool) => tool.name == name)
            .firstOrNull;
        if (definition == null) {
          return _toolResult({'ok': false, 'error': 'Unknown canvas tool.'});
        }
        final handler = _handler;
        if (handler == null) {
          return _toolResult({
            'ok': false,
            'error': 'Canvas tools are not available for this request.',
          });
        }
        final result = await handler(definition.name, arguments);
        return _toolResult(result);
      default:
        throw const FormatException('Unsupported MCP method.');
    }
  }

  Map<String, dynamic> _toolResult(Map<String, dynamic> result) => {
    'content': [
      {'type': 'text', 'text': jsonEncode(result)},
    ],
    'isError': result['ok'] == false,
  };

  Future<void> _writeJson(
    HttpResponse response,
    Map<String, Object?> body,
  ) async {
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType.json;
    response.headers.set('MCP-Protocol-Version', _protocolVersion);
    response.write(jsonEncode(body));
    await response.close();
  }

  Future<void> close() async {
    await _subscription.cancel();
    await _server.close(force: true);
  }
}

String? _firstNonEmptyString(Map<String, dynamic> values, List<String> keys) {
  for (final key in keys) {
    final value = values[key]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return null;
}

String _imageDataOnly(String value) {
  final normalized = value.trim();
  final comma = normalized.indexOf(',');
  if (normalized.toLowerCase().startsWith('data:image/') && comma >= 0) {
    return normalized.substring(comma + 1);
  }
  return normalized;
}

Object? jsonDecodeOrNull(String source) {
  try {
    return jsonDecode(source);
  } on FormatException {
    return null;
  }
}

String? _safeDisplayText(Object? raw) {
  final text = raw?.toString().trim();
  if (text == null || text.isEmpty) return null;
  return text
      .replaceAll(RegExp(r'[\x00-\x1F]'), ' ')
      .substring(0, text.length > 120 ? 120 : text.length);
}

String? _safeErrorText(Object? raw) {
  final text = _safeDisplayText(raw);
  if (text == null) return null;
  return text
      .replaceAll(
        RegExp(
          r'\b(?:bearer|token|api[_-]?key|authorization|access_token|refresh_token)\s*[:=]\s*[^\s,;]+',
          caseSensitive: false,
        ),
        '[redacted credential]',
      )
      .replaceAll(
        RegExp(r'(?<![A-Za-z0-9])(?:[A-Za-z]:[\\/]|/(?:Users|home)/)[^\s<>]+'),
        '[redacted path]',
      );
}
