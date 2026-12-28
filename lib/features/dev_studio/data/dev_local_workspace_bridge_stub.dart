import 'dev_local_workspace_bridge.dart';

bool get isLocalWorkspaceSupported => false;

Future<DevLocalWorkspaceProfile> inspectLocalWorkspace(String rootPath) async {
  throw UnsupportedError(
    'Local repository inspection is available on Desktop builds. On Web, use Export File or ZIP Bundle.',
  );
}

Future<DevFileWritePlan> planLocalFileWrite({
  required String rootPath,
  required String relativePath,
  required String content,
}) async {
  throw UnsupportedError(
    'Direct repository file writes are available on Desktop builds. On Web, use Export File or ZIP Bundle.',
  );
}

Future<void> applyLocalFileWrite(DevFileWritePlan plan) async {
  throw UnsupportedError(
    'Direct repository file writes are available on Desktop builds.',
  );
}

Future<DevCommandRunResult> runLocalDevCommand({
  required String workingDirectory,
  required String rawCommand,
  Duration timeout = const Duration(seconds: 30),
}) async {
  return DevCommandRunResult(
    commandLine: rawCommand,
    exitCode: -1,
    stdout: '',
    stderr:
        'Embedded command runner requires the Desktop build (Windows/macOS/Linux).',
    durationMs: 0,
    supported: false,
  );
}
