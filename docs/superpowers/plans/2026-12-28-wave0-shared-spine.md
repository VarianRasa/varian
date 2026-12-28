# Wave 0 — Shared Spine & Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build Varian's five shared cross-studio infrastructure spines (`StudioHostDelegate` + studio persistence, Document-Level CRDT + per-actor undo, Supabase + local `WorkspaceDesignSystem` / Brand Kit spine, Shared `VideoExportWorker`, and Live `VarianMcpServer` + modular `McpToolRegistry`) with Web + Windows Desktop parity.

**Architecture:** Extract studio lifecycle and chrome routing out of `CanvasEditorSurface` into per-mode `StudioHostDelegate`s backed by durable `CanvasDocument.metadata['studio']`; extend `CrdtDocumentSession` with forward-compatible unknown-op clock advancement, protocol-version gating, document-level LWW registers, and a per-actor compensating undo journal; unify tokens, brand kits, and shared components under a pull-based `WorkspaceDesignSystem` repository backed by fail-closed Supabase RLS + `design-systems/<id>/...` Storage RLS and local offline fallback; provide a single cancellable `VideoExportWorker` (FFmpeg auto-detect on Desktop, `MediaRecorder` WebM on Web) wired end-to-end into `MotionExportDialog`; and expose a loopback-only `VarianMcpServer` + `McpToolRegistry` wired live into Dev Studio.

**Tech Stack:** Flutter `3.44.8` / Dart, Riverpod, `package:web` (`MediaRecorder` / `HTMLCanvasElement`), `dart:io` (`HttpServer`, `Process.start`, `MediaCodecRuntime`), Supabase Postgres + Storage RLS, `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-28-wave0-shared-spine-design.md` (Master Roadmap: `docs/superpowers/specs/2026-12-28-studio-maturity-roadmap.md`)

## Global Constraints

- Follow `AGENTS.md`: never weaken RLS, auth checks, loopback-only MCP invariants, or secret redaction; never commit `.env` or real secrets; preserve unrelated user changes in the main checkout (execute in isolated git worktree `feat/wave0-shared-spine`).
- UI surfaces follow `design-system/varian/MASTER.md` and `AppTokens`, `AppSpacing`, `AppRadius`, `AppControlSize`, `AppIconSize`, `AppMotion` from `lib/app/theme.dart`.
- `CanvasDocument._durableMetadata()` enforces depth `<= 5` and strips keys matching `path|url|bytes|base64|token|secret` or URI schemes/FS paths — all persisted metadata keys must obey this contract.
- `CrdtOperation.maxEncodedBytes` is 256 KB; large nested metadata maps (`motionTimeline`, `stackiProject`) split per subkey when exceeding 64 KB.
- Supabase migrations must enforce `public.is_non_anonymous_user()`, `(select auth.uid())` init-plan optimization, `revoke all` from `anon`/`public`, `set search_path = public` on RPCs, and 2 MiB max check on `payload_json`.
- Do not bundle FFmpeg binaries; auto-detect system/Settings FFmpeg with graceful fallback to GIF/PNG ZIP.
- Final validation commands: `dart format --output=none --set-exit-if-changed lib test tool`, `flutter analyze`, `flutter test --no-pub --coverage`.

## Review Focus

- Legacy documents missing `metadata['studio']` or carrying unknown durable keys must load cleanly with `WorkspaceStudioMode.canvas` default and preserve unknown keys across saves (pinned in Task 1).
- Pre-Wave-0 CRDT peers in a mixed-version room must not stall in `_causalBuffer`, and unrecognized future op kinds must advance the actor's clock via `CrdtOperationKind.unknown` (pinned in Task 3).
- Remote CRDT updates for `studio`, `activePageId`, or `focusMode` must never forcibly switch another collaborator's active studio or page (pinned in Task 3).
- Pulling a newer `WorkspaceDesignSystem` version must preserve local user-edited token overrides unless explicitly reset, and guest/offline mode must work via local storage without throwing (pinned in Tasks 5 & 6).
- Odd-dimension video frames (e.g., `641x361`) must clamp cleanly to even dimensions for `yuv420p`, mid-export cancellation must terminate the FFmpeg subprocess, and missing FFmpeg must surface actionable fallback status instead of crashing (pinned in Tasks 7 & 8).

---

### Task 1: Studio Mode Persistence & Durable Metadata Preservation

**Files:**
- Create: `lib/features/canvas/domain/studio_document_preferences.dart`
- Modify: `lib/features/canvas/state/autosave_controller.dart`
- Modify: `lib/features/canvas/presentation/pages/project_route_screen.dart`
- Modify: `lib/features/canvas/presentation/pages/guest_canvas_route_screen.dart`
- Test: `test/features/canvas/state/studio_mode_persistence_test.dart`

**Interfaces:**
- Produces:
  - `class StudioDocumentPreferences { final WorkspaceStudioMode activeMode; final WorkspaceDevFramework devFramework; final WorkspaceDeckFormat deckFormat; final String deckThemeId; Map<String, dynamic> toJson(); static StudioDocumentPreferences fromJson(Object? raw); }`
  - `AutosaveController.currentDocument()` retains non-managed durable keys from `_baseMetadata` and writes `metadata['studio']`.
  - `AutosaveController.restoreDocument(CanvasDocument doc, {bool preserveActiveStudioMode = false})` restores `workspaceStudioModeProvider`, `workspaceDevFrameworkProvider`, `workspaceDeckFormatProvider`, and `workspaceDeckThemeProvider`.

- [ ] **Step 1: Write failing persistence & legacy-compatibility tests**
  In `test/features/canvas/state/studio_mode_persistence_test.dart`:
  - `test_round_trips_studio_preferences_and_preserves_unknown_durable_keys`: seed document with `metadata: {'customPlugin': {'flag': true}}`, switch studio to `WorkspaceStudioMode.atelier`, `WorkspaceDevFramework.nextjs`, `WorkspaceDeckFormat.socialSquare`, `WorkspaceDeckTheme.emerald`, assert `currentDocument().metadata['studio']` matches and `metadata['customPlugin']` survives `toPersistenceJson()`.
  - `test_legacy_document_without_studio_metadata_defaults_to_canvas`: restore a document with empty `metadata`, assert `workspaceStudioModeProvider == WorkspaceStudioMode.canvas`.
  - `test_explicit_deep_link_studio_override_wins_on_initial_open`: verify `preserveActiveStudioMode: true` keeps an explicit initial mode override without clobbering saved metadata until user changes studio.

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test --no-pub test/features/canvas/state/studio_mode_persistence_test.dart`
  Expected: FAIL (missing `studio_document_preferences.dart`).

- [ ] **Step 3: Implement `StudioDocumentPreferences` and wire `AutosaveController` + route hydration**
  - Create `lib/features/canvas/domain/studio_document_preferences.dart` with `StudioDocumentPreferences` (depth-2 safe JSON keys: `activeMode`, `devFramework`, `deckFormat`, `deckThemeId`, using `WorkspaceStudioMode.fromId` and safe enum fallbacks).
  - Update `AutosaveController` to retain `_baseMetadata` from loaded/restored documents, listen to `workspaceStudioModeProvider`, `workspaceDevFrameworkProvider`, `workspaceDeckFormatProvider`, and `workspaceDeckThemeProvider`, serialize `metadata['studio']`, and hydrate them in `restoreDocument()`.
  - Update `project_route_screen.dart` and `guest_canvas_route_screen.dart` to hydrate `StudioDocumentPreferences` on document load while respecting any explicit deep-link studio override.

- [ ] **Step 4: Run tests to verify pass**
  Run: `flutter test --no-pub test/features/canvas/state/studio_mode_persistence_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  Commit `feat(wave0): persist studio preferences and preserve durable metadata`.

---

### Task 2: `StudioHostDelegate` Extraction & Registry

**Files:**
- Create: `lib/features/canvas/presentation/studio_host/studio_host_delegate.dart`
- Create: `lib/features/canvas/presentation/studio_host/studio_host_delegates.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Test: `test/features/canvas/presentation/studio_host_delegate_test.dart`

**Interfaces:**
- Produces:
  - `abstract class StudioHostDelegate { WorkspaceStudioMode get mode; void onEnter(StudioHostContext ctx, WorkspaceStudioMode previous); void onExit(StudioHostContext ctx, WorkspaceStudioMode next); CanvasTool? coerceTool(CanvasTool requested, StudioHostContext ctx); void onNodeInserted(CanvasNode node, StudioHostContext ctx); Widget? buildTopAccessory(BuildContext context, StudioHostContext ctx); Widget? buildBottomDock(BuildContext context, StudioHostContext ctx); Widget? buildRightRail(BuildContext context, StudioHostContext ctx); }`
  - `class StudioHostRegistry { const StudioHostRegistry(Map<WorkspaceStudioMode, StudioHostDelegate> delegates); StudioHostDelegate forMode(WorkspaceStudioMode mode); }`
  - Concrete delegates: `CanvasStudioHost`, `DrawingStudioHost`, `MotionStudioHost`, `DevStudioHost`, `DecksStudioHost`, `AtelierStudioHost`.

- [ ] **Step 1: Write failing unit tests for all 6 `StudioHostDelegate` lifecycle & tool rules**
  In `test/features/canvas/presentation/studio_host_delegate_test.dart`:
  - Verify `StudioHostRegistry.defaultRegistry()` covers every `WorkspaceStudioMode.values` entry.
  - Verify `MotionStudioHost.onExit` pauses motion playback and `MotionStudioHost.onNodeInserted` registers new nodes at playhead.
  - Verify `DecksStudioHost.onExit` clears `activeDeckPresentationIndexProvider`.
  - Verify `DrawingStudioHost.onEnter` activates inline drawing studio and coerces non-drawing tools to `CanvasTool.brush` (unless creation-blocked), while `onExit` deactivates inline drawing and resets drawing-only tools to `CanvasTool.select`.
  - Verify `AtelierStudioHost.onEnter` triggers empty-page skeleton callback when page has no nodes and mutation is allowed.

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test --no-pub test/features/canvas/presentation/studio_host_delegate_test.dart`
  Expected: FAIL (missing `studio_host_delegate.dart`).

- [ ] **Step 3: Implement `StudioHostDelegate`, 6 concrete delegates, and delegate `CanvasEditorSurface` studio hooks**
  - Implement `StudioHostContext`, `StudioHostDelegate`, and `StudioHostRegistry` cleanly so future waves extend only their studio's delegate file.
  - Replace the inline studio `ref.listen<WorkspaceStudioMode>` transition branches (`canvas_editor_surface.dart:13016-13110`) and node-insert motion hook with calls through `StudioHostRegistry.defaultRegistry().forMode(...)`, preserving exact existing behavior and security gates (`_stackiBlocksCreation`, `_stackiInspectBlocksMutation`).

- [ ] **Step 4: Run tests to verify pass**
  Run: `flutter test --no-pub test/features/canvas/presentation/studio_host_delegate_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  Commit `refactor(wave0): extract StudioHostDelegate registry from CanvasEditorSurface`.

---

### Task 3: Document-Level CRDT Sync, Forward-Compat `unknown` Op & Protocol Gating

**Files:**
- Modify: `lib/features/collaboration/domain/crdt_primitives.dart`
- Modify: `lib/features/collaboration/domain/crdt_engine.dart`
- Modify: `lib/domain/models/collaboration.dart`
- Modify: `lib/features/collaboration/state/collaboration_session_provider.dart`
- Test: `test/features/collaboration/crdt_document_spine_test.dart`

**Interfaces:**
- Produces:
  - `CrdtOperationKind` gains: `metadataEntrySet`, `metadataEntryDelete`, `navigationEntrySet`, `navigationEntryDelete`, `tokenCollectionUpsert`, `tokenCollectionDelete`, `tokenMetaSet`, `unknown`.
  - `static const int crdtProtocolVersionV2 = 2;` advertised in collaborator presence (`CollaboratorPresence.crdtProtocolVersion`).
  - `CrdtDocumentSession` methods: `setMetadataEntry(String key, Object? value)`, `deleteMetadataEntry(String key)`, `setNavigationEntry(String key, Object? value)`, `deleteNavigationEntry(String key)`, `upsertTokenCollection(DesignTokenCollection collection)`, `deleteTokenCollection(String id)`, `setTokenMeta({String? activeMode, StackiProjectConfig? stackiProject})`, and `canEmitV2DocumentOps(Iterable<int> peerProtocolVersions)`.
  - `static const Set<String> perUserOnlyMetadataKeys = {'studio'};` and `perUserOnlyNavigationKeys = {'activePageId', 'focusMode'};`.

- [ ] **Step 1: Write failing CRDT document-spine & mixed-version tests**
  In `test/features/collaboration/crdt_document_spine_test.dart`:
  - `test_unknown_op_kind_deserializes_and_advances_clock_without_stalling_causal_buffer`: parse JSON with `"kind": "futureWave9Op"`, apply to session, follow with a dependent `nodeUpsert`, verify `nodeUpsert` applies immediately without stalling.
  - `test_mixed_version_room_gates_v2_ops`: verify `canEmitV2DocumentOps([1, 2]) == false` and `canEmitV2DocumentOps([2, 2]) == true` and `canEmitV2DocumentOps([]) == true`.
  - `test_two_peers_converge_metadata_navigation_and_rich_tokens`: sync `motionTimeline`, `devStudio`, `guides`, `pages`, `bookmarks`, `DesignTokenCollection`, `activeMode`, and `stackiProject` across 2 peers in different arrival orders; verify identical materialized `CanvasDocument`.
  - `test_large_metadata_splits_per_subkey_below_64kb_and_reassembles`: sync a >64 KB `motionTimeline` map across peers, verify every emitted op is `< 256 KB` and reassembled map equals original.
  - `test_per_user_studio_and_active_page_never_hijack_remote_view`: verify `perUserOnlyMetadataKeys` / `perUserOnlyNavigationKeys` are excluded from live remote provider hydration.

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test --no-pub test/features/collaboration/crdt_document_spine_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `CrdtOperationKind` additions, `CrdtDocumentSession` sync/reassembly, and `CollaborationSessionController` wiring**
  - Update `CrdtOperation.fromJson` to map unrecognized kinds to `CrdtOperationKind.unknown` (preserving raw wire kind for diagnostics, never throwing `FormatException`).
  - Add LWW register maps for shared `metadata`, shared `navigation`, `DesignTokenCollection`s, `activeMode`, and `stackiProject` in `CrdtDocumentSession` (including snapshot export, `_restoreState`, and `_materializeDocument`).
  - Implement deterministic subkey splitting (`<root>.<subkey>`) when serialized value exceeds 64 KB, and deterministic reassembly in `_materializeDocument()`.
  - Add `crdtProtocolVersion` (default `1` on deserialize when absent, `2` for local presence) to presence payload in `collaboration.dart` / `collaboration_session_provider.dart`, gating v2 emission on room capability.
  - Wire `CollaborationSessionController` to emit/hydrate shared metadata (`motionTimeline`, `devStudio`, `guides`, `designSystemRef`), shared navigation (`pages`, `sections`, `bookmarks`, `startViewBookmarkId`), and full `DesignTokenSet`, explicitly excluding per-user view state (`studio`, `activePageId`, `focusMode`).

- [ ] **Step 4: Run tests to verify pass**
  Run: `flutter test --no-pub test/features/collaboration/crdt_document_spine_test.dart` and existing collaboration tests (`flutter test --no-pub test/features/collaboration/`).
  Expected: PASS.

- [ ] **Step 5: Commit**
  Commit `feat(wave0): add document-level CRDT sync, unknown-op clock advance, and v2 gating`.

---

### Task 4: Per-Actor CRDT Undo/Redo Journal

**Files:**
- Create: `lib/features/collaboration/domain/crdt_actor_undo_journal.dart`
- Modify: `lib/features/collaboration/domain/crdt_engine.dart`
- Modify: `lib/features/collaboration/state/collaboration_session_provider.dart`
- Test: `test/features/collaboration/crdt_actor_undo_test.dart`

**Interfaces:**
- Consumes: Task 3 `CrdtDocumentSession` registers and dots.
- Produces:
  - `class CrdtUndoResult { final List<CrdtOperation> operations; final List<String> skippedConflictTargets; bool get hadConflicts; }`
  - `CrdtDocumentSession.beginLocalUndoGroup()` / `endLocalUndoGroup()` / `undoLocal() -> CrdtUndoResult` / `redoLocal() -> CrdtUndoResult` / `bool get canUndoLocal` / `bool get canRedoLocal`.
  - `CollaborationSessionController.undoLocalCrdt()` / `redoLocalCrdt()` (returns non-destructive conflict message if any field was skipped).

- [ ] **Step 1: Write failing per-actor undo & remote-conflict tests**
  In `test/features/collaboration/crdt_actor_undo_test.dart`:
  - `test_actor_a_undo_reverts_only_actor_a_changes_preserving_actor_b`: Actor A moves Node 1, Actor B adds Node 2 and edits Node 3; Actor A calls `undoLocal()`, syncs to Actor B; Node 1 reverts while Node 2 & Node 3 stay intact on both peers.
  - `test_actor_a_undo_skips_field_overwritten_by_newer_remote_dot`: Actor A sets Node 1 fill to red, Actor B subsequently sets Node 1 fill to blue (newer `CrdtDot`); Actor A calls `undoLocal()`; Node 1 stays blue and `result.hadConflicts == true` with Node 1 listed in `skippedConflictTargets`.
  - `test_redo_reapplies_undone_local_transaction_with_fresh_dots`: `undoLocal()` then `redoLocal()` restores Actor A's edit with strictly greater Lamport dots and converges across peers.

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test --no-pub test/features/collaboration/crdt_actor_undo_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `CrdtActorUndoJournal` and wire into `CrdtDocumentSession` + `CollaborationSessionController`**
  - Record prior local LWW state per local transaction group (capped at 100 entries) for nodes, edges, text fields, tokens, shared navigation, and shared metadata.
  - On `undoLocal()`, inspect current winning `CrdtDot` per affected `(entity, field)`: if `currentDot != recordedLocalDot`, skip reverting that specific field and add to `skippedConflictTargets`; otherwise emit compensating CRDT ops with fresh local dots.
  - Wire `CollaborationSessionController` so canvas `Cmd/Ctrl+Z` / `Cmd/Ctrl+Shift+Z` routes to `undoLocalCrdt()` / `redoLocalCrdt()` during live sessions while Drawing Studio and Motion Studio keep their studio-local undo stacks (emitting forward CRDT ops on undo).

- [ ] **Step 4: Run tests to verify pass**
  Run: `flutter test --no-pub test/features/collaboration/crdt_actor_undo_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  Commit `feat(wave0): add per-actor CRDT undo journal with remote-conflict protection`.

---

### Task 5: Single Design System Domain Model & Pull/Merge Engine

**Files:**
- Create: `lib/domain/models/workspace_design_system.dart`
- Modify: `lib/domain/models/component_payload.dart`
- Test: `test/domain/workspace_design_system_test.dart`

**Interfaces:**
- Produces:
  - `class ComponentLibrarySourceRef { final String designSystemId; final String componentId; final int syncedVersion; }` (optional serialized field `librarySourceRef` on `ComponentPayload`, backwards-compatible).
  - `class WorkspaceBrandKit { final String id; final String name; final Map<String, int> paletteArgb; final String displayFont; final String bodyFont; final String monoFont; final Map<String, DurableAssetReference> logoAssetRefs; final bool isBuiltInStarter; final DateTime updatedAt; List<DesignToken> toDesignTokens(); static List<WorkspaceBrandKit> builtInStarterKits(); }`
  - `class WorkspaceDesignSystem { final String id; final String ownerId; final String? sourceProjectId; final String name; final int version; final DesignTokenSet tokens; final List<WorkspaceBrandKit> brandKits; final String? activeBrandKitId; final ComponentLibrary components; final Map<String, List<CanvasNode>> componentMasterSubtrees; final DateTime updatedAt; }`
  - `class DesignSystemSubscription { final String designSystemId; final String name; final int syncedVersion; final DateTime syncedAt; }`
  - `class DesignSystemPullPlanner { static DesignSystemPullResult planTokenPull({required DesignTokenSet currentTokens, required List<WorkspaceDesignSystem> subscribedSystems, required Set<String> locallyOverriddenTokenIds, bool resetLocalOverrides = false}); static ComponentPullInsertion buildCachedMasterAndInstance({required WorkspaceDesignSystem system, required String componentId, required Offset position}); }`

- [ ] **Step 1: Write failing unit tests for Brand Kit starter parity, Pull merge, and component insertion**
  In `test/domain/workspace_design_system_test.dart`:
  - `test_starter_brand_kits_match_all_workspace_deck_themes`: assert every `WorkspaceDeckTheme.values` entry maps to a `WorkspaceBrandKit` whose `toDesignTokens()` produces brand color tokens.
  - `test_pull_preserves_local_overrides_unless_reset_requested`: verify pulling v2 from a subscribed library updates untouched tokens, preserves `locallyOverriddenTokenIds` when `resetLocalOverrides == false`, overwrites them when `resetLocalOverrides == true`, and applies deterministic subscription-order precedence across 2 libraries.
  - `test_cached_master_and_instance_attaches_library_source_ref`: verify inserting a cross-project component creates a local master + instance carrying `ComponentLibrarySourceRef(designSystemId, componentId, syncedVersion)` that survives JSON round-trip.

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test --no-pub test/domain/workspace_design_system_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `workspace_design_system.dart` and add optional `librarySourceRef` to `ComponentPayload`**
  - Implement all models, JSON serialization, `builtInStarterKits()`, `DesignSystemPullPlanner`, and backward-compatible `ComponentPayload.librarySourceRef`.

- [ ] **Step 4: Run tests to verify pass**
  Run: `flutter test --no-pub test/domain/workspace_design_system_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  Commit `feat(wave0): add WorkspaceDesignSystem, BrandKit, and pull-merge domain models`.

---

### Task 6: Supabase Design Systems Migration, Storage RLS & `DesignSystemRepository`

**Files:**
- Create: `supabase/migrations/20261228120000_workspace_design_systems.sql`
- Create: `lib/features/components/data/design_system_repository.dart`
- Create: `lib/features/components/state/design_system_provider.dart`
- Modify: `lib/data/remote/supabase_storage_path_resolver.dart`
- Test: `test/features/components/design_system_repository_test.dart`
- Test: `test/supabase/workspace_design_systems_migration_contract_test.dart`

**Interfaces:**
- Consumes: Task 5 `WorkspaceDesignSystem`, `WorkspaceBrandKit`, `DesignSystemSubscription`.
- Produces:
  - SQL tables `public.workspace_design_systems`, `public.project_design_system_links`, helper functions `public.can_read_design_system(uuid)` / `public.can_edit_design_system(uuid)`, RPC `public.upsert_workspace_design_system(...)`, and Storage RLS policies for `assets` bucket prefix `design-systems/<design_system_id>/...`.
  - `DesignSystemRepository` (`listAccessible()`, `publish(WorkspaceDesignSystem, {int? expectedVersion})`, `linkToProject(projectId, designSystemId)`, `unlinkFromProject(...)`, `checkUpdates(List<DesignSystemSubscription>)`) with automatic local storage fallback when offline or guest.
  - Riverpod providers: `designSystemRepositoryProvider`, `workspaceDesignSystemsProvider`, `activeBrandKitProvider`.

- [ ] **Step 1: Write failing repository + SQL migration contract tests**
  - `test/features/components/design_system_repository_test.dart`: test guest/offline local round-trip without throwing, authenticated remote publish + local cache mirror, optimistic version conflict detection, and `checkUpdates` reporting available version upgrades.
  - `test/supabase/workspace_design_systems_migration_contract_test.dart`: assert `20261228120000_workspace_design_systems.sql` enforces `revoke all` from `anon`, `public.is_non_anonymous_user()`, `(select auth.uid())`, `set search_path = public`, `2097152` payload byte cap, and `design-systems/` storage RLS rules.

- [ ] **Step 2: Run tests to verify they fail**
  Run: `flutter test --no-pub test/features/components/design_system_repository_test.dart test/supabase/workspace_design_systems_migration_contract_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Author SQL migration, update storage path resolver, and implement `DesignSystemRepository` + providers**
  - Write `supabase/migrations/20261228120000_workspace_design_systems.sql` following exact security patterns from `20261210090000_add_publishing_destinations.sql` and `20260923100000_harden_private_asset_delivery.sql`.
  - Update `SupabaseStoragePathResolver` to recognize `design-systems/<uuid>/...` storage paths cleanly.
  - Implement `DesignSystemRepository` (injectable remote client + `LocalStorageService` cache) and Riverpod providers.

- [ ] **Step 4: Run tests to verify pass**
  Run: `flutter test --no-pub test/features/components/design_system_repository_test.dart test/supabase/workspace_design_systems_migration_contract_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  Commit `feat(wave0): add workspace_design_systems migration, storage RLS, and repository`.

---

### Task 7: Shared `VideoExportWorker`, Dynamic Capability Probe & Settings UI

**Files:**
- Create: `lib/features/export/video_export_worker.dart`
- Create: `lib/features/export/video_export_worker_io.dart`
- Create: `lib/features/export/video_export_worker_web.dart`
- Create: `lib/features/export/video_export_worker_stub.dart`
- Modify: `lib/features/export/export_capabilities.dart`
- Modify: `lib/features/settings/domain/settings_models.dart`
- Modify: `lib/features/settings/presentation/settings_screen.dart`
- Test: `test/features/export/video_export_worker_test.dart`

**Interfaces:**
- Produces:
  - `enum VideoExportFormat { mp4, webm }`
  - `class VideoExportCapability { final Set<VideoExportFormat> supportedFormats; final String? encoderVersion; final String? resolvedExecutable; final String reason; bool supports(VideoExportFormat format); }`
  - `class VideoExportRequest` & `class VideoExportResult` (`bytes`, `mimeType`, `extension`, `frameCount`, `durationMs`, `cancelled`, `errorMessage`, `recommendedFallback`).
  - `abstract class VideoExportWorker { Future<VideoExportCapability> probeCapability({String? configuredFfmpegPath}); Future<VideoExportResult> exportVideo(VideoExportRequest request); }`
  - `VideoExportWorker createPlatformVideoExportWorker({String? configuredFfmpegPath})`
  - `ExportCapabilityRegistry.probeVideo({VideoExportWorker? worker, String? configuredFfmpegPath})` (preserving existing synchronous `ExportCapabilityRegistry.video` for backward compatibility while exposing live async probing).
  - Settings field `ffmpegExecutablePath` + Desktop "Test FFmpeg encoder" status row in `settings_screen.dart`.

- [ ] **Step 1: Write failing tests for FFmpeg command building, even dimensions, cancellation, and missing binary fallback**
  In `test/features/export/video_export_worker_test.dart`:
  - `test_clamps_odd_dimensions_to_even_for_yuv420p`: verify `641x361` becomes `640x360` in the FFmpeg filter/dimension spec.
  - `test_builds_mp4_and_webm_ffmpeg_args_with_optional_audio`: verify `libx264 -pix_fmt yuv420p -movflags +faststart` for MP4, `libvpx-vp9` for WebM, and `-c:a aac`/`libopus -shortest` when audio bytes provided.
  - `test_cancellation_kills_subprocess_and_returns_cancelled`: inject fake process runner, trigger `isCancelled() => true` mid-stream, assert subprocess `kill()` called and `result.cancelled == true`.
  - `test_missing_ffmpeg_returns_unavailable_with_gif_fallback_recommendation`: inject failing `MediaCodecRuntime` probe, assert `supportedFormats.isEmpty` and actionable reason mentioning Settings + GIF/PNG ZIP fallback.

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test --no-pub test/features/export/video_export_worker_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `VideoExportWorker` (IO, Web, Stub), capability probe, and Settings FFmpeg row**
  - IO impl (`video_export_worker_io.dart`): uses `MediaCodecRuntime.probe(configuredPath: ...)` + injectable process starter, streams PNG frames into `ffmpeg -f image2pipe -vcodec png -framerate <fps> -i pipe:0`, optional temp audio file muxing, cleans up temp files on finally, kills subprocess on cancel.
  - Web impl (`video_export_worker_web.dart`): probes `MediaRecorder.isTypeSupported`, decodes PNG frames via `createImageBitmap`, draws to detached `HTMLCanvasElement`, captures stream + optional `AudioContext` destination, and resolves final `Blob.arrayBuffer()` into real `Uint8List` bytes.
  - Add `ffmpegExecutablePath` to Settings models/repository and a concise Desktop-only encoder status + "Test" button in `settings_screen.dart` using `MASTER.md` primitives.

- [ ] **Step 4: Run tests to verify pass**
  Run: `flutter test --no-pub test/features/export/video_export_worker_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  Commit `feat(wave0): add shared VideoExportWorker (Desktop FFmpeg + Web MediaRecorder) and capability probe`.

---

### Task 8: Wire `MotionClipExporter` & `MotionExportDialog` to `VideoExportWorker`

**Files:**
- Modify: `lib/features/canvas/domain/motion_clip_exporter.dart`
- Modify: `lib/features/canvas/presentation/widgets/motion_export_dialog.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Test: `test/features/canvas/motion_video_export_test.dart`

**Interfaces:**
- Consumes: Task 7 `VideoExportWorker`, `VideoExportCapability`, `VideoExportFormat`.
- Produces:
  - `MotionExportFormat` gains `mp4` and `webm`.
  - `MotionClipExporter.exportVideo(...)` delegating frame rendering to `VideoExportWorker.exportVideo(...)`.
  - `MotionExportDialog` shows live probed video availability (disabling unsupported formats with tooltip + one-click fallback guidance to GIF/PNG ZIP).

- [ ] **Step 1: Write failing unit & widget tests for Motion video export & fallback UX**
  In `test/features/canvas/motion_video_export_test.dart`:
  - `test_motion_clip_exporter_streams_rendered_frames_to_video_worker`: inject fake `VideoExportWorker`, verify exact frame count, FPS, clamped dimensions, progress callback, and file save outcome.
  - `test_motion_export_dialog_disables_unavailable_video_formats_and_shows_fallback_hint`: pump `MotionExportDialog` with `supportedFormats: {VideoExportFormat.webm}` (Web profile) and `supportedFormats: {}` (Windows without FFmpeg); assert MP4/WebM chip states and clear fallback hint text.

- [ ] **Step 2: Run test to verify it fails**
  Run: `flutter test --no-pub test/features/canvas/motion_video_export_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Wire `MotionClipExporter`, `MotionExportDialog`, and `CanvasEditorSurface` export handler**
  - Add `mp4` and `webm` to `MotionExportFormat`, implement `MotionClipExporter.exportVideo`, pass probed `VideoExportCapability` into `MotionExportDialog`, and connect the export dispatch in `CanvasEditorSurface`.

- [ ] **Step 4: Run tests to verify pass**
  Run: `flutter test --no-pub test/features/canvas/motion_video_export_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  Commit `feat(wave0): wire Motion Studio export dialog to shared VideoExportWorker`.

---

### Task 9: Live `VarianMcpServer`, Modular `McpToolRegistry` & Dev Studio Integration

**Files:**
- Create: `lib/features/ai/domain/mcp_tool_registry.dart`
- Create: `lib/features/ai/data/varian_mcp_server.dart`
- Create: `lib/features/ai/data/varian_mcp_server_io.dart`
- Create: `lib/features/ai/data/varian_mcp_server_stub.dart`
- Create: `lib/features/ai/state/varian_mcp_server_provider.dart`
- Modify: `lib/features/ai/data/ai_agent_runtime_io.dart`
- Modify: `lib/features/dev_studio/domain/dev_assets_and_schemas.dart`
- Modify: `lib/features/dev_studio/presentation/dev_studio_tabs_secondary.dart`
- Test: `test/features/ai/varian_mcp_server_test.dart`
- Test: `test/features/dev_studio/dev_mcp_bridge_ui_test.dart`

**Interfaces:**
- Produces:
  - `class McpToolModule { final String id; final WorkspaceStudioMode? studioScope; final bool externalIdeVisible; final Set<String> writeToolNames; final List<AICanvasAgentToolDefinition> tools; final AIAgentCanvasToolHandler handler; }`
  - `class McpToolRegistry` with `registerModule`, `listTools({required bool externalIde, required bool allowWrites})`, `invokeTool(String name, Map<String, dynamic> args, {required bool externalIde, required bool allowWrites})`.
  - Real Dev Studio MCP module registering: `varian_canvas_inspect` (alias `inspect_ir`), `varian_canvas_export_code` (alias `export_code`), `varian_canvas_audit_selection`, `varian_canvas_export_tokens` — backed by `DevLayoutIrBuilder`, `DevRecursiveCodegen`, `DevQaA11yAuditor`, `DevTokenExporter`.
  - `VarianMcpServer` + `varianMcpServerProvider` exposing `McpServerSessionState` (`status: stopped|running|unsupportedOnWeb`, `allowExternalCanvasWrites: false`, `endpointUrl`, `maskedToken`, `registeredTools`) and actions `start()`, `stop()`, `rotateToken()`, `setAllowExternalCanvasWrites(bool)`, `buildClientConfig(DevMcpClientPreset)`.

- [ ] **Step 1: Write failing loopback server, access-policy, and Dev Studio UI tests**
  - `test/features/ai/varian_mcp_server_test.dart`:
    - Starts real loopback `VarianMcpServer`, verifies `tools/list` returns real `varian_canvas_inspect` & `varian_canvas_export_code` and **omits** `projectFileMcpTools` for external IDE sessions.
    - Invokes `varian_canvas_inspect` and `varian_canvas_export_code` over JSON-RPC HTTP with live Bearer token and asserts real IR / generated code response.
    - Invokes a canvas write tool while `allowExternalCanvasWrites == false` and asserts JSON-RPC refusal error before handler executes; enables toggle and verifies write succeeds.
    - Calls `rotateToken()`, verifies old bearer token gets `401 Unauthorized` and new token succeeds.
  - `test/features/dev_studio/dev_mcp_bridge_ui_test.dart`:
    - Verifies Dev Studio Audit/MCP tab shows stopped state by default (no hardcoded `127.0.0.1:48271`), Start/Stop/Rotate/Read-Only toggle controls, real tool list, and honest Web unsupported banner when `status == unsupportedOnWeb`.

- [ ] **Step 2: Run tests to verify they fail**
  Run: `flutter test --no-pub test/features/ai/varian_mcp_server_test.dart test/features/dev_studio/dev_mcp_bridge_ui_test.dart`
  Expected: FAIL.

- [ ] **Step 3: Implement `McpToolRegistry`, `VarianMcpServer` (IO + Stub), and wire Dev Studio UI**
  - Extract `_AIAgentMcpServer` transport cleanly into `varian_mcp_server_io.dart` (preserving all existing loopback/256 KB/Bearer/`JournalSecretStore` invariants and delegating `_AIAgentMcpServer` in `ai_agent_runtime_io.dart` to it so internal agent behavior stays 100% intact).
  - Register `devStudio` read-only tools backed by `DevLayoutIrBuilder`, `DevRecursiveCodegen`, `DevQaA11yAuditor`, and `DevTokenExporter`.
  - Update `DevAssetsAndSchemas.buildMcpClientConfig` to take live `endpointUrl` & `token` (no hardcoded `48271` placeholder) and wire `DevAuditAndMcpTabView` to `varianMcpServerProvider` with Start, Stop, Rotate Token, Read-Only / Allow Canvas Edits toggle, and Copy Config.

- [ ] **Step 4: Run tests to verify pass**
  Run: `flutter test --no-pub test/features/ai/varian_mcp_server_test.dart test/features/dev_studio/dev_mcp_bridge_ui_test.dart`
  Expected: PASS.

- [ ] **Step 5: Commit**
  Commit `feat(wave0): expose live VarianMcpServer, modular McpToolRegistry, and Dev Studio wiring`.

---

## Final Verification Gate (End of Wave 0)

- [ ] Run `dart format --output=none --set-exit-if-changed lib test tool`
- [ ] Run `flutter analyze`
- [ ] Run `flutter test --no-pub --coverage`
- [ ] Verify `git status` in main checkout is untouched and all Wave 0 commits live cleanly on `feat/wave0-shared-spine` worktree.
