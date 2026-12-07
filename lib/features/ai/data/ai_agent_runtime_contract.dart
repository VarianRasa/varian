import '../domain/ai_agent_registry.dart';
import '../domain/ai_canvas_agent_tools.dart';

class AIAgentAuthMethod {
  final String id;
  final String name;
  final String? description;
  final String type;
  final List<String> arguments;
  final Map<String, String> environment;

  const AIAgentAuthMethod({
    required this.id,
    required this.name,
    this.description,
    this.type = 'agent',
    this.arguments = const [],
    this.environment = const {},
  });

  bool get canAuthenticateInApp => type == 'agent';

  bool get hasUnsafeTerminalEnvironment => environment.keys.any((name) {
    final normalized = name.toUpperCase();
    return normalized == 'PATH' ||
        normalized.startsWith('LD_') ||
        normalized.startsWith('DYLD_') ||
        const {
          'NODE_OPTIONS',
          'NODE_PATH',
          'PYTHONPATH',
          'BASH_ENV',
          'HTTPS_PROXY',
          'HTTP_PROXY',
          'ALL_PROXY',
          'SSL_CERT_FILE',
          'REQUESTS_CA_BUNDLE',
          'CURL_CA_BUNDLE',
          'NODE_EXTRA_CA_CERTS',
        }.contains(normalized);
  });
}

class AIAgentTerminalAuthSession {
  final Stream<String> output;
  final Future<int> exitCode;
  final Future<void> Function(String input) writeInput;
  final Future<void> Function() cancel;

  const AIAgentTerminalAuthSession({
    required this.output,
    required this.exitCode,
    required this.writeInput,
    required this.cancel,
  });
}

class AIAgentConnectionInfo {
  final String agentName;
  final String? agentVersion;
  final List<AIAgentAuthMethod> authMethods;
  final bool hasLogout;
  final bool supportsImagePrompts;
  final bool supportsCanvasTools;

  const AIAgentConnectionInfo({
    required this.agentName,
    this.agentVersion,
    this.authMethods = const [],
    this.hasLogout = false,
    this.supportsImagePrompts = false,
    this.supportsCanvasTools = false,
  });
}

enum AIAgentSessionConfigType { select, boolean }

class AIAgentSessionConfigChoice {
  final String value;
  final String name;
  final String? description;
  final String? groupName;

  const AIAgentSessionConfigChoice({
    required this.value,
    required this.name,
    this.description,
    this.groupName,
  });
}

class AIAgentSessionConfigOption {
  static const int _maxOptionCount = 32;
  static const int _maxChoiceCount = 64;
  static const int _maxTextLength = 160;

  final String id;
  final String name;
  final String? description;
  final String? category;
  final AIAgentSessionConfigType type;
  final Object currentValue;
  final List<AIAgentSessionConfigChoice> choices;

  const AIAgentSessionConfigOption({
    required this.id,
    required this.name,
    this.description,
    this.category,
    required this.type,
    required this.currentValue,
    this.choices = const [],
  });

  bool get isBoolean => type == AIAgentSessionConfigType.boolean;

  String get currentLabel {
    if (isBoolean) return currentValue == true ? 'On' : 'Off';
    for (final choice in choices) {
      if (choice.value == currentValue) return choice.name;
    }
    return currentValue.toString();
  }

  bool accepts(Object value) {
    if (isBoolean) return value is bool;
    return value is String && choices.any((choice) => choice.value == value);
  }

  AIAgentSessionConfigOption withCurrentValue(Object value) =>
      AIAgentSessionConfigOption(
        id: id,
        name: name,
        description: description,
        category: category,
        type: type,
        currentValue: value,
        choices: choices,
      );

  static List<AIAgentSessionConfigOption> parseList(Object? raw) {
    if (raw is! List || raw.length > _maxOptionCount) return const [];
    final parsed = <AIAgentSessionConfigOption>[];
    final ids = <String>{};
    for (final item in raw.whereType<Map>()) {
      final option = _parseOption(Map<Object?, Object?>.from(item));
      if (option == null || !ids.add(option.id)) continue;
      parsed.add(option);
    }
    return List.unmodifiable(parsed);
  }

  static AIAgentSessionConfigOption? _parseOption(Map<Object?, Object?> raw) {
    final id = _displayText(raw['id']);
    final name = _displayText(raw['name']);
    final category = _displayText(raw['category']);
    final description = _displayText(raw['description']);
    final type = raw['type'];
    if (id == null || name == null) return null;
    if (type == 'boolean') {
      final value = raw['currentValue'];
      if (value is! bool) return null;
      return AIAgentSessionConfigOption(
        id: id,
        name: name,
        description: description,
        category: category,
        type: AIAgentSessionConfigType.boolean,
        currentValue: value,
      );
    }
    if (type != 'select' || raw['currentValue'] is! String) return null;
    final rawChoices = raw['options'];
    if (rawChoices is! List || rawChoices.length > _maxChoiceCount) {
      return null;
    }
    final choices = <AIAgentSessionConfigChoice>[];
    final choiceIds = <String>{};
    for (final entry in rawChoices) {
      if (entry is! Map) continue;
      final groupId = _displayText(entry['group']);
      final groupName = _displayText(entry['name']);
      final nested = entry['options'];
      if (groupId != null && nested is List) {
        for (final choice in nested.whereType<Map>()) {
          _addChoice(
            choices,
            choiceIds,
            Map<Object?, Object?>.from(choice),
            groupName,
          );
        }
      } else {
        _addChoice(choices, choiceIds, Map<Object?, Object?>.from(entry), null);
      }
      if (choices.length >= _maxChoiceCount) break;
    }
    final currentValue = raw['currentValue'] as String;
    if (choices.isEmpty || !choiceIds.contains(currentValue)) return null;
    return AIAgentSessionConfigOption(
      id: id,
      name: name,
      description: description,
      category: category,
      type: AIAgentSessionConfigType.select,
      currentValue: currentValue,
      choices: List.unmodifiable(choices),
    );
  }

  static void _addChoice(
    List<AIAgentSessionConfigChoice> choices,
    Set<String> choiceIds,
    Map<Object?, Object?> raw,
    String? groupName,
  ) {
    final value = _displayText(raw['value']);
    final name = _displayText(raw['name']);
    if (value == null || name == null || !choiceIds.add(value)) return;
    choices.add(
      AIAgentSessionConfigChoice(
        value: value,
        name: name,
        description: _displayText(raw['description']),
        groupName: groupName,
      ),
    );
  }

  static String? _displayText(Object? value) {
    if (value is! String) return null;
    final sanitized = value.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ').trim();
    if (sanitized.isEmpty) return null;
    return sanitized.length <= _maxTextLength
        ? sanitized
        : sanitized.substring(0, _maxTextLength);
  }
}

class AIAgentRuntimeException implements Exception {
  final String message;

  const AIAgentRuntimeException(this.message);

  @override
  String toString() => message;
}

abstract interface class AIAgentRuntime {
  Future<AIAgentConnectionInfo> connect(
    AIAgentDefinition definition, {
    Map<String, String> environment = const {},
  });

  Future<void> authenticate(String agentId, String methodId);

  Future<AIAgentTerminalAuthSession> startTerminalAuthentication(
    String agentId,
    String methodId,
  );

  Future<void> logout(String agentId);

  Future<List<AIAgentSessionConfigOption>> prepareSession(
    String agentId,
    String projectId, {
    AIAgentCanvasToolHandler? canvasToolHandler,
  });

  Future<List<AIAgentSessionConfigOption>> setSessionConfigOption(
    String agentId,
    String projectId,
    String configId,
    Object value, {
    AIAgentCanvasToolHandler? canvasToolHandler,
  });

  Future<String> sendPrompt({
    required String agentId,
    required String projectId,
    required String prompt,
    String? imageBase64,
    String? imageMimeType,
    AIAgentCanvasToolHandler? canvasToolHandler,
  });

  Future<void> cancelPrompt({
    required String agentId,
    required String projectId,
  });

  Future<void> disconnect(String agentId);

  Future<void> dispose();
}

/// Optional capability for runtimes that can report whether a project session
/// already contains a completed prompt. Providers use this to restore recent
/// chat context only when opening a fresh session.
abstract interface class AIAgentRuntimeConversationState {
  bool hasConversation(String agentId, String projectId);
}
