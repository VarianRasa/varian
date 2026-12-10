import 'terminal_session_contract.dart';

/// Named-rejecting terminal session used on platforms where no PTY
/// implementation exists yet (Stacki Fase 5 slice: contract + stub only,
/// no `dart:io`, no UI).
///
/// Every operation fails with
/// [TerminalFailureKind.unsupportedPlatform] as a *value* the caller can
/// branch on — except [kill]/[dispose], which are always safe no-ops,
/// matching the lifecycle contract in `terminal_session.dart`.
class UnsupportedTerminalSession implements TerminalSession {
  const UnsupportedTerminalSession();

  TerminalException get _unsupported =>
      const TerminalException(TerminalFailureKind.unsupportedPlatform);

  @override
  Stream<String> get output => const Stream.empty();

  @override
  Stream<TerminalSize> get sizeChanges => const Stream.empty();

  @override
  bool get isAlive => false;

  @override
  Future<void> spawn(TerminalSpawnRequest request) async => throw _unsupported;

  @override
  Future<void> write(String data) async => throw _unsupported;

  @override
  Future<void> resize(TerminalSize size) async => throw _unsupported;

  @override
  Future<void> kill() async {}

  @override
  Future<void> dispose() async {}
}

/// Creates the platform terminal session. In this slice every platform
/// gets [UnsupportedTerminalSession]; the desktop ConPTY / remote-worker
/// decision (Fase 5 spec §9.1) replaces this.
TerminalSession createTerminalSession() => const UnsupportedTerminalSession();

/// Explicit alias for callers/tests that want the rejecting stub by name.
TerminalSession createUnsupportedTerminalSession() =>
    const UnsupportedTerminalSession();
