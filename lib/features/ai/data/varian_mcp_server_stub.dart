import 'package:flutter/foundation.dart' show VoidCallback;

import '../domain/ai_canvas_agent_tools.dart';
import '../domain/mcp_tool_registry.dart';

/// Web/non-IO stub for [VarianMcpServer].
///
/// Browser sandboxes cannot bind a local loopback TCP server, so the UI
/// reports `unsupportedOnWeb` cleanly instead of pretending a server exists.
class VarianMcpServer {
  static const bool isSupportedOnPlatform = false;
  static const int maxRequestBytes = 256 * 1024;

  VarianMcpServer._();

  static Future<VarianMcpServer> start({
    required McpToolRegistry registry,
    bool externalIde = true,
    bool allowWrites = false,
    VoidCallback? onRequestHandled,
  }) async {
    throw UnsupportedError(
      'Local loopback MCP server requires Varian Desktop; in-app AI tools remain active.',
    );
  }

  static Future<VarianMcpServer> startInternal(
    AIAgentCanvasToolHandler handler, {
    McpToolModule? extraDevStudioModule,
  }) async {
    throw UnsupportedError(
      'Local loopback MCP server requires Varian Desktop; in-app AI tools remain active.',
    );
  }

  McpToolRegistry get registry =>
      throw UnsupportedError('Not supported on Web.');

  bool get allowWrites => false;

  bool get isClosed => true;

  int get port => 0;

  int get requestCount => 0;

  String get endpointUrl => '';

  String get token => '';

  String get maskedToken => '';

  void setAllowWrites(bool allow) {}

  void updateHandler(AIAgentCanvasToolHandler? handler) {}

  Map<String, Object?> get acpConfiguration => const <String, Object?>{};

  Map<String, Object?> stdioAcpConfiguration(String pythonExecutable) =>
      const <String, Object?>{};

  static String maskMcpToken(String token) {
    if (token.length <= 8) return '••••••••';
    final tail = token.substring(token.length - 4);
    return '••••••••$tail';
  }

  Future<void> close() async {}
}
