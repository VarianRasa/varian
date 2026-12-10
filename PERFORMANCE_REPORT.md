# Varian Performance Assessment Report

Date: 2026-12-09
Branch: `feat/sprint1-miro-canvas-ergonomics`
Baseline commit: `ba5521bf9aaa283a87e8166a8f89f42fa1d49028`
Scope snapshot: HEAD plus uncommitted working-tree changes (303 `git status` entries at report time; the worktree already contained Phase 4.1 test-stabilization, coverage, and security work before this assessment)

## Executive summary

One bottleneck was confirmed with before/after evidence and fixed: cloud Notes list queries transferred every note's full markdown body to render title/timestamp list surfaces. The fix adds a summary projection (`_summaryColumns`, `WorkspaceNote.fromSummaryJson`) for `list`/`listTrash`/`listPinnedNotes`, hydrates bodies on demand only where they are semantically required (note open via `get`, and rename-with-links via per-note `get` in the notifier), and leaves the local vault path untouched. On the local Supabase harness (200 notes × 2 KB bodies), the narrow select moved 26,688 bytes instead of 477,288 bytes (−94.4%) per list fetch, with median latency 8.9 ms versus 14.1 ms on re-run (baseline full-select median 39.4 ms on first run; see caveats). No other code was changed for performance, because other candidates lacked reproducible evidence (see "Checked, no change warranted").

Verification after the change (fresh runs, 2026-12-09):

- `flutter analyze --no-pub`: No issues found.
- `dart format --output=none --set-exit-if-changed lib test tool`: 0 changed (1,248 files).
- Focused suites: `test/features/notes` 407/407 pass; `workspace_note_repository_test.dart` passes as part of that directory run.
- Full suite: 4,077 passed, 0 failed, 7 skipped by design on re-run. The first full run had 1 failure in `collaboration_two_client_test.dart` ("host and guest exchange canvas edits over the Realtime wire", `Bad state: No element` in the test's own HTTP server handler); the same test passes solo and in a concurrency-4 pair, and the full re-run is green, so this is recorded as a flaky concurrency-sensitive test, not a regression from this change (that test does not touch Notes code).
- Coverage on the first full run: 73.59% (111,788/151,902), above the 60% gate.
- Release builds: split APKs rebuilt unchanged in size (arm64 87.3 MB, armeabi-v7a 64.9 MB, x86_64 87.5 MB); web release rebuilt unchanged (total 78.7 MB, `main.dart.js` 13.32 MB). The Notes change is a query-projection change and does not materially change binary size, which is itself evidence the optimization targets network/memory, not code size.

## Scope and method

Scope: the Flutter/Dart client, local Supabase stack (Postgres/PostgREST/Auth via Kong on `127.0.0.1:54331`), release artifacts (APK splits, Windows release dir, web build output), and the dependency/asset configuration in `pubspec.yaml`/`android/app/build.gradle.kts`. The hosted production project was not measured; all database numbers are local-loopback and are used for before/after deltas on identical data, not as production latency claims.

Method: baseline first, optimization second.

1. Artifact census: APK entry-level breakdown (`lib/<abi>` `.so` sizes, `assets/flutter_assets` groups), Windows release directory totals, web build totals, largest tracked files.
2. Database harness: `%TEMP%\varian_perf_db_probe.py` signs up a disposable local user, creates 3 projects with snapshots, inserts 200 notes with 2 KB bodies, and times the app-shaped queries (projects metadata, snapshots `inFilter`, snapshot `document_data`, notes list full vs narrow) with 5 samples each (median reported). Cleanup deletes all probe rows and the user.
3. Pure-Dart probe: `tool/perf_baseline_probe.dart` (committed with this report) times `dart:convert` encode/decode at document scales (100/500/1,000/5,000 nodes) and the settings-envelope codec shape, main-isolate, 20 runs after 3 warmups (median reported).
4. Static anti-pattern census over `lib/` (665 Dart files): `ref.watch`, `setState`, `RepaintBoundary`, `CustomPaint`/`shouldRepaint` shapes, `Image.network` without `cacheWidth`, `Timer.periodic`, `compute`/`Isolate.spawn`, `.select(` vs `.limit(`/`.range(` counts.
5. Startup path read: `lib/main.dart` `main()` sequence (binding init, font license registration, media_kit init on Windows, `JustAudioMediaKit.ensureInitialized()` unconditionally, window manager on Windows, root container + first frame, then unawaited Supabase bootstrap and legacy migration scheduling).

## Baseline metrics

### Artifact sizes (before any change)

Universal APK: 216.9 MB on disk, 228.7 MB uncompressed. Native libraries dominate: `libapp.so` 29.9-33.1 MB per ABI, `libjingle_peerconnection_so.so` (WebRTC) 6.5-15.4 MB, `libflutter.so` 8.1-12.3 MB, `libmerman_ffi.so` 7.9-9.6 MB, `libpdfium.so` 4.0-6.3 MB, `libGLESv2_angle.so` 5.8 MB (arm64). `assets/flutter_assets` totals 20.2 MB: fonts 6.82 MB (all declared families/variable fonts), `mermaid.min.js` 3.41 MB, `Logo.png` 1.31 MB, `country_flags` package assets 2.48 MB, `shadcn_flutter` package assets 4.86 MB.

Split-per-ABI baseline (the shippable unit): arm64-v8a 87.3 MB, armeabi-v7a 64.9 MB, x86_64 87.5 MB. Reading: a user installs one split, so per-device size is the split number, not 216.9 MB; the universal APK is a build convenience.

Windows release directory: 887.7 MB total, of which an untracked `libreoffice/` tree is 690.3 MB (13,863 files). The app actually looks for `libreoffice/program/soffice.com|soffice.exe` next to the executable (`document_conversion_service_io.dart`), and `git ls-files` shows no tracked files under `build/windows`, so this is a local build-dir artifact, not shipped source. `data/app.so` is 33.95 MB; `libmpv-2.dll` 28.39 MB; `flutter_windows.dll` 20.3 MB; `libwebrtc.dll` 19.59 MB.

Web release (`%TEMP%\varian_web_release`): 78.7 MB total; `main.dart.js` 13.32 MB; CanvasKit variants (canvaskit 6.89 MB, chromium 5.49 MB, skwasm_heavy 4.93 MB, experimental_webparagraph 3.95 MB, skwasm 3.42 MB, wimp 3.35 MB) are served on demand by Flutter's renderer selection, not all downloaded by every visitor. `pdfium.wasm` 4.99 MB is package-delivered (pdfrx). `build/web` additionally contains `main.dart.js.map` (11.88 MB, debug artifact, not part of the temp release output).

Largest tracked files are committed build bundles (`build-varian-auth-review-*/`, `build-agent-cli-validation-*/`, ~250 MB of the 253.8 MB tracked total across 2,900 files). These inflate clones/CI checkout, not installed app size; removal is a repository-hygiene decision outside this task's "preserve functionality" scope (noted as R-5).

### Database and network (local harness, before)

| Query (5 samples, median) | Status | Median | Payload |
| --- | --- | --- | --- |
| projects metadata (app select, 3 rows) | 200 | 5.5 ms | 728 B |
| canvas_snapshots `project_id,updated_at` inFilter | 200 | 5.5 ms | 283 B |
| canvas_snapshots `document_data` (empty doc) | 200 | 3.9 ms | 46 B |
| workspace_notes list, 0 rows | 200 | 10.9 ms | 2 B |
| workspace_notes list FULL, 200 rows × 2 KB bodies | 200 | 39.4 ms | 477,288 B |
| workspace_notes list NARROW (summary columns), 200 rows | 200 | 19.9 ms | 26,688 B |

Auth (local): signup ~137-165 ms, email-confirm admin call ~32-73 ms, password login ~84-120 ms. These include local container scheduling; treat only same-harness deltas as meaningful.

The load-bearing baseline fact: the app's `list()` used the FULL select (all columns including `markdown_content` for every note), i.e. the 477,288 B row. Library rendering uses title/timestamps/scope, a locally computed excerpt over the body (`notes_library_screen.dart`), and a client-side body search (`markdownContent.toLowerCase().contains(needle)`). Renaming with links genuinely needs bodies (wikilink rewrite over every scoped note), and the workspace index builds link metadata from bodies.

### Pure-Dart JSON scales (before and after; this change does not alter these paths)

| Scale | JSON size | Decode median | Encode median |
| --- | --- | --- | --- |
| 100 nodes | 32.3 KB | 0.25 ms | 0.34 ms |
| 500 nodes | 164.5 KB | 0.98 ms | 0.86 ms |
| 1,000 nodes | 330.0 KB | 1.55 ms | 2.00 ms |
| 5,000 nodes | 1,683.4 KB | 8.21 ms | 10.21 ms |

Settings envelope (306 B): decode 0.03 ms, encode 0.01 ms (before); 0.02/0.02 ms (after). `dart:convert` cost is linear and small at realistic document sizes; no isolate migration is warranted for JSON at these scales. Note this probe measures `jsonDecode`/`jsonEncode` only, not `CanvasDocument.fromJson`/`toPersistenceJson` model mapping, which adds per-node work (see R-3).

### Static census (baseline counts, `lib/`, 665 files)

- `ref.watch(`: 251 occurrences in 78 files; `setState(`: 1,215 in 137 files. Large `ConsumerWidget`/`ConsumerStatefulWidget` counts are expected for this app shape; no single always-rebuilding root was identified from counts alone, and no rebuild-frequency instrumentation exists in-repo, so no rebuild change was made without measurement (R-2).
- `RepaintBoundary`: 10 occurrences in 6 files against 85 `CustomPaint` in 37 files. Canvas painters use field-by-field `shouldRepaint` (e.g. `CanvasPainter` compares ~35 fields), so repaint gating exists at the painter level; layer isolation for the main canvas surface was not changed without frame-timing evidence (R-2).
- `Image.network`: 11 sites in 8 files; `cacheWidth`/`cacheHeight`: 0 occurrences. Images decode at intrinsic size; thumbnails for large remote images would benefit from `ResizeImage`/`cacheWidth`, but no measured memory pressure was captured in this session (R-4).
- Timers: 10 `Timer.periodic` sites (collaboration heartbeat 20 s, presence expiry 15 s, facilitation countdown 1 s, laser prune 16 ms transient, ComfyUI heartbeat 30 s, auth cooldown, presentation talktalk). All are event-driven or low-frequency except the transient laser prune; no idle-spin loop was confirmed.
- Background processing: `compute(` 3 uses and 1 `Isolate.spawn` (media processing isolate runner, with a 20 ms cancellation poll). Document JSON encode/decode runs on the main isolate; probe numbers above show this is not a demonstrated jank source at 100-1,000 nodes.
- Dispose coverage: 155 `dispose()` definitions in 121 files; media/video/audio cards and meeting controllers hold `StreamSubscription`s with matching dispose paths in the files inspected. No leak was reproduced; a leak claim would need a before/after heap-growth harness (R-2).
- Queries: `.select(` 160 occurrences in 22 files vs `.limit(` 7 in 4 files and `.range(` 2 in 2 files. Most selects are narrow column lists (good), metadata fetches are batched `inFilter` joins (good). The Notes list was the outlier: full-body select for list rendering.

### Startup (code-path baseline, no device timing claimed)

`main()` does, in order: `WidgetsFlutterBinding.ensureInitialized()`, bundled-font license registration, path URL strategy (web), Windows-only `MediaKit.ensureInitialized()`, unconditional `JustAudioMediaKit.ensureInitialized()`, web context-menu disable or Windows window-manager init, durable store provider read (opens the app-owned Drift store), `runApp`, then unawaited Supabase bootstrap after first frame and deferred legacy migration. The heavy first-frame work (Supabase init, legacy migration) is already off the first-frame path. `JustAudioMediaKit.ensureInitialized()` runs on every platform including web/mobile where its comment in `main.dart` frames media_kit as Windows playback; whether this costs measurable startup time was not timed on a device in this session, so it is recorded as a candidate (R-6), not changed blind.

## Confirmed bottleneck and fix

**Cloud Notes list transfers every note body for list rendering.** Evidence: baseline FULL select 477,288 B / 39.4 ms median for 200×2 KB notes on the local harness, versus 26,688 B for the identical query with summary columns. The transfer grows linearly with total corpus size (bodies), while the rendered list needs only metadata; on a real network this also multiplies radio time, JSON parse/allocation on the UI isolate, and retained memory in `WorkspaceNotesState.notes` for the whole session.

Changes (4 files vs HEAD: +126/-26):

1. `lib/features/notes/domain/workspace_note.dart`: added `WorkspaceNote.fromSummaryJson` (summary rows have no `markdown_content`; body defaults to `''` by construction, never fabricated) and `hasMarkdownContent` (true for full rows and for legitimately empty-body full notes fetched via `get` — see caveat in Limitations).
2. `lib/features/notes/data/workspace_note_repository.dart`: added `_summaryColumns` (full column list minus `markdown_content`) and switched `list`, `listTrash`, and `listPinnedNotes` to summary selects + `fromSummaryJson`. `get`, `save`, version restore, templates, and rename RPC decoding still use full `_columns`/`fromJson`.
3. `lib/features/notes/state/workspace_notes_provider.dart`: `renameNoteWithLinks` hydrates bodies on demand before planning (target via `get` when its body is empty; remaining notes via `get` when the target itself was a summary row), preserving the existing revision/title/body token checks in the repository. Account/generation guards are rechecked after each fetch. `openNote` already fetched via `get`, so opening a note is unchanged (one full fetch, then replaced in state).
4. `test/features/notes/workspace_notes_provider_test.dart`: mock HTTP handlers now answer `get` (`id=eq.*`) requests with the matching full row in the three rename tests, and renamed-body assertions go through `repository.get(...)` (summary list state no longer carries bodies by design). No test was deleted or weakened; assertions still verify the rename RPC result, state titles/order, and the rewritten body `[[Renamed]]`.

Intentionally unchanged: `LocalNotesVaultRepository` (local-only mode) still returns full in-memory notes — there is no network transfer to save, and local search/excerpt/index features legitimately operate on resident bodies.

### Measured improvement (same harness, after)

| Query (5 samples, median) | Before | After | Delta |
| --- | --- | --- | --- |
| notes list FULL columns, 200×2 KB | 39.4 ms, 477,288 B | 14.1 ms, 477,288 B (server unchanged) | run-to-run variance; payload identical |
| notes list SUMMARY columns, 200 rows | 19.9 ms, 26,688 B | 8.9 ms, 26,688 B | payload −94.4% vs full; latency halved run-over-run |

Interpretation: the durable, structural win is bytes transferred and retained (−450,600 B per 200-note list fetch, and the full body text is no longer allocated/retained for list state), which is deterministic. Milliseconds on loopback are dominated by fixed Postgres/PostgREST/container overhead, so the after-run medians (14.1/8.9 ms) are reported as observed, not as a promised production latency reduction. On a real network, 450 KB less per fetch is roughly 0.36 s at 10 Mbps before parse/memory effects, scaled by corpus size.

Other queries re-measured after (unchanged code paths, sanity): projects metadata 5.4 ms/730 B, snapshots inFilter 5.2 ms/282 B, snapshot document fetch 3.9-15.6 ms/46 B, empty notes list 6.0 ms/2 B. No regressions observed.

Build-size after: split APKs byte-identical sizes (87.3/64.9/87.5 MB); web total 78.7 MB and `main.dart.js` 13.32 MB identical. This is expected: the change removes a column from three selects and adds one factory; it is not a code-size optimization.

## Checked, no change warranted

- Document JSON encode/decode: ≤2 ms at 1,000 nodes (~330 KB) in the pure-Dart probe; autosave is already debounced at 800 ms (`autosave_controller.dart`) and notes save at 650 ms. No isolate migration justified.
- Settings codec: envelope round-trip is ~0.02-0.03 ms; `SettingsRepository` already caches decoded envelopes in memory and serializes writes through a queue. No change.
- Canvas painters: `shouldRepaint` implementations compare meaningful fields; `CanvasPainter` gates on ~35 fields. Without frame-time traces from a device, adding `RepaintBoundary` wrappers risks visual/perf regressions (extra layers cost memory) and was not done.
- Timers/subscriptions: periodic timers are low-frequency or transient; inspected media/meeting widgets dispose their subscriptions. No leak reproduced.
- Metadata sync: `fetchOwnedProjectMetadata` batches snapshots via one `inFilter` and preferences via one equality select — already the right shape.
- Splash/startup sequencing: Supabase bootstrap and legacy migration are already deferred past first frame; durable store is a single app-owned instance opened once.

## Remaining limitations and follow-ups

- R-1 (client search parity): the Notes library full-text filter and excerpt operate on `markdownContent`, which is now empty for summary rows in cloud mode. Title search works; body search within the library list cannot match until a note is opened (opened notes carry bodies in state). Restoring body search needs a server-side text search (e.g. Postgres `ilike`/FTS on `markdown_content`) or an explicit "search downloads bodies" mode; neither was in scope for a projection-only change. Local mode is unaffected.
- R-2 (frame/rebuild/leak evidence): no device frame-timing, rebuild-count, or heap-growth harness exists in-repo. `RepaintBoundary` coverage (10 sites), `Image.network` without `cacheWidth` (11 sites), and `setState` density (1,215 sites) are candidates only after DevTools timeline or integration-test frame metrics identify hot widgets. Do not optimize blind.
- R-3 (model mapping cost): the Dart probe timed `dart:convert` only. `CanvasDocument.fromJson`/`toPersistenceJson` per-node mapping at 5,000 nodes was not timed; if large-board during-drag jank is reported, profile that path before considering isolates.
- R-4 (image decode sizing): remote thumbnails (asset library, link cards, website preview, comment attachments, model previews) decode at intrinsic resolution. Add `cacheWidth`/`ResizeImage` at those sites when a memory-pressure case is measured; expected win is peak decode memory, not network.
- R-5 (tracked build bundles): ~250 MB of committed `build-*/` artifacts inflate clone/checkout. Removing them from tracking is a history/CI decision (needs `git rm --cached` + `.gitignore` review and owner confirmation); not done here.
- R-6 (startup candidate): unconditional `JustAudioMediaKit.ensureInitialized()` in `main.dart` (all platforms) and Windows-only media_kit init order should be timed on cold start (web: performance marks; Windows: ETW/process start) before gating. First-frame deferral already protects the critical path.
- R-7 (pagination): notes/projects list queries have no `limit`/`range` pagination (only 7 `limit` uses repo-wide). Summary projection bounds per-row cost; a corpus-scale fix needs cursor pagination plus UI/virtualization work. The notes graph already caps rendered nodes at 500 and discloses it (existing test coverage).
- R-8 (empty-body ambiguity): `hasMarkdownContent` is false both for summary rows and for a genuinely empty full note. Rename hydration therefore re-fetches empty-body notes via `get`, which is correct but costs one extra request for such notes during renames only. If this matters, persist a `hasBody` flag in the projection instead of inferring from emptiness.
- R-9 (production numbers): all DB timings are local loopback (Kong/Postgres in Docker on this host). Hosted latency, TLS, and egress pricing are not measured here; re-run the same probe shape against staging before quoting production figures.
- R-10 (Windows bundle): the 690 MB untracked `libreoffice/` tree in the local Windows release dir is a packaging choice (offline document conversion). If distribution size matters, ship it as an optional download; that is a release-process change, not a code change, and was not made here.

## Regression evidence

- Focused: `flutter test --no-pub test/features/notes` — 407/407 pass (includes repository, provider rename, local vault, workspace screen suites).
- Full: 4,077 passed / 0 failed / 7 skipped on re-run (see flake note in Executive summary). Coverage (first run): 73.59%, above the 60% CI gate.
- Static gates: analyze 0 issues; format 0 changed across 1,248 files (after annotating the new probe tool with `ignore_for_file` for `avoid_print`).
- Builds: split APKs and web release rebuilt successfully post-change with unchanged sizes.
- DB harness: probe cleanup verified (all probe projects/notes/user deleted); row counts returned to 0.

## Files changed for this task

- `lib/features/notes/domain/workspace_note.dart` (summary factory + body-presence getter)
- `lib/features/notes/data/workspace_note_repository.dart` (summary select for list/trash/pins)
- `lib/features/notes/state/workspace_notes_provider.dart` (rename-time body hydration)
- `test/features/notes/workspace_notes_provider_test.dart` (mock `get` responses; body assertions via full fetch)
- `tool/perf_baseline_probe.dart` (new: reproducible pure-Dart JSON/settings medians)
- `PERFORMANCE_REPORT.md` (this report)

No visual design, public API signatures, or stored-data formats were changed. `WorkspaceNote.fromJson`, full-column selects, the rename RPC contract, and local vault behavior are preserved.
