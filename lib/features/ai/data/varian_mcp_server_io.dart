import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show VoidCallback;

import '../../project_files/data/journal_secret_store_io.dart';
import '../../project_files/data/journal_secret_wiring_io.dart';
import '../../project_files/data/project_file_mcp_tools.dart';
import '../../project_files/data/project_file_store.dart';
import '../../project_files/domain/project_file_service.dart';
import '../domain/ai_canvas_agent_tools.dart';
import '../domain/mcp_tool_registry.dart';
import 'ai_agent_mcp_stdio_bridge.dart';

/// Ephemeral loopback-only Streamable HTTP MCP server shared by both
/// Varian's internal desktop AI agent sessions and Dev Studio's external IDE
/// MCP bridge.
///
/// Security invariants preserved from `_AIAgentMcpServer`:
/// - Binds exclusively to `127.0.0.1:0` (OS-assigned ephemeral port).
/// - Rejects non-loopback peers with `403 Forbidden`.
/// - Uses a fresh 24-byte CSPRNG URL path (`/mcp/<random>`) and a fresh
///   32-byte CSPRNG Bearer token compared in constant time.
/// - Enforces POST-only (`405`), 256 KB request body cap (`413`), and
///   JSON-RPC 2.0 protocol negotiation.
/// - Internal sessions attach `JournalSecretStore`-backed `ProjectFileService`;
///   external IDE sessions hide `projectFiles` and enforce read-only gating
///   centrally inside [McpToolRegistry].
class VarianMcpServer {
  static const bool isSupportedOnPlatform = true;
  static const int maxRequestBytes = 256 * 1024;
  static const String _defaultProtocolVersion = '2025-11-25';
  static const Set<String> _handshakeVersions = <String>{
    '2024-11-05',
    '2025-03-26',
    '2025-06-18',
    '2025-11-25',
  };

  final HttpServer _server;
  final String _path;
  final String _token;
  final McpToolRegistry _registry;
  final bool externalIde;
  final VoidCallback? _onRequestHandled;
  bool _allowWrites;
  String _protocolVersion = _defaultProtocolVersion;
  int _requestCount = 0;
  bool _closed = false;
  late final StreamSubscription<HttpRequest> _subscription;

  VarianMcpServer._(
    this._server,
    this._path,
    this._token,
    this._registry,
    this._allowWrites,
    this._onRequestHandled, {
    required this.externalIde,
  }) {
    _subscription = _server.listen((request) {
      unawaited(_handle(request));
    });
  }

  /// Starts a loopback MCP server backed by [registry].
  static Future<VarianMcpServer> start({
    required McpToolRegistry registry,
    bool externalIde = true,
    bool allowWrites = false,
    VoidCallback? onRequestHandled,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final random = Random.secure();
    final path = base64Url
        .encode(List<int>.generate(24, (_) => random.nextInt(256)))
        .replaceAll('=', '');
    final token = base64Url
        .encode(List<int>.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
    return VarianMcpServer._(
      server,
      '/mcp/$path',
      token,
      registry,
      allowWrites,
      onRequestHandled,
      externalIde: externalIde,
    );
  }

  /// Starts an internal desktop AI agent MCP session preserving exact
  /// `_AIAgentMcpServer` behavior (`canvas` + `JournalSecretStore`-backed
  /// `projectFiles` modules).
  static Future<VarianMcpServer> startInternal(
    AIAgentCanvasToolHandler handler, {
    McpToolModule? extraDevStudioModule,
  }) async {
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

    final projectFileService = ProjectFileService(
      store: MemoryProjectFileStore.requiredSecret(null, journalSecret),
      journalSecret: journalSecret,
      requireJournalSecret: true,
    );

    final registry = McpToolRegistry([
      McpToolRegistry.canvasModule(handler: handler),
      McpToolRegistry.projectFilesModule(
        handler: (toolName, arguments) =>
            handleProjectFileMcpTool(projectFileService, toolName, arguments),
      ),
      ?extraDevStudioModule,
    ]);

    return start(registry: registry, externalIde: false, allowWrites: true);
  }

  McpToolRegistry get registry => _registry;

  bool get allowWrites => _allowWrites;

  bool get isClosed => _closed;

  int get port => _server.port;

  int get requestCount => _requestCount;

  String get endpointUrl =>
      'http://${_server.address.address}:${_server.port}$_path';

  /// Ephemeral bearer token held in memory only — never persist to disk or docs.
  String get token => _token;

  /// Safe preview of [token] for UI surfaces.
  String get maskedToken => maskMcpToken(_token);

  void setAllowWrites(bool allow) {
    _allowWrites = allow;
  }

  /// Updates the `canvas` module handler (used by internal ACP sessions).
  void updateHandler(AIAgentCanvasToolHandler? handler) {
    _registry.updateModuleHandler(McpToolRegistry.canvasModuleId, handler);
  }

  Map<String, Object?> get acpConfiguration => {
    'type': 'http',
    'name': 'varian_canvas',
    'url': endpointUrl,
    'headers': [
      {'name': 'Authorization', 'value': 'Bearer $_token'},
    ],
  };

  Map<String, Object?> stdioAcpConfiguration(String pythonExecutable) =>
      aiAgentMcpStdioConfiguration(
        command: pythonExecutable,
        url: endpointUrl,
        token: _token,
      );

  static String maskMcpToken(String token) {
    if (token.length <= 8) return '••••••••';
    final tail = token.substring(token.length - 4);
    return '••••••••$tail';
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
    final authHeader = request.headers.value(HttpHeaders.authorizationHeader);
    if (authHeader == null ||
        !_constantTimeEquals(authHeader, 'Bearer $_token')) {
      request.response.statusCode = HttpStatus.unauthorized;
      await request.response.close();
      return;
    }

    final body = BytesBuilder(copy: false);
    await for (final chunk in request) {
      if (body.length + chunk.length > maxRequestBytes) {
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
    _requestCount++;
    try {
      final result = await _dispatch(method, params);
      _onRequestHandled?.call();
      await _writeJson(request.response, {
        'jsonrpc': '2.0',
        'id': id,
        'result': result,
      });
    } on McpJsonRpcException catch (error) {
      _onRequestHandled?.call();
      await _writeJson(request.response, {
        'jsonrpc': '2.0',
        'id': id,
        'error': {
          'code': error.code,
          'message': error.message,
          if (error.data != null) 'data': error.data,
        },
      });
    } catch (error) {
      _onRequestHandled?.call();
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
            'tools': {'listChanged': true},
          },
          'serverInfo': {'name': 'varian_canvas', 'version': '1.0.0'},
        };
      case 'ping':
        return const <String, dynamic>{};
      case 'tools/list':
        return {
          'tools': _registry.listMcpToolsJson(
            externalIde: externalIde,
            allowWrites: _allowWrites,
          ),
        };
      case 'tools/call':
        final name = params['name']?.toString();
        final rawArguments = params['arguments'];
        if (rawArguments != null && rawArguments is! Map) {
          return _toolResult(const {
            'ok': false,
            'error': 'Tool arguments must be an object.',
          });
        }
        final arguments = rawArguments == null
            ? <String, dynamic>{}
            : Map<String, dynamic>.from(rawArguments as Map);
        if (name == null || name.isEmpty) {
          return _toolResult(const {
            'ok': false,
            'error': 'Unknown canvas tool.',
          });
        }
        final result = await _registry.invokeTool(
          name,
          arguments,
          externalIde: externalIde,
          allowWrites: _allowWrites,
        );
        return _toolResult(result);
      default:
        throw const McpJsonRpcException(-32601, 'Unsupported MCP method.');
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
    if (_closed) return;
    _closed = true;
    await _subscription.cancel();
    await _server.close(force: true);
  }
}

bool _constantTimeEquals(String a, String b) {
  final aBytes = utf8.encode(a);
  final bBytes = utf8.encode(b);
  var diff = aBytes.length ^ bBytes.length;
  final maxLen = aBytes.length > bBytes.length ? aBytes.length : bBytes.length;
  for (var i = 0; i < maxLen; i++) {
    final av = i < aBytes.length ? aBytes[i] : 0;
    final bv = i < bBytes.length ? bBytes[i] : 0;
    diff |= av ^ bv;
  }
  return diff == 0;
}

String? _safeDisplayText(Object? raw) {
  final text = raw?.toString().trim();
  if (text == null || text.isEmpty) return null;
  final sanitized = text.replaceAll(RegExp(r'[\x00-\x1F]'), ' ');
  return sanitized.length > 120 ? sanitized.substring(0, 120) : sanitized;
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
