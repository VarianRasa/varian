# Wave 0 — Shared Spine & Hardening Design

**Date:** 2026-12-28
**Program:** Varian 6-Studio Maturity Roadmap ([2026-12-28-studio-maturity-roadmap.md](2026-12-28-studio-maturity-roadmap.md))
**Size:** Project (Full Design Spec)
**Target Platforms:** Web (Cloudflare Pages / Browser) + Windows Desktop Parity + Supabase Backend

---

## 1. Intent & Why

Varian has rich existing implementations across all six studios (`Canvas`, `Drawing Studio`, `Motion Studio`, `Dev Studio`, `Canva & Decks`, `Atelier`), but four structural gaps currently block every subsequent studio wave:
1. All studio lifecycle hooks, docks, and inspector rails are hardcoded inside the 39,700-line `CanvasEditorSurface`, and active studio state is ephemeral (lost on reload).
2. Real-time collaboration (`CrdtDocumentSession`) drops document metadata (`motionTimeline`, `devStudio`, `studioMode`), `navigation` (pages/guides/bookmarks), and rich `DesignTokenSet` fields (`collections`, `activeMode`, `stackiProject`), and local undo can clobber remote collaborators' edits.
3. Design tokens, `ComponentLibrary`, and `WorkspaceDeckTheme` are fragmented and local-only, preventing shared workspace design systems across Canvas, Decks, Atelier, and Dev Studio.
4. Video export is hardcoded unavailable (`ExportCapabilityRegistry.video`) despite FFmpeg and browser `MediaRecorder` primitives already existing in the repo, and Dev Studio's MCP configuration emits hardcoded placeholder credentials (`127.0.0.1:48271`) disconnected from the real ephemeral `_AIAgentMcpServer`.

**Wave 0** establishes these five shared spines cleanly once so Waves 1–6 can build flagship studio features without duplicating infrastructure or colliding inside monolithic files.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- **Studio Host Architecture & Persistence:** Persist active studio mode (and key studio preferences) inside `CanvasDocument.metadata` without dropping unknown metadata keys, and extract studio-specific lifecycle/chrome orchestration out of `CanvasEditorSurface` into a `StudioHostDelegate` registry.
- **Document-Level CRDT + Per-Actor Undo:** Sync document `metadata`, `navigation`, and full `DesignTokenSet` across collaborators via CRDT ops, with per-actor inverse undo inside `CrdtDocumentSession`.
- **Single Design System Spine:** Persist and sync workspace-level Design Tokens, Team Component Library entries, and Brand Kits in Supabase with offline/guest local fallback, while keeping existing `DesignTokenSet`, `ComponentLibrary`, and built-in `WorkspaceDeckTheme` presets backward-compatible.
- **Shared Video/Animation Export Worker:** Provide one cancellable, progress-reporting `VideoExportWorker` usable by Motion Studio, Drawing Timelapse, and Decks Talktrack — outputting `.webm` on Web (`MediaRecorder`) and `.mp4`/`.webm` on Windows Desktop (auto-detected `ffmpeg` + Settings path override + automatic fallback to `.gif`/PNG ZIP).
- **Live Ephemeral MCP & Studio Tool Registry:** Promote `_AIAgentMcpServer` to a reusable `VarianMcpServer` + modular `McpToolRegistry`, wire real ephemeral connection credentials (Start / Copy / Rotate / Stop) into Dev Studio, and implement real `varian_canvas_inspect` and `varian_canvas_export_code` handlers.

### Non-Goals (Explicitly Deferred to Waves 1–6)
- Deep studio-specific feature builds: Bezier boolean rewrite (Wave 1), tiled raster/Liquify persistence (Wave 2), Motion Graph Editor & Lottie export (Wave 3), unified Decks presenter & Slide Masters (Wave 4), Atelier CMS & multi-page hosting (Wave 5), ConPTY & two-way AST code sync (Wave 6).
- Full decomposition of all 39.7k lines of `CanvasEditorSurface` (Wave 0 extracts the studio host lifecycle, dock/rail routing, and studio-specific overlay slots; non-studio canvas pointer/tool handlers stay intact unless directly coupled to studio switching).
- Bundling an FFmpeg binary inside the Windows installer (explicitly rejected by user decision).
- Deploying Supabase migrations to production automatically (migrations are written and validated locally; production apply remains an explicit reviewed step per `AGENTS.md`).

### Anti-Goals (Failure Modes to Prevent)
- **Breaking existing saved documents or guest mode:** Every new metadata key, CRDT op, and design-system record must deserialize old `CanvasDocument` snapshots losslessly and work cleanly offline/as guest without requiring Supabase login.
- **Weakening security boundaries:** Never bind MCP to non-loopback interfaces, never log/persist ephemeral MCP bearer tokens into documents or git, never weaken Supabase RLS (`is_non_anonymous_user()`, `project_role()`, `revoke all` from `anon`), and never let undo or MCP bypass `AIAgentToolAccessMode` or locked-node rules.
- **Silent platform stubs:** Never leave a button that throws `UnsupportedError` on Web or silently does nothing when `ffmpeg` is missing on Windows; always surface explicit runtime capability status and actionable fallback.

---

## 3. Approaches Considered

1. **Spine-First → Sequential Studio Waves (Selected by User):** Build all five shared infrastructure pillars in Wave 0 before executing Waves 1–6 per studio. Eliminates duplicate export workers, fragmented token/brand stores, CRDT sync blind spots, and merge contention in `CanvasEditorSurface`. Tradeoff: Wave 0 is foundational rather than visually flashy up front.
2. **Fix-Broken-First Sweep → Deep Flagship Pass:** Patch bugs/stubs across all 6 studios first, then build flagship features. Tradeoff: creates throwaway bridges that must be refactored when shared video, brand kit, and CRDT foundations land.
3. **Vertical Studio-by-Studio:** Take one studio from start to 100% maturity before moving on. Tradeoff: cross-studio primitives get built piecemeal and migrated repeatedly.

**Windows Video Encoder Packaging Decision (Selected by User):**
- **Auto-detect system FFmpeg + configurable Settings path + UI status guide + automatic GIF/PNG ZIP fallback (Selected)** vs. bundling LGPL FFmpeg binaries in the Windows release (+30–60 MB & binary license maintenance).

---

## 4. Constraints

- **Tech Stack:** Flutter `3.44.8` / Dart (Riverpod state management), Web (`package:web` JS interop), Windows Desktop (`dart:io`), Supabase Postgres + RLS.
- **UI Conventions:** All Wave 0 UI surfaces (MCP session card, Video encoder status/settings banner, Design System Library / Brand Kit drawer) must follow `design-system/varian/MASTER.md` and `AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion` from `lib/app/theme.dart`.
- **Metadata Hygiene:** `CanvasDocument._durableMetadata()` (`lib/domain/models/document.dart`) enforces depth `<= 5` and strips keys matching `path|url|bytes|base64|token|secret` or URI schemes/FS paths. All new persisted metadata keys MUST obey this contract (no secrets, no local file paths, bounded depth).
- **CRDT Payload Limit:** `CrdtOperation` enforces a 256 KB max operation size (`lib/features/collaboration/domain/crdt_engine.dart`). Large nested metadata updates must be scoped per logical key rather than dumping whole documents into one op.
- **Validation Gate:** Must pass `dart format --output=none --set-exit-if-changed lib test tool`, `flutter analyze`, `flutter test --no-pub --coverage`, and local Supabase RLS/migration verification.

---

## 5. Architecture & Technical Design (5 Pillars)

### Pillar 1: Studio Mode Persistence & `StudioHostDelegate` Extraction

**Current Problem:** `AutosaveController.currentDocument()` (`lib/features/canvas/state/autosave_controller.dart:207-230`) reconstructs `docMetadata` from scratch with only `motionTimeline` and `devStudio`, discarding other metadata keys and ignoring `workspaceStudioModeProvider`, `workspaceDeckFormatProvider`, `workspaceDeckThemeProvider`, and `workspaceDevFrameworkProvider`. Meanwhile, `CanvasEditorSurface` hardcodes all 6 studio lifecycle transitions (L13016–13110) and chrome panels (L13664–18230).

**Design:**
1. **Durable Studio State Schema in `CanvasDocument.metadata['studio']`** (depth 2, safe keys only):
   ```json
   {
     "activeMode": "canvas",
     "devFramework": "flutter",
     "deckFormat": "slide16x9",
     "deckThemeId": "midnight"
   }
   ```
   - `AutosaveController` preserves unknown durable keys from a retained `_baseMetadata` map and overlays `studio`, `motionTimeline`, and `devStudio`.
   - `AutosaveController` listens to `workspaceStudioModeProvider`, `workspaceDevFrameworkProvider`, `workspaceDeckFormatProvider`, and `workspaceDeckThemeProvider` (debounced autosave) and restores them in `restoreDocument()` and route initializers (`project_route_screen.dart`, `guest_canvas_route_screen.dart`) using `WorkspaceStudioMode.fromId(...)` with safe fallback to `canvas`.
   - Deep-link or explicit query-param studio selection overrides persisted `activeMode` on initial open without erasing saved document data until the user switches.

2. **`StudioHostDelegate` Contract (`lib/features/canvas/presentation/studio_host/studio_host_delegate.dart`):**
   - Define an abstract `StudioHostDelegate` registered in a `StudioHostRegistry` keyed by `WorkspaceStudioMode`:
     - `WorkspaceStudioMode get mode`
     - `void onEnter(StudioHostContext ctx, WorkspaceStudioMode previous)` (e.g., Atelier empty-page skeleton check, Drawing inline activation, Motion tool guard)
     - `void onExit(StudioHostContext ctx, WorkspaceStudioMode next)` (e.g., pause Motion playback, close Deck presentation overlay, deactivate Drawing inline session)
     - `CanvasTool? coerceTool(CanvasTool requested, StudioHostContext ctx)`
     - `void onNodeInserted(CanvasNode node, StudioHostContext ctx)` (e.g., Motion Cel clip registration)
     - `Widget? buildTopAccessory(BuildContext context, StudioHostContext ctx)` (e.g., Atelier toolbar)
     - `Widget? buildBottomDock(BuildContext context, StudioHostContext ctx)` (e.g., Motion timeline dock, Decks toolbar/sorter/speaker notes, Dev terminal drawer)
     - `Widget? buildRightRail(BuildContext context, StudioHostContext ctx)` (e.g., Dev Studio rail, Atelier 3-tab inspector, Drawing right inspector)
   - Provide six thin concrete delegate implementations (`CanvasStudioHost`, `DrawingStudioHost`, `MotionStudioHost`, `DevStudioHost`, `DecksStudioHost`, `AtelierStudioHost`) under `lib/features/canvas/presentation/studio_host/`, wired into `CanvasEditorSurface` so `CanvasEditorSurface` delegates instead of branching inline across 6 modes.

---

### Pillar 2: Document-Level CRDT Sync & Per-Actor Undo

**Current Problem:** `CrdtDocumentSession._materializeDocument()` (`lib/features/collaboration/domain/crdt_engine.dart:2245`) only reconstructs `nodes`, `edges`, `assets`, and flat `tokens.entries`/`tokens.modes`, dropping `DesignTokenSet.collections`, `activeMode`, `stackiProject`, `CanvasDocument.metadata`, and `CanvasDocument.navigation`. Additionally, `CrdtOperation.fromJson` (`crdt_primitives.dart:245`) throws `FormatException` on unrecognized op kinds, which drops them before `_causalBuffer` can advance the sender's clock, and local undo uses full-snapshot replacement (`historyProvider`) that can overwrite remote peers' edits.

**Design:**
1. **Forward Compatibility & Mixed-Version Rollout Guard *(Agent Call)*:**
   - Add a `CrdtOperationKind.unknown` variant in `CrdtOperation.fromJson` so any future unrecognized wire op kind is preserved as a no-op payload that still advances `_clock` / `_versionVector` in `CrdtDocumentSession.applyRemote` (preventing causal deadlock in future waves).
   - Advertise `crdtProtocolVersion: 2` in collaborator presence (`sync_models.dart`). Emit new Wave 0 op kinds only when solo or when all connected room peers advertise `crdtProtocolVersion >= 2` (otherwise fall back cleanly to v1 op emission so pre-Wave-0 tabs/clients never stall in `_causalBuffer`).
2. **New `CrdtOperationKind` Values & Per-User vs. Shared State Boundary *(Agent Call)*:**
   - `metadataEntrySet` / `metadataEntryDelete`: LWW-register map keyed by top-level or two-segment metadata key. Syncs **shared document metadata** (`motionTimeline`, `devStudio`, `guides`, `designSystemRef`). Each key carries its own `CrdtDot` so editing Dev Studio metadata never clobbers Motion timeline metadata.
   - `navigationEntrySet` / `navigationEntryDelete`: LWW-register map covering **shared structural navigation** (`pages`, `sections`, `bookmarks`, `startViewBookmarkId`).
   - **Per-User View State Exclusion:** `metadata['studio']` (`activeMode`, `devFramework`, `deckFormat`, `deckThemeId`), `navigation['activePageId']`, and `navigation['focusMode']` are persisted as document last-opened defaults via `AutosaveController`, **never** live-applied from remote CRDT ops — so Collaborator B switching studios or pages never forcibly switches Collaborator A's screen.
   - **Guides Ownership:** Guides remain readable from `CanvasPrecisionSettings` for backward compatibility and are mirrored into `metadata['guides']` for document persistence and CRDT sync (`metadataEntrySet('guides', ...)`), with a loop-prevention guard on remote hydration.
   - `tokenCollectionUpsert` / `tokenCollectionDelete` and `tokenMetaSet`: syncs `DesignTokenSet.collections`, `activeMode`, and `stackiProject` (`selectors`, `customFonts`, `breakpoints`, `brandKitRef`) alongside existing `tokenUpsert`/`tokenDelete`.
   - **Size Guard:** Reject or split any single op exceeding the existing 256 KB limit; `motionTimeline` and `stackiProject` sync per-subkey (e.g., `motionTimeline.track.<nodeId>`, `motionTimeline.settings`, `stackiProject.selector.<id>`) when exceeding 64 KB, with a deterministic reassembly step in `_materializeDocument()`.
3. **Materialization & Snapshot Hydration:**
   - Update `_materializeDocument()`, snapshot export, and `_restoreState()` in `CrdtDocumentSession` to round-trip `metadata`, `navigation`, and full `DesignTokenSet` losslessly.
   - Wire `collaboration_provider.dart` so local edits to shared metadata, shared navigation, and full `DesignTokenSet` emit CRDT ops, and incoming remote ops hydrate the corresponding Riverpod providers without echoing back.
4. **Per-Actor CRDT Undo/Redo Stack & Studio Stack Boundary *(Agent Call)*:**
   - Add a bounded `CrdtActorUndoJournal` (default 100 transactions) inside `CrdtDocumentSession`.
   - **Scope:** In an active CRDT session, `CrdtActorUndoJournal` replaces canvas `historyProvider` for shared canvas nodes, edges, text sequences, tokens, shared navigation (`pages`/`sections`/`bookmarks`), and shared metadata (`devStudio`, `guides`). Inline Drawing Studio (`drawingStudioProviderFamily`) and Motion Studio (`motionTimelineProvider`) retain their specialized studio-local undo stacks and emit forward CRDT ops when undone — avoiding fragile inverse reconstruction of dense raster buffers or subkey-split motion timelines.
   - `undoLocal()` pops the latest local transaction and emits **compensating CRDT operations** with fresh Lamport `CrdtDot`s that restore only the fields/entities touched by that actor. If a remote peer modified the exact same `(entity, field)` with a newer `CrdtDot`, skip reverting that conflicted field and report a non-destructive conflict notice rather than silently clobbering the collaborator's newer work.
   - `redoLocal()` re-emits the original local ops with fresh `CrdtDot`s. When offline/solo, existing `historyProvider` continues unchanged.

---

### Pillar 3: Single Design System Spine (Supabase + Local Cache)

**Current Problem:** `DesignTokenSet` (per-document), `ComponentLibrary` (`SharedPreferences` per-project only), and `WorkspaceDeckTheme` (4 hardcoded enums) are disconnected.

**Design:**
1. **Domain Model (`lib/domain/models/workspace_design_system.dart`):**
   - `WorkspaceBrandKit`:
     - `id`, `name`, `palette` (background, surface, accent, ink, mutedInk, semantic colors — maps 1:1 to `DesignToken` entries under a `brand` collection so Decks, Canvas, Atelier, and Dev Studio read the exact same tokens), `typography` (display/body/mono font families & scale), `logoAssetRefs` (light/dark/mark `DurableAssetReference`), `updatedAt`.
     - Built-in `WorkspaceDeckTheme` presets (`midnight`, `paper`, `emerald`, `coral`) become read-only starter `WorkspaceBrandKit` templates so existing Decks code stays 100% compatible.
   - `WorkspaceDesignSystem`:
     - `id`, `ownerUserId`, `projectId` (nullable for user-wide library or anchored to a source project), `name`, `version` (monotonic int), `tokens` (`DesignTokenSet`), `brandKits` (`List<WorkspaceBrandKit>`), `activeBrandKitId`, `components` (`ComponentLibrary` + serialized master node subtrees so instances can be inserted into *other* projects), `updatedAt`.
   - `DesignSystemSubscription` (stored in `CanvasDocument.metadata['designSystemRef']`): links a project to one or more `WorkspaceDesignSystem` IDs + pinned `syncedVersion` in deterministic priority order so the editor surfaces an explicit **"Updates available (v3 → v4)"** prompt.
   - **Explicit Pull / Update Prompt Merge Model *(User Decision)*:**
     - Linked library tokens and the active `WorkspaceBrandKit` are **materialized/copied into `CanvasDocument.tokens`** on initial link and on explicit **Pull** (keeping documents 100% self-contained for offline mode, guest mode, export, and CRDT without hidden external reads).
     - Conflict precedence on Pull: local user-edited overrides on a token ID are preserved by default unless the user chooses "Reset to library"; when multiple libraries define the same token name, subscription list order resolves precedence deterministically.
     - **Cross-Project Component Insertion:** Inserting a component from a `WorkspaceDesignSystem` into another project creates a **local cached master + instance** carrying optional `ComponentLibrarySourceRef` (`designSystemId`, `componentId`, `syncedVersion`) on `ComponentPayload`. Instances work identically offline, in exports, and over CRDT, and receive explicit Pull updates when the source library publishes a newer version.
2. **Supabase Schema, Storage RLS & Security (`supabase/migrations/20261228120000_workspace_design_systems.sql`):**
   - Table `public.workspace_design_systems`:
     - `id uuid primary key default gen_random_uuid()`
     - `owner_id uuid not null default auth.uid()`
     - `source_project_id text references public.projects(id) on delete set null`
     - `name text not null check (char_length(trim(name)) between 1 and 120)`
     - `version integer not null default 1 check (version >= 1)`
     - `payload_json jsonb not null` (bounded size check `pg_column_size(payload_json) <= 2097152` — 2 MiB max; holds `tokens`, `brandKits`, `components`)
     - `created_at timestamptz not null default now()`, `updated_at timestamptz not null default now()`
   - Join table `public.project_design_system_links(project_id text references public.projects(id) on delete cascade, design_system_id uuid references public.workspace_design_systems(id) on delete cascade, linked_by uuid not null default auth.uid(), created_at timestamptz not null default now(), primary key (project_id, design_system_id))`.
   - **Dedicated Cross-Project Asset Storage Namespace *(Agent Call)*:**
     - Extend Storage RLS on the private `assets` bucket (`supabase/migrations/20260923100000_harden_private_asset_delivery.sql` pattern) with a dedicated `design-systems/<design_system_id>/...` path prefix authorized via `public.can_read_design_system(design_system_id)` (owner, source-project member, or member of any linked project) and `public.can_edit_design_system(design_system_id)` (owner or source-project owner/editor), enforcing `public.is_non_anonymous_user()`.
     - On Brand Kit / Component publish, referenced binary assets (logos, component images) are copied/uploaded to `design-systems/<design_system_id>/<asset_id>` and resolved through `SupabaseStoragePathResolver` so linked-project members without `source_project_id` membership can still render them cleanly.
   - **Table RLS (Strict Repo Baseline):**
     - `revoke all` from `anon` and `public`; `grant select, insert, update, delete` to `authenticated`.
     - All policies require `public.is_non_anonymous_user()` and `(select auth.uid())` init-plan optimization.
     - `SELECT` on `workspace_design_systems`: `public.can_read_design_system(id)`.
     - `INSERT`/`UPDATE`/`DELETE` on `workspace_design_systems`: `public.can_edit_design_system(id)` (optimistic concurrency check on `version` via RPC `upsert_workspace_design_system` with `set search_path = public`).
     - `project_design_system_links`: readable by any member of `project_id`; writable only by `owner`/`editor` of `project_id` who also passes `public.can_read_design_system(design_system_id)`.
3. **Repository & Offline Fallback (`lib/features/components/data/design_system_repository.dart`):**
   - Authenticated users sync to Supabase and mirror to local storage (`LocalStorageService`) for offline resilience.
   - Guest / offline users read/write local storage seamlessly with an explicit "Sign in to sync across projects" status badge (never silent failure).
   - Provide Riverpod providers (`workspaceDesignSystemsProvider`, `activeBrandKitProvider`) consumed by Canvas tokens/components, Decks theme picker, Atelier variables, and Dev Studio token exporter.

---

### Pillar 4: Shared Video & Animation Export Worker

**Current Problem:** `ExportCapabilityRegistry.video` (`lib/features/export/export_capabilities.dart:33`) is hardcoded `unavailable`. Meanwhile, Desktop already has `MediaCodecRuntime` + `PlatformMediaVideoProxyTranscoder` (cancellable `ffmpeg` execution), and Web already has `browser_video_recorder_web.dart` (`HTMLCanvasElement.captureStream` + `MediaRecorder`).

**Design:**
1. **Shared Contract (`lib/features/export/video_export_worker.dart`):**
   ```dart
   enum VideoExportFormat { mp4, webm }

   class VideoExportRequest {
     final int width;
     final int height;
     final int fps;
     final int frameCount;
     final VideoExportFormat format;
     final Future<Uint8List> Function(int frameIndex) renderFramePng;
     final Uint8List? audioBytes;      // optional WAV/MP3/WebM audio track
     final String? audioMimeType;
     final void Function(double progress, String stage)? onProgress;
     final bool Function()? isCancelled;
   }
   ```
   - Returns typed `VideoExportResult` (`bytes`, `mimeType`, `extension`, `frameCount`, `durationMs`, or structured failure/cancelled/unavailable reason with recommended fallback format).
2. **Runtime Capability Probing (`ExportCapabilityRegistry`):**
   - Replace static `ExportCapabilityRegistry.video` with an injectable `VideoExportCapabilityProbe`:
     - **Web (`video_export_worker_web.dart`):** Probes `web.MediaRecorder.isTypeSupported('video/webm;codecs=vp9') || isTypeSupported('video/webm')`. Reports `webm` supported when available (and `mp4` unavailable on Web unless browser supports `video/mp4` MediaRecorder, guiding users cleanly to `.webm` or `.gif`).
     - **Windows / Desktop (`video_export_worker_io.dart`):** Probes `MediaCodecRuntime.resolveExecutable(configuredPath: configuredFfmpegPath)` (checking Settings override → `VARIAN_FFMPEG_PATH` → `VARIAN_VIDEO_ENCODER` → `PATH`). Reports `mp4` & `webm` supported when resolved; otherwise reports `unavailable` with an actionable status message ("FFmpeg not found — configure path in Settings or export GIF / PNG ZIP").
3. **Platform Implementations:**
   - **Desktop (`video_export_worker_io.dart`):**
     - Streams rendered PNG frames sequentially into a temp directory (`frame_%05d.png`) or directly over `ffmpeg`'s `image2pipe` stdin (preferring `image2pipe -vcodec png` to minimize disk churn, with bounded backpressure `stdin.flush()` and temp-dir fallback if audio muxing requires inputs).
     - Encodes `.mp4` (`-c:v libx264 -pix_fmt yuv420p -movflags +faststart`) or `.webm` (`-c:v libvpx-vp9 -pix_fmt yuv420p`), optionally muxing `audioBytes` (`-c:a aac` for MP4, `-c:a libopus` for WebM, `-shortest`).
     - Enforces cancellation every frame + kills subprocess cleanly on cancel/timeout; enforces even dimensions (`width & ~1`, `height & ~1`) for `yuv420p` compatibility.
   - **Web (`video_export_worker_web.dart`):**
     - Generalizes `browser_video_recorder_web.dart` to decode PNG frames via `createImageBitmap(Blob)` onto an offscreen/detached `HTMLCanvasElement`, drives `canvas.captureStream(fps)` + `MediaRecorder`, optionally attaches decoded audio via `AudioContext.createMediaStreamDestination()`, and converts the final `Blob` via `await blob.arrayBuffer().toDart` into real `Uint8List` bytes (fixing the empty `Uint8List(0)` limitation).
4. **Settings & Initial Consumers Wired in Wave 0:**
   - Add an optional `FFmpeg executable path` setting + live "Test encoder" status indicator in App Settings (Desktop only).
   - Wire `MotionClipExporter` + `MotionExportDialog` to offer `.mp4`/`.webm` alongside `.gif`/PNG ZIP using `VideoExportWorker` (proving the worker end-to-end in Wave 0; Drawing Timelapse and Decks Talktrack plug into the exact same worker in Waves 2 & 4).

---

### Pillar 5: Live Ephemeral MCP & Studio-Aware AI Tool Registry

**Current Problem:** `_AIAgentMcpServer` (`lib/features/ai/data/ai_agent_runtime_io.dart:1139`) is private and hardcodes `[...aiCanvasAgentMcpTools, ...projectFileMcpTools]`. Meanwhile, `DevAssetsAndSchemas.buildMcpClientConfig` (`lib/features/dev_studio/domain/dev_assets_and_schemas.dart:448`) outputs hardcoded fake URL `http://127.0.0.1:48271/mcp` + `<EPHEMERAL_SESSION_TOKEN>` and lists 2 non-existent tools (`varian_canvas_inspect`, `varian_canvas_export_code`).

**Design:**
1. **Modular `McpToolRegistry` (`lib/features/ai/domain/mcp_tool_registry.dart`):**
   - Defines `McpToolModule` (`id`, `studioScope`, `isWriteTool`, `tools: List<AICanvasAgentToolDefinition>`, `handler: AIAgentCanvasToolHandler`).
   - Built-in modules registered at startup:
     - `canvas` (existing `aiCanvasAgentTools`)
     - `projectFiles` (existing `projectFileMcpTools`, respecting `JournalSecretStore` — attached to **internal desktop AI agent sessions only**; omitted from external IDE MCP sessions in Wave 0 because local repo writes move through `MutationPlan` + undo journal in Wave 6)
     - `devStudio` (Wave 0 real tools: `inspect_ir` / alias `varian_canvas_inspect`, `export_code` / alias `varian_canvas_export_code`, `audit_selection`, `export_tokens` — backed directly by `DevLayoutIrBuilder`, `DevRecursiveCodegen`, `DevQaA11yAuditor`, and `DevTokenExporter`, all read-only safe)
   - Future waves (`decks`, `motion`, `atelier`) register their own `McpToolModule` without touching server transport code.
   - **Access-Mode Policy *(User Decision)*:**
     - Internal in-app AI agent sessions continue using `aiAgentProvider.toolAccessMode` (`readOnly | ask | editAutomatically`).
     - External IDE MCP (`VarianMcpServer` started from Dev Studio) uses an **independent external access policy** on the Dev Studio MCP card: **Read-Only by default**, with an explicit manual toggle **"Allow canvas edits from external MCP"** (`editAutomatically` for canvas tools only). External MCP does **not** implement an async HTTP-to-UI `ask` approval dialog in Wave 0; write tool calls while the toggle is off are refused centrally in `McpToolRegistry` with a clear JSON-RPC error explaining how to enable the toggle.
2. **Public `VarianMcpServer` & Riverpod Session Controller (`lib/features/ai/data/varian_mcp_server_io.dart` + `_stub.dart`):**
   - Extracts `_AIAgentMcpServer` cleanly, preserving every existing security invariant (loopback `127.0.0.1:0` only, 24-byte random URL path, 32-byte random Bearer token, 256 KB body limit, JSON-RPC 2.0 protocol negotiation, `JournalSecretStore`).
   - Adds `McpServerSessionState` (`stopped | running | unsupportedOnWeb`, `allowExternalCanvasWrites: false`, live `endpointUrl`, masked token preview, active registered module IDs, tool count, request counter).
   - Provides explicit user controls: **Start**, **Allow canvas edits toggle** (default OFF / Read-Only), **Copy IDE Config** (Cursor / Claude Desktop / VS Code / Generic JSON with the real live URL & ephemeral token, never persisted to disk/document), **Rotate Token** (restarts listener with fresh path+token), and **Stop**.
   - On Web (`varian_mcp_server_stub.dart`), reports `unsupportedOnWeb` cleanly in UI ("Local loopback MCP server requires Varian Desktop; in-app AI tools remain active") instead of showing fake port `48271`.
3. **Dev Studio Integration:**
   - Replace hardcoded `buildMcpClientConfig` and mock `availableMcpTools()` in `DevAssetsAndSchemas` with live reads from `varianMcpServerProvider` and `mcpToolRegistryProvider`.

---

## 6. Decisions Made vs. Left to Builder

### Explicitly Decided with User
- **Platform & Backend Baseline:** Web + Windows Desktop Parity + Supabase Backend.
- **Program Ordering:** Spine-First (`Wave 0`) followed by sequential Waves 1–6 (`Canvas` → `Drawing` → `Motion` → `Decks` → `Atelier` → `Dev Studio`).
- **Windows Video Encoder Strategy:** Auto-detect system `ffmpeg` + configurable Settings path + UI status guide + automatic fallback to GIF/PNG ZIP (do not bundle FFmpeg binaries).
- **Design System / Brand Kit Sync Model:** Explicit Pull / Update Prompt (Figma Library model) — materialize/copy linked tokens, Brand Kits, and component cached masters into `CanvasDocument` with `sourceLibraryRef` and explicit Pull update prompts.
- **External IDE MCP Access Policy (Wave 0):** Independent Dev Studio MCP toggle defaulting to **Read-Only**, with manual opt-in toggle to allow canvas edits (`editAutomatically` for canvas tools only, no async HTTP-to-UI `ask` dialog in Wave 0); `projectFileMcpTools` omitted from external IDE MCP until Wave 6's `MutationPlan` + undo journal.

### Calls Proposed by Agent (Verify During Review)
1. **CRDT forward compatibility & mixed-version guard:** Add `CrdtOperationKind.unknown` clock advancement for future waves and gate Wave 0 CRDT op emission behind presence `crdtProtocolVersion >= 2` so pre-Wave-0 clients never stall in `_causalBuffer`.
2. **Per-user view state vs. shared CRDT state:** Persist `metadata['studio']`, `navigation['activePageId']`, and `focusMode` as document last-opened defaults only — never live-hydrate them from remote CRDT ops. Mirror `CanvasPrecisionSettings` guides into `metadata['guides']` for document/CRDT sync.
3. **CRDT per-actor undo scope & conflict rule:** `CrdtActorUndoJournal` replaces canvas `historyProvider` (nodes, edges, text, tokens, shared navigation/metadata) while inline Drawing Studio and Motion Studio keep their specialized studio-local undo stacks (emitting forward CRDT ops on undo). On per-field undo conflict against a newer remote `CrdtDot`, skip reverting that field and surface a non-destructive conflict notice.
4. **Cross-project Design System asset Storage RLS:** Add a dedicated `design-systems/<design_system_id>/...` prefix in the private `assets` bucket with fail-closed `can_read_design_system` / `can_edit_design_system` Storage RLS policies, and copy/upload Brand Kit logos and component images there on publish; cap `payload_json` at 2 MiB.
5. **Wave 0 consumer proof for `VideoExportWorker`:** Wire `MotionExportDialog` in Wave 0 so the shared worker has a real end-to-end UI + test consumer immediately (Drawing Timelapse and Decks Talktrack connect in Waves 2 & 4).
6. **Live MCP lifecycle default:** External Dev Studio `VarianMcpServer` starts **stopped by default** (explicit Start button; internal desktop AI agent sessions continue to auto-start on demand).

### Left to the Builder (Implementation Details)
- Exact internal class decomposition of the 6 `StudioHostDelegate` adapters and helper mixins extracted from `CanvasEditorSurface`.
- Specific FFmpeg CLI flag tuning (CRF/preset/bitrate defaults) within `libx264`/`libvpx-vp9` `yuv420p` compatibility constraints.
- Exact UI layout of the Settings FFmpeg status row, Dev Studio Live MCP session card, and Design System / Brand Kit selector popover (following `MASTER.md` tokens).
- Specific unit/widget/contract test filenames and mock harnesses for `VideoExportWorker`, `VarianMcpServer`, `CrdtDocumentSession`, and `DesignSystemRepository`.

---

## 7. Verification Strategy

- **Unit & Contract Tests:**
  - `AutosaveController` round-trip tests preserving `metadata['studio']`, `motionTimeline`, `devStudio`, and unknown durable metadata keys; backward compatibility with legacy documents lacking `studio`.
  - `CrdtDocumentSession` multi-peer convergence tests for `metadataEntrySet`, `navigationEntrySet`, `tokenCollectionUpsert`, `tokenMetaSet`, >64 KB subkey splitting, and per-actor undo with concurrent remote edits.
  - `WorkspaceDesignSystem` serialization, `WorkspaceDeckTheme` starter-kit compatibility, local offline cache fallback, and Supabase RPC/RLS SQL contract tests (non-anonymous guard, role checks, 2 MiB check, optimistic version conflict).
  - `VideoExportWorker` fake-process IO tests (FFmpeg args, even-dimension clamping, cancellation killing subprocess, missing-binary fallback) + Web capability/MediaRecorder contract tests + `MotionExportDialog` integration test.
  - `VarianMcpServer` loopback HTTP tests (`tools/list` dynamic modules, `varian_canvas_inspect` & `varian_canvas_export_code` real output, token rotation invalidating old bearer token, `readOnly` access-mode gating, Web stub honesty).
- **Repo Quality Gates:**
  - `dart format --output=none --set-exit-if-changed lib test tool`
  - `flutter analyze`
  - `flutter test --no-pub --coverage`
