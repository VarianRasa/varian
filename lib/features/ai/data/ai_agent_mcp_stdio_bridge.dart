const aiAgentMcpStdioBridgeScript = r'''
import json
import os
import sys
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

MAX_MESSAGE_BYTES = 262144
MCP_URL = os.environ.get("VARIAN_CANVAS_MCP_URL", "")
MCP_TOKEN = os.environ.get("VARIAN_CANVAS_MCP_TOKEN", "")
PROTOCOL_VERSION = "2025-11-25"


def write_message(message):
    sys.stdout.write(json.dumps(message, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def write_error(request_id, code, message):
    write_message({"jsonrpc": "2.0", "id": request_id, "error": {"code": code, "message": message}})


def forward(message):
    global PROTOCOL_VERSION
    body = json.dumps(message, separators=(",", ":")).encode("utf-8")
    request = Request(
        MCP_URL,
        data=body,
        headers={
            "Authorization": "Bearer " + MCP_TOKEN,
            "Content-Type": "application/json",
            "MCP-Protocol-Version": PROTOCOL_VERSION,
        },
        method="POST",
    )
    with urlopen(request, timeout=120) as response:
        response_body = response.read(MAX_MESSAGE_BYTES + 1)
        if len(response_body) > MAX_MESSAGE_BYTES:
            raise ValueError("MCP response is too large")
        protocol = response.headers.get("MCP-Protocol-Version")
    if not response_body:
        return None
    decoded = json.loads(response_body.decode("utf-8"))
    result = decoded.get("result") if isinstance(decoded, dict) else None
    if isinstance(result, dict) and isinstance(result.get("protocolVersion"), str):
        PROTOCOL_VERSION = result["protocolVersion"]
    elif protocol:
        PROTOCOL_VERSION = protocol
    return decoded


while MCP_URL and MCP_TOKEN:
    line = sys.stdin.buffer.readline(MAX_MESSAGE_BYTES + 1)
    if not line:
        break
    if len(line) > MAX_MESSAGE_BYTES:
        while line and not line.endswith(b"\n"):
            line = sys.stdin.buffer.readline(MAX_MESSAGE_BYTES + 1)
        write_error(None, -32600, "MCP request is too large")
        continue
    try:
        message = json.loads(line.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        write_error(None, -32700, "Invalid JSON-RPC request")
        continue
    if not isinstance(message, dict) or not isinstance(message.get("method"), str):
        write_error(message.get("id") if isinstance(message, dict) else None, -32600, "Invalid JSON-RPC request")
        continue
    method = message["method"]
    request_id = message.get("id")
    if method.startswith("notifications/"):
        continue
    if method not in ("initialize", "ping", "tools/list", "tools/call"):
        write_error(request_id, -32601, "Method not found")
        continue
    try:
        response = forward(message)
    except (HTTPError, URLError, TimeoutError, ValueError, UnicodeError):
        write_error(request_id, -32603, "Varian canvas tools are unavailable")
        continue
    if response is None:
        write_error(request_id, -32603, "Varian canvas tools returned no response")
    else:
        write_message(response)
''';

Map<String, Object?> aiAgentMcpStdioConfiguration({
  required String command,
  required String url,
  required String token,
}) => {
  'name': 'varian_canvas',
  'command': command,
  'args': ['-u', '-c', aiAgentMcpStdioBridgeScript],
  'env': [
    {'name': 'VARIAN_CANVAS_MCP_URL', 'value': url},
    {'name': 'VARIAN_CANVAS_MCP_TOKEN', 'value': token},
  ],
};
