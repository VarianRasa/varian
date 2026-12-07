# AI Agent Integration Tasks

## Objective

Make the AI Engine a usable canvas agent with Varian's own `varian agent` CLI.
The CLI connects to the app-owned host and uses the model route configured in
Varian. It must perform canvas work through typed app tools, permission checks,
reviewable transactions, and undoable commands.

## Product scope

The built-in Varian CLI is the required agent runtime. Third-party ACP tools
such as OpenCode, Hermes, Claude Agent, and Codex remain optional adapters;
their installation and sign-in flows do not gate the built-in CLI.

## Implementation status

- [x] **AIA-01 - Expose agent mode and connection controls in AI Engine.** The
  panel opens in Agent mode the first time it appears and has a direct
  Agent/Create switch, provider picker, connection status, provider setup, and
  Ask/Edit automatically/Read-only access mode controls.
  Connected ACP sessions load their advertised model, reasoning, and session
  configuration options into compact controls in the Agent panel.
- [x] **AIA-02 - Connect API chat function calls to canvas tools.** The
  OpenAI-compatible chat path sends only registered functions, limits the
  number of model and tool turns, validates function names and argument JSON,
  and returns tool results to the model.
- [x] **AIA-03 - Bridge compatible ACP agents to app tools.** Desktop ACP
  sessions can receive Varian's registered tools over an authenticated,
  loopback-only HTTP MCP endpoint, directly for agents that advertise HTTP MCP
  or through an app-managed stdio bridge when Python is available. Tool
  permission requests are allow-listed; other ACP operations are denied.
  Hermes runs under a Varian-managed profile with built-in ACP toolsets disabled
  and only the per-session canvas MCP server supplied by Varian. This remains
  optional interoperability and is not required by the built-in CLI.
- [x] **AIA-04 - Keep canvas changes reviewable and permission-gated.** Ask is
  the default and stages typed canvas transactions for review. Automatic edits
  still require valid transactions and the user's canvas edit permission.
- [x] **AIA-05 - Surface optional ACP provider sign-in in AI Engine.** Advertised in-app
  sign-in methods appear after connection. Terminal sign-in first shows the
  executable, arguments, and environment overrides, then runs in an in-app
  terminal and reconnects after a successful exit. Risky environment overrides
  are blocked. ACP sign-in is optional; the built-in CLI uses Varian's
  configured model route and does not launch an external agent CLI.
- [ ] **AIA-06 - Verify the built-in Varian CLI.** The native
  `varian_cli.exe agent` command now has an interactive prompt loop, streamed
  responses, per-change approval, cancellation, heartbeats, and reconnect
  handling. Native protocol tests and a Windows release build pass. Still run
  the CLI against a signed-in app host with a writable document and verify the
  live launch, disconnect, and reconnect path. Do not require any third-party
  CLI installation.
- [x] **AIA-07 - Complete the built-in canvas tool catalog.** The native CLI
  supports bounded context and search pagination, object create/edit/move,
  resize/rotation, rename/style/visibility, layer ordering, grouping/ungrouping,
  duplication/deletion, connector create/edit/delete, layout, title
  suggestions, history undo/redo, and configured image/video/3D jobs. Each
  mutation is scoped to the active project/document, checks current edit
  permission and locked objects, and uses terminal approval or the typed
  transaction flow before applying.
- [ ] **AIA-08 - Verify end-to-end built-in agent tasks.** Use the app's model
  route with a local/mock endpoint to verify multi-step canvas work through the
  native CLI, including create then connect/edit, review and apply, cancellation,
  and undo. Pending preview IDs must never be usable as applied nodes. External
  ACP agents and their sign-in flows are not acceptance requirements.

## Acceptance checks

- API tool calls work with a mock OpenAI-compatible endpoint and no configured
  handler means no canvas functions are exposed.
- Tool names outside the allow-list are rejected.
- Object creation, text updates, and movement are bounded, previewed, and
  undoable.
- Agent-created links use only existing, unlocked nodes from the scoped context;
  link previews become undoable edge commands.
- The native CLI can undo or redo app canvas history only after a terminal
  approval and a fresh history/permission check.
- The panel exposes Agent mode and provider/access controls without hiding the
  existing image-generation flow.
- In-app and terminal authentication are driven by the methods advertised by
  the connected ACP agent; terminal launch details are reviewed before start.
- ACP tools are available only to a connected agent with HTTP MCP support or
  the stdio fallback; app mutations remain gated by the selected access mode
  and canvas edit permission.
- ACP model, reasoning, and boolean options follow the session config protocol;
  values are validated against the active session and provider-required safe
  modes cannot be changed from Varian.
- Targeted AI analysis and focused AI tests pass. Live provider sign-in remains
  optional for ACP adapters; the built-in CLI must be testable with the app's
  configured route and a local/mock model endpoint.
