import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ai_agent_runtime.dart';
import '../domain/ai_canvas_agent_tools.dart';
import '../domain/ai_agent_registry.dart';
import '../domain/ai_agent_system_prompt.dart';

/// ACP agents are child processes. Flutter web and mobile builds cannot host
/// those processes, so the API-backed agent is the portable option there.
bool canUseLocalAIAgentRuntime() {
  if (kIsWeb) return false;
  return switch (defaultTargetPlatform) {
    TargetPlatform.windows ||
    TargetPlatform.macOS ||
    TargetPlatform.linux ||
    TargetPlatform.fuchsia => true,
    TargetPlatform.android || TargetPlatform.iOS => false,
  };
}

String _webClaudeAgentApiKey = '';

final aiAgentRuntimeProvider = Provider<AIAgentRuntime>((ref) {
  final runtime = createAIAgentRuntime();
  ref.onDispose(() => unawaited(runtime.dispose()));
  return runtime;
});

final aiAgentSettingsProvider =
    StateNotifierProvider<AIAgentSettingsNotifier, AIAgentSettingsState>(
      (ref) => AIAgentSettingsNotifier(ref),
    );

class AIAgentSettingsState {
  final String selectedProviderId;
  final String customExecutable;
  final String customArgumentsJson;
  final bool isConnecting;
  final bool isDisconnecting;
  final bool isConnected;
  final String? connectedAgentName;
  final String? connectedAgentVersion;
  final List<AIAgentAuthMethod> authMethods;
  final bool canLogout;
  final bool supportsImagePrompts;
  final bool supportsCanvasTools;
  final bool isLoadingSessionConfiguration;
  final String? sessionConfigProjectId;
  final List<AIAgentSessionConfigOption> sessionConfigOptions;
  final String? sessionConfigError;
  final AIAgentToolAccessMode toolAccessMode;
  final AIAgentDesignMode designMode;
  final bool showFloatingAiBar;
  final bool claudeApiKeyConfigured;
  final String? message;
  final bool messageIsError;

  const AIAgentSettingsState({
    this.selectedProviderId = openAICompatibleAgentId,
    this.customExecutable = '',
    this.customArgumentsJson = '[]',
    this.isConnecting = false,
    this.isDisconnecting = false,
    this.isConnected = false,
    this.connectedAgentName,
    this.connectedAgentVersion,
    this.authMethods = const [],
    this.canLogout = false,
    this.supportsImagePrompts = false,
    this.supportsCanvasTools = false,
    this.isLoadingSessionConfiguration = false,
    this.sessionConfigProjectId,
    this.sessionConfigOptions = const [],
    this.toolAccessMode = AIAgentToolAccessMode.ask,
    this.designMode = AIAgentDesignMode.style,
    this.showFloatingAiBar = false,
    this.claudeApiKeyConfigured = false,
    this.message,
    this.messageIsError = false,
    this.sessionConfigError,
  });

  AIAgentSettingsState copyWith({
    String? selectedProviderId,
    String? customExecutable,
    String? customArgumentsJson,
    bool? isConnecting,
    bool? isDisconnecting,
    bool? isConnected,
    Object? connectedAgentName = _unset,
    Object? connectedAgentVersion = _unset,
    List<AIAgentAuthMethod>? authMethods,
    bool? canLogout,
    bool? supportsImagePrompts,
    bool? supportsCanvasTools,
    bool? isLoadingSessionConfiguration,
    Object? sessionConfigProjectId = _unset,
    List<AIAgentSessionConfigOption>? sessionConfigOptions,
    Object? sessionConfigError = _unset,
    AIAgentToolAccessMode? toolAccessMode,
    AIAgentDesignMode? designMode,
    bool? showFloatingAiBar,
    bool? claudeApiKeyConfigured,
    Object? message = _unset,
    bool? messageIsError,
  }) => AIAgentSettingsState(
    selectedProviderId: selectedProviderId ?? this.selectedProviderId,
    customExecutable: customExecutable ?? this.customExecutable,
    customArgumentsJson: customArgumentsJson ?? this.customArgumentsJson,
    isConnecting: isConnecting ?? this.isConnecting,
    isDisconnecting: isDisconnecting ?? this.isDisconnecting,
    isConnected: isConnected ?? this.isConnected,
    connectedAgentName: identical(connectedAgentName, _unset)
        ? this.connectedAgentName
        : connectedAgentName as String?,
    connectedAgentVersion: identical(connectedAgentVersion, _unset)
        ? this.connectedAgentVersion
        : connectedAgentVersion as String?,
    authMethods: authMethods ?? this.authMethods,
    canLogout: canLogout ?? this.canLogout,
    supportsImagePrompts: supportsImagePrompts ?? this.supportsImagePrompts,
    supportsCanvasTools: supportsCanvasTools ?? this.supportsCanvasTools,
    isLoadingSessionConfiguration:
        isLoadingSessionConfiguration ?? this.isLoadingSessionConfiguration,
    sessionConfigProjectId: identical(sessionConfigProjectId, _unset)
        ? this.sessionConfigProjectId
        : sessionConfigProjectId as String?,
    sessionConfigOptions: sessionConfigOptions ?? this.sessionConfigOptions,
    sessionConfigError: identical(sessionConfigError, _unset)
        ? this.sessionConfigError
        : sessionConfigError as String?,
    toolAccessMode: toolAccessMode ?? this.toolAccessMode,
    designMode: designMode ?? this.designMode,
    showFloatingAiBar: showFloatingAiBar ?? this.showFloatingAiBar,
    claudeApiKeyConfigured:
        claudeApiKeyConfigured ?? this.claudeApiKeyConfigured,
    message: identical(message, _unset) ? this.message : message as String?,
    messageIsError: messageIsError ?? this.messageIsError,
  );

  static const Object _unset = Object();
}

class AIAgentSettingsNotifier extends StateNotifier<AIAgentSettingsState> {
  static const _selectedAgentKey = 'ai_agent_selected_provider';
  static const _customExecutableKey = 'ai_agent_custom_executable';
  static const _customArgumentsKey = 'ai_agent_custom_arguments';
  static const _toolAccessModeKey = 'ai_agent_tool_access_mode';
  static const _designModeKey = 'ai_agent_design_mode';
  static const _showFloatingAiBarKey = 'ai_agent_show_floating_bar';
  static const _legacyStyleModeEnabledKey = 'ai_agent_style_mode_enabled';
  static const _claudeApiKeyStorageKey = 'claude_agent_api_key';
  static const _secureStorage = FlutterSecureStorage();

  final Ref _ref;
  String _claudeApiKey = '';
  bool _selectionChanged = false;
  bool _claudeKeyChanged = false;
  late final Future<void> _ready;

  AIAgentSettingsNotifier(this._ref) : super(const AIAgentSettingsState()) {
    _ready = _loadSettings();
  }

  Future<void> get ready => _ready;

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedAgent = prefs.getString(_selectedAgentKey);
      final savedToolAccessMode = AIAgentToolAccessMode.values.firstWhere(
        (mode) => mode.name == prefs.getString(_toolAccessModeKey),
        orElse: () => AIAgentToolAccessMode.ask,
      );
      final savedDesignMode = prefs.containsKey(_designModeKey)
          ? aiAgentDesignModeFromName(prefs.getString(_designModeKey))
          : (prefs.getBool(_legacyStyleModeEnabledKey) ?? true)
          ? AIAgentDesignMode.style
          : AIAgentDesignMode.general;
      final savedShowFloatingAiBar =
          prefs.getBool(_showFloatingAiBarKey) ?? false;
      if (!_selectionChanged &&
          aiAgentDefinitionById(savedAgent ?? '') != null &&
          savedAgent != openAICompatibleAgentId &&
          canUseLocalAIAgentRuntime()) {
        state = state.copyWith(
          selectedProviderId: savedAgent,
          customExecutable: prefs.getString(_customExecutableKey) ?? '',
          customArgumentsJson: prefs.getString(_customArgumentsKey) ?? '[]',
          toolAccessMode: savedToolAccessMode,
          designMode: savedDesignMode,
          showFloatingAiBar: savedShowFloatingAiBar,
        );
      } else {
        state = state.copyWith(
          customExecutable: prefs.getString(_customExecutableKey) ?? '',
          customArgumentsJson: prefs.getString(_customArgumentsKey) ?? '[]',
          toolAccessMode: savedToolAccessMode,
          designMode: savedDesignMode,
          showFloatingAiBar: savedShowFloatingAiBar,
        );
      }
    } catch (_) {}

    if (!_claudeKeyChanged) {
      try {
        _claudeApiKey = kIsWeb
            ? _webClaudeAgentApiKey
            : await _secureStorage.read(key: _claudeApiKeyStorageKey) ?? '';
      } catch (_) {
        _claudeApiKey = '';
      }
      state = state.copyWith(
        claudeApiKeyConfigured: _claudeApiKey.trim().isNotEmpty,
      );
    }
  }

  Future<void> selectProvider(String providerId) async {
    if (aiAgentDefinitionById(providerId) == null) return;
    final previousProviderId = state.selectedProviderId;
    if (previousProviderId == providerId) return;
    _selectionChanged = true;
    state = state.copyWith(
      selectedProviderId: providerId,
      isConnecting: false,
      isDisconnecting: false,
      isConnected: false,
      connectedAgentName: null,
      connectedAgentVersion: null,
      authMethods: const [],
      canLogout: false,
      supportsImagePrompts: false,
      supportsCanvasTools: false,
      isLoadingSessionConfiguration: false,
      sessionConfigProjectId: null,
      sessionConfigOptions: const [],
      sessionConfigError: null,
      message: null,
      messageIsError: false,
    );
    if (previousProviderId != providerId &&
        previousProviderId != openAICompatibleAgentId) {
      try {
        await _ref.read(aiAgentRuntimeProvider).disconnect(previousProviderId);
      } catch (error) {
        final previousDefinition = aiAgentDefinitionById(previousProviderId);
        final message = error is AIAgentRuntimeException
            ? error.message
            : 'The ${previousDefinition?.name ?? 'previous agent'} process could not be fully stopped. Reconnect it or restart the app if it remains active.';
        if (state.selectedProviderId == providerId) {
          state = state.copyWith(message: message, messageIsError: true);
        }
      }
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_selectedAgentKey, providerId);
    } catch (_) {}
  }

  Future<void> setToolAccessMode(AIAgentToolAccessMode mode) async {
    state = state.copyWith(toolAccessMode: mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_toolAccessModeKey, mode.name);
    } catch (_) {
      state = state.copyWith(
        message: 'Could not save the agent access mode.',
        messageIsError: true,
      );
    }
  }

  Future<void> setDesignMode(AIAgentDesignMode mode) async {
    state = state.copyWith(designMode: mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_designModeKey, mode.name);
    } catch (_) {
      state = state.copyWith(
        message: 'Could not save the agent design mode.',
        messageIsError: true,
      );
    }
  }

  Future<void> setShowFloatingAiBar(bool value) async {
    state = state.copyWith(showFloatingAiBar: value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_showFloatingAiBarKey, value);
    } catch (_) {
      state = state.copyWith(
        message: 'Could not save the floating AI bar setting.',
        messageIsError: true,
      );
    }
  }

  Future<void> setClaudeApiKey(String value) async {
    final key = value.trim();
    _claudeKeyChanged = true;
    try {
      await _ref.read(aiAgentRuntimeProvider).disconnect('claude-code');
      if (kIsWeb) {
        _webClaudeAgentApiKey = key;
      } else if (key.isEmpty) {
        await _secureStorage.delete(key: _claudeApiKeyStorageKey);
      } else {
        await _secureStorage.write(key: _claudeApiKeyStorageKey, value: key);
      }
      _claudeApiKey = key;
      state = state.copyWith(
        isConnected: state.selectedProviderId == 'claude-code'
            ? false
            : state.isConnected,
        connectedAgentName: state.selectedProviderId == 'claude-code'
            ? null
            : state.connectedAgentName,
        connectedAgentVersion: state.selectedProviderId == 'claude-code'
            ? null
            : state.connectedAgentVersion,
        authMethods: state.selectedProviderId == 'claude-code'
            ? const []
            : state.authMethods,
        canLogout: state.selectedProviderId == 'claude-code'
            ? false
            : state.canLogout,
        supportsImagePrompts: state.selectedProviderId == 'claude-code'
            ? false
            : state.supportsImagePrompts,
        supportsCanvasTools: state.selectedProviderId == 'claude-code'
            ? false
            : state.supportsCanvasTools,
        isLoadingSessionConfiguration: false,
        sessionConfigProjectId: state.selectedProviderId == 'claude-code'
            ? null
            : state.sessionConfigProjectId,
        sessionConfigOptions: state.selectedProviderId == 'claude-code'
            ? const []
            : state.sessionConfigOptions,
        sessionConfigError: state.selectedProviderId == 'claude-code'
            ? null
            : state.sessionConfigError,
        claudeApiKeyConfigured: key.isNotEmpty,
        message: key.isEmpty
            ? 'Anthropic API key removed.'
            : 'Anthropic API key saved securely on this device.',
        messageIsError: false,
      );
    } catch (_) {
      state = state.copyWith(
        message: 'Could not save the Anthropic API key securely.',
        messageIsError: true,
      );
    }
  }

  Future<bool> setCustomACPCommand({
    required String executable,
    required String argumentsJson,
  }) async {
    final command = executable.trim();
    if (command.isEmpty || command.length > 512) {
      state = state.copyWith(
        message: 'Enter an executable path or command (up to 512 characters).',
        messageIsError: true,
      );
      return false;
    }
    if (argumentsJson.length > 8192) {
      state = state.copyWith(
        message: 'The argument list is too long.',
        messageIsError: true,
      );
      return false;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(argumentsJson);
    } on FormatException {
      state = state.copyWith(
        message: 'Arguments must be a JSON array of strings, such as ["acp"].',
        messageIsError: true,
      );
      return false;
    }
    if (decoded is! List ||
        decoded.length > 32 ||
        decoded.any((value) => value is! String || value.length > 512)) {
      state = state.copyWith(
        message: 'Use a JSON array with up to 32 string arguments.',
        messageIsError: true,
      );
      return false;
    }
    final normalizedArguments = jsonEncode(decoded);
    await _ref.read(aiAgentRuntimeProvider).disconnect(customACPAgentId);
    state = state.copyWith(
      customExecutable: command,
      customArgumentsJson: normalizedArguments,
      isConnected: state.selectedProviderId == customACPAgentId
          ? false
          : state.isConnected,
      connectedAgentName: state.selectedProviderId == customACPAgentId
          ? null
          : state.connectedAgentName,
      connectedAgentVersion: state.selectedProviderId == customACPAgentId
          ? null
          : state.connectedAgentVersion,
      authMethods: state.selectedProviderId == customACPAgentId
          ? const []
          : state.authMethods,
      canLogout: state.selectedProviderId == customACPAgentId
          ? false
          : state.canLogout,
      supportsImagePrompts: state.selectedProviderId == customACPAgentId
          ? false
          : state.supportsImagePrompts,
      supportsCanvasTools: state.selectedProviderId == customACPAgentId
          ? false
          : state.supportsCanvasTools,
      isLoadingSessionConfiguration: false,
      sessionConfigProjectId: state.selectedProviderId == customACPAgentId
          ? null
          : state.sessionConfigProjectId,
      sessionConfigOptions: state.selectedProviderId == customACPAgentId
          ? const []
          : state.sessionConfigOptions,
      sessionConfigError: state.selectedProviderId == customACPAgentId
          ? null
          : state.sessionConfigError,
      message: 'Custom ACP command saved on this device.',
      messageIsError: false,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_customExecutableKey, command);
      await prefs.setString(_customArgumentsKey, normalizedArguments);
    } catch (_) {
      state = state.copyWith(
        message: 'Could not save the custom ACP command.',
        messageIsError: true,
      );
      return false;
    }
    return true;
  }

  Future<void> connectSelected() async {
    await _ready;
    final selectedDefinition = aiAgentDefinitionById(state.selectedProviderId);
    if (selectedDefinition == null ||
        state.selectedProviderId == openAICompatibleAgentId) {
      return;
    }
    final definition = selectedDefinition.id == customACPAgentId
        ? selectedDefinition.copyWith(
            executable: state.customExecutable,
            arguments: _parseCustomArguments(state.customArgumentsJson),
          )
        : selectedDefinition;
    if (definition.executable.trim().isEmpty) {
      state = state.copyWith(
        message: 'Configure the custom ACP executable before connecting.',
        messageIsError: true,
      );
      return;
    }
    state = state.copyWith(
      isConnecting: true,
      isDisconnecting: false,
      isConnected: false,
      canLogout: false,
      supportsImagePrompts: false,
      supportsCanvasTools: false,
      isLoadingSessionConfiguration: false,
      sessionConfigProjectId: null,
      sessionConfigOptions: const [],
      sessionConfigError: null,
      connectedAgentName: null,
      connectedAgentVersion: null,
      authMethods: const [],
      message: 'Starting ${definition.name}…',
      messageIsError: false,
    );
    try {
      final environment = definition.id == 'claude-code'
          ? {
              if (_claudeApiKey.trim().isNotEmpty)
                'ANTHROPIC_API_KEY': _claudeApiKey,
            }
          : const <String, String>{};
      final info = await _ref
          .read(aiAgentRuntimeProvider)
          .connect(definition, environment: environment);
      if (state.selectedProviderId != definition.id) {
        await _ref.read(aiAgentRuntimeProvider).disconnect(definition.id);
        return;
      }
      state = state.copyWith(
        isConnecting: false,
        isDisconnecting: false,
        isConnected: true,
        connectedAgentName: info.agentName,
        connectedAgentVersion: info.agentVersion,
        authMethods: info.authMethods,
        canLogout: info.hasLogout,
        supportsImagePrompts: info.supportsImagePrompts,
        supportsCanvasTools: info.supportsCanvasTools,
        isLoadingSessionConfiguration: false,
        sessionConfigProjectId: null,
        sessionConfigOptions: const [],
        sessionConfigError: null,
        message: info.authMethods.isEmpty
            ? '${info.agentName} is connected.'
            : 'Choose an advertised sign-in method if this agent needs authentication.',
        messageIsError: false,
      );
    } catch (error) {
      if (state.selectedProviderId != definition.id) return;
      state = state.copyWith(
        isConnecting: false,
        isDisconnecting: false,
        isConnected: false,
        authMethods: const [],
        message: error.toString(),
        messageIsError: true,
      );
    }
  }

  Future<void> authenticate(String methodId) async {
    final definition = aiAgentDefinitionById(state.selectedProviderId);
    if (definition == null || !definition.supportsAgentAuthentication) return;
    try {
      await _ref
          .read(aiAgentRuntimeProvider)
          .authenticate(definition.id, methodId);
      if (state.selectedProviderId != definition.id) return;
      state = state.copyWith(
        message: 'Authentication completed by ${definition.name}.',
        messageIsError: false,
      );
    } catch (error) {
      state = state.copyWith(message: error.toString(), messageIsError: true);
    }
  }

  Future<void> refreshSessionConfiguration({
    required String projectId,
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async {
    final agentId = state.selectedProviderId;
    if (!state.isConnected || agentId == openAICompatibleAgentId) return;
    state = state.copyWith(
      isLoadingSessionConfiguration: true,
      sessionConfigProjectId: projectId,
      sessionConfigOptions: const [],
      sessionConfigError: null,
    );
    try {
      final options = await _ref
          .read(aiAgentRuntimeProvider)
          .prepareSession(
            agentId,
            projectId,
            canvasToolHandler: canvasToolHandler,
          );
      if (state.selectedProviderId != agentId ||
          state.sessionConfigProjectId != projectId) {
        return;
      }
      state = state.copyWith(
        isLoadingSessionConfiguration: false,
        sessionConfigProjectId: projectId,
        sessionConfigOptions: options,
        sessionConfigError: null,
      );
    } catch (error) {
      if (state.selectedProviderId != agentId) return;
      state = state.copyWith(
        isLoadingSessionConfiguration: false,
        sessionConfigProjectId: projectId,
        sessionConfigOptions: const [],
        sessionConfigError: error.toString(),
      );
    }
  }

  Future<void> setSessionConfigurationOption({
    required String projectId,
    required String configId,
    required Object value,
    AIAgentCanvasToolHandler? canvasToolHandler,
  }) async {
    final agentId = state.selectedProviderId;
    if (!state.isConnected || agentId == openAICompatibleAgentId) return;
    state = state.copyWith(
      isLoadingSessionConfiguration: true,
      sessionConfigError: null,
    );
    try {
      final options = await _ref
          .read(aiAgentRuntimeProvider)
          .setSessionConfigOption(
            agentId,
            projectId,
            configId,
            value,
            canvasToolHandler: canvasToolHandler,
          );
      if (state.selectedProviderId != agentId ||
          state.sessionConfigProjectId != projectId) {
        return;
      }
      state = state.copyWith(
        isLoadingSessionConfiguration: false,
        sessionConfigOptions: options,
        sessionConfigError: null,
      );
    } catch (error) {
      if (state.selectedProviderId != agentId) return;
      state = state.copyWith(
        isLoadingSessionConfiguration: false,
        sessionConfigError: error.toString(),
      );
    }
  }

  Future<AIAgentTerminalAuthSession> startTerminalAuthentication(
    String methodId,
  ) async {
    final definition = aiAgentDefinitionById(state.selectedProviderId);
    final method = state.authMethods
        .where((value) => value.id == methodId)
        .firstOrNull;
    if (!state.isConnected || definition == null || method == null) {
      throw const AIAgentRuntimeException(
        'Connect the agent again before starting sign-in.',
      );
    }
    if (method.type != 'terminal') {
      throw const AIAgentRuntimeException(
        'This sign-in method is handled directly by the agent.',
      );
    }
    return _ref
        .read(aiAgentRuntimeProvider)
        .startTerminalAuthentication(definition.id, methodId);
  }

  Future<void> reconnectSelected() async {
    await disconnectSelected();
    await connectSelected();
  }

  Future<void> disconnectSelected() async {
    final definition = aiAgentDefinitionById(state.selectedProviderId);
    if (definition == null ||
        state.selectedProviderId == openAICompatibleAgentId ||
        state.isDisconnecting) {
      return;
    }
    state = state.copyWith(
      isDisconnecting: true,
      message: null,
      messageIsError: false,
    );
    try {
      await _ref.read(aiAgentRuntimeProvider).disconnect(definition.id);
      if (state.selectedProviderId != definition.id) return;
      state = state.copyWith(
        isDisconnecting: false,
        isConnected: false,
        connectedAgentName: null,
        connectedAgentVersion: null,
        authMethods: const [],
        canLogout: false,
        supportsImagePrompts: false,
        supportsCanvasTools: false,
        isLoadingSessionConfiguration: false,
        sessionConfigProjectId: null,
        sessionConfigOptions: const [],
        sessionConfigError: null,
        message: '${definition.name} disconnected.',
        messageIsError: false,
      );
    } catch (error) {
      if (state.selectedProviderId != definition.id) return;
      state = state.copyWith(
        isDisconnecting: false,
        message: 'Could not disconnect ${definition.name}: $error',
        messageIsError: true,
      );
    }
  }

  Future<void> logoutSelected() async {
    final definition = aiAgentDefinitionById(state.selectedProviderId);
    if (definition == null || !state.canLogout) return;
    try {
      await _ref.read(aiAgentRuntimeProvider).logout(definition.id);
      await _ref.read(aiAgentRuntimeProvider).disconnect(definition.id);
      if (state.selectedProviderId != definition.id) return;
      state = state.copyWith(
        isConnected: false,
        connectedAgentName: null,
        connectedAgentVersion: null,
        authMethods: const [],
        canLogout: false,
        supportsImagePrompts: false,
        supportsCanvasTools: false,
        isLoadingSessionConfiguration: false,
        sessionConfigProjectId: null,
        sessionConfigOptions: const [],
        sessionConfigError: null,
        message: 'Signed out using ${definition.name}.',
        messageIsError: false,
      );
    } catch (error) {
      state = state.copyWith(message: error.toString(), messageIsError: true);
    }
  }
}

List<String> _parseCustomArguments(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return decoded.whereType<String>().toList(growable: false);
  } on FormatException {
    return const [];
  }
}
