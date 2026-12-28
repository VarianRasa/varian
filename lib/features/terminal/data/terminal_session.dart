// Conditional export mirroring the ai_agent_runtime pattern.
//
// Desktop/IO platforms receive `IoTerminalSession` (backed by
// `startTerminalProcess` with `includeParentEnvironment: false` and the
// `TerminalEnvironmentAllowlist`), while Web stays on the named-rejecting
// `UnsupportedTerminalSession` stub.
export 'terminal_session_stub.dart'
    if (dart.library.io) 'terminal_session_io.dart';
export 'terminal_session_contract.dart';
