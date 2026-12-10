# Varian Agent CLI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` (recommended) or `superpowers:executing-plans` to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the embedded AI Agent mode and external ACP connectors with a Windows-first bundled `varian agent` terminal that talks to the active Varian app, reuses its existing harness, canvas actions, credentials, and image/video/3D jobs.

**Architecture:** Keep the app as the only agent runtime and provider/credential authority. Add a versioned, current-user Windows named-pipe protocol for CLI prompt/event/approval traffic and an app-side transient session coordinator with streaming, canvas tools, and explicit media job confirmation. Remove the in-app Agent mode/ACP process integrations only after the CLI host can handle their supported canvas-chat behavior; keep AI Create and all generation paths intact.

**Tech Stack:** Flutter/Dart, existing Riverpod app state, existing `AIService`/`AIJob`/artifact stores/canvas transactions, Windows C++ runner, a Windows console CLI launcher, Windows named pipes, existing Flutter test and Windows runner test infrastructure.

**Spec:** `docs/superpowers/specs/2026-11-24-varian-agent-cli-design.md`

## Global Constraints

- Target Windows desktop only in release one; package/register `varian agent` for the current Windows user with the app.
- The agent loop, provider requests, keys, project/document context, AI jobs, artifacts, and canvas mutations remain app-owned; CLI must not hold provider keys, Supabase tokens, or persistent conversation data.
- Require an explicit terminal approval for every canvas mutation and each potentially billable image/video/3D job. Job summary includes operation, provider/model, output semantics, and provider billing notice.
- Accepted media jobs continue only while the app process remains open; app exit/crash may interrupt an in-flight request. Never place a result into a canvas/document other than the document bound when the user approved/submitted the job.
- Maintain per-session conversation only in app memory; do not write CLI conversation turns to regular AI job history or persistent storage.
- Local named pipe uses current-user-only DACL, rejects remote clients, uses versioned bounded frames, and carries no secret/provider token or arbitrary file path.
- Preserve existing AI Create, provider settings/secure storage, image/video/3D services, artifact stores, governance, and output transaction semantics. No production/remote resource operations.
- Preserve the existing dirty `main` checkout; no reset/clean or broad rewrite. This work was explicitly approved in the current checkout.

## Review Focus

- **App auto-launch and stale/single-instance handoff:** command is forwarded exactly once to the active app; startup races wait for host-ready rather than silently dropping the prompt. (Task 2 named-pipe launch tests.)
- **Disconnect during streamed generation or canvas approval:** pending mutation is rejected; accepted media job remains app-owned only while app stays open; a later connection starts a fresh ephemeral session and never resubmits an uncertain prompt/job. (Tasks 3/4 host coordinator and IPC tests.)
- **Active project/document changes:** context and every proposed action stay bound to original project/document; result is never inserted into another active canvas. (Task 4 stale-document tests.)
- **Credential and transcript leakage:** CLI arguments, pipe frames, logs, crash/error text, and persisted AI history contain no provider keys or CLI chat history. (Tasks 2/3 protocol and persistence tests.)
- **Agent removal regression:** AI Create, settings, image/video/3D actions, artifact placement, governance and existing provider config remain functional after Agent-only UI/runtime removal. (Task 6 existing AI suites and updated panel tests.)

---

## File Structure

### Windows CLI and runner

- Create `cli/windows/varian_cli.cpp`: parse `varian agent`, discover/start sibling app, connect to app named pipe, render interactive prompt/events/approval, send interrupt/exit, redact failures.
- Create `cli/windows/CMakeLists.txt`: build the CLI executable independently from the Flutter runner but within the Windows packaging build.
- Modify `windows/CMakeLists.txt`: build/stage CLI binary for packaging.
- Modify `windows/runner/main.cpp`, `windows/runner/utils.cpp`, `windows/runner/utils.h`: recognize app-host launch mode, forward CLI requests to active instance, create current-user pipe, and preserve auth deep-link handling.
- Create `windows/runner/agent_cli_pipe.h/.cpp`: named-pipe lifecycle, DACL, framing, protocol version handshake, client identity, request/event write/read, single-instance forwarder.
- Modify `windows/runner/flutter_window.h/.cpp`: expose native pipe messages to Flutter over a dedicated platform channel.
- Modify Windows installer/package configuration identified in the existing release path during execution; register per-user `varian` command and stage its binary. Do not invent admin-level PATH/registry changes.

### App host and agent session

- Create `lib/features/ai/data/agent_cli_protocol.dart`: versioned typed JSON message/event contracts, size limits, IDs, and parsers.
- Create `lib/features/ai/data/agent_cli_transport.dart`: injectable app-side transport interface for connect/disconnect, incoming CLI requests, and streamed app events.
- Create `lib/features/ai/data/agent_cli_host.dart`: transient session lifecycle, readiness/project binding, streaming turns, idempotency, pending approvals, CLI disconnect handling.
- Create `lib/features/ai/data/agent_cli_tools.dart`: dispatch allow-listed canvas tools and media job requests via existing `AIAgentCanvasToolHandler`, `AIService`, `AICreativeEngineNotifier`/equivalent app service seams.
- Create `lib/features/ai/domain/agent_cli_session.dart`: session state and typed events if current state types do not express readiness/stream/approval lifecycle.
- Modify `lib/features/ai/state/ai_provider.dart` only where required to expose app-owned job submission with an explicit target project/document and a no-conversation-persistence flag. Keep existing UI `executeSequence` behavior unchanged by default.
- Modify `lib/features/ai/data/ai_service.dart` only where required for streaming assistant response, interrupt/cancellation, or job submission seams. Keep image/video/3D routes and current tests intact.
- Modify `lib/features/ai/presentation/ai_canvas_transaction_review.dart` only if a shared transaction apply boundary is needed for terminal approvals; app remains final validator and applier.

### Remove embedded Agent/ACP UI without touching generation

- Modify `lib/features/ai/presentation/ai_panel.dart`: remove the Agent/Create switch and Agent/ACP sections; retain Create UI, backend/provider settings needed for generation, and shared canvas transaction review only if another feature still needs it.
- Modify `lib/features/ai/state/ai_agent_provider.dart` and agent-only providers/runtime files after checking all references; delete only ACP registry/runtime/auth/profile files with no remaining consumers.
- Modify `lib/features/ai/domain/ai_agent_registry.dart`, `ai_agent_system_prompt.dart`, `ai_agent_provider_executor.dart`, `ai_agent_runtime*.dart`, `ai_agent_mcp_stdio_bridge.dart`, and Hermes profile files only after search confirms app-hosted CLI still reuses the needed canvas tool catalog/action handlers.
- Modify `lib/features/ai/domain/ai_canvas_agent_tools.dart` only if renaming is necessary; preserve tool schemas and validators for the app-hosted harness.
- Modify `README.md`, `TASKS.md`, and `test/features/ai/ai_panel_source_test.dart` to describe the CLI/new Create-only panel. Keep generation documentation and existing image/video/3D instructions.

### Tests

- Create `cli/windows/test/agent_cli_protocol_test.cpp` or the closest existing Windows test target for parsing, frame bounds, invalid UTF-8/JSON, request IDs, and exit/cancel events.
- Create `test/features/ai/agent_cli_protocol_test.dart`.
- Create `test/features/ai/agent_cli_host_test.dart`.
- Create `test/features/ai/agent_cli_tools_test.dart`.
- Update `test/features/ai/ai_panel_source_test.dart` to prove Agent/ACP UI removed while Create/generation/backend settings remain.
- Update/add tests only for targeted guarantees in existing `ai_service_agent_tools_test.dart`, `ai_service_video_test.dart`, `ai_service_3d_test.dart`, and `ai_generated_output_transaction_test.dart`; do not delete tests for preserved generation contracts.

---

## Task 1: CLI Protocol and Windows Pipe Primitive

**Files:**
- Create: `lib/features/ai/data/agent_cli_protocol.dart`
- Create: `windows/runner/agent_cli_pipe.h`
- Create: `windows/runner/agent_cli_pipe.cpp`
- Modify: `windows/runner/utils.h`
- Modify: `windows/runner/utils.cpp`
- Test: `test/features/ai/agent_cli_protocol_test.dart`
- Test: Windows runner test target for `agent_cli_pipe` (add to existing Windows CMake test target if present; otherwise create focused C++ test executable without changing production target behavior)

**Interfaces:**
- Produces protocol version `1` JSON frames with `requestId`, `sessionId`, `type`, and bounded `payload`; UTF-8 JSON only; max inbound/outbound frame 1 MiB; reject unknown protocol version, malformed JSON, oversized frame, empty/oversized ID, and unsupported message type.
- Message types: `hello`, `host_ready`, `user_prompt`, `approval_response`, `cancel_turn`, `end_session`, `assistant_delta`, `assistant_status`, `tool_proposal`, `media_confirmation`, `turn_complete`, `turn_failed`, `session_ended`.
- `AgentCliPipeServer::Start(pipe_name, current_user_sid)` creates a local named pipe with current-user-only DACL and rejects remote clients. `Stop()` closes handles and wakes blocked reads.
- `AgentCliPipeServer::ReadFrame()` and `WriteFrame(frame)` use length-prefixed UTF-8 JSON frames with a hard 1 MiB limit. Before frames, the pipe uses a separate transport-level length-prefixed UTF-16 `VARIAN_AGENT_HELLO_V1` / `VARIAN_AGENT_READY_V1` exchange; a mismatched pipe peer receives `VARIAN_AGENT_REJECTED` and is not marked connected. This is distinct from Task 2 application-level JSON `hello` / `host_ready` messages.
- `ForwardToRunningInstance(pipe_name, frame_protocol_version, frame)` accepts only `frame_protocol_version == kProtocolVersion` and a bounded non-empty frame; it does not parse JSON in C++. The app-side Dart `AgentCliFrame.decode` is the authority for the JSON `version`/fields/type. Pipe transport uses its separate UTF-16 hello/ready handshake. A successful write only confirms transport delivery; Task 2 must validate the application-level JSON `host_ready` response before reporting the app host ready or submitting a prompt.

- [ ] **Step 1: Write failing Dart protocol tests** for valid version-1 handshake/prompt/approval/event, invalid JSON, missing fields, unknown version/type, oversized IDs, and payload/frame > 1 MiB.
- [ ] **Step 2: Run `flutter test test/features/ai/agent_cli_protocol_test.dart` and confirm failures.**
- [ ] **Step 3: Implement typed protocol DTOs/parsers** in `agent_cli_protocol.dart`; reject invalid frames before state dispatch.
- [ ] **Step 4: Rerun the focused Dart test and confirm pass.**
- [ ] **Step 5: Add Windows named-pipe primitive tests** for same-user connect, denied other-user access, remote-client rejection, length framing, disconnect, and shutdown wakeup.
- [ ] **Step 6: Build/run Windows pipe tests**; expected: all access-control/framing tests pass without changing app startup behavior.

## Task 2: Bundled Windows CLI Launcher and Single-Instance Handoff

**Files:**
- Create: `cli/windows/varian_cli.cpp`
- Create: `cli/windows/CMakeLists.txt`
- Modify: `windows/CMakeLists.txt`
- Modify: `windows/runner/main.cpp`
- Modify: `windows/runner/agent_cli_pipe.h/.cpp`
- Test: `cli/windows` launcher/protocol tests

**Interfaces:**
- CLI syntax: `varian agent` starts interactive mode; `varian agent --help` prints usage. Extra arguments are rejected until explicitly added to the protocol.
- The CLI obtains the sibling app executable path from its own install directory; it must not search arbitrary PATH executables or accept a user-supplied app path in release one.
- App startup flag: `--varian-agent-host`; forwarded request identifier is passed only through the pipe, not in command-line arguments.
- Named pipe name is stable per current user/session using a non-secret app identifier plus a user SID hash. Pipe access remains current-user restricted; actual user/project authorization is verified in the app after host readiness.
- `varian agent` launches the app if needed, attaches if already running, waits for a version handshake and `host_ready`; timeout 120 seconds prints “Open Varian, sign in, and select a project, then retry.” and exits nonzero.
- CMake packages `varian.exe` plus `varian_cli.exe`; the existing Windows installer registers a per-user `varian` command/PATH entry. No elevation is required.

- [ ] **Step 1: Add failing CLI parser tests** for `agent`, `--help`, unknown subcommand/flags, executable path with spaces, missing app sibling, and no admin/elevation requirement.
- [ ] **Step 2: Run CLI parser test target and confirm failures.**
- [ ] **Step 3: Implement launcher parsing and sibling-app launch/attach**; no provider keys, tokens, prompts, or raw project IDs in process arguments.
- [ ] **Step 4: Add failing runner tests** for first app starts host mode and second CLI forwards/attaches to existing host exactly once; ensure auth URL handling remains intact.
- [ ] **Step 5: Implement single-instance forwarding and host-mode flag** in runner, reusing existing `SendAppLinkToInstance` only if its implementation supports typed bounded agent frames; otherwise add the dedicated pipe server from Task 1.
- [ ] **Step 6: Stage CLI in CMake/package and add per-user installer command registration.** Test paths containing spaces and user without admin privileges.
- [ ] **Step 7: Run Windows build and packaging smoke test.** Expected: one app instance, two CLI invocations do not duplicate prompt/session, command available through the package PATH registration.

## Task 3: App-Side Pipe Transport and Transient Session Host

**Files:**
- Create: `lib/features/ai/data/agent_cli_transport.dart`
- Create: `lib/features/ai/data/agent_cli_host.dart`
- Create: `lib/features/ai/domain/agent_cli_session.dart`
- Modify: `windows/runner/flutter_window.h/.cpp`
- Modify: `lib/app/runtime_bootstrap.dart` (only where needed to register host in Windows desktop process)
- Test: `test/features/ai/agent_cli_host_test.dart`

**Interfaces:**
- `abstract interface class AgentCliTransport { Stream<AgentCliIncomingFrame> get incoming; Stream<AgentCliConnectionState> get connectionState; Future<void> send(AgentCliOutgoingFrame frame); Future<void> close(); }`
- `AgentCliHost.start({required AgentCliTransport transport, required Future<AgentCliReadyContext?> Function() resolveReadyContext}) -> Future<void>`; host emits `host_ready` only after authenticated user and active writable project/document are resolved.
- `AgentCliHost` owns one active session; a second CLI attaches only if it presents a fresh handshake and the current session policy permits it; default reject parallel CLI sessions with a typed `session_busy` event.
- User/assistant conversation history is held in memory only and is never submitted to `_persistJobHistory` or job history storage. A submitted prompt gets an idempotency ID. Disconnect ends that ephemeral session and drops its transcript; a later connection starts a fresh session and does not resubmit uncertain prompts.
- If app starts without authenticated user/selected project, emit `host_waiting_for_app_ready`; CLI remains attached while app UI performs login/project selection. User sign-out or active project/document removal fails the session and pending approval.
- Host handles `cancel_turn`, `end_session`, heartbeat timeout, disconnect, and app shutdown; pending canvas approvals fail closed. Accepted media jobs are detached from CLI session and remain owned by normal app job lifecycle only while app process stays open.

- [ ] **Step 1: Write failing host unit tests** for waits-until-login/project-ready, ready handshake, transient-only history, rejected duplicate request IDs, second CLI session busy, disconnect, cancel, app shutdown, and sign-out.
- [ ] **Step 2: Run `flutter test test/features/ai/agent_cli_host_test.dart` and confirm failures.**
- [ ] **Step 3: Implement transport abstraction and session state machine** with injectable app readiness, clock/timeout, and event sink.
- [ ] **Step 4: Add a native channel endpoint in `FlutterWindow`** that feeds pipe frames to Dart and serializes outgoing Dart frames to the correct CLI connection.
- [ ] **Step 5: Register host during Windows app bootstrap**; do not create agent host on web/mobile or alter generation initialization.
- [ ] **Step 6: Rerun host tests and existing AI job history tests.** Expected: CLI turns never become persisted AI jobs and regular job history behavior is unchanged.

## Task 4: Streaming Model Loop, Canvas Tools, and Terminal Approval

**Files:**
- Create: `lib/features/ai/data/agent_cli_tools.dart`
- Create or modify: `lib/features/ai/data/ai_agent_provider_executor.dart` (extract/reuse only app-owned model/function-call loop; remove ACP runtime dependencies from the reused harness interface)
- Modify: `lib/features/ai/data/ai_service.dart` (add an injectable streaming chat execution seam for CLI sessions without persisting chat turns)
- Reuse: `lib/features/ai/domain/ai_canvas_agent_tools.dart`
- Reuse: `lib/features/ai/data/ai_canvas_actions.dart`
- Reuse: `lib/features/ai/state/ai_canvas_transaction_provider.dart`
- Reuse/modify: `lib/features/ai/presentation/ai_panel.dart` canvas tool dispatcher only until Agent UI removal in Task 6; move dispatcher to app-owned service if tests show widget coupling blocks host reuse.
- Test: `test/features/ai/agent_cli_tools_test.dart`, `test/features/ai/ai_service_agent_tools_test.dart`

**Interfaces:**
- `AgentCliToolDispatcher.dispatch({required String sessionId, required String projectId, required String documentId, required String toolName, required Map<String,dynamic> arguments}) -> Future<AgentCliToolResult>`.
- Tool set reuses existing eleven allow-listed canvas functions and adds only explicit media tools: `generate_image`, `edit_image`, `generate_video_from_image`, `generate_3d`. Unsupported video operations, upscale, denoise, sharpen, restore, detail enhancement remain unavailable.
- For every canvas mutation, app sends `tool_proposal` with typed action, target IDs, readable summary, and opaque approval ID. CLI must send one `approval_response` for that exact ID. App revalidates authenticated user, active project/document, current permission, node scope, transaction freshness, and action schema before apply; no approval or mismatch rejects.
- For every media tool, app sends `media_confirmation` with operation, provider/model, output semantics, source summary, and provider billing notice. `y` approves exactly one job; `n`, timeout, or disconnect submits no job. Provider price estimate omitted unless an existing trusted price source is available.
- Media job submission goes through existing `AICreativeEngineNotifier` sequence/governance/`AIService.executeJob` and normal artifact placement, with explicit target project/document captured at approval. Modify placement so it never inserts a completed CLI job into a different currently active document; if target unavailable, preserve job/artifact and defer/skip placement with clear status rather than target another document.
- Agent model response streams in bounded deltas; current `_handleRemoteChat` non-streaming path is not presented as streaming. Model/API key comes only from app-owned `BackendConfig`; CLI frames never contain it.

- [ ] **Step 1: Write failing canvas dispatcher tests** for valid read tool, unknown tool, out-of-context node, read-only mutation denial, missing terminal approval, approved apply, denial, stale project/document, permission revocation, and duplicate approval ID.
- [ ] **Step 2: Run focused tests and confirm failures.**
- [ ] **Step 3: Extract the canvas dispatcher from widget-only code into an app-owned injectable service**; keep current UI tests green before wiring CLI.
- [ ] **Step 4: Write failing media confirmation tests** proving denial invokes zero provider calls and one approval submits one job with configured provider/model and captured target document.
- [ ] **Step 5: Implement media tool dispatch through current generation job sequence**; accepted jobs continue if CLI disconnects while app remains open, but not promised after app process exit.
- [ ] **Step 6: Add streaming chat interface/tests** for ordered deltas, completion, cancellation, failure sanitization, no persisted transcript, and model timeout.
- [ ] **Step 7: Implement the app-owned streamed model/tool loop** using configured endpoint/key and existing allow-list. Do not use ACP or a separately configured model client.
- [ ] **Step 8: Run `flutter test test/features/ai/agent_cli_tools_test.dart test/features/ai/ai_service_agent_tools_test.dart test/features/ai/ai_generated_output_transaction_test.dart test/features/ai/ai_service_video_test.dart test/features/ai/ai_service_3d_test.dart`.** Expected: CLI-approved media and existing Create jobs use the same artifact/placement pipeline; all existing generation assertions pass.

## Task 5: Terminal UX and CLI Runtime

**Files:**
- Modify: `cli/windows/varian_cli.cpp`
- Modify: `cli/windows` terminal UI components as established in Task 2 (create focused `terminal_session.h/.cpp` if implementation needs separation)
- Test: `cli/windows` protocol/UX tests

**Interfaces:**
- `varian agent` enters interactive loop; text line submits `user_prompt`; `Ctrl+C` sends `cancel_turn`, second interrupt requests `end_session`; `exit` sends `end_session` and exits cleanly.
- Stream and render assistant deltas/status while preserving user input; show `[Canvas approval]` and `[Media confirmation]` prompts distinctly and require explicit `y` or `n`; default to `n` on EOF, timeout, or malformed input.
- On app-not-ready state, print a short message that Varian is open and waiting for sign-in/project selection; do not ask user for passwords/tokens in terminal.
- On pipe disconnect, end the ephemeral session and show the last known turn state. A later connection starts a fresh empty session; never reattach a transcript or resubmit an uncertain prompt or approval automatically.
- Redact API key/token patterns and do not print raw provider response bodies, full uploaded content, or stack traces.

- [ ] **Step 1: Write failing terminal state-rendering tests** for prompt, assistant delta, canvas proposal, media summary, `y/N`, EOF defaults to `n`, status/error redaction, and exit/cancel.
- [ ] **Step 2: Run focused CLI tests and confirm failures.**
- [ ] **Step 3: Implement interactive input/event rendering** and request/approval correlation.
- [ ] **Step 4: Add tests** that app-not-ready waits, Ctrl+C cancels one turn, second interrupt exits, and reconnect never duplicates a request.
- [ ] **Step 5: Implement bounded reconnect/interrupt behavior** in CLI launcher; after reconnect, create a fresh empty session and require explicit user retry for any uncertain turn.
- [ ] **Step 6: Run the Windows CLI test target and app/CLI integration smoke using fake host/model.** Expected: multi-turn session, streaming, canvas approval, media approval, app-not-ready, app disconnect, and cancellation work without live provider calls.

## Task 6: Remove Embedded Agent Mode and ACP Connectors, Preserve Create

**Files:**
- Modify: `lib/features/ai/presentation/ai_panel.dart`
- Modify/delete after reference search: `lib/features/ai/state/ai_agent_provider.dart`, `lib/features/ai/data/ai_agent_runtime.dart`, `ai_agent_runtime_io.dart`, `ai_agent_runtime_stub.dart`, `ai_agent_mcp_stdio_bridge.dart`, `ai_agent_hermes_profile_io.dart`, `ai_agent_provider_executor.dart`, `lib/features/ai/domain/ai_agent_registry.dart`, `ai_agent_system_prompt.dart`
- Preserve: `lib/features/ai/domain/ai_canvas_agent_tools.dart`, `lib/features/ai/data/ai_canvas_actions.dart`, canvas transaction providers/review used by CLI host, `lib/features/ai/data/ai_service.dart`, generation providers/stores/config
- Modify: `test/features/ai/ai_panel_source_test.dart`
- Modify: `README.md`, `TASKS.md`
- Test: current AI panel source/widget suite and all AI generation suites

**Interfaces:**
- AI panel remains Create-only. Remove Agent/Create mode switch and ACP/assistant UI; keep `AI CANVAS AGENT` labels only if reused by CLI-facing transaction UI? Prefer relabel generic canvas action transaction UI as “AI canvas change” without ACP semantics.
- Remove `AICreativeCategory.aiAssistant` app UI route and ACP-only settings only after repository-wide reference analysis. If `AIService` function-calling helper remains needed by the CLI host, retain/refactor it behind the new host rather than delete its allow-list/security checks.
- `BackendConfig` fields and key storage continue powering generation and model-provider chat calls needed by the host. Do not remove the configured API key/base URL/model or secure-storage behavior.
- README documents `varian agent` as Windows-only, app must be installed/running-ready, keys stay in app, and Create mode remains the route for direct media generation.

- [ ] **Step 1: Update panel tests first** to expect no embedded Agent mode/ACP controls and continued Create prompt, image/video/3D, backend settings, governance, and attachment behavior.
- [ ] **Step 2: Run `flutter test test/features/ai/ai_panel_source_test.dart` and confirm only Agent-mode assertions fail.**
- [ ] **Step 3: Remove the Agent/Create toggle and ACP UI sections from `ai_panel.dart`**, retaining shared Create mode widgets and transaction/review components needed by the app host.
- [ ] **Step 4: Search all references to each ACP class/provider before deleting; remove ACP-only state/runtime/auth files only after host/tool reuse is wired and tests prove no surviving callers.**
- [ ] **Step 5: Remove Agent-only capability/category UI exposure without changing domain serialization for existing historical jobs; retain migration/read compatibility where persisted jobs can contain `aiAssistant`.
- [ ] **Step 6: Update docs/TASKS to remove unsupported ACP/Agent-mode usage instructions and document the bundled CLI.**
- [ ] **Step 7: Run `flutter test test/features/ai test/features/backend_sync_test.dart`; verify image/video/3D configuration, jobs, generated output transaction, and panel Create workflows remain passing.

## Task 7: Installer Packaging and End-to-End Verification

**Files:**
- Modify: `windows/CMakeLists.txt`
- Modify existing Windows packaging/installer files discovered in execution; preserve current install behavior.
- Modify: `README.md`, `AGENTS.md` only if setup/validation commands change.
- Tests: CLI package smoke, Windows Flutter runner smoke, focused AI suites.

**Interfaces:**
- Installed package exposes `varian agent` in current-user PATH and launches the sibling app; uninstaller removes only its own per-user command registration. No administrator privilege required.
- App and CLI versions must perform protocol handshake; mismatched versions return explicit upgrade message, not malformed session behavior.
- App exit/crash may interrupt an in-flight media provider request; user sees explicit failed/interrupted job status. Do not claim persistent background completion. Approved job continues after CLI exit only while app remains open.

- [ ] **Step 1: Write package smoke test/checklist** for fresh install, existing app attach, spaces in install path, per-user PATH registration, launch without elevation, uninstall cleanup, auth deep link unchanged.
- [ ] **Step 2: Implement packaging integration** for CLI binary, current-user PATH registration, app sibling discovery, and version compatibility.
- [ ] **Step 3: Run Windows build and packaged smoke tests**; expected: `varian agent` opens/attaches to app and protocol handshake succeeds.
- [ ] **Step 4: Run full required validation:**

```powershell
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test --no-pub --coverage
python tool/check_markdown_links.py AGENTS.md
python -m unittest tool.test_check_markdown_links
```

- [ ] **Step 5: Run focused native tests** for Windows named pipe, CLI launcher, and app/CLI integration on a configured Windows host. Document that these cannot run on Web/mobile and that live provider calls remain opt-in.
- [ ] **Step 6: Verify no remaining embedded Agent/ACP UI references** except historical migration/domain compatibility docs and code intentionally retained for shared tool contracts. Verify no OpenCode hosted/Vercel Sandbox/Supabase relay source was added.

---

## Execution Notes

- Work in the current checkout as the user explicitly selected; the checkout is `main` with pre-existing changes in many unrelated files. Do not reset, clean, or restore them. Before each implementation pass, inspect `git status --short --branch` and relevant file diffs.
- Treat installer/package integration, Windows native IPC, app session host, UI removal, and generated media as separate reviewable deliverables. Do not proceed to UI/ACP deletion until host protocol and tests can execute all required CLI paths.
- Do not call live providers, add remote services, deploy, or provision billable external compute during baseline tests. Use `MockClient`, fake app host, fake pipe transport, and fake provider responses by default.
