# Varian Agent CLI Design

## Intent

Replace the embedded AI Agent mode and third-party ACP connectors with Varian's own interactive Windows CLI, `varian agent`. Keep the existing AI harness, provider credentials, canvas, and generation services inside the signed-in Varian desktop app. The CLI is a terminal front end to that running app, not a second model runtime or a new provider integration. Preserve AI Create mode and its existing image, image-edit, video, and 3D workflows.

## Current state

- `AIService` in `lib/features/ai/data/ai_service.dart` executes `AIJob`s, routes current image/chat/video/3D providers, materializes `AIArtifact`s, and exposes cancellation/retry seams. Video and 3D have provider interfaces; image/chat routes are currently implemented inside `AIService`.
- `AICreativeEngineNotifier` in `lib/features/ai/state/ai_provider.dart` creates jobs and applies completed media output to the active canvas. `ai_agent_runtime_io.dart` hosts the local ACP process and loopback MCP tools. Those ACP integrations and the app's embedded Agent panel are the removal scope.
- Provider keys/configuration live in app configuration (`lib/data/remote/backend_config.dart`): native secrets use secure storage; the web API key is session-memory only. The CLI must not read, copy, request, or persist provider credentials.
- The canvas agent tool catalog and transaction path (`ai_canvas_agent_tools.dart`, `ai_canvas_actions.dart`, `ai_canvas_transaction_provider.dart`) already provide bounded tools, permission-aware previews, approval, and undo. Reuse those app-side boundaries.
- No Varian CLI entry point/package exists today. `windows/runner/main.cpp` parses app arguments, calls `SendAppLinkToInstance()`, and forwards arguments to Flutter, but the current runner does not implement a bidirectional CLI request/stream channel. The repo has Flutter Windows, Linux, and macOS runners; this design targets Windows first.

## Goals and chosen behavior

- Deliver a Windows terminal command `varian agent`, installed alongside the desktop app and registered in the current user's PATH by the Windows installer/package.
- Run the agent loop, context management, model-provider requests, tool authorization, and `AIService` calls in the active Varian desktop app. Do not create a separate provider client in the CLI.
- The CLI starts the app host automatically if needed. The app remains responsible for sign-in and project selection; the CLI waits until the user finishes those UI steps. The CLI does not bypass authentication or choose a project on the user's behalf.
- Provide a multi-turn interactive terminal with streamed assistant text/status, tool summaries, per-action approvals, errors, interrupt/cancel, and clean exit. Keep conversation context in a transient app-hosted CLI session that is never written to AI job history or other persistence; clear it when the CLI disconnects/exits or the app exits.
- Connect CLI and app with an authenticated, local Windows named pipe restricted to the current Windows user. Define a versioned, bounded request/event protocol with request IDs, session IDs, heartbeats, and reconnect/error handling. No TCP listener, remote endpoint, provider key, or Supabase token is exposed through the pipe.
- Support active-canvas context and all existing allow-listed canvas tools through the app. Show each proposed canvas mutation in the terminal and require an explicit terminal approval before applying it. The app remains the authority for current-user/project/edit permission, node scoping, transaction validation, apply, and undo. A missing project, expired login, read-only state, stale node, or disconnected host must fail closed.
- Support `AIService` media jobs available in the current app: text-to-image, image editing, `imageToVideo`, and supported text/image-to-3D routes. Before each potentially billable image/video/3D job, show operation, provider/model, active Insert/Replace output semantics, source/context summary, and the warning that charges/credits are controlled by the provider; require `y/N` confirmation in the terminal. Do not assume or invent a price estimate when provider pricing is not configured. Cancellation before consent submits no job.
- Once a media job has been approved and accepted by the app, the app completes it if the CLI exits while the app remains open. If the app exits/crashes, existing in-memory work may be interrupted; do not add a new persistent background job service in this scope. The app updates normal job history and materializes/inserts the result only into the project/document that accepted the job, using existing artifact stores and Output Semantics. If that target document is no longer open/available at completion, preserve the generated artifact/job result and defer placement until that same document is reopened; never place it into a different active document.
- Keep AI Create mode, backend/provider configuration, secure storage, governance, `AIService`, provider implementations, artifact stores, image/video/3D workers, and local media tests intact.

## Explicit removal scope

- Remove the embedded **Agent** panel mode, its Create/Agent switch, provider picker, ACP connect/auth/logout/session-config controls, Agent chat transcript/composer, and Agent-specific quick settings. The panel remains on AI Create and keeps generation/backend controls needed by existing jobs.
- Remove external ACP provider integrations from the app registry/runtime: Codex, Claude Code ACP, OpenCode ACP, Hermes ACP, custom ACP command settings, terminal-auth launcher/review dialogs, ACP stdio/loopback-MCP subprocess management, Hermes profile management, and ACP-only provider sign-in/key settings. The app no longer launches arbitrary external agents or processes for AI chat.
- Remove only UI exposure of the `aiAssistant` capabilities in the app. Keep reusable typed canvas tool definitions/action handling, transaction/review code, system instructions, and any `AIService` chat/function-call path needed by the app-hosted Varian harness. Remove or refactor ACP-only call sites only after confirming those helpers are not used by the CLI host or generation flows.
- Remove the superseded hosted OpenCode/Vercel Sandbox/Supabase relay design draft created during the prior abandoned approach. Do not add hosted OpenCode services, Vercel resources, Supabase agent migrations, provider allowlists, or server-side BYOK storage.

## Non-goals

- A standalone CLI that calls model providers directly, keeps its own provider/API credentials, or duplicates the app's agent loop/configuration.
- Linux/macOS CLI support in the first release. The shared protocol should be versioned so those launchers can be added later, but no non-Windows installer or named-pipe implementation is required now.
- Persisting CLI conversation transcripts after the process/CLI session exits, or guaranteeing media-job continuation after the desktop app exits/crashes.
- Changing existing provider/image/video/3D endpoints, remote Supabase schema, RLS, deployed functions, or production secrets.
- Automatically applying canvas mutations without terminal approval, or silently cancelling an already approved media job when the terminal exits.

## Architecture and flow

1. **Launcher/discovery:** The bundled `varian` CLI locates the sibling Varian desktop executable and starts it in host mode if it is not running. It then discovers/connects to that user's named pipe. If another app instance already hosts the pipe, the CLI connects there instead of opening duplicate windows. If the app needs login or project selection, it surfaces that state in the app and waits for a ready event. Installer setup registers the bundled CLI command for the current Windows user; the CLI does not require administrator privileges.
2. **Local security:** The app creates a named pipe with a restrictive Windows DACL for the current user and rejects remote clients. The app performs a protocol-version handshake and binds one active agent session to the CLI process/request. Limit frame size, concurrent requests, queue depth, prompt length, tool result size, and session idle time. Never pass provider secrets, session refresh tokens, or arbitrary file paths in protocol frames. Bind all messages to the active authenticated user and selected project inside the app.
3. **Conversation:** Terminal prompt/event frames enter a new app-hosted agent-session coordinator that reuses the existing Varian prompt, `AIService`, canvas context, provider config, and bounded canvas tools. Model calls use the existing configured provider and API key in app memory. The app streams text/progress and typed tool/approval events back to the terminal. Conversation state is in memory and ends with the CLI process; reconnect must not silently duplicate a submitted turn.
4. **Canvas tools:** The app snapshots the current project/document/selection context when starting each turn. Read tools use bounded context. Mutation tools create typed transactions using existing preview logic; the app sends a redacted summary to the terminal and waits for approval tied to that exact transaction ID and snapshot. On approval, revalidate that the same user/project/document is active, current permissions permit the operation, all node IDs remain in scope, and the transaction is still valid; then apply via existing transaction/undo logic. Denial, timeout, pipe loss, project switch, or permission loss rejects the pending mutation.
5. **Media generation:** Agent requests to create/edit image, generate video, or generate 3D become normal `AIJob`s through the app's existing creative engine. Before job submission, send a terminal confirmation event with operation/provider/model and the provider-billing notice. After explicit approval, call the existing sequence/job path so governance, job state, provider selection, artifact materialization, Output Semantics, and canvas insertion remain consistent. The CLI reports progress/result but does not materialize provider output itself.
6. **Lifecycle:** Closing/interrupting the CLI ends only the ephemeral conversation and discards pending unapproved tool/media requests. Already approved and accepted media jobs remain app-owned and continue while the app process stays open. App exit/crash closes the pipe, fails pending canvas approval, and may interrupt an in-flight provider request; do not promise background completion. Retain any successfully materialized result in normal job/artifact storage and place it only into the bound target document when available. The CLI may relaunch the app, but requires the user to sign in/select a project again if app state is not ready.

## Harness and capability boundaries

- The app is the sole authority for credentials, provider selection, governance, project/document identity, canvas state, media job creation, artifact storage, and result placement.
- Use the app's existing tool catalog and typed action validators. CLI confirmation is an additional human approval boundary, not a replacement for app permission checks.
- The agent may invoke only registered canvas tools and explicit media-job tools. No shell, filesystem, external MCP, arbitrary HTTP, or external ACP tools are exposed to the in-app harness.
- Keep currently unsupported capabilities unsupported. In particular, the documented video path is `imageToVideo`; do not expose unimplemented first/last-frame, camera motion, object animation, or restyle operations. Dedicated upscaling/denoising/sharpening/restoration/detail enhancement remain unsupported unless independently implemented later.
- `AIService.executeJob` may simulate outputs when provider configuration is absent. The CLI must distinguish simulated/unconfigured/error states and must not report simulation as a completed provider generation.

## Verification and failure handling

- Add Windows runner/IPC tests for launch argument parsing, single-instance CLI forwarding, named-pipe ownership, protocol handshake/versioning, bounded frames, stream ordering, concurrent request rejection, app-not-ready wait, disconnect, reconnect, interrupt, and process exit.
- Add host coordinator contract tests using fake model/provider responses for multi-turn context, canvas tool allowlist, terminal approval/denial, stale project/node/permission rejection, and request idempotency.
- Add media tool tests for confirmation-before-submission, denial produces zero provider calls, job submission uses configured provider/settings, accepted jobs continue after CLI close, and result materialization uses existing Insert/Replace semantics and artifact references.
- Preserve/run current image/web/video/3D and generated-output transaction test suites. Update AI panel tests/docs to assert Agent mode is removed and Create/generation controls remain.
- Test normal installer-launched command, auto-start app behavior, existing running app attach, and clean terminal behavior on a host without a signed-in/selected project. Keep live provider calls optional; default tests use injected fakes and must not need production credentials.
- Do not run a shared/production migration, deploy a function, modify remote Supabase/Vercel resources, or use production credentials. Any such need requires separate explicit approval.

## Approaches considered

1. **Bundled CLI frontend with the agent harness hosted in the running desktop app — selected.** Reuses provider credentials, `AIService`, canvas permissions, transaction history, and artifact placement. It requires a secure Windows IPC protocol, app auto-launch/ready handshake, and installer registration.
2. **CLI-owned agent loop with a shared extracted AI core.** More independent CLI lifecycle, but requires a significant refactor of Flutter/Riverpod-dependent `AIService`, credential access, project/session ownership, and canvas bridge. Not selected for the first release.
3. **Keep Agent mode in the app and only remove external ACP/OpenCode.** Leaves two user-facing agent experiences and does not fulfill the request to make the app's own agent available as CLI. Not selected.

## Calls left to implementation

- Select a Windows CLI implementation/package shape that supports an interactive terminal and can be bundled with the Flutter desktop distribution; the user-facing contract is `varian agent` and user-level PATH registration.
- Implement the versioned named-pipe protocol in the Windows runner and CLI. Evaluate whether to extend the currently incomplete existing single-instance forwarding mechanism or add a dedicated pipe server; do not use an unauthenticated loopback TCP port.
- Build the app-side session coordinator as an injectable seam around existing services. Add a streaming model-request path for CLI sessions (the existing chat path waits for the complete response); do not persist CLI assistant/user turns through the normal AI job history path. Preserve/Create-mode UI state and provider contracts while removing Agent-only state.
- Bound chat context, pipe frame/message sizes, pending approvals, media progress events, and IPC idle/cancel timeouts. Use existing AI job/artifact identifiers for correlation.
- Preserve unrelated modifications in the current dirty `main` checkout; no reset/clean or broad file rewrite. Product edits are authorized only within the approved AI Agent removal and Windows CLI scope.
