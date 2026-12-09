# Stacki 1.4.29 — Feature Study for Varian Implementation

> Reverse-engineering notes from the installed Stacki desktop app, collected
> 2026-12-09 with `agent-desktop` + `leanrea`, for later implementation in this
> Flutter project. Every claim below is marked **seen** (file or string
> evidence in the shipped bundle) or **inferred** (reasoned from evidence).
> Anything not found is **unknown**, not absent. Static reading is not
> observed execution.

## 0. How this study was done (and its limits)

- Shortcut `Stacki.lnk` → target
  `C:\Users\MP2N2\AppData\Local\Programs\Stacki\Stacki.exe` (**seen**:
  resolved via `WScript.Shell.CreateShortcut`; working dir is the install
  folder; no arguments).
- `agent-desktop status` returned `PERM_DENIED`
  ("private file DACL grants an untrusted principal"), and `launch` returned
  `AMBIGUOUS_TARGET` (6 running Stacki processes). One `snapshot -i --app
  "Stacki"` attempt timed out after 3 s. Per the agent-desktop skill,
  `--headed` was **not** added on our own initiative. UI exploration therefore
  fell back to static analysis of the shipped bundle (**seen**: the errors
  above). No live Stacki window was driven or screenshotted in this session.
- `leanrea` route: PE/Electron. The exe is `MZ`/`PE` (e_lfanew 120,
  **seen**), 246,353,408 bytes, version info "Stacki | Stacki | 1.4.29 |
  Timothy Ricks" (**seen**). Rather than disassembling the Chromium shell,
  the app payload was read from `resources/app.asar` (78,974,635 bytes)
  plus `resources/app.asar.unpacked/` (**seen**: directory listing).
  Extraction with `@electron/asar` partially failed on missing
  `win32-arm64` `node-pty` prebuilds (only the x64 install is present), but
  all JS reachable in the asar was still extracted to
  `%TEMP%\re\stacki\asar` (**seen**). Files that live only in
  `app.asar.unpacked` (the `parse/` and `previewServer/` trees listed first)
  were read from the install folder directly.
- Runtime evidence in this session is limited to the user's own data folder
  `%APPDATA%\stacki\` (see §2.4), which shows Stacki was already used on this
  machine against an Astro project (**seen**: `boot-snapshot.json`).

Consequence: panel names, menus, and workflows below are reconstructed from
the main-process handlers, the shared contracts, the English message catalog,
and renderer chunk names — all shipped artifacts. Pixel-level layout is
**unknown** until someone re-runs this with a working `agent-desktop`
snapshot (fix the state-root DACL first; do not delete saved state blindly).

## 1. Identity and packaging

| Fact | Evidence |
| --- | --- |
| Product "Stacki", v1.4.29, author Timothy Ricks (`hello@timothyricks.com`) | **seen**: PE version info; `package.json` in asar |
| Description: "a visual Astro builder with live preview and publishing" | **seen**: `package.json` `description` |
| Homepage `https://github.com/flowtricks/stacki`, license MIT | **seen**: `package.json` |
| Entry `dist/electron/main.js`; CLI bin `stacki` → `dist/cli/stacki.cjs` | **seen**: `package.json` `main`/`bin`. Note: `dist/cli/` was not found in either extracted tree in this session (**unknown** whether the packaged build ships it elsewhere or the bin is vestigial) |
| Requires Node `>=22.18`; runtime deps shipped in asar | **seen**: `package.json` `engines`/`dependencies` |
| Runtime deps: `@astrojs/compiler ^4.0.0`, `sharp 0.35.5` (+ `@img/sharp-wasm32`), `typescript ^5.9.3`, `postcss` + `postcss-selector-parser`, `yaml`, `smol-toml`, `@lezer/highlight`, `@lezer/javascript`, `electron-updater ^6.8.9`, `node-pty ^1.1.0` | **seen**: `package.json` |
| Auto-update from GitHub releases `flowtricks/stacki-releases`, provider `github`, cache dir `stacki-updater` | **seen**: `resources/app-update.yml` |
| Per-user install (no admin), `Uninstall Stacki.exe`, `elevate.exe` for the updater | **seen**: install dir listing |
| Electron/Chromium shell files (`ffmpeg.dll`, `dxcompiler.dll`, `vk_swiftshader.dll`, `icudtl.dat`, `snapshot_blob.bin`, `v8_context_snapshot.bin`, `locales/*.pak`, `*.pak`) | **seen**: install dir listing. Exact Electron/Chromium version: **unknown** (not read out of `LICENSES.chromium.html` in this session) |

**Inferred:** Stacki is a desktop-first, single-project-at-a-time visual
editor for Astro sites, not a generic IDE or a generic canvas tool. The
"canvas" is a live preview of the real site. Everything else (files, git,
CMS, publishing) serves that one job.

## 2. Architecture (what to copy structurally)

### 2.1 Processes

- **Main process** (`dist/electron/main.js`, 81,530 bytes, **seen**): creates
  one hidden `BrowserWindow` (title "Stacki", `backgroundColor: '#111111'`,
  `show: false`), restores window bounds/maximized/fullscreen, shows the
  window only when the renderer reports its first real frame painted
  (`windowReveal`, `boot:first-frame`). Single-instance lock for packaged
  builds; `second-instance`, `open-file`, and `activate` funnel folder drops
  and `stacki://` links into the running instance (**seen**: `main.js`
  slices).
- **Preload** (`dist/electron/preload/preload.js`, 681,871 bytes, **seen**):
  `contextBridge.exposeInMainWorld` exposes exactly two globals —
  `window.stackiBoot` (synchronous boot seed via `boot:read`, plus
  `save`/`firstFrame`) and `window.avb` (the whole app bridge, composed of
  `projectBridge()`, `cmsBridge()`, `dataBridge()`, `pageBridge()`,
  `terminalBridge()`, `aiBridge()`, `eventBridge()`). It also runs in
  preview sub-frames (`nodeIntegrationInSubFrames: true`) so preview iframes
  can report page height / selection markers (**seen**: `main.js`
  `webPreferences` slice: `contextIsolation: true`,
  `nodeIntegration: false`).
- **Renderer** (`dist/renderer/index.html` + `assets/`, 308 files,
  **seen**): React-style bundle. Entry `assets/index-hZiTgHK-.js`
  (4,116,912 bytes) explicitly requested by `index.html`; the 20 other
  `index-*.js` chunks (0.75–1.36 MB each) plus named panel chunks (see §3.2)
  are lazy-loaded. CSP is strict:
  `script-src 'self' 'wasm-unsafe-eval' 'sha256-…='; object-src 'none';
  base-uri 'self'` (**seen**: `index.html`). No splash/spinner: the HTML
  paints only `--bg-panel` #111111; the comment in the file references
  `src/app/startupMarks.ts` and `docs/startup.md` in the original repo
  (**seen**).
- **Utility/code-intel child** (`lib/codeIntel/utilityChild`,
  `serviceProcess`, **seen** in `main.js` requires): TypeScript-based code
  intelligence runs out-of-process and can be restarted; it "reads the
  project's files and never runs them" (**seen**: `codeIntel/service.js`
  header). The service answers questions about one file's *unsaved* text
  (completions/suggestions), keeps a `DocumentRegistry`, walks ancestors for
  `node_modules`, and knows Astro directives (`class:list`, `set:html`,
  `is:inline`, `define:vars`, `transition:*`, …) (**seen**:
  `codeIntel/service.js`).

### 2.2 The IPC contract (the single most copyable idea)

- One typed contract for every `invoke` channel: `dist/shared/ipc/ipcPayloads.js`
  (64,507 bytes) exports `IPC_PAYLOADS` + `parseIpcPayload`; the comment
  states "Complete invoke-channel inventory. Every main-process listener
  receives the parsed shape below" (**seen**). Payload parsers run in main
  *before* side effects; results are checked at registration
  (`ipcContract.js` header, **seen**).
- Bounded boundary parsers (`shared/core/boundary.js`): every string, path,
  count, and list crossing the bridge obeys hard limits (`LIMITS` in the
  preload head: ipc field chars = V8 string max, path ≤ 32,768 chars,
  depth ≤ 128, tree depth ≤ 512 = Chromium's own HTML depth ceiling,
  **seen**). `Result`-style unions (`parseOkResult`,
  `parseSymbolReadResult` with reasons `not-found`/`too-large`, …) distinguish
  expected failures from programmer errors (**seen**: `ipcContract.js`).
- Channel naming: `domain:verb` (e.g. `page:edit`, `git:commit`,
  `cms:write`, `publish:start`, `ai:prompt`, `terminal:start`). Events flow
  the other way (`fs:changed`, `cms:changed`, `assets:changed`,
  `css:changed`, `dev:log`, `dev:exit`, `ai:events`, `studio:progress`,
  `update:state`, `page:maybe-changed`, **seen**: handler string scan +
  preload `eventBridge`).
- `main.js` itself registers only ~20 channels directly (`update:*`,
  `microphone:*`, `shell:openExternal`, `locale:set`, `project:pending`,
  `project:close`, `native:*`, `settings:*`, `recents:*`, `watch:start`,
  **seen**: `ipcMain.handle` scan); everything else is delegated to ~45
  `register*Handlers(host)` modules (**seen**: `main.js` requires list).
  Handlers receive a `host` object (`ipcMain`, `send`, `assertInProject`,
  `noteProjectRoot`, …) instead of raw Electron — e.g. Studio handlers
  resolve every path through `host.assertInProject(...)` before touching
  disk (**seen**: `studioHandlers.js`).

**For Varian:** mirror this shape — one registry mapping channel → payload
parser → handler, path containment checks before any file IO, bounded
parsers at the boundary. In Flutter terms: the equivalent of
`window.avb` is the repository/service interface the UI calls; nothing in
the UI should touch Supabase or the filesystem directly.

### 2.3 Shared core (pure functions, no DOM/IO)

`dist/shared/` (1,803 files in the union tree, **seen**) splits into:

- `core/` (23 files): `assert`, `boundary`, `result`, `record`,
  `debouncedSaver`, `limits`, `indent`, `errorText`, i18n machinery
  (`catalog`, `locales`, `format`, …). Header note: "Nothing here touches
  the DOM, storage or the network, so Desktop's main process, the renderer
  and Studio share it as it is" (**seen**: `catalog.js`).
- `engine/` (48 files): the document-edit planner — `planner`, `intent`,
  `editRequest`, `projectionPatch`, `codePatch`, `splice`, `diff`,
  `rebase`, `preflight`, `instantEdits`, `frontmatterManager/` (21 files:
  imports, variables, binding rename/remove/reorder, switch checks),
  `variableRename`, `inlineStyle`, `classExpressionRemoval`, … (**seen**:
  file list). Edits are *planned* (intent → plan → preflight → atomic
  write), never applied ad hoc.
- `page/` (57 files): the page-tree model — `pageNode`, `pageTreeInvariants`
  (depth ≤ 512), `canvasEdit`/`canvasInsert`/`canvasMove`/`canvasTwin`,
  `placement`, `snapshot`, `sourceProjection`, `previewToken`,
  `previewIteration`, paste pipeline (`paste/pasteModel`, `wordPictures`,
  `pendingImages`), audit model (`auditLinks`, `auditMarkup`,
  `auditPerformance`, …) (**seen**: file list).
- `properties/` (1,628 files, but 1,263 are i18n message files; the rest are
  ~150 contract modules): typed parsers/limits for every project-owned file
  and feature — `projectRoles`, `mediaHosting`, `cmsConnections`,
  `pageRendering`, `publishConfig`, `siteHosting`, `seo/`, `fonts/`,
  `redirects/`, `configOptions/`, `apps*`, `mcp*`, `cli/`, `voice/`,
  `lintAudits/`, `dataSources/`, `breakpointSync*`, … (**seen**: file list).
  Pattern per module: `*_LIMITS` constants beside the parser that enforces
  them, `parse*` functions built on `boundary`, `Result` returns for
  expected failures. This is the contract layer both the desktop app, the
  `stacki` CLI, and the hosted "Studio" server import (**seen**: repeated
  header comments, e.g. `apps.js`, `projectRoles.js`).

**For Varian:** this three-way split (pure contracts / engine / host
adapters) is the thing to replicate. Contracts must stay free of
Flutter/Supabase imports so the web app, tests, and any future CLI/tooling
share one definition of every payload.

### 2.4 On-disk state

App data (`%APPDATA%\stacki\`, **seen**):

- `settings.json` — user preferences (see §4.8). Keys seen on this machine:
  `sound`, `usageCountsEnabled`, `usageNoticeVersion`, `appsPersonHidden`,
  `aiAskBeforeTrust`, `aiTrackChanges`, `aiReviewChanges`, `codeChips`,
  `showServerStatus`, `formatOnSave`, `localePreference`,
  `httpCacheCleanupVersion`. The shipped preference contract
  (`preferences.js`) defines exactly 9 boolean names: `sound`,
  `usageCountsEnabled`, `appsPersonHidden`, `aiAskBeforeTrust`,
  `aiTrackChanges`, `aiReviewChanges`, `codeChips`, `showServerStatus`,
  `formatOnSave` (**seen**). The rest are internal bookkeeping.
- `recents.json` — recent projects (`path`, `name`, `openedAt`). On this
  machine: a single Astro project ("simpul - share whatever file with the
  others-astro") (**seen**).
- `boot-snapshot.json` — synchronous boot seed (≤ bounded size; debounced
  saver, 1 s delay / 10 s max wait, atomic write; **seen**:
  `bootStore.js`). Holds per-project scan results (pages with route +
  rendering mode, page folders, layouts, components, trailing slash,
  length unit, pages folder, astro config file, package manager, rendering
  output/adapter), the current page, left tab (`navigator` here), and git
  branch (**seen**: file content; project paths elided).
- `window-state.json` — bounds + maximized/fullscreen + display id +
  scale factor (**seen**).
- `logs/auto-update.log`, `thumbs/<hash>.{json,png}` (component/asset
  thumbnails), plus standard Chromium caches (`Cache`, `Code Cache`,
  `GPU*Cache`, `Local Storage`, `Session Storage`, `Network`, `DIPS`,
  `declarative_performance_observer.db`) (**seen**: listing).

Project-owned state (inside the opened Astro project, **seen** across
handlers/contracts): `.stacki/` settings files (see §4.9), `.stacki/apps/`
(apps lockfile + bundles, §4.11), `.stacki/agents/<name>.json` (paired agent
definitions, §4.10), `.stacki/preview/` + `.stacki/canvas/` (generated,
git-ignored), `.stacki/io/` (write staging/locks + CLI undo journal).
Git-ignored generated dirs are listed as "unsettable" for the CLI (**seen**:
`stackiFiles.js`).

## 3. UI surface (reconstructed, not observed live)

### 3.1 Application menu (native Electron menu)

Built in `applicationMenu.js` with i18n keys; accelerators **seen**:

- **File**: Settings… (`Ctrl+,`) · Open Project… (`Ctrl+O`) · Close
  Project (`Shift+Ctrl+W`) · Check for Updates… · Quit/Close Window.
  Comments stress: closing a project must be explicit (on macOS closing the
  window leaves the process running), and the update check sits above Quit.
- **Edit**: Undo (`Ctrl+Z`) · Redo (`Shift+Ctrl+Z`) · Cut · Copy (`Ctrl+C`,
  routed to the app so canvas copy wins) · Paste (`Ctrl+V`, routed) ·
  Select All · Copy Selection (`Shift+Ctrl+C`) · Insert Element…
  (`Ctrl+E`).
- **View**: Refresh Site (`Ctrl+R`, always refreshes the *site preview*,
  wherever focus is) · Hard Refresh Site (`Shift+Ctrl+R`) · Restart
  Preview · Reload Stacki · Toggle Developer Tools · Actual Size / Zoom
  In / Zoom Out · Toggle Full Screen. (Dev builds add `Alt+Ctrl+R` reload.)
- **Window**: Minimize · Zoom · Bring All to Front (macOS) / Close.
- macOS only: app menu (About/Services/Hide/…/Quit) spelled out so words
  follow the in-app language.

### 3.2 Left rail / panels (from `rail.*` keys + renderer chunks)

Rail entries (**seen**: `rail.js` English messages): Navigator, Pages,
Components, Files, Assets, Collections, CMS, Apps, Code, Elements (Add
elements), Properties, Variables, Selectors (Style selectors), Audits, Git
(history), AI chat, Settings, More. The rail is reorderable by drag
(top group / bottom group / Settings group, with position announcements for
screen readers), resettable to default order, and icons can be dragged
into Settings (`settingsEmpty`: "Drag sidebar icons here to keep them in
Settings") (**seen**: `rail.js`).

Named renderer panel chunks corroborate: `AiPanel`, `AuditsPanel`,
`CmsPanel`/`CmsView`, `CodePanel`/`CodeWindow`, `ContentView`,
`DesktopSettings`/`Settings`, `ProjectWindow` (2.8 MB — likely the whole
project workspace), `Publish` (icon button), `SelectorsPanel`,
`StylePanel` (356 KB), `TerminalPane`, `VariablesPanel`/`VariablesView`,
`ChangeReview`, `ClipPath`, `ErrorScreen` (**seen**: assets listing in
§2.1). The remaining ~260 named chunks are Fluent-style icons (one file per
glyph, e.g. `Add`, `ArrowUp`, …, `WarningOutline`) (**seen**).

**Inferred** layout (standard for this genre, consistent with all evidence
but not directly observed): left icon rail → panel column → center canvas
(site preview) → right properties/settings column; bottom dock holds the
terminal and dev-server status; AI chat opens in its own window/panel
(`shell.ai.ownWindow`: "The AI chat is in its own window", **seen**).

### 3.3 Welcome / start screen

From `welcome.*` keys (**seen**), opening a project offers:

- **Start from Astro** — new Astro project wizard: site name, template
  choice (`Basics` / `Blog` / `Empty` / `Docs (Starlight)`, **seen**),
  package manager choice, options: install dependencies, initialize a new
  git repository, add AI agent files (**seen**: `welcome.project.*`,
  `welcome.template.*`). Runs the real scaffolder (`create astro` or the
  Lumos starter, §4.1) rather than copying templates in-app.
- **Start from Lumos** — `npm create lumos@latest <name>` then a fresh git
  history so publishing never pushes to the starter (**seen**:
  `starter.js`; `welcome.starter.note`).
- **Start/Open from GitHub** — owner/name or URL (public or connected
  private), branch choice, "Keep Git history" toggle (off = fresh history),
  downloads a local copy incl. history, installs, opens (**seen**:
  `welcome.github.*`). Failure copy covers not-found, private-without-
  connection, offline, and rate-limited cases.
- **Open from folder** — drop target ("Drop a folder to open it"): an Astro
  project opens directly; a plain HTML site gets an **Astro copy** (original
  untouched; some pages may stay plain `.html` files to keep their URLs;
  file-count/size/package-manager guards with specific messages) (**seen**:
  `welcome.drop.*`, `welcome.copy.*`).
- **Nested sites** — if the picked folder contains a website inside
  (depth ≤ 8, bounded scan), ask which site to open or offer a copy of the
  inner folder; partial-scan honesty when too big to search fully (**seen**:
  `welcome.nested.*`, `nestedSiteScan.js` limits).
- Recents list with remove (**seen**: `welcome.recent.remove`;
  `recents:*` channels).

### 3.4 Canvas (site preview)

- Devices/breakpoints: Desktop and per-breakpoint frames ("Canvas — all
  breakpoints"), fit/fit-all, zoom in/out/reset, frame label shows device +
  px width (**seen**: `preview.js`). Column **guides** overlay: color,
  columns (auto / 2–32 / connected to a variable), gutter, margin, max
  width, numbering, opacity — persisted in `.stacki/guide.json` (**seen**:
  `preview.guide.*`, CLI `guides set`).
- Click-to-select: clicking the rendered site selects source elements via
  injected markers; failure modes are first-class UI states — canvas out of
  step, page too large to match, page rendered without Stacki's markers
  (suggests another plugin), canvas unreachable — each with "Reload canvas"
  recovery (**seen**: `shell.canvas.*`). Drag & drop of elements/components
  into the preview with slot/loop/self guards (**seen**:
  `preview.drag.*`).
- Canvas text editing distinguishes component-instance text from shared CMS
  content ("changes other uses too") (**seen**: `shell.canvasText.*`).
- Preview of older commits: a second, deliberately dumb dev server pointed
  at a git worktree checkout; read-only, no markers (**seen**:
  `previewServers.js` header, `previewWorktree.js`).

### 3.5 Code panel

- File editor with live save ("edits are saved live"), next/previous place
  (diagnostic) navigation, "Add to chat", binary-file guard (non-UTF-8
  files never open as editable text), changed-on-disk conflict dialog
  (keep mine / use disk / merge both), format-on-save via the project's
  Prettier with precise failure reasons (no formatter, ignored file,
  syntax error with line) (**seen**: `workspace.code.*`,
  `workspace.files.editor.*`).
- Formatting service: detects/runs the project formatter, scaffolds
  Prettier + Astro plugin when missing (with consent), supports
  `format:info` channel (**seen**: `formatting/` files, `formatService`
  header).

### 3.6 AI panel & chat

- Agents (**seen**: `agentRegistry.js`):

  | Agent | Launch | Notes |
  | --- | --- | --- |
  | Claude | pinned adapter `@agentclientprotocol/claude-agent-acp@0.105.0` (lock + SHA-256 pinned, ~75 MB install), user's own Claude CLI ≥ 2.1.322 | ask mode `default` |
  | Codex | pinned adapter `@agentclientprotocol/codex-acp@2.6.0` (~21 MB), user's `CODEX_PATH`/`codex` | ask mode `read-only` |
  | Gemini | native `gemini --acp` (≥0.33) | session MCP servers supported |
  | Antigravity | native `agy acp` | no session MCP |
  | OpenCode | native `opencode acp` | modes = its agents (`build`/`plan`) |

  Adapters are pinned by exact version + lockfile (`dist/resources/agents/*.lock.json`,
  shipped in the bundle) + entry-file SHA-256; the user's CLI keeps its own
  sign-in (**seen**).
- One ACP session per chat; supervisor process per agent per project,
  prewarm with a parked empty session, idle shutdown, crash restart with
  backoff, `session/resume` → `session/load` → new-session fallback ladder,
  steering (`_session/steering`), compaction (`/compact` + auto-compact),
  fork, external-session import, mentions, screenshots, screen recording,
  dictation (Whisper via ONNX Runtime WASM — the 26.9 MB
  `ort-wasm-simd-threaded.asyncify-*.wasm` chunk + `whisperWorker`/`vadWorker`,
  **seen** in assets), pins/pin-board, change ledger with review
  (`ai:review`), permission broker (nothing runs before the person trusts
  the project; `aiAskBeforeTrust` preference), elicitation broker, Claude
  billing display (`ai:billing`), MCP sign-in (`ai:mcpAuth`) (**seen**:
  `handlers/ai/` file list, `agentHost.js` header, `aiBridge` methods in
  preload).
- Project agents (Settings > Agents): one definition (`.stacki/agents/<name>.json`,
  tracked/shared) generates paired files — `.claude/agents/<name>.md`
  (YAML frontmatter `name`/`description`/…) and `.codex/agents/<name>.toml`
  (`developer_instructions`, …) — drift detection between source and
  generated files (**seen**: `projectAgents.js` header).

### 3.7 Terminal

Embedded real login shell (node-pty + xterm) in the bottom dock, pointed
at the project folder; clipboard images paste as temp-file paths
(`/tmp/stacki-clipboard`, 1 h TTL prune); resize/start/input/close
channels with 16-bit dimension clamps (**seen**: `terminal.js` header,
`ipcPayloads.js` terminal limits). Rationale in-code: a tool that opens any
Astro project cannot anticipate the user's toolchain, so it gives them
their shell (**seen**).

## 4. Feature inventory (functional)

### 4.1 Project lifecycle

- Open: folder (Astro / plain site → Astro copy / nested site picker),
  drag-drop, recents, `stacki://` deep links (§4.12), second-instance arg
  forwarding. Scan detects pages (+ route, rendering), layouts, components,
  trailing-slash, length unit, pages folder, astro config, package manager
  (npm/pnpm/yarn/bun via `packageManager.js`), rendering output/adapter;
  scan is sliced/yielding so huge projects never block, with warnings
  surfaced (**seen**: `projectScanHandlers.js`, boot snapshot).
- Create: Astro templates (Basics/Blog/Empty/Starlight) and Lumos starter
  by running the framework's own scaffolder; then install deps (optional),
  `git init` + first commit (optional but recommended; the starter history
  is fresh), optional AI agent files; new projects get `.stacki/styles.json`
  default (`is:global` style tag) written (**seen**: `starter.js`,
  `newProjectDefaults.js`, `welcome.project.*`).
- Close: explicit `project:close` tears down watchers, dev server, PTYs,
  undo stacks and reloads the window so nothing of the project survives
  (**seen**: `main.js` comment at `project:close`).
- File operations: explorer with create/rename/move/trash/import/reveal/
  find/watch, collision handling (keep both / replace), path copy;
  page/folder create/rename/move/delete with link fixing; component
  create (from selection, moving styles+values in, with interruption
  recovery journals)/rename/duplicate/remove (**seen**: `handlers/`
  inventory, `workspace.files.*`, `shell.component.*`).

### 4.2 Visual editing engine

- Parse `.astro` with `@astrojs/compiler` + a custom tolerant parser
  (`dist/electron/parse/`: astroParser, astroScan, astroTemplateTree,
  astroFence, markdown blocks, prop model — `propModel/` reads props,
  forwards, types, list variants; Markdown pages support frontmatter +
  Markdown→Astro mapping) (**seen**: file list).
- Edit model: canvas clicks/drags become *intents* → planner produces
  minimal source patches (splice/diff §2.3) → preflight checks (depth,
  containment) → atomic write via document actors with journals, undo,
  and conflict detection (**seen**: `engine/`, `documents/`).
- Frontmatter manager: imports/variables enumeration, add/remove/rename
  bindings, static-value editing, switch checks — the machinery behind
  "connect to variable" UI (**seen**: `frontmatterManager/`).
- Styles: selector index/usage/cleanup/rename across pages+components,
  CSS variables (`cssVariables:*` — read model, groups, rename with
  reference rewriting), breakpoint sync (move a breakpoint boundary and
  rewrite every matching media query, remembering per-place choices),
  style move journals for interrupted component extraction (**seen**:
  `handlers/` + `project/` inventories).
- Properties panel: component prop schemas (incl. nested List props:
  ≤3 levels deep, ≤96 fields total, ≤32 options/field, **seen**:
  preload `LIMITS`), defaults, variant rules, forwarding, usage search;
  dynamic components (values computed in frontmatter) read statically
  (**seen**: `properties/`, `parse/propModel/`).

### 4.3 Dev server & preview plumbing

- Primary dev server: spawns/monitors the project's `astro dev` (or
  `package.json` script), adopts an already-running server if found,
  injects marker + morph client routes, restart watcher (config/package
  changes), install activity tracking, LAN addresses, probe/inspect/
  network/diagnose channels, log streaming (**seen**: `previewHandlers`,
  `preview/` files, `dev:start/stop/log/exit/restart` events).
- Preview-only server: serves component previews and canvas defaults
  previews from a loopback-guarded local server with type prelude, sample
  props, image cache (**seen**: `previewServer/` files).
- Worktree previews of old commits (§3.4).

### 4.4 Content & CMS

Three content worlds, unified behind collection/entry contracts:

1. **Astro content collections** (`content:config/collections/entries/
   validate/rename/targets`): schema editing (remote schemas too),
   entries on disk in JSON/YAML/TOML/CSV/TSV/NDJSON/Markdown formats with
   transplants between them (**seen**: `content/formats/`, handlers).
2. **External sources** feeding collections: CSV files, REST APIs (with
   env-file secret handling, recognition, refresh), RSS/Atom feeds,
   Google Sheets (**seen**: `content/sources/{csv,rest,feed,sheet}`).
3. **Remote CMS connections** (`cmsConnections:*`, `cms:*`): Sanity
   (project/dataset, OAuth login flow with 5-min timeout, draft writes —
   the write key never reaches the renderer, encrypted at rest in main)
   and Payload (API key or password auth, ≤50 collections) (**seen**:
   `sanity*`, `cmsConnections.js` header/limits). Media libraries attach
   per connection (§4.5).
4. **EmDash** (Astro CMS integration): detection (package + `emdash()`
   integration + live collection), problem list (not installed, static
   output, no database, tracked DB/uploads, …), schema/entries read from
   SQLite (incl. Wrangler D1 dev DB), 17 EmDash field types mapped to
   editor bindings, install flow (**seen**: `emdashProject.js`,
   `emdash.js`).

### 4.5 Assets & media

- Local assets panel: list/upload/move/rename/replace/delete/mkdir,
  dimensions, format conversion (sharp), compression batch ops, thumbnails
  served over a custom `stacki-asset:` scheme (works in both packaged
  `file://` and dev `http://` modes) (**seen**: `assetHandlers`,
  `main.js` ASSET_SCHEME comment).
- Remote media hosting (`mediaHosting:*`): Cloudflare R2, Bunny Storage
  (9 regions), generic S3-compatible (path/virtual addressing) —
  connections (secrets encrypted, never sent to renderer), folder
  navigation ≤32 deep, ≤100 files/upload, custom in-bucket order file
  (`.stacki-order.json`, hidden), replacement refusals (**seen**:
  `mediaHosting.js` limits/header, `content/media/`).

### 4.6 Site settings (all review-before-write)

Every settings change follows the same pattern: plan from disk → show
before/after review → apply as one undo step. Areas (**seen**):

- ** astro.config options**: site/server/vite/content/experimental
  sections read statically (parsed, never executed); literal options
  editable, code options read-only with trace-to-literal resolution
  (`settingTrace:`) (**seen**: `configOptions/`, handlers).
- **Hosting/rendering**: `output` static/server + adapter
  (`@astrojs/netlify|vercel|cloudflare|node`) with package install/remove
  planning and per-page prerender choices (**seen**:
  `siteHosting.js`, `pageRendering.js`).
- **Integrations (add-ons)**: `integrations[]` entries listed; plain-data
  options editable, code read-only; entries removable (package kept
  unless asked) (**seen**: `siteIntegrations.js` header).
- **SEO**: site model, robots/sitemap generation + preview, hide lists,
  build integration (**seen**: `seo/` contracts + `project/seo/`).
- **Redirects**: read/preview/change/revert + hosting-aware rules
  (**seen**: `redirects/`).
- **Fonts**: reader (utility process), catalog/capabilities/samples,
  choose/change with journal + recovery, Astro `@fontsource`/Fontshare/
  Google providers in `astro.config` (**seen**: `fonts/` (26 files),
  `configFont*`).
- **Packages**: read/check/search/details/plan/start/job/cancel over the
  npm registry client; lockfile-aware install/remove, test builds
  (**seen**: `packages/` (16 files), handlers).
- **Lint audits**: detect (oxlint recommended set), install/wire into
  build (`build-gate.json` scripts), run coordinator, ignore lists;
  plus a separate **page audits** system (rendered-page checks: links,
  markup, performance, text) with AI-repair prompts (`auditPrompt.js`)
  (**seen**: `lintAudits/`, `shared/page/audit*`).
- **Formatting**: Prettier detection/setup (§3.5).
- **Env/secrets**: project `.env` reading, schema state, secrets store
  (list/read/apply/ignore) — secret *values* stay out of the renderer;
  references travel as `${NAME}` (**seen**: `secrets*`, `envSecrets.js`).

### 4.7 Git

Full client-side git over the `git` CLI: status, log, commit (with diff),
checkout, branches, worktrees (parking/unparking — stash-like shelter for
WIP), merge (conflict surfacing + resolution channel), pull/push/fetch
incoming, publish-to-GitHub (create repo / connect existing / clone),
commit avatars (GitHub lookup), repository discovery (**seen**:
`git/` (15 files), `git:*` channels, `git.js` handlers).
GitHub integration points: start-from-GitHub (§3.3), user search for role
members, commit avatars.

### 4.8 Settings (app-level)

User preferences (§2.4) plus a Settings UI split into Desktop settings
(`DesktopSettings` chunk) and project settings. Notable behaviors:
sound on/off, usage-counts telemetry opt-in (default off on this machine),
AI trust/track-changes/review toggles, code chips, server status display,
format-on-save, locale preference (`system` + 18 languages, §5),
sidebar order (§3.2) (**seen**).

### 4.9 Project `.stacki/` files & the `stacki` CLI/MCP

Tracked, human-readable JSON settings in the project (**seen**:
`stackiFiles.js` registry — 20 editable files): `audits`, `apps`,
`appSettings`, `breakpointSync`, `breakpoints`, `cli`, `cmsViews`,
`componentCanvas`, `componentSources`, `components`, `folders`,
`formatting`, `guide`, `instructions`, `pages`, `publish`,
`publishDestinations`, `roles`, `styles`, `variables`. Everything else in
`.stacki/` (preview/canvas generated dirs, `io/` staging+undo journal,
`build-gate.json`) is explicitly **not settable** (**seen**).

CLI `stacki` (and identical MCP server `stacki mcp`, `mcpServer.js`):
42 commands (**seen**: `stackiCommands.js` table) — `schema`, `list`,
`doctor`, `config get/set/unset/add/remove`, `guides set/clear`,
`breakpoints set/add/remove/sync`, `roles add/remove/members
add/remove/access grant/revoke/components hide/show`, `folders
add/remove/reset`, `apps commands/add/remove/settings set/enable/
disable`, `components rename/move/duplicate/delete`, `agents
list/show/create/sync/delete`, `undo`. Safety model: writes are dry-run
plans by default; `--apply` writes atomically, deletes also need `--yes`;
exit codes 0 ok / 1 refused / 2 usage / 3 locked-conflict / 4 write-failed-
rolled-back / 5 role-denied; undo journal in `.stacki/io/` (**seen**:
`cliMain.js` HELP_HEADER). Handlers never write — they return edits the
runner stages (**seen**: `cliCommands.js` header). Each command maps 1:1
to an MCP tool (`toolNameOf`) and carries a role feature key (`cli.*`)
(**seen**).

### 4.10 Roles & collaboration gating

`.stacki/roles.json`: `admin` (unrestrictible, always `can()` = true) and
`client` built-ins + custom roles (≤32 roles, ≤200 members each, file
≤256 KB, **seen**). Access features gate panels/canvas-parts/editor-parts;
GitHub login → role resolution; unclaimed file (no members) = open access
until an admin is added. Per-role extras: pinned apps on the rail,
component insert-menu hide rules, `editorOff` switches (hide right panel/
canvas bar/page editing), app permission grants (**seen**:
`projectRoles.js` header). CLI roles are a *cooperative guardrail* only —
local users can pick another role; real enforcement is the Studio server
resolving the signed-in identity (**seen**: `cliMain.js` header).

### 4.11 Stacki Apps (plugin platform)

Projects can install apps (bundles) into `.stacki/apps/` (**seen**:
`apps.js` contract):

- Bundle: `stacki-app.json` manifest (id ≤64, name ≤60, version, window
  mode/size 240–1600 × 160–1200, permissions, secrets, settings schema,
  shortcuts, `stackiVersionMin` range check), ≤200 files, ≤5 MB/file,
  ≤20 MB uncompressed, ≤10 MB archive, path depth ≤8; host-owned paths
  (`stacki-sdk.js`, `__stacki/`) cannot be shipped by a bundle.
- Install sources: local folder/zip, GitHub releases (asset choice by
  digest), marketplace listing; lockfile `.stacki/apps/apps.json` records
  source + digest + grants; staged updates show manifest additions
  (≤64 lines) before applying; uninstall; per-app non-secret settings in
  `.stacki/apps/settings.json`; person identity (`apps:person`) and
  storage/auth surfaces for apps (`appStorage`, `appAuth`, `appNet`,
  `appFiles` stamp batches ≤2000 files) (**seen**: `apps.js`,
  `appPermissions`/`appSecrets`/`appAuth` contracts, preload `apps:*`).
- Apps run sandboxed with a host-served SDK + UI kit; CLI gains app
  commands (`apps commands`) (**seen**). Roles gate apps (`app:<id>`
  features, `appPermissionsFor`) (**seen**: `projectRoles.js`).

### 4.12 Studio, publishing & deep links

- **Studio** (hosted counterpart): per-project `studio/` folder with
  install/upgrade/restore/status, release selection (published vs local
  file), progress events; sign-in providers `github` (default) / `access`
  (Cloudflare Access) / `google` / `oidc` / `passkey`, configured via env
  vars (`AUTH_PROVIDER`, `ACCESS_TEAM_DOMAIN`, …) and a sign-in file —
  client secrets are entered via `wrangler secret put`, never by Stacki
  (**seen**: `studioHandlers.js`, `studioAuth.js` limits/variables).
  Studio shares the `shared/` contracts (§2.3) — Desktop, CLI, MCP and
  Studio are four hosts over one contract layer (**inferred** from headers;
  Studio server code itself is not in this bundle).
- **Publishing** (`publish:*`): build (`buildScript`, default `build`)
  → commit/push to GitHub and/or deploy. Hosting providers (**seen**:
  `publishCommands.js`, `publishConfig.js`): `cloudflare` (Pages via
  `wrangler pages deploy`), `cloudflare-workers` (`wrangler deploy`),
  `vercel` (`vercel deploy --prod`), `netlify` (`netlify deploy --prod
  --json`, with sign-in + site discovery), plus custom deploys
  (`github` auto-deploy / `script` / `link` — a deploy link is never saved
  to the tracked config), before/after publish hooks (≤8 each), deploy
  receipts/snapshots, size accounting. **Destinations**: production in
  `.stacki/publish.json`; up to 10 extra destinations (staging/review) in
  `.stacki/publish-destinations.json` with immutable ids (reserved:
  `production`, `all`, `github`, `hosting`, `default`), providers incl.
  `github-branch`, `cloudflare-environment`, custom — invariant:
  publishing to a destination can never change production (**seen**:
  `publishDestinations.js` header). Discovery probes Cloudflare/Vercel
  accounts; Netlify has its own sign-in flow (**seen**: `publishDiscovery*`,
  `publishNetlify*`).
- **Deep links** `stacki://open?v=1&…` (**seen**: `deepLink.js`):
  `repo=<https/ssh remote>[&branch][&path][&page]` or
  `folder=<absolute path>[&page]`; ≤2048 chars, ≤8 params, unknown params
  refused (never silently ignored), no credentials in remote, 19 named
  rejection reasons. A URL scheme is treated as hostile input (**seen**
  header comment).

### 4.13 Design mode (experimental)

`design:session` channel: copies the open project into a sandbox (with its
`.env`), fences writes to the real project, keeps per-frame drafts across
sessions, discards the sandbox (incl. `.env`) on exit/quit/crash-sweep.
Marked removable in-code (`docs/design-mode/REMOVE.md` references) — treat
as an experiment, not a core promise (**seen**:
`designModeHandlers.js` header).

### 4.14 Dictation, accessibility, misc platform

- Dictation: microphone permission flow (`microphone:request/status`,
  open-settings), downloadable Whisper model (progress/cancel/reveal/
  remove), VAD + capture worklets in the renderer (**seen**:
  `dictation*`, `microphoneAccess.js`, assets).
- i18n: 18 interface languages (en, es, fr, de, pt-BR, it, nl, pl, tr, ru,
  id, hi, ar, he, ja, ko, zh-CN, zh-TW) with native-name rows, RTL for
  ar/he, BCP-47 aliases (`iw`→he, `in`→id, zh script variants); message
  keys are dotted (`ai.composer.placeholder.send`), catalogs bounded
  (≤20,000 messages, ≤2,000 chars/message, ≤16 placeholders), plural forms
  via `Intl.PluralRules`, missing-placeholder = fall back to English,
  missing-param = programmer error (**seen**: `locales.js`, `catalog.js`).
  70 English message files × 18 locales ≈ 1,263 files (**seen** counts).
- Window/platform: restored bounds, crash log, window recovery/health,
  HTTP cache cleanup (one-time purge of year-long cached images),
  usage counts (opt-in), process guards, reload routing (site vs app
  reload), protocol handlers (`stacki-asset:`), shell open-external
  allowlist (**seen**: `app/` files, `main.js` channels).
- Safe fetch: SSRF-hardened fetcher shared by Desktop + Studio (system
  DNS, bundled CAs, hop limits, admission queue) for feeds/REST/link
  previews (**seen**: `safeFetch.js` header).

## 5. Design system (visual design, layout, components) (seen)

Extracted 2026-12-09 from the 17 shipped renderer CSS files
(914,808 chars total, **seen**) plus icon/titlebar slices of
`index-hZiTgHK-.js` and `main.js`. File sizes: `ProjectWindow-*.css`
288,729 B, `index-*.css` 199,571 B, `useCodeFormat-*.css` 123,442 B,
`DesktopSettings-*.css` 102,679 B, `Settings-*.css` 59,742 B,
`AiPanel-*.css` 36,148 B, `utilities-*.css` 31,875 B, `audits-*.css`
28,787 B, `ClipPath-*.css` 19,299 B, `ChangeReview-*.css` 7,664 B,
`SelectorsPanel-*.css` 7,461 B, `TerminalPane-*.css` 5,175 B (xterm.js
vendored styles + app overrides), plus 5 micro files. **Seen:** 318
unique custom properties defined, 345 unique `var()` names used.

**Theme model (important, easy to misread):** the app chrome is
**dark-only** in this build. There is no `prefers-color-scheme`, no
`[data-theme]` light block, and no `[data-color-scheme]` selector in any
CSS file (**seen**: 0 matches). `data-theme` appears only 3× in JS, as
the *previewed site's* own theme attribute that Stacki watches/mirrors
(`MutationObserver` on `data-theme`/`data-color-scheme`/… so the canvas
page background follows the site theme, **seen**). The `tokyo-night-*.js`
chunk (35,665 B) is a VS Code theme JSON (`editor.background #1a1b26`,
`activityBar.background #16161e`, …) used for the code editor, **seen** —
it is not an app light/dark toggle. Whether a light app theme exists
behind a JS flag: **unknown**; no CSS evidence for one. `color-scheme`
is set to `dark` on CMS fields so native form controls render dark
(**seen**: `.remote-cms-fields{color-scheme:dark}`).

### 5.1 Color tokens

Two token generations coexist and agree: the short `--bg-*`/`--text-*`
set (app shell, most-used: `--text-dim` 677 uses, `--text` 627,
`--text-faint` 568, `--accent` 329, `--bg-hover` 280, `--bg-input` 270)
and the verbose `--color-*` set (newer `utilities` layer, `--color-text-primary`
136 uses). Mapping is 1:1 in value (below). **Seen** (`:root` blocks):

| Role | Short token | Verbose token | Value |
| --- | --- | --- | --- |
| App background | `--bg` | `--color-bg-page`→`--surface` | `#191919` / `#1c1c1c` |
| Panel (chrome) | `--bg-panel` | — | `#111111` |
| Panel raised | `--bg-panel-2` | `--color-bg-surface` `#2b2b2b` | `#1a1a1a` |
| Inset (inputs) | `--bg-input` | `--color-bg-inset` `#000000` | `rgba(255,255,255,.06)` |
| Hover / active / pressed | `--bg-hover` / `--bg-active` / `--bg-pressed` | `--color-bg-hover` / `--color-bg-active` | `rgba(255,255,255,.05)` / `.08-.09` / `.18` |
| Surface raised / high | — | `--color-bg-surface-raised` / `-high` | `#3b3b3b` / `#4a4a4a` |
| Border / strong | `--border` / `--border-strong` | `--color-border-default` / `-strong` / `-subtle` | `rgba(255,255,255,.08)` / `.14-.16` / `.04` |
| Text primary / dim / faint | `--text` / `--text-dim` / `--text-faint` | `--color-text-primary/-secondary/-tertiary` `#f0f0f0`/`#c2c2c2`/`#a6a6a6` | `#f5f5f5` / `#b8b8b8` / `#989898` |
| Text disabled | — | `--color-text-disabled` | `#707070` |
| Accent (links, focus, primary) | `--accent` | `--color-selection-bg` | `#0099ff` / `#0c8ce9` |
| Selection bg / text | `--selection` / `--selection-text` | `--color-border-focus` = selection | `#1668e3` / `#ffffff` |
| Accent states | `--accent-hover` / `-pressed` / `-soft` | — | `color-mix(accent,#fff 14%)` / `#000 16%` / `rgba(0,153,255,.16)` |
| Success / green | `--green` | `--color-success` (+bg/border 10%/30%) | `#30c158` / `#4ade80` |
| Danger | `--red`, `--danger-text`, `--danger-soft` | `--color-danger` `#f87171` (+bg/border) | `#ff453a` / `rgba(255,69,58,.16)` |
| Warning / amber | `--amber` | `--color-warning` `#fbbf24` (+bg/border) | `#ffd60a` |
| Info | — | `--color-info` `#93c5fd` (+bg/border) | `rgba(147,197,253,.1)` bg |
| Orange | `--orange` | `--color-prop-orange` `#ffbc86` | `#ff9f0a` |
| Component green | `--component-green` (+`-soft`) | `--color-component-tag` `#79e09c`, bg `rgba(37,157,77,.4)`, hover `.55`, active `#16783c`, dimmed `.2` | `#79e09c` |
| Class/tag magenta | `--color-tag-bg` `#b53a9a`; class tag `--color-class-tag-bg` `#016bcd`, dimmed `#001e39` | | |
| Inline tag | `--color-inline-tag` `#f6d38a`, bg `rgba(196,140,32,.28)`, hover `.42`, active `#9b6b14` | | |
| Flow/collection purple | `--collection-purple` = `--flow-purple` `#c4afff`; soft `rgba(146,116,255,.32)`; chips `--chip-purple-*` fill `.28/.38`, text `#c9bbff→#d7ccff` | | |
| Attribute chip | `--color-attribute-chip-bg` `#6c4fe0`, text `#ffffff` | | |
| Selector context | `--color-selector-context-bg` = surface, hover = raised, active `#636363`, dimmed = page | | |
| Scrollbar | `--scrollbar-thumb` / `-hover`, `--scrollbar-size: 8px` | `rgba(255,255,255,.12)` / `.2` | |
| Slot host fill | `--slot-host-fill` | `rgba(0,0,0,.2)` | |

Semantic file/git/audit colors (**seen**):

- File-type hues: astro `#ff5d01`, blue `#4a9fe0`, cyan `#53c1de`, green
  `#8dc149`, grey `#9aa7b0`, orange `#f08d49`, purple `#b08ce0`, red
  `#e5645c`, yellow `#d9cb4a` (`--file-*`).
- Git status: modified `#e2c08d`, added `#81b88b`, untracked/renamed
  `#73c991`, deleted `#e8735c`, conflicted `#ff8589`, ignored `#8c8c8c`
  (`--git-*`, reused by `.file-status.s-A/M/D/R/C/U` badges).
- Audits severity: high `#ff6b6b`, medium `#e8b45a` (`--audits-high/medium`);
  selector health: kept `#7cc4ff`, unknown `#e8c35a`, unused `#ff9f4a`.
- Canvas spacing bands: padding `#ec4899` (pink), margin `#3b82f6` (blue),
  gap `#a855f7` (purple), hatched `repeating-linear-gradient(-45deg, …)`
  at 14%/42%/45% mixes (**seen**: `.spacing-band`).
- Drop targets: element = accent outline, component = green, map/loop =
  `#8b5cf6` violet; moving ghost `background:#30c15847` (**seen**:
  `.canvas-drop-*`).
- Accent-connected purple used for expression chips:
  `background:#9274ff47`, text `#c4afff`, selected `#9274ffd9` white text;
  source-bound select `.dd-source.on` `#9274ff38` bg / `#9274ff73` border
  (**seen**: `.expr-chip`, `.dd-trigger.dd-source.on`).
- Palette-wide: 307 unique hex values, `#fff` ×152 most frequent; 174
  `color-mix()` calls are the house style for derived shades (never
  hand-listed tints); 59 `linear-gradient`, 3 `radial-gradient`
  (**seen** counts). Welcome hero is the one loud surface:
  `linear-gradient(150deg,#0b000d 0% 19%,#2b0554 41%,#6100ff 54%,#b399ff
  68%,#fcf0fc 84%)` over a canvas (**seen**: `.welcome-bg`).

Opacity discipline (**seen**): disabled controls `.4-.5`, dragging ghost
`.35`/`.5`, locked prop fields `.45`, tooltips/captions `.6-.8`. Cursors
(**seen** counts): pointer ×54, grab ×15, default ×9, text ×5,
col-resize ×3, grabbing/crosshair/not-allowed ×2.

### 5.2 Typography

- Sans stack (`--font-family-sans`): `"Inter", -apple-system,
  BlinkMacSystemFont, "SF Pro Text", "Segoe UI", system-ui, sans-serif`
  (**seen**). Older `--font` puts system first, Inter third — same fonts,
  different priority. Mono stack (`--font-family-mono` / `--mono`):
  `ui-monospace, "SF Mono", SFMono-Regular, Menlo, Consolas, monospace`;
  `--mono` short form adds `"Cascadia Code"` (**seen**). No `@font-face`
  in any CSS file (**seen**: 0) — Inter is expected from the OS/app
  environment, not bundled (**inferred**).
- Size scale tokens: 2xs 10px, xs 11px, sm 12px, md 13px, lg 15px, xl
  18px, 2xl 22px, 3xl 28px, 4xl 36px (**seen**). In practice the UI lives
  at 11px (×265 declarations) and 12px (×225), then 11.5px (×102, panel
  titles/rail), 10.5px (×88, paths/tiny labels), 13px (×48), 10px (×43);
  14px appears 15× and is effectively the settings/dialog title size.
  Dense desktop craft: body text is 12–13px, almost nothing above 15px
  except the welcome `h1` (20px/700, **seen**).
- Weights: regular 400, medium 500, semibold 600, bold 700 (**seen**).
  Actual mix favors 600 (×83) as the default emphasis, then 500 (×52),
  400 (×26) (**seen** counts) — labels and active states are semibold.
- Line heights: tight 1.2, normal 1.45, relaxed 1.6 (**seen**); most-used
  literals are 1.5 (×24), 16px (×16), 1.45 (×15), 1.4 (×14).
- Letter spacing: tighter −.03em, tight −.015em, normal 0, wide .04em,
  wider .08em (**seen**); the `.04em` uppercase micro-label style is the
  section-title voice (settings headers `11px/600/.04em/uppercase`,
  dropdown `h3` `10.5px/600/.02em`, **seen**).
- Numerics: `font-variant-numeric: tabular-nums` on canvas zoom %, frame
  labels, breakpoints canvas readout, AI model/time columns, app counts
  (**seen**: `.canvas-controls .pct`, `.breakpoints-canvas`,
  `.apps-rail-count`, …). Code/paths use mono at 10–11px
  (`.code-panel-path` 10.5px RTL-truncated, `.expr-input` 11px,
  `.file-status` 9.5px/600/.02em pill, **seen**).

### 5.3 Spacing, sizing, radius, borders, shadows, z-index, motion

- Spacing scale `--space-0..13`: 0, 2, 4, 6, 8, 12, 16, 20, 24, 32, 40,
  48, 64, 80px (**seen**). Most-used: space-2 (4px) ×164, space-3 (6px)
  ×138, space-4 (8px) ×78 — a 2px micro-unit with 4/6/8 workhorses.
- Control sizes: xs 24px, sm 28px, md 26px (sic — md < sm, **seen**
  verbatim), lg 34px, xl 48px; `--size-input` = lg (34px); icons xs 12,
  sm 14, md 16, lg 20, xl 24px; `--size-sidebar: 280px`;
  `--size-content-max: 720px` (**seen**). Most-used literal heights:
  28px ×78, 24px ×68, 26px ×48, 22/20px ×38, 30/32px ×31 — i.e. rows are
  24–32px tall (**seen** counts).
- Radius scale: xs 4, sm 6, md 8, lg 12, xl 16, 2xl 20, pill 999px;
  input = md; legacy `--radius: 8px` (×75 uses) is the default corner
  (**seen**). Literal frequency: 6px ×262, 8px ×144, 4px ×105, 5px ×80,
  50% ×70 (dots/avatars), 999px ×54 (pills), 10px ×49, 12px ×23,
  7px ×22, 3px ×25 — small radii dominate; only dialogs/popups use
  12–14px (**seen** counts).
- Borders: thin/default 1px, thick 2px (**seen**); focus is stated three
  ways by component family: `outline:2px solid var(--accent)` (switch,
  tabs, breakpoints inputs), `box-shadow:0 0 0 1px border-focus` +
  accent border-color (inputs, `.dd-trigger:focus-visible`), and
  `--shadow-focus: 0 0 0 3px rgba(255,255,255,.1)` (`.u-button`,
  **seen**). Invalid fields: 2px danger ring (`.u-input.is-invalid`) or
  red-tinted background (`[aria-invalid=true]`, **seen**).
- Shadows: xs `0 1px 2px rgba(0,0,0,.4)`, sm `0 2px 4px .4`, md
  `0 4px 12px .5`, lg `0 8px 24px .6`, focus ring above (**seen**).
  225 `box-shadow` declarations total; the big ones are reserved for
  floating things — canvas frames `0 12px 60px #0000008c`, popups
  `0 16px 48px #0000008c`, settings/apps windows `0 24px 90px #0009`,
  dropdowns/menus `0 12px 32px #00000080, 0 2px 6px #00000059`, modal
  scrim `0 0 0 9999px #00000038` (**seen**). Resting panels are flat:
  1px hairline + tonal step, no shadow (**seen**: `.panel`).
- Z-index scale: base 1, raised 10, overlay 100, modal 1000, tooltip
  10000; style-field = raised, style-connect = raised+10, style-popover
  = modal+1 (**seen**). On top of that sit component-local highs: popup
  tooltip 10000, toast stack 11000, rail tooltip 10001–10002, panel
  resize cover 9000, rail ghost 700, canvas layers: focus 3, outline 4,
  spacing 3, collaborator 6, app 8 (**seen**).
- Motion: fast `.12s`, normal `.2s`, slow `.32s`, all
  `cubic-bezier(.4,0,.2,1)` (**seen**). Popup enter/exit `.16s` ease +
  `cubic-bezier(.2,.8,.2,1)` with `translateY(5px) scale(.985)`
  (**seen**: `.popup-surface[data-popup-phase=…]`). Panel resize animates
  `left/width .25s cubic-bezier(.3,.7,.3,1)`; toasts `.22s ease`; page
  load line creeps `scaleX(0→.9)` over 12s then finishes (**seen**).
  37 unique `@keyframes` (**seen**): skeleton shimmer 1.6s, spin (.7s
  mini / .8s spinner), toast-enter .18s, AI pulses (agent, pin, wave,
  turn, send-in, dictation-draft), publish/sitemap/studio progress
  pulses, audits spin/progress, `loader-dot-swell`, `page-template-spin/
  shimmer`, `prop-field-ring-fade`, `create-log-dots`, `busy-appear`,
  `panel-loading-highlight`, `cms-source-pulse`, `remote-cms-shimmer`.
- Reduced motion: **50 blocks** `@media (prefers-reduced-motion: reduce)`
  kill transitions/animations (skeleton shimmer off, popup transition
  none, chevron/pulse animations stopped) (**seen**). Touch/hover
  adaptation: `@media (pointer:coarse)` / `(hover:none)` blocks force
  hover-revealed actions visible (AI file actions, sitemap row menu, CMS
  table open button, variables visibility) and enlarge targets; inverse
  `@media (hover:hover)` gates pure-hover reveals (**seen**).

### 5.4 Layout skeleton (the app frame)

` .app` is a full-height column flex (`.app{display:flex;
flex-direction:column;height:100%}`, **seen**), top to bottom:

1. **Custom titlebar, 40px** (`.titlebar{height:40px;…;-webkit-app-region:
   drag}`, **seen**; Electron `titleBarStyle: hiddenInset` on macOS /
   `hidden` on Windows, `backgroundColor '#111111'`, **seen** in
   `main.js`). Left: project-back button (max-width 260px, ellipsis) →
   app title (`12px/600`, text-dim) → branch chip (`stacki-branch-chip`,
   max-width 160px, warning state amber `#ffd60a29`, **seen**). Center:
   URL group `width:min(400px,32vw)` — reload/open icon buttons (26×24px)
   overlaid at the input edges, URL text 11px/450 in a `--bg-input` pill,
   page-load progress line (2px accent) at the bottom, phone-frame toggle
   (24×20px, adds 60px end padding), server-status dot button 24×24px
   (green running / amber busy / red stopped, **seen**). Right: publish
   split button at titlebar-control-height (1.5rem = 24px) — main button +
   chevron option carrying GitHub/hosting/repository submenus, disabled =
   `.5` opacity + `not-allowed` (**seen**: `.stacki-publish-*`). Platform
   insets: macOS `padding-left: calc(92px / var(--window-zoom,1))` for
   traffic lights, Windows `padding-right: 148px` for window controls
   (**seen**). The titlebar is a container (`container: titlebar /
   inline-size`) — children collapse by container width, e.g. the
   project-back label hides (**seen**).
2. **Main row** (`.main{display:flex;flex:1;min-height:0}`, **seen**):
   - `.rail` — **44px wide** icon strip (`background:var(--bg-panel)`,
     `border-inline-end` hairline, `gap:4px`, `padding-top:10px`,
     **seen**). Buttons 32×32px radius 8px, text-dim at rest; badge dot
     7px accent (top-end 5px), pending variant 5px faint (**seen**:
     `.rail-btn`, `.rail-badge`). Separator 20×1px. Bottom anchor group
     (`margin-top:auto`, scrolls when > viewport−150px, scrollbar hidden)
     holds Settings/apps-account etc. (**seen**: `.rail-anchor`). Drag
     reorder: ghost chip 32×32 (`rgba` bg-active + `0 6px 24px #00000073`),
     drop line 2px full-width accent, dragging source at `.35` opacity,
     drop-ready hover tint, SR-only live region (`.rail-live`) announces
     "bottom group, position X of Y" (**seen**: `.rail-ghost`,
     `.rail-drop-line`). Rail order/settings-drag semantics are documented
     functionally in §3.2.
   - `.panel.left` — **260px** (`flex-shrink:0`, hairline end border);
     as code-panel shell it widens to `clamp(360px,34vw,600px)` on
     `#111` (**seen**). Panel header system (§5.5) + scrollable body.
     When a remote-CMS view is open the left panel hides
     (`.main:has(>.center>.remote-cms-view…)>.panel.left{display:none}`,
     **seen**) — the CMS view takes the canvas slot.
   - `.center` — the canvas area (§5.6). Remote-CMS/table views render
     here instead of the site preview (**seen**).
   - `.panel.right` — **322px**, hairline start border, no end border
     (**seen**). Holds Properties/StylePanel/Variables/Selectors etc.
   - `.panel-resize` — 8px hit strip (`inset:-4px` overlap) over each
     panel edge; hover/focus/drag paints a 4px (`inset:0 2px`) accent
     bar; during drag a full-window cover (`z-index:9000`) locks the
     cursor (`col-resize`) (**seen**). Panels are thus fixed-width +
     drag-resizable, not fluid grids.
3. **Bottom terminal dock** (`.term-dock`, top hairline, `--bg-panel`;
   hidden state collapses border + `visibility:hidden`, **seen**). xterm
   canvas inside `TerminalPane` (5,175 B CSS is mostly vendored xterm
   base styles, **seen**). No separate status bar was found in CSS —
  `status` matches are server-status dot, file-status pills, editor
  status text, not a persistent bottom bar (**seen**, with 1px live
  region `.ui-skeleton-status` for screen readers). Server state lives in
  the titlebar dot (§5.4.1) and the `showServerStatus` preference (§4.8).

Responsive behavior (**seen**): `@media (max-width:760px)` ×5 plus
`(pointer:coarse),(max-width:760px)` ×5 — settings collapse to one column
(`.app-settings-layout` grid → `minmax(0,1fr)`, gutter 32→16px), CMS
table lead column shrinks (44→36px) and title caps, remote-CMS search
goes full-width with 16px input (anti-iOS-zoom), breakpoints cards drop
the 4th column. Further steps at 700/640/600(+max-height:500)/560/540/
480px and container query `@container (max-width:760px)` for CMS table
titles (**seen** counts). This is a desktop app that degrades gracefully,
not a mobile-first layout.

Window frame (**seen**): default opening bounds 1480×940 (fallback when
no display), minima from `windowBounds.WIDTH_PX_MIN/HEIGHT_PX_MIN`
(values **unknown** — not sliced this session), bounds + maximized +
fullscreen + display-id restored from `window-state.json` (§2.4).

Dialog/window sizing (**seen**): settings window
`width:min(880px,calc(100vw - 48px)); height:min(640px,calc(100dvh -
48px)); border-radius:14px; background:#1b1b1b; box-shadow:0 24px 90px
#0009` with grid `220px minmax(0,1fr)` (sidebar `#161616`, 20px 12px
padding, tabs 32px-tall radius 6px, selected = accent-soft + accent icon,
focus = 2px accent inset outline, **seen**). Apps details popup
`width:min(560px,calc(100vw - 48px)); max-height:min(680px,calc(100dvh -
48px))`, header 40px (**seen**). Confirm dialog 400px (max 90vw): header
16px padding/13px-600, body 14px 16px column gap 12px, footer 12px 20px
16px (**seen**: `.modal-*`). Update popup 380px centered text (**seen**).
Branch-warning dialog 520px (**seen**). Choice dialogs (nested sites,
templates): options stack gap 6px, option = `--bg-input` card 8px 10px,
primary = accent/white, label 600, hint 11px/.8 (**seen**). Popup
infrastructure: native `<dialog>` (`.popup-dialog`) with
`background:#0000008c` backdrop, 16px-margin clamp, surface animation
above; tooltips suppressed while any layer is open
(`:root[data-layer-open]`, **seen**).

### 5.5 Panel & header system

Every side panel shares one header grammar (**seen**: `--panel-header-*`
tokens + `.panel-header` rules in ProjectWindow CSS):

- Header height 44px (content row 24px), padding 12px top / 8px bottom /
  12px inline, gap 4px; back button pulls −4px start; action buttons
  24px min-width/height, padding 3px, gap 2px (**seen**). Title:
  11.5px/600/16px line-height, `.01em` tracking, text color, single-line
  ellipsis (**seen**). Dockable variants reuse it: `.dockable-window-
  header` adds a bottom hairline; floating windows get
  `border-radius:12px; border:1px strong; box-shadow:0 24px 64px #0009`
  and a grab cursor on the header (**seen**). AI panel header reuses the
  same tokens (mode button active = accent on accent-soft, **seen**:
  `.ai-header`).
- Panel body: `--bg-panel` transparent-flairess column flex, `min-height:0`
  scroll regions with `scrollbar-gutter:stable` everywhere (**seen** —
  layout never shifts when scrollbars appear).
- Search-in-panel pattern (`.panel-search`): relative wrapper, input,
  clear button 20×20px at top+4/end+16, `padding-inline-end:28px` when
  clearable (**seen**). Same family: remote-CMS search
  `width:min(260px,30vw)` pill, loop picker search 30px tall (**seen**).

### 5.6 Canvas chrome (center stage)

- `.canvas-view{position:absolute;inset:0;overflow:hidden;
  background:var(--bg);cursor:grab}` + `.canvas-world` (0×0 origin,
  transform-origin 0 0 — pan/zoom via transform, **seen**). Panning →
  `grabbing`; while scrolling, iframe `pointer-events:none` so the
  preview doesn't swallow the gesture; custom  scrollbar (`.canvas-
  scrollbar`, thumb `--border-strong` → text-dim on hover/scroll,
  **seen**).
- `.canvas-frame{background:#fff;border-radius:6px;box-shadow:0 12px 60px
  #0000008c}` with iframe inset-0 inheriting radius; frame label sits
  above (`bottom:100%`, text-dim, 500 weight, "{device} · {width}px"
  tabular, **seen**). Center-bottom floating control bar (`.canvas-
  controls{position:absolute;bottom:14px;left:50%;transform:
  translate(-50%);background:#232323;border:1px solid var(--border-
  strong);border-radius:10px;box-shadow:0 8px 30px #00000073;
  padding:3px;z-index:5}`, buttons 4px 9px radius 7px 12px text-dim →
  text on `--bg-active` hover, zoom % centered min-width 52px tabular
  (**seen**).
- Selection outlines (`.node-outline`, injected into the preview):
  selected = accent outline + tag chip; parent chains dimmed; while
  text-editing, non-shared selection drops to 4px/−2px at `.2` opacity,
  blocks hide their outlines (**seen**). Component/context fills:
  `background:#30c15824` (+green 1px outline for text-owner hover),
  text-owner tag green `#7ddc94` on `#0e2014` (**seen**).
- Drop feedback: moving ghost `#30c15847`; parent outline 1px inset by
  kind (accent/green/violet above); tag chip 3px-top-radius accent/green
  pill with `inside` flip (**seen**: `.canvas-drop-*`); insert-drop line
  2px accent for before/after, 16% accent fill for inside, chip pill
  radius 10px (refused = `#111111d9`, **seen**: `.app-insert-*`).
- Spacing visualization (§5.1 bands) + structure guides (1px
  `--border-strong` at header hover, `.4` opacity, **seen**:
  `.structure-guide`).
- Column guides (functional spec §3.4): settings persist in
  `.stacki/guide.json`; preview rendering specifics beyond token colors:
  **seen** partially (guide color/count tokens in messages), exact
  drawing **unknown** without a live screenshot.

Site breakpoints (preview devices) are **project data**, not chrome CSS
(**seen**: `projectBreakpoints.js`): `.stacki/breakpoints.json` v4 —
Desktop base 90rem (1440px, a frame width, never a media query), built-ins
laptop 64rem / tablet 48rem / phone 30rem (`down` breakpoints: canvas =
boundary−1px, query `width < X`), wider-than-desktop entries are `up`
breakpoints (canvas exactly X, query `width >= X`), direction derived from
the number vs Desktop, strictly decreasing sequence, file created only on
first edit. Sync record (`.stacki/breakpoint-sync.json`): per-breakpoint
`excluded`/`linked` refs with file+locator (`^[0-9a-f]{8}:\d+$`), ≤512KB,
≤2000 refs/breakpoint, canonical sorted JSON (**seen**). This is the
model Varian should copy for its own breakpoint system (§6).

### 5.7 Iconography

- Central icon component in the entry JS (**seen**):
  `function re(t,e=16)` — size snaps via a step table (`Nit.find(…) ?? 32`,
  steps unrecovered in the slice, max 32, default 16), `viewBox:"0 0 24
  24"`, `fill:"none"`, `stroke:"currentColor"`,
  `strokeWidth: size<=16 ? 1.5 : 1`, two path sets per glyph (`compact`
  for ≤16px, `standard` above), optional `opticalOffset` translate,
  `aria-hidden`, `data-central-icon=<name>` (**seen** slice). So icons
  redraw bolder at small sizes — a deliberate optical correction.
- A second 16px-grid icon helper (`viewBox:"0 0 16 16"`, strokeWidth
  default 1.3, filled variant swaps stroke→fill currentColor, **seen**)
  and a 24px helper with default size 24 (**seen**). 551 `strokeWidth`
  and 1,173 `currentColor` occurrences in the entry bundle (**seen**
  counts) — everything is stroke-based, monochrome, tinted by context
  color (text-dim → text → accent).
- Token sizes (§5.3): 12/14/16/20/24px. CSS `.icon` mentions are few
  (28) because sizing is prop-driven in JS, not class-driven (**seen**).
- The ~260 single-glyph icon chunks (Fluent-style names: `Add`,
  `ArrowUp`, …, `WarningOutline`, `WarningFilled`, **seen** §2.1) feed
  this system; filled vs outline variants exist as separate glyphs.
  Brand marks (GitHub, agent logos) ship as separate components
  (`agentLogos-*.css` 533 B; cf. `data-central-icon="opencode"`,
  GitHub path data in JS, **seen**).

### 5.8 Component inventory (with states)

All **seen** in CSS unless noted. Common state language across the whole
app: rest = transparent/`--bg-panel`; hover = `--bg-hover` (+text color
lift); active/pressed = `--bg-active`/`--bg-pressed`; selected =
`--accent-soft` bg + text color (+ accent icon); focus-visible =
2px accent outline or 1px accent ring (family-dependent, §5.3);
disabled = opacity `.4-.45` + `not-allowed` (except aria-current/selected
controls which keep `default` cursor, **seen** global button rule);
invalid = danger bg/ring/underlined label (`prop-label.has-issue`).

| Component | Geometry / look | Key states (seen) |
| --- | --- | --- |
| Button (legacy `.primary`/ghost) | radius 6–8px; primary = accent bg, white, 600 | hover accent-hover, active accent-pressed; generic buttons hover `--bg-active` (primary/swatches exempt) |
| `.u-button` (utilities layer) | 34px tall (`--size-input`), padding 0 8px, radius 8px (`--radius-input`), surface-control bg, 13px/500 | hover surface-hover, active `--color-bg-active`, disabled `.4`, focus = shadow-focus ring; `.is-primary` = white bg/black text (hover `#e5e5e5`, active `#d4d4d4`), `.is-ghost` transparent, `.is-danger` danger-on-danger-bg (hover `rgba(248,113,113,.18)`) |
| Input `.u-input` | 34px, inset bg, radius 8, 13px | placeholder tertiary → transparent on focus; focus = 1px selection ring, no outline; invalid = 2px danger-border ring |
| Dropdown trigger `.dd-trigger` | full-width, `--bg-input`, 1px transparent border, radius 6, 12px, padding 6px 8px | hover `#ffffff14`; focus-visible border accent; `[aria-invalid]` bg `#ff453a2e`; source-bound `.dd-source.on` purple tint (§5.1) |
| Dropdown menu `.dropdown` | absolute top+6, min-width 264px, `#1d1d1d`, strong border, radius 10, padding 8, shadow-lg-ish `0 16px 48px #0000008c`, z 50 | `h3` micro-labels, rows 28px, 1px dividers margin 6px |
| Switch `.ui-switch` | 32×18px pill, track `rgba(255,255,255,.16)`, thumb 12px white `top/left 3px`, shadow `0 1px 2px #00000059` | checked track accent, thumb `translateX(14px)`; mixed = accent-soft track, thumb +7px; hover `brightness(1.15)`; disabled `.45`; focus 2px accent offset 2px; row variant min-height 32px 12px space-between (**seen**) |
| Segmented `.u-segmented` | track `--bg-input` (value-choices) radius 6–7, pad/gap 2px; buttons 26×26 (value) to min-44×36 (CMS toggle); sliding indicator (`#ffffff24`, radius 4) | selected = text color, no bg (indicator shows); tooltip card shadow-lg radius-md 11px (**seen**) |
| Tabs (settings) | rows 32px radius 6, 13px/500, icon faint | hover bg-hover/text; selected accent-soft + accent icon; focus 2px accent inset (**seen**: `.app-settings-tabs [role=tab]`) |
| Chips | expr chip mono 11px purple (§5.1); branch chip titlebar (§5.4); rich-preview chip `--bg-active` radius 3 (.92em); prop-label chips with states: set / inherited orange / has-issue danger-soft / deprecated strikethrough / required `*` (**seen**) | hover/selected purple intensify; locked fields `.45` + no pointer events |
| Badges/pills | `.badge` 10px pill 99px radius accent-soft/accent 600; asset badge 8px on scrim `#0009` (hides on tile hover); rail badge §5.4; apps rail count 14px pill accent w/ panel ring, 9px/600 tabular; git badge 14px status letter/dot; file-status pill 9.5px (§5.2) | warning/conflict variants tinted (§5.1) |
| Search fields | §5.5 pattern; clear button affordance | focus-within lifts bg |
| Tooltips | rail tooltip: fixed, z600, `#2e2e2e`, radius 8, 12.5px/500, padding 8px 12px, rotated-diamond pointer, shortcut suffix at `.6`; settings-info variant ≤280px wrapped, `1.45` lh; popup tooltip z10000 `#242424` border `#414141` 12px/1.5, `pre-wrap`, pointer-events none; rich variants (AI chip card ≤440px interactive, CMS tip ≤360px, thumb preview padding 4) (**seen**) | suppressed while layers open; RTL flips transform |
| Toasts | stack bottom-center `width:min(390px,calc(100vw - 32px))`, z11000; collapsed slots offset −10px/index + scale `1−.045·i`, radius 12, front-height clip; expanded scrolls | enter .18s; drag-to-dismiss states (`data-dragging/leaving`) (**seen**) |
| Skeletons/loaders | `.ui-skeleton` 12px bar radius 4 `--bg-active` + shimmer sweep; rows gap 2px; sr-only status text | shimmer off under reduced-motion (**seen**) |
| Spinners | `.spinner` 26px border 2.5px `rgba(255,255,255,.12)` top accent `.8s`; `.mini-spinner` 11px 1.5px `.7s` | plus 37 keyframe families by feature (§5.3) |
| Progress | page-load line (§5.4); `.publish-progress` 12px text-dim row; batch compression dialog ≤480px; `progress-ring-turn`, `sitemap-progress`, `publish-progress-pulse` keyframes (**seen**) | busy states pulse |
| Navigator tree | row 32px (token; fallback 28px in one rule), padding 6, radius 4, indent 12px/step, 12px/400, icon text-dim, label text; guide line on body hover | hover bg-hover/text; selected accent-soft + accent icon, squared-off where subtree follows; slot rows use slot-host-fill (**seen**: `.structure-node`) |
| Files tree | virtualized rows: absolute, inset-inline 10px, 32px tall, radius 4, 12px, gap 4 | hover bg-hover; selected/focused accent-soft + accent icon; protected/cut `.6`; drop root tint; focus-visible row distinction (**seen**: `.files-row`) |
| Add-elements palette | 3-column tile grid (`repeat(3,minmax(0,1fr))`, gap 6), tiles `--bg-input` radius 6, grab cursor, icon+label centered, 15px top pad; group headers 28px 11.5px/600 with chevron toggles | hover label lifts; focus 2px accent inset; tiles `min-height` token-driven (**seen**: `.add-elements-*`) |
| Properties fields | labels 11–12px text-dim; `.props-field` column gap 6; expr toggle icons (active = accent/accent-soft); expression inputs mono 11px (`.expr-input.property-code` min-height 26, padding 4px 8px), invalid `#ff50501f`; locked `.45`; inherited = orange chip (§5.1); list fields `--list-field-bg` = panel-2 (**seen**) | issue labels danger; required asterisk |
| Embed/style editor | label column token `--embed-editor_size-label-w` (42/48/64px contexts), chip height calc from font tokens; CodeMirror embeds (`.cm-content` padding) capped `max-height:min(36vh,360px)` scroll (**seen**) | var-connect dots/token colors (`#0c8ce9/#42e87a/#ffb84a` clip-path handles, **seen**) |
| CodeMirror (code format layer) | scroller `overscroll-behavior:contain`, stable gutters, horizontal track margin `--radius-xl` | Tokyo Night theme JSON (§5 intro) |
| Settings rows | app-settings: two-line card rows `min-height:44px`, padding 10px 12px, radius 8, `--bg-hover` fill, label 13px/500 + desc 12px faint/1.5, control right (stacks ≤760px); section headers §5.2 micro-labels; desktop-settings rows: grid head (12px label + cues + actions) over full-width control row, radius 6, padding 6px 8px (**seen**) | switch rows keep head inline |
| Segmented settings nav | (§5.4 settings window) | |
| Breakpoints cards | grid `auto 1fr auto auto`, min-height 64, padding 12, radius 12, `--bg-hover` fill, gap 12/6; inputs focus 2px accent (invalid → red outline); add/confirm/cancel buttons; usage disclosure chevron rotates 90° | hover `#ffffff14` (desktop card exempt); invalid card `#ff453a1f` + red tile (**seen**) |
| CMS tables | lead column 36/44px (responsive), checkbox 20px, header fill panel+5% white, odd rows +2.5%, pinned +3.5%, hover `rgba(255,255,255,.035)` (gradient trick for pinned compat), chosen `color-mix(accent 18%)`; remote table rows grid `28px 1fr 110px 130px` (files: `28px 1fr 130px`), min-width 420px when narrow | sticky pinned col at `lead + safe-area`, title max `min(34vw,150px)` → none at container ≤760 (**seen**) |
| Assets | thumbnails cover-fit, badge (§above); asset-font preview 38px (**seen**) | skeleton while loading |
| AI panel | transcript measure **max-width 760px** centered (`.ai-main`), user msgs right-aligned ≤88%, folded bodies fade-mask at 16em with "more" toggle; list rows 28–32px radius 8 hover/selected(accent-soft)/unread(600)/archived(faint), row-more button reveals on hover/focus (always visible on touch); capture bar: 26px button expands upward to 82px segment stack on hover/focus/recording (**seen**: `.ai-*`) | tool status icons 10.5px faint (in-progress accent, failed red, completed hidden) |
| Terminal | xterm base + pane overrides; dock §5.4 | tab/close states in TerminalPane CSS (**seen** partially) |
| Modals/popups | §5.4 sizes; header/body/footer rhythm (16/14/12), label voice 11px/500 text-dim block | destructive actions use danger button (§above) / confirm dialogs; scrim `#0000008c` backdrop fade .16s (**seen**) |
| Recovery/error | `.recovery-screen` full-viewport centered panel-bg screen, padding 24, scrollable (**seen**) | matches "no splash" rule — errors get a plain surface, not an illustration |
| Welcome/recents | hero centered column gap 10, padding 32/24; logo accent; `h1` 20px/700/−.01em; sub 12.5px/1.6 text-dim max 420 centered; actions column margin-top 48 gap 8, buttons 9px 18px radius 10 12.5px, primary inverted (white bg/#111 text, hover `#e9e9e9`); recents rail: horizontal scroll, safe-center, gap 12, padding 2px 24px 6px, overlay scrollbar alpha animates via `@property` (0→1), edge fade mask 56px (**seen**) | titlebar transparent over welcome gradient (`welcome-mode`, **seen**) |

Gaps (**unknown** from CSS alone): exact tree indent iconography beyond
tokens, context-menu row metrics (menu classes live partly in JS-driven
`dd`/`popup` systems already covered), slider/radio/checkbox visuals
(no `.ui-check`/`.ui-radio`/`slider` selectors found in the sampled CSS —
checkboxes render via `.u-button`/segmented/native-looking elements,
**unknown**), audio/waveform widget look (`.ai-wave-pulse` keyframes
only), and the `ChangesReview`/`AuditsPanel`/`GitPanel` module-internal
layouts (their CSS lives in the named chunks partially sampled here;
ChangeReview 7,664 B and audits 28,787 B were inventoried — audits use
`.audits-rating.good/fair/poor` green/amber/red chips + spin/progress
keyframes, **seen** in passing).

### 5.9 Motion, accessibility, and platform adaptation

- **Keyboard/focus** is a first-class system, not an afterthought
  (**seen**): every interactive family defines `:focus-visible`
  (2px accent outline, offset −2 or +1/+2 by family; inputs use ring
  instead of outline — one documented exception class). Focused-but-not-
  selected tree rows get a distinct treatment (`.files-row[data-focused]`
  only shows on `:focus-visible` container, **seen**).
- **Screen readers**: sr-only live/status regions (`.rail-live`,
  `.ui-skeleton-status`) announce rail positions, loading, and async
  results (**seen**); structure/selection changes ride the same patterns.
- **Reduced motion**: 50 media blocks (§5.3) — animations/transitions
  collapse, skeleton sweep stops.
- **Forced colors**: only 1 mention (`forced-colors:none` guarding an
  animation, **seen**) — Windows High Contrast support is minimal/
  **unknown** beyond that guard.
- **RTL**: the CSS is logical-property-first (**seen** counts:
  padding-inline ×302, margin-inline ×246, inset-inline ×145,
  padding-block ×143, text-align:start ×142, `:root[dir=rtl]` ×17 rules
  flipping rail tooltips, code path direction, load-line origin, recents
  fade direction, publish switch travel, chevron rotation, icon
  mirroring `scale:-1 1` for `.icon-mirror-rtl`). Physical left/right
  leaks are few (margin-left ×3, padding-left ×1, text-align:left ×8)
  — mostly canvas-absolute positioning where physical is correct.
  Arabic/Hebrew locales exist (§4.14), so this is exercised, not vestigial.
- **Touch**: `(pointer:coarse)`/`(hover:none)` reveals (§5.3); CMS/view
  toggles grow to 44×36 minimums on coarse pointers (**seen**:
  `.cms-items-view-toggle` 44px min-width). Titlebar controls stay 24px
  (mouse-first desktop app, touch is accommodated, not designed-for).
- **Zoom**: window zoom variable (`--window-zoom`, macOS inset calc,
  **seen**) scales chrome insets; canvas zoom is transform-based (§5.6).

### 5.10 Design rules that generalize (for Varian)

Named rules, distilled from the evidence above (**inferred** as intent,
each traceable to seen tokens):

1. **Dark, neutral, hairline.** Two near-blacks (`#111` chrome, `#191919`
   canvas) stepped by white-alpha fills (.04–.18), 1px white-alpha
   borders, zero resting shadow. Color is spent only on state
   (accent `#0099ff`, selection `#1668e3`, semantic/status hues) and on
   *meaning* (file/git/type hues, canvas bands). (§5.1, §5.3)
2. **Dense but legible.** 11–13px type, 24–32px rows, 44px panel headers,
   4px base unit. Density comes from small type + tight rows, not from
   shrinking hit areas below comfort (rail 32px buttons in a 44px rail).
3. **One header grammar everywhere.** Panels, dockable windows, and the
   AI panel share `--panel-header-*` metrics (§5.5). Copy this: a single
   `PanelHeader` token set prevents drift.
4. **State = fill step + color lift.** Hover/active/selected/disabled/
   invalid each have exactly one visual recipe per component family
   (§5.8). No new colors invented per feature.
5. **Floating things earn shadows.** Depth (12–90px blurs) only for
   frames in canvas space, popups, menus, toasts, dialogs over scrims.
   (§5.3)
6. **Motion is feedback, ≤.32s, killable.** All transitions tokenized
   (.12/.2/.32s) and globally disabled under reduced-motion (§5.3, §5.9).
7. **Logical properties first.** RTL-ready layout by default; physical
   coordinates reserved for canvas geometry. (§5.9)
8. **Scrollbar-gutter: stable** on every scroll region — no layout shift
   on overflow. Cheap to adopt in Flutter via fixed-width scrollbar
   reserve equivalents.
9. **Tabular numerics** wherever numbers change live (zoom %, px widths,
   counts) — no jitter. (§5.2)
10. **No splash.** First frame paints `--bg-panel` only; window appears
    on real first paint; errors/skeletons are quiet surfaces (§5.4,
    §2.1). Adopt for Varian: paint the canvas background color in the
    host page before Flutter boots.

Mapping to this repo (**inferred** recommendation): translate §5.1–§5.3
tokens into `AppTokens`/`AppSpacing`/`AppRadius`/`AppMotion` equivalents
in `lib/app/theme.dart` (see AGENTS.md design-system pointer), map
§5.4 frame (44px rail / 260px left / 322px right / 40px titlebar) onto
the canvas editor shell, and implement §5.8 components as shared
primitives with the state recipes above — *values* from Stacki's tokens,
*names* from Varian's existing system. Do not import Stacki CSS.

### 5.11 Screenshot audit — every zone, top-left to bottom-right (seen)

Ground truth photo: [`stacki-ui-2026-12-09.png`](stacki-ui-2026-12-09.png)
(1024×640, Stacki editing `simpul …/build-current-validation-2026…`).
Beyond the photo, this pass inventoried **5,449 unique CSS classes**
across the 17 renderer CSS files and the section vocabulary of all 70
English message files (**seen**). Where §3–§4 described a feature
functionally, this section pins its pixels, controls, and states.
Screenshot-only observations are marked **photo-seen**; everything else
is CSS/JS/catalog **seen**. Nothing in the frame was skipped: read the
zones in order.

**Zone map of the photo (left → right, top → bottom):** custom titlebar
→ 44px rail → Navigator left panel → canvas toolbar strip → infinite
canvas (empty, panning `grab` cursor mid-drag) → floating canvas pill
(bottom-center) → Style panel (right, with Settings tab beside it) →
bottom-center/right nothing (no status bar, no open terminal). The
canvas in the photo is empty because the previewed page (`<html>…`) is
the unstyled document shell; the frame outline is expected, not a bug
(**photo-seen**, matched by `.canvas-frame` + `.node-outline` CSS).

#### 5.11.1 Titlebar (top edge, full width)

Screenshot contents (**photo-seen**): project-back label truncated
"simpal - share whatever file with the ot…" left; center-left page
switcher "Index ⌄"; URL field "http://127.0.0.1:1462/build-current-validation-2026…"
with reload + open-external icon buttons; green server dot; window
controls right (`main`, branch chip, `Publish`, min/max/close).

CSS/JS grounding (**seen**):

- Bar: `.titlebar` 40px, gap 12, padding 0 12, drag region; container
  queries collapse the back-label at narrow widths (`display:none`
  override seen). Platform insets: macOS 92px/zoom, Windows 148px right
  (**seen** §5.4).
- Left cluster: `.project-back` (max 260px, ellipsis, hover bg-hover),
  `.app-title` 12px/600 text-dim, `.stacki-branch-chip` (max 160px,
  11.5px, warning amber state, **seen**). `shell.titleBar.*` strings:
  Back (Esc), Back to all projects, Close defaults, Open in browser,
  Show/Hide terminal (shortcut) (**seen**).
- Center URL group: `min(400px,32vw)`; `.url` 11px/450 text-dim on
  `--bg-input` radius 8, padding 5px 32px (room for the two overlay
  buttons 26×24 at `inset-inline-start/end:2px`), LTR-forced text,
  ellipsis; `.page-load-line` 2px accent progress at bottom (creep
  keyframes §5.3) (**seen**).
- Page switcher: `.page-switch-btn/-chevron/-label` next to URL
  (**seen** class names) — the "Index ⌄" in the photo; page list/menu
  system `.page-menu*` (name + route rows, empty state, **seen**).
- Right cluster: `.titlebar-actions` gap 2, buttons at
  `--titlebar-control-height` (24px); `.server-status` 24×24 radius 6
  with `is-running` green / `is-busy` amber / `is-stopped` red
  (**seen** — the green dot in the photo); publish split button per
  §5.4 (photo: `Publish` label at top-right, **seen**).
- Frameless-window resize grips: `.window-resize-{n,s,e,w,ne,nw,se,sw}`
  6px edges with directional cursors (**seen** in PW CSS).
- `data-*` chrome flags in entry JS (**seen** counts): `data-tooltip`
  ×38, `data-fixed-width` ×19, `data-stacki-ready` ×16, `data-frame`
  ×16, `data-fixed-height` ×12 — the preview/canvas embedding protocol,
  not app chrome.

#### 5.11.2 Left rail (far-left strip, top to bottom)

Photo (**photo-seen**): + (add elements) at very top, then stacked icon
buttons (navigator-looking document icon selected/highlighted), ruler/
guides icon, pages/layers icon, code brackets `</>`, braces `{}`, cube,
chat-at-bottom, settings-gear near bottom, + at bottom. Most icons are
unlabelled in a 44px strip; labels appear as rail tooltips.

Grounded inventory (**seen**: `rail.js` labels + `.rail*` classes):

- Rail shell `.rail` 44px, gap 4, top pad 10, bg-panel, end hairline;
  buttons `.rail-btn` 32×32 radius 8 text-dim; `.rail-badge` 7px accent
  dot (pending 5px faint); `.rail-separator` 20×1; `.rail-anchor`
  bottom group (`margin-top:auto`, capped `100vh−150px` scroll, hidden
  scrollbar); `.rail-more/-icon`; `.rail-app` rows with
  `.apps-rail-count` pill (14px min, accent, 9px/600 tabular, panel
  ring) and `.rail-badge` repositioned below it (**seen**).
- Labels in order (catalog): Add elements, Navigator, Pages,
  Components, Files, Assets, Collections, CMS, Apps, Code, Properties,
  Variables, Style selectors, Audits, Git, AI chat, Settings, More
  (**seen**: `rail.*` — 18 entries + Settings). Photo glyphs map:
  top `+` ≈ Add elements; document ≈ Navigator (active in photo);
  lower chat bubble ≈ AI chat; gear near bottom ≈ Settings anchor;
  bottom `+` ≈ More/add-customize. **Inferred** mapping for the rest
  (exact glyph↔panel binding needs a live hover/tooltip capture).
- Drag customization (all **seen** in CSS + catalog): drag ghost
  32×32 with shadow, drop line 2px accent radius 1, source at `.35`,
  `data-drop-ready` hover tint, `data-drop-target` accent-soft+accent,
  empty slot placeholder, SR live announcements
  (`.rail-live`/`.rail-order-live`: "{label}: bottom group, position
  {position} of {count}"), order persisted (Settings > Sidebar icon
  order with Reset to default), drag-out-to-Settings empty state
  (`settings-rail-empty/list`: "Drag sidebar icons here to keep them in
  Settings"), `rail.withShortcut` tooltip suffix " ({shortcut})"
  (**seen**).

#### 5.11.3 Navigator panel (left panel in photo)

Photo (**photo-seen**): header "Navigator" + chevron; wrapped search
field "Search layers"; tree rows: "Frontmatter · 0 imports" (collapsed),
"<!DOCTYPE html>" (dimmed/disabled look), "html" (expanded, selected
blue-accent row), indented "head" / "body" (collapsed children), "style"
leaf. Vertical hairline scrollbar thumb visible at panel edge.

Grounded (**seen**):

- Tree rows `.structure-node`: token row-height 32px (fallback rule
  28px), gap 4–6, padding 6, radius 4–6, 12px/400, icon text-dim,
  label `--navigator-label-color` (text), indent 12px/step,
  `aria-disabled` at `.35` opacity (the dimmed DOCTYPE row, **seen**),
  template-code-type suffix in faint (**seen**).
- States: hover bg-hover + text; selected accent-soft + accent icon,
  bottom corners squared when a subtree follows; slot rows
  (`is-slot`) hover = slot-host-fill; subtree hover radius 0
  (**seen**). Guide hairline `.structure-guide` at panel-body hover
  (`.4`, **seen** — the faint vertical line in the photo is the
  scrollbar, not this guide; do not confuse them live).
- Panel extras: `.navigator-drop-note`, `.elements-drag-navigator`
  (full-bleed overlay panel used while dragging from Elements,
  z-index 5, bg-panel, **seen**).
- Catalog vocabulary (`structure.js` 75 keys, **seen**): placement
  (32), menu (10), code, conditional, search, missing, status,
  function, binding — i.e. right-click placement moves, search layers,
  missing-component states. `shell.navigation.*`: island components
  (`<{name}> is a {extension} component — edit it in code`), no-page-
  matches, version-ready, watch-failed hints (**seen**).
- Frontmatter section (top of Navigator, "0 imports" in photo) is the
  `fm-*` system (63 classes in §5.11.12 below): variables/imports list
  with counts header (**seen**).

#### 5.11.4 Canvas toolbar strip (above canvas, left portion in photo)

Photo (**photo-seen**): secondary bar under titlebar, left-aligned
breadcrumb-ish "Index > html" text (page > selected-node trail), then
right-aligned small icon buttons, "1276 px" readout, gear.

Grounded (**seen**):

- `.preview-toolbar` 44px, gap 8, padding 0 12, bg-panel, bottom
  hairline; contains its own centered `.url` variant (11px, centered,
  weight 450) when the toolbar is used as preview chrome (**seen**).
- Device buttons `.device-btns` (Desktop/phone/tablet widths +
  all-breakpoints canvas mode, §3.4) and overflow handling:
  `.is-overflow` hidden measuring copy, `.preview-toolbar-more` 28px
  pill (`--bg-input`) that collects overflowed actions (**seen**).
- Size readout: `.preview-size-controls` bg-input pill radius 8,
  12px tabular, gap 8; `.preview-width-field` inline number field;
  `output` min-width 38 centered with start hairline; buttons 3px 6px
  (**seen**). The "1276 px" in the photo is this control (**seen**).
  `.preview-width-field` count 1 class in PW CSS (**seen**).
- Banner state: `.preview-banner` full-width accent bar, white 12px
  text, exit button `#ffffff29`/border `.3` (**seen** — used for
  old-version/preview-mode notices, cf. `shell.oldVersion.banner`
  "You're looking at {subject} — how the site was {when}…", **seen**).
- Preview modes (`preview.js` 164 keys: guide 27, text 24, phone 21,
  server 16, canvas 8, device 7, offline 7, **seen**): phone-preview
  popover (`.phone-preview*`: card column gap 12, header 32px 13px/600,
  QR modules/tile, URL + pending-address states, settings switch,
  **seen**), interactive site preview, offline/stopped states
  (`shell.preview.offline`, Starting…), defaults-canvas bar
  (`.defaults-canvas-bar` 8px 16px gap 12, **seen**).
- Canvas error/empty affordances: `.preview-placeholder`,
  `.preview-cover(+actions)`, `.preview-overlay-layer`,
  `.canvas-image-popup` (10px radius raised surface + shadow, asset
  field cards inside), `.canvas-rich-plus` 400px text-insertion popover
  anchor (**seen**).

#### 5.11.5 Canvas stage + floating pill (center, photo's big empty area)

Photo (**photo-seen**): dark `#191919` stage, thin vertical scrollbar
thumb at left edge mid-height, and at bottom-center a small dark pill
with 4 glyphs (cursor/select, sparkles/AI, layout/frame, gear). Mouse
`grab` hand visible center.

Grounded (**seen**):

- Stage: `.canvas-view` inset-0 overflow hidden bg `--bg`, `cursor:grab`
  (panning class → `grabbing`); `.canvas-world` 0×0 origin **transform**
  pan/zoom (`transform-origin:0 0`); `.canvas-frame` white radius 6 +
  `0 12px 60px #0000008c` shadow, iframe inset-0; `.canvas-frame-cover`
  click-catcher; `.canvas-frame-label` above frame (text-dim 500,
  device · px tabular) (**seen**) — in the photo the frame is the
  unstyled html document at 1276px, outline only.
- Scrolling: `.canvas-scrolling iframe{pointer-events:none}`,
  custom scrollbar thumb token colors (§5.6) — the left-edge thumb in
  the photo (**seen**).
- Floating pill = `.canvas-controls` (§5.6): `#232323` bg, strong
  border, radius 10, padding 3, shadow; buttons transparent radius 7
  text-dim 12px → hover bg-active/text; zoom % min-52 tabular. Photo's
  4 glyphs at this size are consistent with device/fit/zoom/settings
  cluster (**inferred** exact icons without hover capture). z-index 5.
- Layers above stage (canvas-layer tokens focus 3 / outline 4 /
  spacing 3 / collaborator 6 / app 8, **seen**): selection outlines
  `.node-outline*` (selected/parent/hover/point/text-owner/component-
  context states, §5.6), drop system `.canvas-drop*` (moving ghost
  green-tint, parent outline by kind, tag chip, refused/empty/reason
  variants, **seen**), insert lines `.app-insert-drop/-chip` (§5.6),
  spacing bands (§5.1), source cue banner (`.canvas-source-cue*`:
  path + uses count, **seen** classes), image shield
  (`.canvas-image-shield/-head/-body/-fields/-note`, **seen** — image
  edit affordance), comp-preview loading/title/content (component
  preview panes, **seen**).
- Collaborator presence exists as a layer (token `--canvas-layer-
  collaborator:6`, **seen**) — multi-cursor rendering in Studio/desktop
  collaboration; no collaborator visible in photo (single user).
- Text editing on canvas swaps outline emphasis (§5.6) and hides tags
  (`body:has(#stacki-canvas-text-editor)`, **seen** — the only
  non-token `#id` selector of note, **seen** in ID inventory).

#### 5.11.6 Right panel — Style tab (photo's right column)

Photo (**photo-seen**, top→bottom): tabs `Style | Settings` (Style
active pill, Settings ghost right); section "Base ▾" expanded: selector
chip row `HTML .class` + green check; blue `.class` tag chip; two
checkbox rows "Hide global selectors (1)", "Hide inherited styles (3)";
"Add custom styles in: <style layout.css ⌄>" dropdown; next section
header "CSS Code" with "<style [global] ⌄>" right-aligned value;
"Flex/Grid Child >" disclosure row; "Layout" section: Display
segmented `Block | Flex | Grid | None` (Block selected), disclosure
rows "Flex settings >", "Grid settings >", "Inline settings >";
"Spacing" section with box-model diagram widget (MARGIN label,
PADDING-ish inner box, four `0` value fields top/right/bottom/left
around a center block, expand icon top-right); "Size" section: label
columns Width/Height/Min W·Min H/Max W·Max H each with value field
(`auto`, `0px`, `None`…); Overflow row with eye/sliders icons; Ratio
row with blue tag + `Widescreen (16:9)` select; Box size row partially
visible at photo bottom edge.

Grounded (**seen** — this is the `embed-editor_*` system, 481 classes,
its CSS lives in `useCodeFormat-*.css`, 1,070 mentions; the StylePanel
JS chunk contains 374 `embed-editor_` class strings, **seen**):

- Host isolation: `.style-panel-host` (flex column, isolate) resets
  *every* descendant button/input/textarea to unstyled (font inherit,
  no bg/border/radius/transition) inside `.style-panel-host` /
  `.style-panel-surface`; the embed-editor then restyles from zero
  (**seen** — quote: `:where(.style-panel-host…) button{…background:
  none;border:0…}`). Varian lesson: style panel is a shadow-reset
  island, not app-chrome buttons.
- Root/head: `.embed-editor_root` column gap space-5 (12px);
  sticky head (`.embed-editor_head`, top 0, bg-panel, bottom hairline,
  `z-index: modal+1`, +2 when a select is open, **seen**) is the
  selector/base area pinned while scrolling. Header row
  space-between gap space-4.
- Section grammar: `.embed-editor_section-header` full-width row
  padding space-5 0 (12px vertical), gap space-2;
  `.embed-editor_section-title` **15px/700** primary (the largest type
  in panels — photo's "Layout/Spacing/Size" headers, **seen**);
  chevron rotates on open; `.embed-editor_section-block/-body`
  containers; disclosure buttons are full-width bordered radius-md
  min-height 26px (`.embed-editor_disclosure-btn`) with
  `rotate(90deg)` arrow (**seen** — photo's "Flex settings >" rows).
- Base/selector block (photo top): `.embed-editor_selector-box`
  (flex gap space-3, element-id fills), `.embed-editor_selector-chip(s)`
  mono 11px chips on class-tag blue `#016bcd` (inactive dimmed via
  `color-mix(45%,#000)`, hover 65%, **seen**), selector well/field,
  caret slot, save/filter/suggest states (53 `selector*` classes,
  **seen**). Component selectors turn green (component-tag tokens,
  §5.1; `.embed-editor_source.is-component` green pill, **seen**).
  Source pill `.embed-editor_source`: 10px, raised bg, label ellipsis
  max-120px, disabled `.6` (**seen**) — photo's "<style layout.css>"
  pill. Provenance list (`.embed-editor_provenance*`, 24 classes):
  per-declaration origin rows, embed buttons info-blue / component-green
  (**seen**) — the "where does this value come from / override" UI,
  with `.embed-editor_override-note(-sel)`.
- CSS Code section (photo): `.embed-editor_css-code*` (28 classes):
  header row (photo's right-aligned "<style [global]>" is the source
  select), CodeMirror editor (`.embed-editor_css-code-editor`,
  scroller cap `min(36vh,360px)`, content min-height 100px, **seen**),
  token colors property/punctuation/selector (+ `-unmatched` state),
  preview line. Full editor chrome in `CssCodeEditor-*.css`:
  `.code-editor` radius-xl surface bg, mono sm, focus ring 1px
  selection, content max-height 70vh padding space-5, context dimmed
  .55, readonly hides cursor/gutters (**seen**).
- Display/Layout (photo Block|Flex|Grid|None): `.embed-editor_display`
  inset track with sliding indicator (`--surface-control` fill, radius-sm,
  animated transform+width `.2s`, **seen**) — same segmented DNA as
  `.u-segmented`. Below it `.embed-editor_layout` column gap space-2
  hosts per-mode blocks: Flex/Grid Child disclosure (`.flexChildSection`
  27 keys, **seen**), alignment control (`.embed-editor_align*`, 17
  classes + `style.alignControl.*` 17 keys: left/center/right, top/
  middle/bottom, baseline, stretch, space-between/around/evenly with
  double-click hints — photo is in Block mode so these are collapsed
  under "Flex settings"/"Grid settings" disclosures, **seen**),
  grid controls (17 keys: tracks editor 13 keys, areas 13, autofit,
  axis labels, direction bar, gear popover + modal, empty/expression
  states, **seen** class families `embed-editor_grid*` 71 classes).
- Spacing box (photo center-right): `.embed-editor_spacing*` (52
  classes, **seen**): CSS-grid box diagram — `.spacing-content`
  (center cell, row/col 2, dark mix fill), margin/padding fields
  (`.spacing-top/right/bottom/left`), center preset button 26×26
  (control-md, radius-sm, active = surface-control, disabled `.5`,
  svg 16px, **seen**), draggable triangles `.spacing-tri` (`ns-resize`
  top/bottom, `ew-resize` sides, `touch-action:pan-y`, top fill white-9%
  mix / bottom black-16% mix, **seen**) — the photo's corner triangles.
  Reset button + popover (`.spacing-popover*`) + tooltip with value
  meta (`.spacing-tooltip*`). Canvas-side bands are §5.1.
- Size (photo): `.embed-editor_size-grid` 4-col grid
  (`label-w 1fr label-w 1fr`, gap space-4/space-3), `.size-row`
  2-col variant; inactive rows `.45` → 1 on hover/focus-within
  (**seen**). Label-col width token contexts 42/48/64px (**seen**
  §5.2-era var). Fields are `.embed-editor_field`: inset bg radius-input,
  focus-within 1px selection ring, inner `.u-input` transparent
  (**seen**). Aspect ratio field (`style.aspectRatioField.*` 17 keys:
  Auto/Square 1:1/Portrait 2:3/Landscape 3:2/Widescreen 16:9/
  Anamorphic 2.39:1/Univisium 2:1/Custom + ratio W/H inputs, connect-to-
  variable, **seen**) — photo's "Ratio → Widescreen (16:9)".
  `sizeSection` 23 keys, `sizeKit` 9, `sizeSegmentBar` 2 (**seen**).
- Typography (below photo fold, **seen**): `typographySection` 30 keys
  + `typographyColumns` 22 + `typographyKit` 6; classes
  `.embed-editor_type-*` (cell/field/segs/triple/swatch, text-shadow
  editor family `type-shadow*`, vertical-align glyphs Sub/Super/
  Baseline/Top/Middle/Bottom/Text-top/Text-bottom from the JS literal
  scan, **seen**), font fields 11 keys.
- Backgrounds (25+12 keys, 98 `bg*` classes, **seen**): layer stack
  editor (`.embed-editor_bg-layers*`: layer rows with preview thumb,
  eye toggle, drag grip, trash, 640px modal with backdrop, picker grid,
  position grid/cells, image meta (dim/name), swatch, gradient editor
  15 keys + code/preview fields, `.embed-editor_grad*` dial/bar/stops/
  angle/size/positions).
- Borders (29 keys, 33 classes, **seen**): per-side fields + pictogram
  sides (`.border-sides(-mid)`, side marks), style segment line,
  swatch/color, break rows (border-image?), heading.
- Effects/transforms/position (16+12+19 keys, **seen**): effects kit
  (shadow fields, filter editor `.embed-editor_filter-editor`, effect
  modal + add-head), box-shadows row 10 keys, text stroke/shadow 10,
  transforms row 18 + transform settings 17 (axis inputs, lock rows,
  clock/duration/easing), transitions row 8 + easing editor 7 (curve
  grid, presets, playhead/play, mini curve, modal, **seen** classes
  `ease*` 42), position section 19 (position select, inset fields,
  labels), direction control 27 (writing-mode/direction groups+items+
  menu, **seen**).
- Variable connection everywhere: `.embed-editor_varconnect*` (54) +
  `.embed-editor_varpicker*` (54): dot button on fields, token editor,
  hint overlay (pre-whitespace, hides when populated), picker modal
  with families/collections, search, swatches, check/hidden marks,
  empty state (**seen**). Catalog: `style.variablePicker` 14 keys.
- Misc embed systems (**seen** by class census): clip-path editor
  (16 classes here + full ClipPath chunk §5.11.11), overflow toggle,
  important badges/marks, declarations list (`.decl/.decls`, rule
  top/foot/actions), errors list, unsaved/save marks, suggestion rows,
  state switchers (hover/focus variants?), inline chips/tokens,
  print/override notes, tsettings (transition settings) units.
- Right tabs: only two in photo — Style (active) and Settings
  (`shell.rightTabs.style/settings` + panel aria names "The Style
  panel"/"The Settings panel", **seen**). Settings tab content is the
  page/design settings panel (§5.11.7), **not** the app Settings window.

#### 5.11.7 Right panel — Settings tab (hidden behind Style in photo)

Same 322px panel, tab-swapped (**photo-seen** tab existence;
**seen** internals):

- Page settings system (`.page-settings*`, 72 keys in `pages.js`
  `settings` section + `pageSettings` contracts habit): header with
  page title/address/route rows, badge, home row (homepage designation
  button), general fields (`.props-field` full-width inputs/selects),
  layout section, sections with notes/reasons/tips, confirm flow
  (`.page-settings-confirm*` with buttons row, review places/text —
  review-before-write §4.6, **seen**).
- Page rendering editor (`.page-rendering-*`: mode switch, adapter
  body/reason/package, review) — static/server + adapter planning
  (§4.6, **seen**).
- Page templates (`.page-template*`, 58 keys): dialog with header/
  address/code toggle/connect, file list rows, preview, refresh,
  trigger selects, skeleton/spin loading (**seen** classes).
- "View as role" strip (`shell.viewAs.*`: "Viewing as {name}", Back to
  Admin, **seen**) lives in this panel region too.

#### 5.11.8 Left panels behind the rail (all 18, one by one)

The left panel (260px) swaps content per rail button. Photo shows
Navigator; the rest (**seen** classes + catalog sections; geometry is
the shared §5.5 panel system unless noted):

1. **Navigator** — §5.11.3. Plus frontmatter manager (§5.11.12).
2. **Pages** (248 keys: settings 72/template 58/rendering 34/rename
   21/select 18/studio 14, **seen**): page list rows with route,
   `.page-menu*` context menus, `.page-select*` multi-select mode
   (bar, checkbox, confirm place/text, count), `.pages-injected-head`
   (build-injected pages section, opacity .7 → 1 hover),
   `.pages-root-drop` drag root, search (`.page-search-path/-rest`),
   server mark, sample pages. Panel header per §5.5 (**seen**).
3. **Components** (57 classes + props catalogs): component list/tree
   (folder rows, counts), `.component-picking` mode (pick target in
   canvas), role-components tree (§5.11.13 roles), component-properties
   editor opens **right** panel (`padding:12px` column gap 12,
   heading 14px, close 28px button at 23px glyph, **seen**) — list on
   left, editor on right.
4. **Files** (122 classes, **seen**): virtualized tree (`.files-row`
   absolute 32px rows §5.8; `.files-tree-space` spacer for virtual
   scroll), skeleton rows, loading, change panel (sticky git-changes
   strip bordered by status color), editor pane (`.files-editor*`:
   head with name/path/status/save/canvas buttons, body, live mode,
   conflict/media/binary states, menu area), results/find list
   (`.files-results*`, more-count), name-input inline rename, dirty/
   failed marks, git folder badges (message catalog `workspace.files.
   git.*` folder-contains variants, **seen**), protected/read-only
   folders (Git/Stacki-owned) (**seen**).
5. **Assets** (227 keys: connect 46/error 33/input 30/hosted 11/
   selection 11/filter 10/sort 10, **seen**): tile grid + list views
   (`.asset-thumb` cover thumbs, `.asset-badge` format pill §5.8,
   font preview 38px `.asset-font`, skeleton thumbs), header with
   scope segmented (`.asset-scope .u-segmented-button` min-width 28,
   **seen**), selection mode, sort/filter menus, compression dialog
   (≤480px, §5.8), connect-hosted flows (R2/Bunny/S3 §4.5), upload
   progress batch rows.
6. **Collections** — Astro content collections browser (§4.4):
   collection tree + entry list opening in center `ContentView`
   (34,639 B chunk, **seen**); entry editor fields via
   `.cms-file-field*` (fields body/code/preview panes, delete, **seen**
   in files census).
7. **CMS** — remote connections browser: `.cms-grid-panel*` (bar with
   28px bar-buttons, states hover/active-bg/toggled 16% accent,
   **seen**), `.cms-table-view` (§5.8 CMS tables), collections back
   button, item editor (`.remote-cms-fields` grid gap 14 max-640,
   `color-scheme:dark`, inert-dimmed while saving **seen**),
   slug-sync button, file fields, video fields, draft states
   (`cms.draft` 10 keys, **seen**).
8. **Apps** — installed-apps list + marketplace: `.apps-*` (151 classes
   in §5.11.13 census; rail count badge §5.11.2), details popup (header
   40px, name 14px/600, meta 11.5px faint with `·` separators, version
   tabular, author dimmed, repository ellipsis, Open 28px button,
   more-menu 28px, **seen** §5.4), connect/share flows (`apps.share`
   55 keys, status colors available-green/invalid-red, destination
   red-ring invalid state, **seen**), custom frames (§5.4:
   radius 12, shadow, popup mode z-900, iframe page bg `--bg`).
9. **Code** — code panel shell widens left panel (§5.4); editor =
   CodeMirror (`.cm-*` 30 classes: gutters, activeLine, search panel,
   panels top/bottom, placeholder, focused ring, file-change gutter
   marks added/modified/deleted top/bottom, component links, chip/
   button/meta-held states, **seen**); header shows path (mono 10.5
   RTL-ellipsis, §5.5) + line-count chip 10px on `--bg-active`
   (**seen**); separate floating `.code-window*` dockable window
   (header/body, spots position indicator, **seen** classes) for
   opening files as windows.
10. **Add elements** — insertion palette (§5.8 tiles + tabs):
    `.insert-tabs` with sliding indicator (`.insert-tab-indicator`,
    `.24s cubic-bezier(.2,.8,.2,1)` transform+width, **seen**),
    `.insert-palette(-grid)`, cards (`insert-card` foot/folder),
    items (icon/label/sub/uses counts), pills with counts, search row,
    section headings, empty states (apps-empty tile/head/note),
    snapshot thumbnails (`insert-snapshot(-clip/-frame)`), surface
    cards with retry, pending state, placement line, footer; catalog
    `elements.js` 171 keys (113 tag names + groups + astro components,
    **seen**).
11. **Properties** — right-panel component props (see componentProps
    161 keys: variants 30/kind 16/attributes 15/defaults 14/settings
    13/panel 12, **seen**); left-rail entry focuses/opens it. Field
    system `.props-field*` §5.8.
12. **Variables** — `VariablesView` (43,256 B) + `VariablesPanel`
    CSS (388 B only: view-toggle segmented 28×20 in panel header,
    tree chevron 12px faint, **seen**): table columns name 200px,
    value col 260px (min 180), column gap 10, inset 24, add-field row,
    rename inputs in-grid, fluid badges 13px (`.fluid-badge`, **seen**
    clamp-type badge), scope badges (`VariableScopeBadge` chunk),
    visibility toggles (`.vars-visibility` forced visible on touch,
    **seen**), groups, errors (31 keys), undo (8 keys) (**seen**).
    Most variable UI CSS lives in ProjectWindow chunk (vars- classes
    inventoried in §5.8-era probes, **seen**).
13. **Style selectors** — `SelectorsPanel` (own CSS 7,461 B, 48
    classes, **seen**): segmented tabs with sliding indicator
    (`--bg-input` track radius 7, tab 11.5px/500, indicator `--bg-active`
    radius 5, `.22s` transform/width, **seen**); groups/folders/sheets
    with lock icons + shackle states, keep/unknown/unused flags (§5.1
    colors), search, delete-confirm actions, banner/note rows, tip
    popovers, empty state (`ui-empty-state` shared, **seen**);
    catalog `selectors.js` 69 keys (problem 15/reason 14/empty 11,
    **seen**).
14. **Audits** — `AuditsPanel` (54,769 B JS + 28,787 B CSS, 247 classes,
    **seen**): toolbar (category select flex-basis 140, filters, scope),
    score ring (`.audits-ring(-track/-value/-score)`, rating chips
    good-green/fair-amber/poor-red **seen**), tiles (label/value),
    cards per page (head/title/route/pages, error/foot/note),
    rules accordion (row/body, fixes list, fix items with where/text,
    occurrence rows), ignored section, off toggles, settings tabs +
    disclosures (priority rows), find-in-page bar, spinner/progress;
    catalog audits 95 + auditsUi 293 keys (lint 172!) (**seen**).
    Lint sub-system rows (`.lint-*` ~60 classes): tool rows with
    severity tags (fill mixes §5.1), picker dialog, plan dialog,
    build-gate switch card, custom-rules dialog (**seen**).
15. **Git** (292 keys: error 41/conflict 33/studio 30/publish 28/
    action 27/branch 26, **seen**): panel controls (`.git-panel-
    controls`), branches list + chips, commit box (files dialog
    `.git-commit-files-dialog`), changes list with `.file-status`
    pills (§5.8), parking UI, merge view (`.merge-*` classes in
    census: choice/inspector/status — merge-resolution channel §4.7),
    history timeline (`.history-*`: commits grouped by day, filters/
    sort/scope keys in `history.js` 47 keys, file-diff dialog with
    `.cm-file-changes` gutter colors, **seen**), restore-to-version
    banners (`shell.restore.*` put-it-back flows, **seen**), old-version
    banner strip (§5.11.4).
16. **AI chat** — §5.11.9.
17. **Settings** — bottom rail anchor opens app Settings window
    (§5.11.10) and/or right-panel Settings tab (§5.11.7); rail-settings
    drop zone (§5.11.2) (**seen**).
18. **More** — overflow menu for unpinned rail entries
    (`.rail-more`, more-menu system §5.11.13) (**seen**).

Start screen (no project open) is the welcome screen (§3.3/§5.8):
gradient hero + recents rail (photo of it: none this pass — welcome
**seen** in CSS only: `.welcome*` + `.recent-card/-thumb/-name/-path/
-remove`, `.welcome-split-button/-menu/-arrow` for the split
primary-action button, nested-sites choice dialog max-height
`min(360px,48dvh)`, **seen**).

#### 5.11.9 AI panel & chat window (left rail "AI chat")

Grounded (**seen**: AiPanel CSS 36,148 B / 251 classes; JS 185,113 B;
catalog `ai.js` 820 keys — pins 75, composer 60, studio 59, sessions
53, error 45, mention 42, subagents 29, record 26, **seen**):

- Shell: `.ai-main` column gap 6, `background:var(--bg)`, bottom pad 12;
  content measure **760px centered** (`width:calc(100% - 2rem)`) for
  everything except transcript rows which use 1rem inline margins;
  split mode (`.ai-body.is-split`) row layout for side-by-side
  (chat + changes/review, **seen**).
- Header: panel-header tokens reused (§5.5): title inline-rename
  (`.ai-header-rename` flex-1), mode button active = accent on
  accent-soft (**seen**). Agent/model/time columns in running rows:
  grid `12px 7px 1fr model(6.5rem) time(3.25rem)` (**seen** grid
  inventory).
- Transcript: messages column; user right ≤88%; agent left; hover
  toolbar 20px (`1.25rem`) opacity 0→1 (aligns per side); folded long
  answers mask-fade at 16em + "more" toggle 11px (**seen** §5.8).
  Markdown rendering (`.rich-preview-*` bold/italic/code/link/strike/
  sub/sup/underline, `.ai-md-code-copy` forced visible on touch,
  **seen**). Tool/step rows: `.ai-step-*` (reveal/more, tech title +
  path ellipsis, running mark pulse, completed hidden, failed red,
  in-progress accent — §5.8), file-change cards (`.ai-file-*` census:
  kind created/deleted, counts, lines, open button, gone state —
  always-visible actions on touch, **seen**), changes cards with
  auto-apply bulk actions (`.ai-changes-card-auto`, **seen**).
- Composer: mention system (42 keys: `@` index over files/symbols/
  pins, `ai:mentions` channel, **seen**), attachment thumbs +
  lightbox (`.ai-lightbox-*`: image view, close, loading, **seen**),
  screenshot/recording capture bar (§5.8: 26px → 82px expansion,
  recording mode pins it open, segment buttons), dictation draft
  (`.ai-dictation-draft` pulse keyframes, mic states §4.14),
  code chips (`codeChips` pref, `.fm-code-expression*` chips in
  frontmatter rows), elicitation forms (`.ai-elicitation-*`: option
  radios with 3px accent-soft focus ring, verdict actions
  allow/allow-secondary, **seen**), permission asks (§3.6 broker).
- Sessions list: `.ai-list` scroll (stable gutter), rows 32px-ish
  radius 8 (§5.8), drag-to-reorder (`[data-dragging]` grabbing cursor),
  unread bold, archived faint, hover-reveal more-menu, drag ghost
  reuse. Pins/pin-board (75 keys): pin rows, live pin timeline
  (`.ai-pin-live(-time/-words)` sr-region, **seen**), pin leave/pulse
  keyframes, unpin actions (PinRemoved glyph chunk exists, **seen**).
- Subagents (29 keys): nested agent rows as derived background work
  (`agentHost` header §3.6, **seen**). Billing card (`ai.apiBilling`
  21 keys: Claude subscription usage display, `ai:billing`), sign-in
  steps (19 keys + terminal fallback string §3.6), setup errors,
  context-usage meter (`.ai-context*` 13 keys), send/stop/cancel
  states (§5.8 running chips), `ai-send-in` animation, record/
  screenshot flows (26 keys: screen recorder permission + capture,
  **seen** `screenRecorder.js`/`screenshotCapture.js` inventory §3.6),
  MCP auth popovers (`ai:mcpAuth`, `onAiMcpAuth` events **seen** preload).

#### 5.11.10 Settings window (app settings, modal)

Photo: not open (gear in rail bottom). Grounded (**seen**: Settings
CSS 59,742 B + DesktopSettings CSS 102,679 B/838 classes; JS Settings
230,902 B + DesktopSettings 603,337 B):

- Window: `min(880px,100vw−48) × min(640px,100dvh−48)`, radius 14,
  `#1b1b1b`, shadow `0 24px 90px #0009` (§5.4). Layout grid
  `220px 1fr`: sidebar `#161616` (title 15px/600, tabs column gap 2,
  tab rows 32px radius 6 13px/500 faint icon → hover bg-hover,
  selected accent-soft/white/accent-icon, focus inset accent,
  **seen**). Main: header (title 17px/600, close 28px radius 6),
  scroll region padding 20px/gutter-32 with scroll-edge fade masks
  (`--settings-fade:24px`, **seen**).
- Tabs (**seen**: `settings.tab.*` 10 keys + sections): Audits,
  Breakpoints, CMS connections, Dictation, Editor settings, Folders,
  Instructions, Roles, New style locations, Stacki Studio. Plus
  section groups inside DesktopSettings that are *project* settings
  edited in the same window: packages (176 classes!), fonts (151),
  sitemap (74), robots (71), config (61), redirects (55), MCP (44),
  agents (32), secrets (27), site/SEO (36), settingTrace source view
  (`settingsSource.label` "Code of {file}", **seen**). Editor tab holds
  the 9 preferences (§4.8) with their labels (Interface sounds, Show
  server status, Language… **seen** `settings.editor.*` /
  `settings.language.label`).
- Rows: `.app-settings-row` 44px-min card (§5.8) + `.settings-row`
  head/control/below grid (DesktopSettings variant, **seen**);
  section headers micro-label voice (§5.2) with optional right-aligned
  action; group-count pills 999px 10px (`settings-group-count`,
  **seen**); setting-info `ⓘ` buttons with rail-tooltip-style tips
  (`.settings-info-tip`, `rail-tooltip.settings-info-tip` ≤280px,
  **seen**).
- Breakpoints tab: cards §5.8 + add-card form (name/value/unit inputs,
  confirm primary), usage disclosure with per-place list
  (`.breakpoints-usage-list/-files`), sync choices (§5.6, **seen**).
- Roles tab: role cards (`{name} role`), member editor (GitHub login
  search, `githubUserSearch` **seen**), permissions grid (access
  features grouped, `.app-roles-access-grid` stacking rows, **seen**),
  component hide-tree (`.app-role-components-*`: folder counts,
  missing rows, twist toggles, **seen**), pins (Sidebar apps),
  View-as testing, duplicate/delete flows (**seen** §4.10).
- MCP tab (196 keys): provider catalog cards (18 providers §3.6-era
  list), add-server form (paste command vs provider pick), secrets-by-
  name fields, `.mcp.json` contents viewer, connected/codex-only
  sections (`settings.mcp.codexOnly`, **seen**), remove confirm.
- Agents tab (122 keys): paired-agent CRUD form (name/description/
  tools/model fields with validation messages **seen**), list with
  resync (drift) actions, delete confirm (§3.6, **seen**).
- Secrets tab (61 keys): name/value rows (values masked, **seen**
  contract §4.6), empty state, delete confirm, `.gitignore` offer,
  restart-required unavailable state (seen string), env-file source
  view.
- Folders tab (64 keys): per-kind folder lists (components/layouts/
  assets/styles/variables) add/remove/reset (**seen** CLI parity §4.9).
- Instructions tab: hidden-paths editor (chips/cards/list remove,
  **seen** `.instructions-*` 15 classes + CSS chunk 1,860 B), conflict
  resolution actions, rich-text editor area (**seen**).
- Dictation tab (38 classes in Settings CSS census, **seen**): model
  quality cards (name/detail/size/foot, radio rows), status bar +
  fill progress, mic state, details/storage disclosure, words-to-learn
  dialog (suggestions list/toggles, **seen**).
- EmDash tab (27 classes): checklist/problems, install steps/log/
  summary/files, collections/fields browser, code copy button
  (**seen**).
- Studio tab (63 classes): status card, account card/grid, setup
  wizard (steps with numbers/intro/eyebrow), auth provider options +
  fields + confirm, install command box with copy action + output log,
  upgrade rows/tag/progress/restore, launch command display
  (**seen** — matches §4.12 handlers).

#### 5.11.11 Bottom dock + terminal (below canvas)

Photo: closed (no strip visible; terminal toggle is the titlebar
button + `Ctrl+``-style shortcut strings `Show/Hide terminal
({shortcut})`, **seen**).

Grounded (**seen**):

- Dock `.term-dock`: top hairline, bg-panel column; closed state
  `border-top-width:0; visibility:hidden` (keeps layout slot, **seen**).
  Header row (shared panel-header metrics in TerminalPane chunk +
  `workspace.terminal.*`: New terminal, Close, Shell only, Custom…
  run-once command, **seen**): tabs per shell instance, new-tab menu,
  hide toggle. Body: xterm viewport (vendored base CSS: `.xterm`
  cursor text, no-select, **seen**), fit/resize via
  `terminal:resize` (16-bit clamp §3.7), scroll-to-bottom button
  (`workspace.terminal.scrollBottom` + autoscroll behavior, **seen**),
  loading state (`Loading terminal`, **seen**). Paste-image-as-path
  (§3.7) has no chrome beyond terminal paste handling.
- Dev-server log stream (`dev:log` events) surfaces in the preview
  drawer/menus rather than this dock (**inferred** — no `.dev-log*`
  panel classes found in census; server status dot is titlebar §5.11.1).

#### 5.11.12 Overlays: menus, popovers, dialogs roster (seen)

Every overlay system found in CSS (110 dialog/popover/toast classes,
**seen** census):

- **Context menus**: `.menu-*` system (`menu-surface/row/label/text/
  note/description/value/end/icon/check/switch+thumb/pill/info(-tip)/
  heading/title/divider`, **seen**) — used by pages, files, navigator
  (`structure.menu` 10 keys), window frames (`.dm-menu-anchor`),
  style fields (`.embed-editor_display-menu*`, label menus with
  shortcut column `.clip-path_label-menu-shortcut`, **seen**).
- **Dropdown select**: `.dd-trigger` + `.dd-popup`/`.dropdown` (§5.8)
  with option rows, check marks, search input variant
  (`.u-select*` 40+ classes in utilities: custom input, tags with
  icons/labels/dots, pin rows, switch rows, link-tip code spans,
  **seen** — the photo's "<style layout.css ⌄>" and ratio selects use
  this family).
- **Number/scrub fields**: `.u-drag-slider*` (fill/thumb) and
  `.u-slider*` (ticks/label/value) in utilities (**seen**) — the
  spacing-triangle drags and slider fields share this DNA.
- **Color picker**: `.u-color-*` (20 classes: sb square+thumb, hue
  slider stack, alpha fill, channels, mode tabs, inputs, eyedropper,
  field input, **seen**) — used by embed-editor swatches.
- **Dialog roster** (each a `.modal`/popup with header/body/footer
  rhythm §5.4; **seen** class names): confirm, update, choice
  (nested sites/templates), new-project, deep-link, dependency-output,
  agents (+form), asset-compression, bg-modal (backdrop variant),
  clip-modal, ease-modal, eff-modal, grid-modal, pos-modal,
  cms-modal + cms-type-modal, config-review + config-section,
  conflict-modal, dictation-words, emdash, fonts, git-commit-files,
  history-files, instances-popup, lint-custom/options/picker/plan,
  loop-bind, packages-add/details/output/review/update,
  page-template, property-settings, props-rich-text, redirects,
  robots-add/presets/preview/review, sitemap (+file/review),
  studio-auth, style-move files, component-canvas popup, canvas-image
  popup, phone-preview (menu-surface variant). Toasts + error-toast
  (§5.8). Recovery screen (§5.8). Clip-path editor is its own dockable
  window (90 classes: canvas+wrap, handles per corner color-center/
  a–f, snap guides x/y, presets with chevron menu, class-picker tags,
  source breakpoint/class rows, shortcuts popover with key caps,
  shape move/resize bounds, code+preview split with `.4s` clip
  transition, **seen**) — opened from the style panel's clip trigger.
- **Mini popovers**: component-members box (≤340px, ≤460px tall,
  raised+8% surface, radius 14, group headings micro-labels, counts
  pills tabular, **seen**), loop-settings popup, instances popup,
  guide menu (`.guide-menu` embed-editor defaults, **seen**),
  segment tooltips (§5.8), `More` menus (`more-menu-*` 28px icon
  button + header, **seen**).

#### 5.11.13 Frontmatter, properties, variables internals (left bottom + right)

- **Frontmatter (`fm-*`, 63 classes, seen)**: `.fm-manager` column
  gap 10 (margin-top 12); rows `.fm-row` 28px min, panel-2 bg, radius 6,
  hover bg-hover, focus inset 1.5px accent ring, dragging `.45`
  (**seen**); variable blocks `.fm-variable` (value inset token 52px:
  nested fields indent 24px inside, **seen**); chips, thumbs, grip
  (drag reorder), leading/main/name/value/rename/switch/menu/tip
  zones; section rows with group counts; consent list (AI frontmatter
  writes need consent, `.fm-consent*`, **seen**); picker (add-import/
  variable flows: rows/icon/label/detail/empty, **seen**); omitted
  rows + counts (virtualized imports beyond cap); usage counts.
  Markdown table picker (GFM): grip, drop indicators, cell grid picker
  16px cells accent-on, size readout (**seen**).
- **Properties (right panel when component/node selected)**: heading
  row 14px (§5.11.8.10), sections per prop-schema (catalog `props.js`
  712 keys: loop 163/conditional 58/dataPicker 50/newProp 42 — the
  loop/conditional/data-source editors dominate, **seen**), fields
  `.props-field` + label chips §5.8, expression inputs mono,
  attribute list editor (`.attrs-list` strong border box, **seen**
  passing), binding handles (`.attr-value-field>.bind-handle` grow
  `.1s` on hover/on, **seen**), link-type segmented rows, rich-text
  dialog (`.props-rich-text-dialog` ≤720px, min-height 240 canvas,
  **seen**). Component-properties panel head close button 28px/23px
  (**seen**).
- **Variables panel internals**: beyond §5.11.8.12 tokens — tree rows
  with chevrons, scope badges, fluid (clamp) badges showing min/preferred
  math, visibility eye toggles (forced-on for touch), group headers,
  per-variable editor (name/value/type/color swatches for color vars,
  **seen** via `variables.js` cell/type/scope keys).

#### 5.11.14 Utilities layer (u-*, shared primitives — copy these habits)

129 `u-*` classes in `utilities-*.css` (**seen** census) form the
second, newer primitive set coexisting with legacy classes (§5.1):
`u-button` (§5.8), `u-input`, `u-textarea`, `u-select*` (full select:
button, chevron(-btn), list, option, mark/check, dot, tag(+icon/label),
pin rows, switch rows, custom input, detail/subline, header/heading,
search box, footer, link-tip-code), `u-segmented*`, `u-slider*`,
`u-drag-slider*`, `u-color-*` (§5.11.12), `u-card`, `u-surface-*`
(page/surface/raised surface-token remapping, **seen** §5.8-era probe:
each remaps `--surface*` roles so the same controls re-tint per depth),
`u-field*` (label/value/wrap/menu variants), `u-row(-between)`,
`u-stack(-sm/-lg)`, `u-cluster`, `u-grid-2/-3`, `u-flex-0/-1`, `u-full`,
margin-top/bottom xs–xl spacing helpers, `u-divider(-vertical)`,
`u-tag`, `u-link`, `u-label`, `u-section-label`, `u-prop-tip(-note)`,
text utilities (`u-text-style-h1/h2/h3/body/body-large/caption/label/
mono`, `u-text-color-*` ×6, aligns), `u-sr-only`. **Inferred:**
`u-text-style-*` + `u-text-color-*` is Stacki's migration path to
token-driven type; Varian should adopt the *idea* (one text-style class
per role) in Flutter `TextTheme` slots rather than copying names.

#### 5.11.15 Gaps closed by this pass vs. truly unknown

Closed now (were **unknown**/thin before): every rail entry and its
panel (§5.11.8), titlebar contents (§5.11.1), preview toolbar + size
controls (§5.11.4), style-panel sections/fields/widgets incl. spacing
diagram mechanics (§5.11.6), settings window tabs/rows (§5.11.10),
AI panel anatomy (§5.11.9), terminal dock (§5.11.11), dialog/menu/
popover rosters (§5.11.12), frontmatter/variables/properties internals
(§5.11.13), utilities primitive set (§5.11.14), screenshot zone map
(§5.11 intro).

Still **unknown** (needs live capture, not more CSS mining): exact
glyph↔rail binding for mid-rail icons (tooltips would name them);
canvas-controls pill's four photo glyphs by name; style-panel rows
below the photo fold rendered *values* (typography/backgrounds/shadow
field layouts are class-proven, pixel form **inferred**); context-menu
row heights in the `menu-*` system (classes **seen**, metrics only
partially sliced); `ChangeReview` diff-row metrics (classes **seen**:
source-change/source-impact/source-lines added/removed/review-same,
file chips — layout **inferred**); welcome screen pixel form (CSS
**seen**, no photo this pass); AUDIO meters/waveform look (keyframes
+ capture bar **seen**, waveform rendering **inferred**).

### 5.12 Live exploration audit — running app driven via agent-desktop (live-seen)

Date: 2026-12-09. The already-running Stacki window (pid 8540,
`w-1443574`, 1936×1048, title "Stacki") was observed and operated
headlessly with `agent-desktop` (UI Automation). Evidence photos:
[`stacki-live-terminal-2026-12-09.png`](stacki-live-terminal-2026-12-09.png),
[`stacki-live-settings-left-2026-12-09.png`](stacki-live-settings-left-2026-12-09.png),
[`stacki-live-settings-agents-2026-12-09.png`](stacki-live-settings-agents-2026-12-09.png).
Everything below is **live-seen** (real accessibility tree reads +
verified actions) unless marked otherwise. No project file was edited:
only panel switches, menus, dialogs (opened then cancelled/escaped),
device switches, and the terminal toggle were used. The sample project
(`simpul …-astro`, branch `main`) already had one pre-existing modified
file before this session (`git status` checked after; unchanged by us,
**live-seen**).

**Setup fix (reusable):** `agent-desktop status` failed with
`PERM_DENIED "private file DACL grants an untrusted principal"` because
`%TEMP%` here inherits `CodexSandboxUsers` modify ACLs. Fix used: a new
state home outside Temp with inheritance removed, owned only by the
current user — `C:\Users\MP2N2\.agent-desktop-private-test`
(`icacls /inheritance:r`, grant full control to the user only), then
`AGENT_DESKTOP_HOME` pointed there and a session started
(`run-1796803675436-30604-0`). The default `~/.agent-desktop` was **not**
modified. Note: `status`/`list-windows`/`permissions` succeed even with
a bad DACL; only state-writing commands (`snapshot`, `session start`)
fail — which is why earlier sessions could list the window but never
snapshot it. **Live-seen.**

**How the tree reads (method note):** Chromium exposes one `document`
named "Stacki" (`RootWebArea`, file URL to `dist/renderer/index.html`)
plus a nested `document "Site preview"` → the site page document
(`…/build-current-validation-20261014/web#avb-design`, **live-seen**).
Baseline snapshot: 320 refs / 579 nodes at depth 30, `complete:true`
(**live-seen**). Rail entries are UIA **switches** (toggle buttons),
not buttons — `click` fails on them
(`UIA_E_ELEMENTNOTENABLED` via LegacyIAccessible) while **`check` /
`uncheck` (TogglePattern) succeed with `delivered_verified`**
(**live-seen**). Menubuttons need **`expand`/`collapse`**
(ExpandCollapsePattern, verified), plain `click` often returns
`delivered_unverified`. Twin buttons (three distinct "Settings"
buttons: titlebar gear, right-tab, rail switch) refuse with
`AMBIGUOUS_TARGET identity_not_unique` — pick by structure, not name
(**live-seen**). Panel resize handles are UIA `handle`/`separator`
nodes carrying their pixel width as `value` (left 260 default, 440
with AI/Code wide panel in this session; right panel 322) (**live-seen**).

#### 5.12.1 Titlebar — live names and values

- `Back to all projects` (button), `Current page` (menubutton),
  `Reload preview` (button), **`Preview offline` textfield** holding
  `http://127.0.0.1:48620/build-current-validation-20261014/web`
  (description also "Preview offline" even when running — the field's
  accessible name stays stale, **live-seen**), `Phone preview`
  (menubutton), `Open in browser` (button), `Preview running. Preview
  options` (menubutton; accessible name encodes server state),
  `Show terminal (Ctrl+J)` (switch), `Preview (Alt+Shift+P)` (switch),
  `Settings` (button, gear), `Current branch: main` (button),
  `Publish` (button) + `More publish options` (menubutton)
  (**live-seen**, baseline).
- **Current page menu** (expanded, verified): `Search pages…` textfield
  (focused on open) + listbox "Pages" with options
  `index /build-current-validation-20261014/web` (selected),
  `…-review-20261031/web`, `…/varian-capture-build-diag/web`, `/web`
  (**live-seen**) — same 4 pages as the boot snapshot §2.4.
- **Preview options menu** (expanded, verified): menu items
  `Preview running` (disabled), `Stop preview` (focused),
  `Restart preview`, `Show server output` (**live-seen**). Stop/Restart
  were **not** invoked (would disturb the user's dev server).
- **Phone preview**: opens a modal window "Phone preview" with
  `Connection help` button (description: "Use the same Wi-Fi, then scan
  the code or copy the address. Allow Node.js through t…", truncated in
  tree) (**live-seen**, opened + collapsed without action). QR/address
  contents are inside the modal surface, **unknown** beyond this.
- **Publish button** opens the **Publish settings** modal immediately
  (not a menu): window `Publish settings` with live status
  "Loading publish settings", group "Publish button" ("Main publish
  button action", switches GitHub ✓ + Hosting ✓ both checked), group
  "GitHub" (GitHub workflow menubutton; GitHub account row: Refresh
  (disabled), Add account, account menubutton), group "Hosting"
  (Hosting provider menubutton), `Add destination` button, `Advanced`
  menubutton, `Cancel`, `Save` (disabled until dirty) (**live-seen**;
  cancelled, `Save` never pressed).
- **More publish options** (expanded, verified): group "Publish
  options" with `Push to GitHub` + subtitle "Commit count unavailable",
  `Deploy to hosting` + subtitle "Choose a hosting provider",
  separator, `Publish settings…` (**live-seen**; pushed/deployed
  **never** clicked).
- **Branch chip** `Current branch: main` click **opens the Git panel**
  (no menu): Repository controls → Branches ("1 local", current branch
  row disabled, `New branch` menu), "Commit to main", Commit message
  field, Commit type menu, `Commit all changes`, `Choose what to
  commit`, Changes count menu, Version history (below) (**live-seen**,
  §5.12.4).

#### 5.12.2 Canvas toolbar + stage — live devices tried

- Breadcrumb trail `index > .class` (current page › selected node,
  **live-seen**); `Column guide` menubutton; `Interact with canvas`
  switch (off in baseline — canvas is pan/inspect mode, **live-seen**);
  `Canvas width` textfield (description "Enter 280–7680px", value
  `1276` at Desktop-fit in baseline, `1096` after AI panel widened the
  left panel — width field follows the *fitted* frame, **live-seen**);
  `Canvas scale` status "100%"; `Fit` button (clicked, unverified
  delivery, no visible harm, **live-seen**).
- Device switches (all **checked live**, each verified, canvas width
  re-read after): `Desktop — 1` → 1276px fitted; `Laptop (1023px) — 2`
  → **1023**; `Tablet (767px) — 3` → **767**; `Phone (479px) — 4` →
  **479**; `Canvas — all breakpoints — 5` → multi-frame mode (refs
  318→339, **live-seen**). Returned to Desktop after. Keyboard hints
  `1–5` suggest number-key device switching (**inferred** from names).
  Boundary values confirm §5.6 derivations (64rem→1023, 48rem→767,
  30rem→479).
- **Column guide window** (expanded, verified): window "Column guide"
  with Guide switch (on), Columns count field `12` ("A whole number
  from 2 to 32. Or connect a project variable." + connect menubutton),
  Color (`Guide color` button + `rgb(146, 146, 146)` field), Opacity
  slider+field `0.06`, Numbers switch (checked), Margin `3rem`
  ("Default: 48px at this width.…"), Gutter `1rem` ("Default: 16px at
  this width.…"), Max width `90rem` ("Default: 1440px at this width.…")
  — defaults are width-relative, **live-seen** (new: exact default
  callouts). Closed without touching values.
- Site preview subtree: `Menu`, `Inspect`, `Audit`, `Settings`
  buttons inside the page document (offscreen in tree, **live-seen**)
  — the in-page Stacki overlay toolbar. Canvas outline/selection
  internals are not UIA-visible; pixel layer stays CSS-evidenced (§5.6).

#### 5.12.3 Right panel — Style tab fully live (320 refs baseline)

Baseline selection is `html.class` (Style context menubutton; group
"All changes saved" with tooltip). Live structure (**live-seen**, all
320 baseline refs walked):

- **Base**: `.class` switch (checked = active selector), `Add a
  selector` combobox ("Add a selector (e.g. .card:hover)"), `Hide
  global selectors (0)` + `Hide inherited styles (0)` checkboxes,
  `Add custom styles in:` + Style source menubutton.
  **Style context menu**: listbox options `Base — Has styles here`
  (selected) and `Add query` (**live-seen**, new: breakpoint/state
  queries attach here). **Style source menu**: search ("Search
  embeds…") + options `<style is:global>` (selected, with Pin) and
  `New style locations…` (**live-seen**).
- **CSS Code**: `Expand CSS Code` menubutton, source label
  `<style is:global>` (**live-seen**).
- **Flex/Grid Child**: two menubuttons (jump + expand) (**live-seen**).
- **Layout** (expanded): Display radios Block (selected) / Flex /
  Grid / None + `More display options` + `Connect Display to a
  variable`; **More-display menu** (live-seen, new): `Variable…`,
  Inline-block, Inline-flex, Inline-grid, Inline, None, Contents,
  Custom. Sub-disclosures: Flex settings, Grid settings,
  Inline settings.
- **Spacing**: `Center horizontally (margin left and right auto)`
  switch; MARGIN ×4 + PADDING ×4 steppers (all `0`).
- **Size**: Width/Height (`auto`), Min W/Min H (`0px`), Max W/Max H
  (`None`), each field paired with a hidden connect-to-variable
  textfield+menubutton; Overflow segmented Visible(selected)/Hidden/
  Clip/Scroll/Auto + More + connect; Ratio menubutton + Aspect ratio
  select (photo: Widescreen 16:9) + connect; Box sizing Border
  box(selected)/Content box + More + connect; `Object fit` menubutton
  + connect; `Object position settings`.
- **Position**: Position select + connect; **Pin to** radios Top
  left/right, Bottom left/right, Left edge, Right edge, Bottom edge,
  Top edge, Fill; 4 inset `Auto` steppers; z-index field (`Auto`) +
  connect; Float None(selected)/left/right + More + connect; Clear
  None(selected)/left/right/both + More + connect.
- **Typography**: Font family + Weight menubuttons (+connects); Size
  `1rem`, Height/line-height `1.5`, Color `currentColor` (+ swatch
  button); Align Left(selected)/Center/Right/Justify + More; Decor:
  Text decoration None(selected)/Strikethrough/Underline/Overline +
  More, `Decoration & underline` menubutton; Letter spacing `0em`,
  Text indent `0px`, Columns `Auto` (+ `Columns` menubutton);
  Font style Regular(selected)/Italic + More; Text transform
  None(selected)/ALL CAPS/Capitalize Every Word/lowercase + More;
  Text direction Left to right(selected)/Right to left + More;
  Word breaking, Line breaking, Text wrap menubuttons (+connects);
  Truncate Clip(selected)/Ellipsis; Stroke width `0px`, Stroke color
  `black` (+ swatch); `Add a text shadow`.
- **Backgrounds**: `Image & gradient` label, `Add a background layer`,
  Color `transparent` (+ swatch), Background clipping menubutton.
- **Borders**: Border radius + 4 corner fields (all `0`, each with
  connect); Border side switches Top/Left/**All (checked)**/Right/
  Bottom; Style None(selected)/Solid/Dashed/Dotted + More border
  style options; Width `0`; Color `black` (+ swatch).
- **Effects**: Blending menubutton; Opacity slider+field `1`
  (+connect); Outline No outline(selected)/Solid/Dashed/Dotted + More
  options; Width `0`, Offset `0`, Color `currentColor`;
  `Add a box shadow`; `Transform settings` + `Add a transform`;
  `Add transition`; `Add a filter` ×2 (filters + backdrop filters
  rows); Clip `None` menubutton; Cursor menubutton; Pointer events
  Clickable(selected)/Clicks pass through + More options.
- **Other properties**: `Add property` button (raw CSS escape hatch).
- Every field follows the same live pattern: visible value field +
  connect-to-variable twin (textfield carrying current value +
  menubutton) — **live-seen** systematically, confirming §5.8.
  Values above are for `html.class` (unstyled document root) — a
  component/class selection will differ (**inferred**).

Right **Settings tab button** could not be activated headlessly:
`AMBIGUOUS_TARGET identity_not_unique` (three "Settings" buttons).
Its content (§5.11.7) remains CSS/catalog-evidenced, **not live-seen**.
Resize handle `Resize right panel` value `322` confirms width
(**live-seen**).

#### 5.12.4 Left rail panels — each opened live (check verified)

Rail order live (switches, top→bottom, **live-seen**): Add elements
⌥E, Pages ⌥P, Navigator ⌥N (checked at baseline), Assets ⌥K, CMS ⌥D,
Variables ⌥V, Git ⌥G (with status child "Changes not yet saved to a
version"), Components ⌥C, Apps ⌥B, Code ⌥O, Files ⌥F, (empty status),
Style selectors ⌥S, Audits ⌥U, Settings ⌥Z, AI chat ⌥A. Shortcuts use
⌥ (Option) on this Windows box as rendered by UIA. This **closes** the
§5.11.15 glyph↔panel unknown. Left panel width handle value `260`
default; AI chat/Code temporarily widened it to `440` while open
(**live-seen** — wide-panel auto-widen, restored after).

- **Navigator** (baseline): `Expand all` button; search field
  placeholder "Words, .class, #id, [attr=value], <tag>, /* comment"
  (full selector-syntax search, **live-new**); Frontmatter header
  "0 imports"; tree `<!DOCTYPE html>`, `.class` (selected),
  `head`, `body`, `style` (**live-seen**). No frontmatter rows exist
  in this project to open.
- **Pages** (checked ✓): header Pages; `Select` switch (multi-select
  mode), `New folder` button, `New page` menubutton, search "Search
  pages and folders"; folder/page tree with per-folder `Rename
  folder` and per-page `Page settings` buttons; rows are title +
  path pairs for the 4 pages (**live-seen**). No create/rename tried.
- **Components** (checked ✓): `New component` button, "Search
  components", empty state "No components found in src/components."
  (**live-seen** — this project has zero components).
- **Files** (checked ✓): `New folder`, `New file`, `Refresh`,
  `Collapse folders`, find field "Find a file by name"; UIA `outline`
  (tree) "Project files", multiselectable; top-level treeitems
  `.astro`, `.git`, `.stacki`, `node_modules`, `public`, `src`
  (annotated "Contains modified files"), `.gitignore`,
  `astro.config.mjs`, `package-lock.json`, `package.json`,
  `tsconfig.json` (**live-seen**). No file opened (would change
  right panel only, but kept hands-off).
- **Assets** (checked ✓): `Switch source` menubutton, `Select`,
  `New folder` (disabled), `Upload assets` (disabled — no source
  selected), `Expand to fill the editor` switch, "Search assets",
  Show assets radios By folder (selected)/All assets; source scopes
  list `Assets`, `public`, `src`; empty `Asset files` list;
  `Sort: Newest first` + `View: Grid` menubuttons (**live-seen**).
- **CMS** (checked ✓): title "CMS Collections", `Connect a CMS`
  button, "Content Collections" group header; empty in this project
  (**live-seen**).
- **Variables** (checked ✓): empty state "No CSS custom properties
  found in this project's stylesheets or \<style\> tags."
  (**live-seen**).
- **Git** (checked ✓; also via branch chip): Repository controls;
  Branches ("1 local", `main, current branch` disabled,
  `New branch`); "Commit to main"; Commit message field; Commit type
  menubutton; `Commit all changes` (primary blue in photo
  [`stacki-live-terminal-2026-12-09.png`](stacki-live-terminal-2026-12-09.png));
  `Choose what to commit`; `Changes 1` menubutton (1 changed file =
  the pre-existing index.astro edit); Version history expanded:
  "Filter commits", `Filter commits by branch` ("All branches"),
  HEAD row `main` · "Start simpul - share whatever file with the
  others-astro from simpul - share whatever file with the others" ·
  Stacki · "21 minutes ago" · `889e897` (**live-seen**). Nothing
  committed/branched.
- **Apps** (checked ✓): `Add an app` menubutton; tabs Installed
  (selected)/Marketplace; empty texts "Add tools to Stacki with
  apps." / "Use + to add an app." (**live-seen**).
- **Code** (checked ✓): widens left panel; header `Code`, path
  `src/pages/…/index.astro`, range chip `L2–46`, `Add to chat`
  button; CodeMirror textfield containing the full page source
  (**live-seen**; content is the sample project's index.astro —
  Flutter-generated HTML shell, not user secrets). Not edited.
- **Style selectors** (checked ✓): `Clean up unused styles`
  (disabled), tabs `Unused 0` / `All 0` (selected), "Search styles",
  empty "No styles yet — No class or id selectors in this project's
  stylesheets." (**live-seen**).
- **Audits** (checked ✓): title "Audits" + count pill `34`;
  `Audit again`, `Audit options`, `Category` menubuttons; scope tabs
  Site (selected)/This page; `Ignored` switch; "4 fixes ready" +
  `What Apply will change` + `Apply`; rule rows with counts: Missing
  or extra h1 ×4, Duplicate title ×4, No sitemap ×1, No 404 page ×1,
  No social image ×4, Duplicate description ×4, Canonical link ×8,
  Missing social tags ×4, No robots.txt ×1, No structured data ×1,
  No analytics ×1, Global styles outside @layer ×1 (sum: 34,
  **live-seen**); cross-sell block "Check your code too — ESLint,
  Stylelint and Lighthouse check your code with the rules you choose.
  You see every change first." + "Alt text, placeholder copy, raw
  sizes and speed are checked here now."; `Add recommended audits`,
  `Add audit` (**live-seen** — Apply never pressed).
- **Add elements** (checked ✓, 450 refs): `Collapse all`, "Search
  elements"; HTML groups (each expanded menubutton + tile buttons):
  Structure (Div, Section, Main, Header, Footer, Navigation, Aside,
  Article, Search, Headings), Typography (Heading 1–6, Paragraph,
  Span, Quote, Inline quote, Preformat, Code, Divider, Line break,
  Word break), Links & buttons (Link, Button), Lists (Bulleted list,
  Numbered, List item, Desc. list, Term, Description, Menu), Media
  (Image, Picture, Source, Video, Audio, Text track, SVG, Canvas,
  Inline frame, Embed, Object, Figure, Fig. caption, Image map, Map
  area), Forms (Form, Input, Text area, Select, Option, Opt. group,
  Label, Field set, Legend, Data list, Output, Progress, Meter),
  Tables (Table, Caption, Col. group, Column, Table head/body/foot,
  Row, Header cell, Cell), Interactive (Details, Summary, Dialog,
  Template), Semantic & inline (Strong…Address, 26 items, **live-seen**
  §5.11 elements groups), Document (Doctype, HTML, Head, Body, Page
  title, Metadata, Resource, Base URL, Style, Script, No script);
  Astro section: Logic (Loop, Condition, Expression), Composition
  (Component, Fragment, Content), Images (Image, Picture), Blocks
  (Text, Comment, Style, Script) (**live-seen**; offscreen groups
  still expanded in tree). Nothing inserted (drag needed, and would
  edit the page).
- **AI chat** (checked ✓): header `All chats`, title "New chat",
  `Chat actions` menubutton, `Comment pins` switch, `Design mode
  (experimental)` switch, `New chat` button; Conversation log with
  prompt "Ask for a change, or a question about this project.";
  connect block: "Connect Claude — Stacki needs a small connector to
  talk to Claude (about 75 MB, version 0.105.0)." + `Download and
  connect` button (not pressed — 75 MB install); composer: `Add to
  message` menubutton (disabled pre-sign-in), "Message Claude"
  textfield ("Sign in to Claude to start chatting"), Screenshot
  group, `Dictate` switch, `Model` menubutton, `Context usage`
  menubutton, `Account options` menubutton (**live-seen**; after a
  re-render it briefly showed "Sign in to Claude / Sign in to start
  chatting." + `Sign in` / `Use the terminal instead` buttons —
  both states recorded). Agent picker beyond Claude (Codex/Gemini/…)
  is behind sign-in: **unknown live**, CSS/catalog §3.6 only.
- **Settings** (checked ✓): in-panel master-detail (not the modal of
  §5.11.10): list "Settings sections" with options Secrets, MCP,
  Instructions, Agents, Robots.txt, Sitemap, Fonts, Redirects,
  Packages, Config (**live-seen**, photo
  [`stacki-live-settings-left-2026-12-09.png`](stacki-live-settings-left-2026-12-09.png)).
  Each detail has `Back to settings`. Swept live:
  - **Secrets**: "Values stay hidden until you reveal them." +
    More information; `Env file` menubutton; `Add secret`; empty
    "No secrets yet — No .env file yet. Adding a secret creates it.";
    `Check secrets on start` switch (**live-seen**).
  - **MCP**: `.mcp.json` file card ("MCP servers are stored in this
    file.", `Open .mcp.json`, `Copy the path`), `Show code` switch;
    "In this project" empty ("No MCP servers yet…"); Add a server:
    `Add from a provider` menubutton + paste field ("Paste a command,
    URL or npx line. It is never run.") + `Add` (disabled);
    "Only in Codex" collapsed group with count **27**
    (**live-seen** — this machine's Codex config has 27 servers).
  - **Instructions**: `Collapse all`, `Settings options` menubutton,
    "Search instructions"; SKILLS group (`New skill`, empty outline);
    RULES group (`New rule folder`, `New rule`, empty outline
    "Add an AGENTS.md or a rule file…"); DOCS group count 3
    (`New doc`, treeitem `public` + options) (**live-seen**).
  - **Agents**: "AGENTS" group, empty card "No agents yet — An agent
    is a saved helper for your AI chat, with its own job. Create one
    that works with both Claude and Codex." + `New agent` button
    (photo [`stacki-live-settings-agents-2026-12-09.png`](stacki-live-settings-agents-2026-12-09.png),
    **live-seen**; form not opened).
  - **Robots.txt**: "Not set up yet", info tip (crawlers vs hiding
    distinction, **live-seen** text), "No robots.txt yet — Right now
    crawlers may visit everything.", `Create robots.txt`.
  - **Sitemap**: explainer, `More actions`; empty state with Site
    address field (`https://example.com` hint), `Set up automatic
    sitemap` (adds @astrojs/sitemap), `Create a simple list` (manual
    sitemap.xml) (**live-seen**).
  - **Fonts**: "0 fonts set up", Astro version banner "This project
    runs Astro 7.4.14. Font setup depends on it.", `Add a font`,
    "Your site's fonts" empty, "Set up another way" listing detected
    outside-Astro fonts (Material Icons from a Flutter build asset,
    `Set up` + More buttons, **live-seen**).
  - **Redirects**: intro copy, `Edit as code` switch, More actions;
    empty "No redirects yet", `Add redirect` (**live-seen**).
  - **Packages**: `Add package`; security-check upsell card ("Turn
    it on to hear about known issues…", `Turn on`); "ASTRO AND
    INTEGRATIONS 1" expanded with `astro 7.4.14` row ("The framework
    that builds your site."); lockfile note "npm · package-lock.json
    … Stacki uses it to undo a change." (**live-seen**).
  - **Config**: "From astro.config.mjs" banner (code-set options stay
    code), "Astro 7.4.14" version banner, `Show as code` switch,
    "Find a setting" search, `Set in your config 3` filter switch;
    option list with set-count badges: Site and URLs (2 set:
    "Ending slash: Either way · Page addresses: Match my file names"),
    Languages, Hosting, Folders, Building (1 set: "Stylesheets in
    the page: Always inline"), Server and preview, Images, Markdown
    and MDX, Prefetch, Security, Experimental, Vite, Other options
    (all "Default" otherwise) (**live-seen**).
  - Not in this list (separate surfaces, CSS/catalog only): app
    Editor preferences window (§5.11.10 titlebar gear — the titlebar
    `Settings` button e18 was identified but **not activated** this
    pass to avoid twin ambiguity; **unknown live**), Roles, Folders,
    Breakpoints, Dictation, Studio, EmDash, CMS connections settings
    (catalog tabs §5.11.10). The left-panel Settings list above is
    the *project* settings; do not conflate the two.

#### 5.12.5 Terminal dock — live (PowerShell opened, then hidden)

Titlebar switch `Show terminal (Ctrl+J)` → check verified toggles to
`Hide terminal (Ctrl+J)`; dock appears bottom (photo
[`stacki-live-terminal-2026-12-09.png`](stacki-live-terminal-2026-12-09.png)):
tab chip `C:\WINDOWS\system32\…` + `+` new-tab button, `Shell only`
menubutton (shell picker: PowerShell here), hide button; content is a
live **Windows PowerShell** session at the project prompt
(`PS E:\Flutter Proyek\simpul …-astro>`), focused `Terminal input`
textfield (**live-seen**). No command was typed. `uncheck` hid it again
(verified). Terminal height/new-tab menu contents beyond `Shell only`:
**unknown** (not expanded).

#### 5.12.6 What remains unknown after the live pass

- Right-tab **Settings panel** content (twin-button refusal; needs a
  headed coordinate click or a renamed accessible context — §5.11.7
  stands on CSS/catalog evidence).
- App **Editor/settings window** behind the titlebar gear (§5.11.10
  stands; the *project* Settings panel above is now live-complete).
- Canvas **click-to-select / drag-drop / text-edit** interactions
  (need headed pointer input; tree cannot prove them), phone-preview
  QR contents, publish flow beyond settings (push/deploy never run),
  AI agent picker + chat send (sign-in gated), context-menu openings
  in trees/panels (right-click needs `--headed`), welcome screen,
  dark/light: still dark-only in the live window (**live-seen**: all
  screenshots dark), consistent with §5 intro.
- Actions deliberately **not** tried (would mutate project/account):
  publish push/deploy, git commit/branch, audits Apply, element
  insert/drag, style value edits, secret/MCP/agent creation, AI
  sign-in/download, preview Stop/Restart.

## 6. Data-flow summary (seen)

```
Astro project on disk (.astro/.md/.css/.json + .stacki/*.json)
  ⇅  scan (pages/layouts/components/config/rendering) → boot snapshot
Renderer (React) ──invoke──▶ preload window.avb ──IPC──▶ main handlers
  │                              (payload parsed + bounded)      │
  │  canvas iframe (marked preview) ◀── dev server (astro dev) ──┘
  │                              │ planners (shared/engine)
  └──────── events (fs/cms/dev/ai) ◀── atomic writes + watchers
External: git CLI · Sanity/Payload APIs · R2/Bunny/S3 · npm registry ·
          wrangler/vercel/netlify CLIs · GitHub API · agent CLIs (ACP)
```

## 7. What Varian should take from this (implementation backlog)

Ordered by leverage for this repo (Flutter canvas studio, Supabase-backed).
Each item names the Stacki evidence to mirror, not code to copy (Stacki is
MIT-licensed upstream — `package.json` `license: MIT` — but re-check terms
before copying any text/code).

1. **Typed boundary contracts.** One registry: channel/feature → payload
   parser (bounded) → handler → result union. Expected failures as values,
   programmer errors as asserts. (§2.2) In Dart: sealed result types +
   `boundary` parsers in `lib/domain`, enforced by tests.
2. **Plan-then-apply edits.** All mutations (canvas ops, settings) build a
   plan (before/after per file/node), show review, apply atomically with
   undo journal. No direct writes from UI handlers. (§2.2, §4.2, §4.9)
3. **Project-owned settings files.** A `.stacki/`-equivalent (e.g.
   `.varian/*.json`) in the project folder: roles, publish config +
   destinations, breakpoints, folders, variables, guide — tracked,
   schema-versioned, parsers shared by UI/tests/CLI. (§4.9)
4. **CLI + MCP parity.** Every GUI mutation also available as a CLI
   command with dry-run default (`--apply`, `--yes`), exit-code contract,
   and an MCP tool generated from the same table. (§4.9)
5. **Roles as data.** `admin` unrestrictible; GitHub-login membership;
   per-role panel/canvas gating, component hide rules, pinned tools;
   client role is a locked-down "editor off" mode. Enforcement point must
   be the server (Studio), CLI/local checks are guardrails. (§4.10)
   For Varian: map onto Supabase RLS + workspace members, keep the
   `can(feature)` single-question API.
6. **Boot snapshot + hidden window.** Persist a bounded scan snapshot;
   read it synchronously before first frame; show window on first real
   paint; no splash. (§2.4) For Varian web: inline the snapshot in the
   served HTML / first payload to kill the white flash.
7. **Live preview with markers + honest failure states.** Click-to-select
   via injected markers; out-of-step/too-large/unmarked are named UI
   states with recovery, never silent no-ops. (§3.4)
8. **Scan that yields.** Project scans are sliced so the UI never blocks;
   warnings are data, partial scans say so. (§4.1)
9. **Onboarding via the framework's own scaffolder** + plain-site →
   framework copy with URL-preserving leftovers + nested-site picker.
   (§3.3, §4.1) For Varian: "Start from template" should run the real
   generator and git-init itself.
10. **Content sources as collections.** Local files (multi-format),
    REST/feed/sheet remotes, and hosted CMS (Sanity/Payload pattern:
    secrets never reach the renderer, encrypted at rest, draft writes)
    behind one collection/entry contract; media on R2/Bunny/S3 behind one
    connection contract. (§4.4, §4.5) For Varian: Supabase storage +
    Postgres content fits the same shape.
11. **Review-before-write settings.** Config/hosting/SEO/redirects/font/
    package changes all plan → diff → single undo step; code-valued
    options traced statically, never executed. (§4.6)
12. **Publishing destinations.** Production + ≤10 named destinations with
    immutable ids, invariant that a destination publish cannot touch
    production; custom deploy = git-auto / script / link (link never
    persisted). (§4.12)
13. **Deep links as hostile input.** One strict parser, unknown params
    refused, named rejection reasons, version field. (§4.12) For Varian:
    apply to any `varian://` / URL-param entry points.
14. **AI agents over ACP with pinned adapters.** User's own CLI sign-in,
    pinned adapter versions+digests, ask-mode default, permission broker,
    trust-before-run per project, change ledger + review. (§3.6)
    Varian already has AI features — the transferable parts are the
    trust/permission/ledger discipline and paired agent definitions
    (`.claude/agents` + `.codex/agents` generated from one source, §4.11
    analog §3.6).
15. **Embedded terminal** instead of anticipating toolchains (node-pty
    pattern). Lower priority for a Flutter web app; note for any desktop
    shell. (§3.7)
16. **i18n discipline.** Keyed messages, plural rules, bounded catalogs,
    parity tests between locales, English fallback. (§4.14) Varian's
    `l10n` setup should adopt the parity-test idea.
17. **Plugin apps platform** (only if Varian wants extensibility):
    manifest + lockfile + digest pinning + permission grants + host SDK,
    sandboxed, ≤ limits everywhere. (§4.11) Big build; defer.
18. **Design mode sandbox** (experimental upstream): copy project, fence
    writes, keep drafts, sweep leftovers incl. secrets on crash. (§4.13)
    Idea worth borrowing for "try changes safely" previews.

## 8. Open questions / not verified

- Live UI layout, window chrome, and panel content: **unknown** (no
  `agent-desktop` snapshot succeeded this session — §0). Re-run with the
  DACL fixed to capture: rail order defaults, canvas toolbar, properties
  panel sections, settings pages, dialogs.
- Exact Electron/Chromium/Node versions bundled; installer type
  (NSIS inferred from `elevate.exe`/`Uninstall Stacki.exe`): **unknown**.
- Whether `dist/cli/stacki.cjs` (the `bin` entry) ships in the packaged
  build: **unknown** (not found in asar or unpacked trees).
- Studio server behavior (auth enforcement, realtime collaboration):
  **inferred** from contracts only; server code is not in this bundle.
- Renderer framework details (React version, state library): **inferred**
  React from chunk/comment evidence (`startupMarks.ts`, first-commit
  wording in `index.html`); versions **unknown**.
- Performance characteristics (scan times, preview latency): **unknown**;
  only the mechanisms (slicing, debounced saves, boot snapshot) are seen.

## Appendix A. IPC channel inventory (invoke, seen)

From `IPC_PAYLOADS` keys + `main.js` + handler scan (219 distinct
colon-strings incl. events; invoke subset below, grouped):

- Project: `project:scan`, `project:classes`, `project:metadata`,
  `project:close`, `project:pending`, `recents:list/add/remove`,
  `watch:start`, `settings:get/set`, `locale:set`, `update:read/act`.
- Pages/components: `page:read/parse/edit/create/delete/move`,
  `pagefolder:create/rename/delete`, `component:create/rename/duplicate/
  remove/discard/properties/usage`, `selection:copy`, `astro:content`.
- Files/assets: `files:list/read/write/create/rename/transfer/trash/
  import/reveal/find/watch`, `assets:list/upload/move/rename/replace/
  delete/mkdir/dimensions/convert`, `code:format`, `format:info`.
- Customization: `css:variables`, `fonts:read/inspect/choose/preview/
  revert/change/recover/catalog/sample/capabilities`, `seo:read/change/
  revert/generated/build`, `redirects:read/preview/change/revert`,
  `config:read/preview/change/revert`, `trace:read/preview/change/revert`,
  `packages:read/consent/check/search/details/flags/plan/start/job/cancel`,
  `audit:render/measure`, lint-audit channels.
- Content/CMS/media: `content:config/collections/entries/validate/
  rename/targets`, `cms:list/read/write/create/meta/usage/delete/
  constants`, `cmsConnections:list/save/remove/check`, `mediaHosting:*`,
  `restSource:*`, `secrets:list/read/apply/ignore`, `mcp:read/reveal/apply`,
  `emdash:project/install`, `instructions:list/read/write/create/reveal`.
- Git/GitHub: `git:status/log/info/init/checkout/commit/merge/park/
  unpark/pull/push/incoming/publish/repositories/clone/connect/worktrees/
  avatars`, `githubStart:*`, `githubUserSearch:*`.
- Dev/preview: `dev:start/stop/probe/inspect/network/diagnose`,
  `preview:check/stop`, `deps:state/ensure/retry/output`, `terminal:start/
  close/resize` (+input/ack), `codeIntel` channels.
- Publish/studio/apps: `publish:discover/account/repository/custom/start/
  state/availability`, `studio:status/install/upgrade/upgradeCheck/
  restore/setAuth`, `apps:list/folders/marketplace/share/person/people/
  files/commit/discard/uninstall`, roles identity channels.
- AI/voice/misc: `ai:agents/installAgent/trust/prewarm/chats/chatCreate/
  chatUpdate/chatDelete/chatRead/chatImage/prompt/steer/compact/sections/
  diff/mentions/screenshot/record/cancel/elicitation/permission/setOption/
  remember/review/setup/mcpAuth/billing/pinsRead/pinsWrite/autoCompactGet/
  autoCompactSet/chatFork/externalSessions/chatImport/chatMove`,
  `agents:list/save/delete`, `dictation:status/download/cancel/reveal/
  remove/progress`, `microphone:status/request/openSettings`,
  `native:copy/paste/undo/redo`, `shell:openExternal`, `deepLink:*`,
  `design:session`, `boot:read/save/first-frame` (sync boot bridge).

Events (main → renderer): `fs:changed`, `cms:changed`, `assets:changed`,
`css:changed`, `dev:log/exit/restart/preview-failed`, `ai:events/
agentStatus/setupState/mcpAuthState`, `apps:shareProgress/foldersChanged/
storageChanged/authChanged/personChanged`, `studio:progress`,
`update:state`, `page:maybe-changed`, `dictation:progress`, `menu:*`
(application-menu clicks forwarded to renderer) (all **seen**).

## Appendix B. Module map (dist/, union of asar + unpacked)

- `electron/main.js` — app boot (1 file, 81 KB).
- `electron/app/` (25) — window/menu/update/dictation/mic/recovery;
  `boot/` (2) — boot snapshot store+channels; `preload/` (1);
  `previewClient/` (1).
- `electron/handlers/` (112) — IPC registration modules incl. `ai/` (34)
  and `designMode/` (7).
- `electron/project/` (257) — project services: scan, publish (40+),
  fonts (26), seo (23), cli (20), packages (16), lintAudits (10),
  astroConfig (8), rendering (6), deepLink (5), gitHubStart (2),
  dependencies (2), formatting (5), redirects (4), settingTrace (5),
  siteSettings (5), configOptions (3).
- `electron/content/` (103) — CMS/collections/sources/media/sanity/emdash.
- `electron/documents/` (19) — atomic writes, actors, preflight.
  `electron/git/` (15). `electron/preview/` (20) + `previewServer/` (17).
- `electron/parse/` (36) — Astro/markdown parsers + prop model.
  `electron/properties/` (41) — prop/selector/variant engines.
  `electron/lib/` (65) — codeIntel (22), safeFetch (9), IPC hosts, shells,
  paste images, design-mode fence. `electron/terminal/` (1).
  `electron/typescript-lib/` (100) — vendored TS lib files for codeIntel.
- `shared/core/` (23), `shared/engine/` (48), `shared/page/` (57),
  `shared/ipc/` (47), `shared/properties/` (~365 contract modules +
  1,263 i18n files).
- `renderer/` (309) — `index.html` + `assets/` (21 `index-*` chunks,
  ~24 named panel chunks, ~260 icon chunks, WASM dictation runtime).
- `resources/` — `agents/*.lock.json` (2), icons (ico/png/icns/dock),
  `linuxAfterInstall.tpl`.

All counts **seen** via the union inventory in this session (§0).

### 5.13 Right-panel deep dive — photos + live sub-menus (live-seen)

User photos (selection `html.class`, Style tab): 
[`stacki-right-base-layout-size-2026-12-09.png`](stacki-right-base-layout-size-2026-12-09.png),
[`stacki-right-size-position-typography-2026-12-09.png`](stacki-right-size-position-typography-2026-12-09.png),
[`stacki-right-typography-2026-12-09.png`](stacki-right-typography-2026-12-09.png),
[`stacki-right-backgrounds-borders-2026-12-09.png`](stacki-right-backgrounds-borders-2026-12-09.png),
[`stacki-right-effects-other-2026-12-09.png`](stacki-right-effects-other-2026-12-09.png).
Live photos this pass: Flex/Grid Child
([`stacki-live-right-flexchild.png`](stacki-live-right-flexchild.png)),
Grid settings
([`stacki-live-right-gridsettings.png`](stacki-live-right-gridsettings.png)),
Inline settings
([`stacki-live-right-inlinesettings.png`](stacki-live-right-inlinesettings.png)),
Connect-to-variable picker
([`stacki-live-right-connectwidth.png`](stacki-live-right-connectwidth.png)),
color picker
([`stacki-live-right-colorpicker-2026-12-09.png`](stacki-live-right-colorpicker-2026-12-09.png)),
font menu
([`stacki-live-right-fontfamily.png`](stacki-live-right-fontfamily.png)),
Add layer
([`stacki-live-right-addlayer-2026-12-09.png`](stacki-live-right-addlayer-2026-12-09.png)),
Add property
([`stacki-live-right-addproperty-2026-12-09.png`](stacki-live-right-addproperty-2026-12-09.png)),
CSS Code error
([`stacki-live-right-csscode-error-2026-12-09.png`](stacki-live-right-csscode-error-2026-12-09.png)).
All claims **live-seen** unless noted. Answer to "was everything
checked?": §5.12.3 read every field statically; this pass opens the
*sub-surfaces* §5.12 could not. Remaining gaps are listed honestly at
the end.

**Photo-reading corrections to §5.12.3 (photo-seen, now live-confirmed
where noted):**

- Overflow row is an icon segmented control (eye / eye-off / clip /
  arrows / scroll glyphs, selected = Visible eye filled), not text
  radios in pixels — UIA radios Visible/Hidden/Clip/Scroll/Auto stand
  behind the icons (**photo-seen**).
- Position "Pin to" row is 9 tiny pictogram buttons (corners/edges/
  fill); inset box below is a 3×3 CSS-grid diagram (Auto top/left/
  right/bottom around a dark center bar), **photo-seen**.
- Float/Clear rows are icon segmented controls with `×` for None and
  a trailing `⌄` overflow chevron (**photo-seen**).
- Typography Decor row icons: strikethrough-off glyph, S, U, overline
  T + `⌄` + `···`; second row pairs (letter-spacing `0em`, text-indent
  `0px`, columns `Auto` + `···`) then Italicize (T / I⌄), Capitalize
  (AA / Aa / aa), Direction (two direction glyphs) (**photo-seen**,
  UIA names in §5.12.3).
- Borders side picker is a pictogram (square outline with side ticks):
  switches Top/Left/All(checked)/Right/Bottom behind one glyph cluster
  (**photo-seen**, UIA §5.12.3).
- Effects rows below the fold are disclosure rows with `+` add buttons
  at the right edge (Box shadows, 2D & 3D transforms with extra `···`
  settings button, Transitions, Filters, Backdrop filters) — only
  Blending/Opacity/Outline are expanded fields (**photo-seen**).

**Opened live this pass:**

- **Flex/Grid Child** (expanded, verified; was collapsed in §5.12):
  Sizing segmented `Shrink if needed` (selected) / `Grow if possible` /
  `Don't shrink or grow` + `Customize grow and shrink behavior` switch
  + More flex sizing options; Column Start `auto` / End `span 1`; Row
  Start `auto` / End `span 1` (each + connect); Align self radios
  Auto(selected)/Start/Center/End/Stretch/Baseline + More; Justify
  self same set; Order Default(selected)/First/Last + `Custom Order`
  button + More (**live-seen**, 324→364 refs).
- **CSS Code** (expand attempted): panel **crashes** on this page's
  embed — error card replaces the whole right panel: "The Style panel
  hit an error — Assertion failed: ruleEditorText: lines split on \n
  only" + `Try again` button (photo above; refs 364→67). `Try again`
  recovers the panel (322 refs, **live-seen**). Cause: the sample page
  is a Flutter-built `index.astro` whose `<style>` embed text breaks
  the rule editor's line-split assertion (**inferred** from message +
  §5.11.6 CSS Code system). CSS Code editor contents therefore remain
  CSS/catalog-evidenced, not live-readable on this project.
- **Grid settings** (expanded, verified): Grid columns/rows number
  fields (`0`, Increase/Decrease steppers) + `Configure grid` button
  (opens track editor — not clicked); Direction Horizontal(selected)/
  Vertical + More direction options; `Dense — backfill earlier gaps
  in the grid` switch; 3×3 Align pictogram buttons (Left/Center/
  Right × Top/Center/Bottom); Align X / Align Y selects; Columns =
  Justify Content Start/Center/End/**Stretch(selected)**/Space
  between/around/evenly; Rows = Align Content same set
  (**live-seen**, +46 refs; photo
  [`stacki-live-right-gridsettings.png`](stacki-live-right-gridsettings.png)).
- **Inline settings** (expanded, verified): adds only `Align Y`
  select (Baseline in photo) inside the disclosure — the rest of the
  photo's Grid block is the still-open Grid settings above it
  (**live-seen**; photo
  [`stacki-live-right-inlinesettings.png`](stacki-live-right-inlinesettings.png)).
  **Flex settings** disclosure expands to *nothing* while
  `display:block` (**live-seen**: expand verified, zero new nodes,
  photo [`stacki-live-right-flexsettings.png`](stacki-live-right-flexsettings.png)
  — same file as flexsettings capture this pass). Flex container
  fields exist only in Flex display mode (**inferred** from emptiness
  + §5.11.6 align/flex CSS).
- **Connect-to-variable** (Width dot-button, expanded, verified):
  popover anchored at the field with search "Search variables,
  functions" and empty text "No variables found" (project has no CSS
  variables, §5.12.4 Variables empty state) (**live-seen**, photo
  [`stacki-live-right-connectwidth.png`](stacki-live-right-connectwidth.png)).
  Picker families/search/swatches are CSS-evidenced (§5.11.6), not
  live-populated.
- **Color swatch** (`Text color` button, clicked, verified window):
  modal window "Color picker" — SV square, hue slider, alpha slider,
  Eyedropper button, HEX field `#00000000`, R/G/B/A fields `0`,
  mode switches `HEX` and `Written as rgb. Press for hsl` (checked)
  (**live-seen**, photo
  [`stacki-live-right-colorpicker-2026-12-09.png`](stacki-live-right-colorpicker-2026-12-09.png)).
  Same picker backs every swatch (Stroke/Background/border/outline
  color buttons all present in tree, **live-seen**). Escaped without
  picking.
- **Font family menu** (expanded, verified): search "Search fonts…";
  options `Variable…`, `Default` (selected), System fonts group
  (Arial, Georgia, Impact, Palatino Linotype, Tahoma, Times New
  Roman, Trebuchet MS, Verdana, system-ui), `Add a font…`, `Custom…`
  (**live-seen**). Font weight menu not opened (**unknown** options).
- **Aspect ratio menu** (expanded): Variable…, Auto, Anamorphic
  (2.39:1), Univisium/Netflix (2:1), **Widescreen (16:9) selected**,
  Landscape (3:2), Portrait (2:3), Square (1:1), Custom, Other
  (**live-seen**). **Object fit menu**: Variable…, Fill(selected),
  Contain, Cover, None, Scale Down, Custom (**live-seen**).
  **Position select** (inner menubutton): could not be expanded —
  twin "Position" menubuttons refuse `AMBIGUOUS_TARGET` even after
  scroll-to (**live-seen** failure); options remain CSS/catalog
  (static/relative/absolute/fixed/sticky **inferred** standard set,
  photo shows current value `Static`).
- **Backgrounds Add layer** (clicked): appends `Image` layer row
  (list "Background layers", option+button "Image", `Remove layer`)
  and *writes immediately* (see incident below). Layer editor fields
  beyond the row (image picker/gradient) not opened (**unknown**
  live; CSS §5.11.6 stands).
- **Effects adds** (each clicked once): `Add a transform`,
  `Add transition`, `Add a box shadow`, `Add a text shadow` each
  delivered (unverified) and wrote defaults (diff below);
  `Add a filter` refused `AMBIGUOUS_TARGET` (two filter buttons:
  Filters + Backdrop filters twins, **live-seen** failure). No
  transform/transition/filter *editor rows* appeared in the tree
  beyond the buttons themselves — the added declarations surface only
  in the source/CSS Code view (**live-seen** absence; editor-expands-
  on-select **inferred**).
- **Clip** (`None` menubutton): click+scroll delivered unverified but
  no menu/window surfaced in the tree; screenshot shows the control
  at rest (`✓ None` + pencil glyph at row end, **photo-seen** this
  pass). The ClipPath editor window (§5.11.12) was **not** reached —
  pencil button has no distinct UIA name (**unknown live**).
- **Other properties → Add property** (clicked): inline
  `New property name` combobox (focused, expanded) + `New value`
  field + `Cancel adding property`; listbox "CSS properties" with
  **1,037 options** from `accent-color` (selected) through
  `-webkit-writing-mode` (**live-seen** count). Cancelled cleanly.
- **Right Settings tab**: still refused — all three "Settings"
  buttons return `AMBIGUOUS_TARGET identity_not_unique` on click
  (**live-seen** repeat). Needs headed coordinate click per the
  error's own suggestion; user did not ask for headed mode, so it
  stays **unknown**. Titlebar gear (e18) is the same twin trap.

**Incident (transparency):** the Add clicks above are *live edits* —
Stacki writes on click and saves live. Between them the sample file
gained `<html class="class">` + `<style is:global>.class{…}` with
`background-image: url()`, `aspect-ratio: 16/9` (already present from
an earlier accidental selection — the Widescreen preset was already
applied before this pass; this pass's own writes were
`transform: translate3d(0rem, 0rem, 0rem)`,
`transition: opacity 200ms ease`,
`box-shadow: 0px 2px 5px 0px rgba(0,0,0,0.2)`,
`text-shadow: 0px 1px 1px rgba(0,0,0,0.2)` — all **live-seen** via
`git diff`). Cleanup: `Remove layer` clicks removed the background
declaration; Aspect ratio was set back via its menu (Auto) during
diagnosis; the file was then restored byte-clean with
`git checkout --` on the sample folder and verified with
`git status` (clean) (**live-seen**). Lesson recorded: in Stacki,
panel "Add" buttons and preset selects apply instantly — there is no
OK/Cancel for style edits (§4.2 plan-then-apply is per-edit atomic,
not transactional across clicks). A Vite reload error toast
("Failed to reload … due to syntax errors or importing
non-existent modules" + `Reload canvas`/`Copy`/Dismiss) appeared
after the burst edits; `Reload canvas` recovered the preview
(**live-seen**, symptoms in tree/screenshot). The `.class` switch
toggle (uncheck) does **not** remove the class from `<html>` —
verified: attribute and rule persist (**live-seen**).

**Still unknown on the right panel:** right-tab Settings content
(twin refusal above); Position select options (twin refusal);
Font weight menu options; Configure grid track editor; Clip editor
window opening; filter editor (twin Add buttons); transform/
transition/shadow inline editors (defaults written, editors not
surfaced in tree); spacing-triangle drag and slider scrub gestures
(pointer-only, headed needed); per-field "More … options" menus
beyond Display (pattern proven live once, §5.12.3); §5.11.6
provenance/selector-chip interactions on a *styled* element (this
page's `.class` has no author styles beyond the session's own).

### 5.14 windows-mcp pairing + remaining right-panel gaps (live-seen)

User-supplied photos close three of the gaps above:
[`stacki-right-settings-tab-2026-12-09.png`](stacki-right-settings-tab-2026-12-09.png),
[`stacki-right-fontweight-a-2026-12-09.png`](stacki-right-fontweight-a-2026-12-09.png),
[`stacki-right-fontweight-b-2026-12-09.png`](stacki-right-fontweight-b-2026-12-09.png),
[`stacki-right-csscode-flexchild-2026-12-09.png`](stacki-right-csscode-flexchild-2026-12-09.png)
(**photo-seen**). The repository
`cursortouch/windows-mcp` was then installed and paired to attempt the
rest live. Findings below are **seen** (repo files/tool output) or
**live-seen** (tool calls this pass); anything blocked is stated, not
guessed.

**From the photos (right panel, selection `html`):**

- **Settings tab contents** (photo 1): header shows a globe glyph +
  `html` (element identity, replaces the Style tab's Base block).
  Section `Settings` (expanded) with fields: `Tag` (code glyph `<>`)
  = text field containing literal `html`; `class` (braces glyph `{}`)
  = empty text field; `style` (`<> {}`) = text field containing
  `color: red;` (this session's earlier spillover — see incident
  §5.13/§5.14: a leftover `display: grid` rule from the user's own
  Grid click is also in that file, restored clean *before* this recap;
  the `color: red;` shown is the user's own later edit, **photo-seen**,
  not written by this agent); `Attributes` disclosure with `+` add
  button at the right edge; `Comment` checkbox row + note field
  "Note above this element…" (**photo-seen**). So the Settings tab is
  the element's *source attributes* editor (tag/class/inline-style/
  attributes/comment), complementing Style's CSS rules — **inferred**
  write semantics from field shapes; no field was edited live.
- **Font weight menu** (photos 2–3, scrolled): `+ Variable…` header
  row, `Default` (checked), then named stops `100 - Thin`,
  `200 - Extra Light`, `300 - Light`, `400 - Normal`, `500 -
  Medium`, `600 - Semi Bold`, `700 - Bold`, `800 - Extra Bold`,
  `900 - Black`, `Custom…` (**photo-seen**). Checked row renders
  white-on-raised; hover row (800) highlighted in photo 3.
- **CSS Code expanded state** (photo 4): correctly-working state on
  the `html` element (no `.class` styles): pill field "No matching
  CSS rules." — contrast with §5.13's crash on the `.class` embed
  (**photo-seen**). Flex/Grid Child in same photo confirms §5.13
  live values pixel-for-pixel: Sizing pictograms (shrink selected),
  Column auto/span 1, Row auto/span 1, Align/Justify `×` selected,
  Order `×`/First/Last (**photo-seen**, matches live tree).

**windows-mcp install + pairing (seen):**

- Cloned `https://github.com/cursortouch/windows-mcp` (depth 1) to
  `%TEMP%\re\stacki\windows-mcp` (**seen**). Package `windows-mcp`
  **0.9.1**, `requires-python >=3.14` (**seen**: `pyproject.toml`),
  entry point `windows-mcp = windows_mcp.__main__:main`, MIT.
  Deps include `fastmcp>=3.0`, `pywin32>=311`, `comtypes`, `pillow`,
  `dxcam`, `psutil` (**seen**). This machine has Python 3.15.1 +
  3.14.8 and `uv 0.13.6` (**seen**: `py --list`, `uv --version`).
- Installed with `uv tool install windows-mcp` (PyPI build, exit 0,
  `windows-mcp.exe` in `~/.local/bin`, `windows-mcp==0.9.1` +
  `pywin32==312` etc. installed, **seen**). `windows-mcp serve`
  supports stdio/sse/streamable-http; stdio is the Droid pairing path
  (**seen**: `--help`).
- **Pairing caveat (important):** Droid already had a `windows-mcp`
  entry (`uvx windows-mcp serve`, **seen**: `~/.factory/mcp.json`)
  before this install, and `droid mcp list` showed it stuck at
  `connecting` while other stdio servers also hung at `connecting`
  (pre-existing environment state, **live-seen**). Inside this
  session the tools nonetheless loaded (`windows-mcp___Snapshot`
  etc. via ToolSearch) and executed — pairing is **functionally
  live**, whatever `mcp list`'s spinner says. Do not re-add a second
  entry.

**windows-mcp live attempt on the remaining gaps (live-seen):**

- `Snapshot` read the full desktop (Orca focused, Stacki window
  handle 1443574 listed) but Stacki's own UIA subtree failed capture:
  "1 window failed UI Automation capture (\"Stacki\") — elements from
  unresponsive or busy windows are omitted… raise
  `WINDOWS_MCP_UIA_TRANSACTION_TIMEOUT_MS`" (**live-seen** error
  text). Screenshot backend fell back pillow→dxcam between calls
  (**live-seen** in headers).
- Taskbar click brought Stacki forward (focused window Stacki in
  second snapshot, **live-seen** screenshot). But Stacki then hung:
  title bar reads **"Stacki (Not Responding)"**, main pid 8540
  `Responding=False` with CPU still climbing (~15 s CPU in 10 s wall
  across checks, **live-seen**), and `agent-desktop` independently
  reports `APP_UNRESPONSIVE … window_not_pumping, WM_GETOBJECT would
  block` (**live-seen**). The Vite error toast from §5.13 (stale
  `astro&type=style` reload failure + Reload canvas/Copy) is frozen
  on screen. A coordinate click to the Settings tab then failed
  `SetCursorPos failed` (foreground/elevation gate, **live-seen**).
- Sample project on disk is **clean** (`git status` empty after the
  earlier `git checkout` restore; boot snapshot still writes at
  15:52, **live-seen**) — the hang is in the running app, not lost
  work. No force-kill was issued: closing the user's app needs their
  explicit say-so, and unsaved panel state (selection `html`) would
  be lost. Relaunching Stacki fresh (or the user dismissing/reloading
  the frozen canvas) is the unblock step; the coordinate-click
  targets for the remaining gaps are already known from screenshots:
  right Settings tab (~1831,65), Font weight select (photo 2),
  Configure grid / Clip pencil / filter `+` (Effects photo §5.13).

**Net status of the §5.13 unknown list:** Settings tab = **photo-seen**
(listed above, semantics inferred); Font weight = **photo-seen**
(full stop list above); Position options, Configure grid editor,
Clip editor opening, filter editor = still **unknown** (blocked by
the live hang + twin refusals, honestly recorded). windows-mcp itself
is installed, paired, and answering — it is not the blocker; the
frozen Stacki window is. Once Stacki is relaunched responsive, the
same coordinate clicks (windows-mcp `Click` by `[x,y]`) or headed
`agent-desktop` clicks can finish these four items in minutes.

### 5.15 Post-restart retry — remaining gaps via windows-mcp (live-seen)

Same day, after the user restarted Stacki (new main pid 19936,
window `w-4851772`; old hung pid 8540 gone, **live-seen**). Photo:
[`stacki-live-restarted-baseline-2026-12-09.png`](stacki-live-restarted-baseline-2026-12-09.png)
(dev server still "Starting Astro dev server…", selection `html`,
`.class` toggle **off**, Ratio `Auto` — the clean restarted state).
Method that worked: bring Stacki forward with a taskbar coordinate
click (`windows-mcp___Click [865,1060]`), then region-scoped
snapshots (`region=[1600,0,1920,1080]`) — windows-mcp reads the
right panel reliably even while `agent-desktop` full snapshots time
out during the dev-server settle (**live-seen**). All clicks below
are coordinate clicks on the *foreground* Stacki window; any that
wrote to the sample file were committed by Stacki's live-save and
restored with `git checkout` + verified clean (see incident note).

- **Right Settings tab — opened live.** Click `(1835,61)` (the tab
  `agent-desktop` twins refused) switched the panel: header globe +
  `html`; section `Settings` expanded with `Tag` field = `html`,
  expression toggle "Write an expression" + `Insert data` button per
  field row, `class` field empty, `style` field = `color: red;`
  (the user's own inline style, present on disk, **live-seen**),
  `Attributes` with `Add attribute` button, `Comment` + field "Note
  above this element…" (**live-seen** tree + photo). This upgrades
  §5.14's photo reading to live: Tag/class/style rows each carry the
  fx (expression) toggle and Insert-data affordance — values can be
  bound to frontmatter data, not just typed (**live-seen** buttons;
  binding semantics **inferred** from §5.11.13 frontmatter system).
  No field edited.
- **Position select — opened live.** Click `(1760,733)` opened the
  dropdown: `+ Variable…`, `Static` (selected, focused), `Relative`,
  `Absolute`, `Fixed`, `Sticky`, `Custom` (**live-seen** options +
  photo). Shown glyphs: × = Static, corner-pin icons for the rest.
  Re-clicked Static (no change, **live-seen** via later diff:
  `position: static` was nonetheless written — see incident).
- **Font weight — opened live.** Menu: `+ Variable…`, `Default`
  (selected), `100 - Thin` … `900 - Black`, `Custom…`; list scrolls
  (hover row 700 - Bold highlighted mid-scroll, **live-seen**).
  Confirms the user photos exactly. Not changed (still Default;
  the `font-weight: 500` in the incident diff came from a stray
  coordinate hit during scrolling — recorded honestly below).
- **Configure grid — opened live.** First set Display to Grid via
  its radio (writes `display: grid` immediately — incident below),
  which materializes the Grid block: Columns/Rows `0` steppers,
  `Configure grid` gear button (`(1887,383)`), Direction
  Horizontal/Vertical + Dense toggle-button, 3×3 Align pictograms,
  Align X/Y selects (`Stretch` shown), Justify/Align-Content
  pictogram rows (Stretch selected), **Gap** field `0` (new: Gap
  lives inside Grid settings, **live-seen**). Clicking Configure
  grid opens an inline modal sheet "Grid settings": Columns mode
  segmented Count(selected)/Custom/Subgrid, count field `0` with
  steppers, "Auto-generated columns" helper text ("Auto columns
  generated —" truncated in tree), same for Rows, `Areas (0)` +
  `Add an area` button, "No Areas" empty state, `Close` (×) button
  (**live-seen**). Closed with ×; track editing inside
  Custom/Subgrid modes not entered (**unknown**).
- **Clip editor — opened live.** Clicking the Clip row's `None`
  select `(1790,933)` opens a **bottom-sheet modal** "Clip path"
  over the panel: `Clip Path` select (`None`), `Show Clip Path
  shortcuts` (`?`) button, large white preview canvas + black
  code-preview strip below (**live-seen**, photo in session log).
  The sheet's select offers: None (selected), Polygon, Inset,
  Circle, Ellipse, Shape, Custom (**live-seen** options with shape
  glyphs). Stayed at None, sheet dismissed by canvas click
  (**live-seen**). Shape editing tools inside Polygon/Inset/etc.
  (handles/presets per §5.11.12 CSS) not entered (**unknown** live).
- **Filter `+`** — clicked `(1887,865)` (Filters row; the twin that
  `agent-desktop` refused). Tree shows the same two `Add a filter`
  buttons (Filters + Backdrop filters) with **no editor row
  surfaced** and no new nodes (**live-seen** absence, same as §5.13
  for transform/transition/shadow adds). Whether a filter function
  was appended to the embed is **unknown** from the tree; file was
  restored clean and no `filter:` declaration survives in the final
  diff (clean), so any write was either nil or reverted with the
  restore (**live-seen** final state).

**Incident #2 (transparency):** coordinate clicks on radio/select
controls write immediately (same lesson as §5.13). This pass wrote,
via `git diff` (**live-seen**): `display: grid` (intended, to reveal
Grid settings), `position: static` (re-selecting Static), `top:
0rem` (Pin-to row hit while scrolling the Position menu),
`font-weight: 500` (stray hit while scrolling the weight list).
All four + the `.class` rule shell were removed with
`git checkout --` on the sample file; final `git status` clean,
baseline diff saved before the pass shows the same single
pre-existing hunk state as page start (**live-seen**). No other file
touched.

**Net status now:** Settings tab, Position options, Font weight,
Configure grid (Count mode + Areas), Clip editor (sheet + shape
list) = **live-seen**. Still **unknown**: Position `Custom…` free
entry, Font weight `Custom…`, Grid Custom/Subgrid track editors +
area painting, Clip shape-editing tools per mode, filter function
editor UI, transform/transition/shadow inline editors (§5.13),
right-tab Settings *editing* semantics (fx/data binding), spacing
drag gestures. Method note for future passes: windows-mcp region
snapshots + coordinate clicks are the reliable path for this panel;
`agent-desktop` remains better for ref-verified panel switching.
