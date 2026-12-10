// Conditional export mirroring the ai_agent_runtime pattern.
//
// Fase 5 slice: there is no PTY implementation on any platform yet, so
// both branches are the same named-rejecting stub. When a real
// implementation lands (desktop ConPTY vs remote worker, Fase 5 §9.1),
// add `terminal_session_io.dart` here and keep this export surface.
export 'terminal_session_stub.dart'
    if (dart.library.io) 'terminal_session_stub.dart';
export 'terminal_session_contract.dart';
