# Test Suite Stabilization Report — Phase 4.1

**Run date:** 2026-12-09 (Asia/Jakarta)
**Environment:** Windows, Flutter 3.44.8 / Dart 3.12.2, Python 3.12.13
(`.venv`), Deno 2.9.6, Node/Playwright 1.65.2
**Verdict: PASS** — zero unresolved Flutter failures, zero actionable
analyzer diagnostics, Deno/worker/E2E all pass, all supported release builds
pass. Seven justified opt-in skips remain documented below.

## Baseline vs. final

| Gate | Baseline (TEST_REPORT.md) | Final (fresh runs) |
| --- | --- | --- |
| Flutter tests | 3,749 passed / 115 failed / 7 skipped | **4,070 passed / 0 failed / 7 skipped** |
| Flutter coverage | 70.87% (107,483/151,652) | **73.57% (111,671/151,785)** (+2.70 pp, no regression) |
| Analyzer | 19 warnings/info | **0 issues** |
| 3D worker | 16/16, 67% (≥60% gate) | **16/16, 67%** |
| Deno | Blocked (stale frozen lock) | **81/81 passed (frozen)** |
| Browser E2E | Missing | **1 journey + 6 guard tests passed** |
| Format | Passed | Passed (1,225 files, 0 changed after format) |
| Web / Windows / Android builds | Passed | Passed (Android APK 216.7 MB) |
| Markdown links | Passed | Passed (`AGENTS.md`, 3 unit tests) |

Reproduction note: a fresh JSON-reporter run on the current worktree before
any Phase 4.1 edits showed **27 failed / 7 skipped**, not 115. The reported
115 came from an older isolated snapshot; most remediation (UiDialog/UiTextField
migration, layout fixes, analyzer cleanup, Deno lock, E2E scaffold) already
existed uncommitted in the worktree. Phase 4.1 triaged the actual 27, then
the fixes unmasked a further 69 failures in files that had been failing in
the baseline run but passing in isolation (cross-file pollution via shared
finders/tokens is minimal; the count grew because fixed compile errors
unblocked whole files). Final full run: **0 failed**.

## Failure inventory (27 fresh + 69 unmasked = 96 resolved)

### Root-cause groups

1. **Gesture-arena double-tap deadline (12 tests).** `CanvasCommandPalette`
   tap-spawn, blueprint drag-to-size, nested-board inline editors, Math
   tap-place, comment-drag pending timer. `GestureDetector` defers tap
   recognition by the 400ms double-tap deadline when `onDoubleTap` is
   registered; `pumpAndSettle` stops short of the pending timer, so spawns
   never fired and drags collapsed to tap fallback (default sizes).
   Fix (tests): flush `pump(400ms)` after tap / after pointer-down, split
   drags into two `moveBy` steps so `onPanUpdate` sets the preview rect.
   Files: `canvas_toolbar_editor_dock_integration_test.dart`,
   `canvas_editor_surface_preview_test.dart`, `math_card_test.dart`,
   `nested_board_editor_test.dart`, `nested_board_inline_editor_test.dart`,
   `comment_attachment_drag_test.dart` (timer flush at teardown).

2. **Stale Material finders after primitive migration (~45 tests).**
   `find.byType(Dialog)` → `UiDialog`; `TextField`/`TextFormField` →
   `UiTextField` (except the seamless inline editor, which is a Material
   `TextField`); `Slider` → `UiSlider`; `ListTile` → `AppInteractiveRow`;
   bare `MaterialApp` → `testApp` (shadcn theme + AppTokens). `.last` on
   empty finders threw during mismatch description (export loading test);
   changed to plain type finders for `findsNothing` assertions.
   Files: assets, charts, capture, drawing_paper, export, governance,
   history, import, inspect, media, mermaid, onboarding, presentation,
   publishing, review, search, templates, web_viewport_zoom, and others.

3. **Legacy token constants (~10 tests).** Assertions compared against
   `AppTokens.dark/light.*` while widgets resolve shadcn-derived tokens
   via `context.appTokens`. Fix: read the live token from the element
   context; keep width/radius assertions unchanged.

4. **ShapeDecoration casts (3 tests).** Sketch swatch, variant thumbnails,
   color-picker frames. Fix: accept `BoxDecoration` or `ShapeDecoration`,
   assert thin/focus widths on the resolved shape.

5. **Missing contractual APIs (2 files failed to compile).**
   `TableMatrixEditorModal.show(context, node:, onUpdate:)` did not exist;
   added mirroring `TodoListEditorModal.show` (forwards save→onUpdate+pop,
   cancel→pop). `PollInlineEditor` did not exist; implemented the inline
   (non-dialog) poll editor with `poll-inline-question` key and live
   `onChanged` emission.

6. **Production defects found by triage (3).**
   - Frame layout guides painted twice (`_paintGridGuides` + selected-frame
     pass) → double alpha (192 vs. expected 128). Removed the duplicate
     pass and the now-dead `_paintGridGuides` method.
   - `CanvasPainter` applied `_projectedCanvasMatrix` and then
     `NodePainter` applied the ancestor projection again → projected
     children of rotated frames painted off-canvas (0 red pixels).
     Removed the CanvasPainter-side apply; pass `frameAncestors` through.
     Documented the rotated-clip column-major matrix (m[4] = −sin).
   - Chart editor inner `SizedBox(height: dialogHeight)` overflowed
     `UiDialog`'s 8px padding by 16px, pushing Save 11px past the dialog
     bottom at compact heights. Subtract `AppSpacing.md * 2`.
   - `BoardA11yDialog` crashed without an `AppTokens` extension; falls
     back to `AppTokens.dark` when absent (production always installs it).

7. **Behavior/label drift (~15 tests).** Justified by current production
   contracts, verified by reading the widgets: CodeBlock edits open the
   docked `CodeBlockEditorDialog` (no inline card editor exists);
   Notes routes are local-only (no auth redirect, commit 8691a42c);
   cluster modes nest under Smart Cluster (bare mode labels);
   map toggle reads 'Coordinates' with fields keyed directly (descendant
   finders matched nothing because the key is on the `UiTextField`);
   embedded column editor uses tooltip 'Add Card' + hint 'Add a card...';
   card rows use `ReorderableDragStartListener` grip in embedded mode;
   shape tool label is 'Shape (R)'; Audio `isLooping`/`playbackSpeed`
   persist (only `isPlaying`/paths are runtime-only); web bootstrap
   scripts load from `app_shell.js` in zoom-before-bootstrap order;
   Windows embed shows live WebView2 loading instead of the reader
   fallback; search semantics label appears twice (dialog + field);
   template grid second row scrolls below the fold; export `.last` on
   empty finder; chart scroll ballistic settle before measuring.

8. **Golden drift (12 baselines regenerated).** Auth/home cards lost
   resting shadows (Hairline-First rule in DESIGN.md: `UiSurface` is flat
   at rest); canvas edge-midpoint handles removed in favor of corner-only
   handles; creative-studio smoke flipped dark-blueprint → light theme;
   mask editor dropdown lost its chevron glyph. Each diff was visually
   reviewed (testImage vs. master) before `--update-goldens`. No golden
   test was deleted or weakened; pixel comparisons still run at 0%
   tolerance via `matchesGoldenFile`.

9. **Manifest drift (1 test).** `tool/comfyui_video_bridge/workflow_api.json`
   changed (4,521 → 4,307 bytes) without updating
   `lib/features/ai/data/comfy_ui_setup_contract.dart` (already updated in
   worktree) or `setup_manifest.json` (stale). Synced the JSON manifest
   size/SHA to the asset; SHA-256 verified against the bundled file.

### Changed production files (Phase 4.1 edits)

- `lib/features/canvas/presentation/painters/canvas_painter.dart` —
  de-duplicated guide painting; removed double projection apply; passes
  `frameAncestors` to `NodePainter`; documents rotated-clip matrix.
- `lib/features/canvas/presentation/widgets/table_matrix_editor_modal.dart` —
  added `TableMatrixEditorModal.show(...)` dialog forwarder.
- `lib/features/canvas/presentation/widgets/sprint34_node_editors.dart` —
  implemented `PollInlineEditor`.
- `lib/features/canvas/presentation/widgets/board_a11y_dialog.dart` —
  token fallback when no AppTheme extension is installed.
- `lib/features/charts/presentation/chart_data_editor_dialog.dart` —
  inner height fits within UiDialog padding.
- `tool/comfyui_video_bridge/setup_manifest.json` — synced pinned size/SHA.
- `deno.lock`, `.github/workflows/quality.yml` — reviewed lock update
  (JSR `@supabase/supabase-js@2.112.3` + npm 2.112.3; 2.116.0 retained),
  frozen enforcement kept, `--allow-env=SUPABASE_URL` added, `browser-e2e`
  CI job added. (These, the `e2e/` tree, landing/canvas-surface work, and
  notes local-only mode pre-existed in the worktree and were verified,
  not authored, by Phase 4.1.)

All other `lib/` diffs vs. HEAD pre-date Phase 4.1 (landing redesign,
canvas surface dock/editor work, inspector additions, theme token,
`UiEmptyState` scroll fix, `UiCheckbox.hitTargetSize`, `showUiDialog`
keyboard inset handling, notes repository accessors). No Phase 4.1 change
alters public behavior beyond the four fixes above.

## Skipped tests (7 by default; 3 now executable on demand)

Follow-up run (same day) executed every automatable case:

| Test | Guard | Disposition |
| --- | --- | --- |
| OpenCode ACP smoke | `--dart-define=VARIAN_RUN_LOCAL_AGENT_SMOKE=1` | **Passes** (re-verified). |
| Hermes ACP smoke | same define | **Passes** (`--timeout 180s`). Root cause was test teardown, not the app: Hermes' host multiplexer parks the profile and holds `gateway.lock` open until its ~30s rescan. Teardown now bounds `dispose()` to 10s and poll-deletes lock+dir (18×2s), leaving the disposable dir behind only if the handle is still held. Stale-lock refusal kept for genuinely live dedicated gateways. |
| Supabase Storage integration ×1 | `ASSET_LIBRARY_INTEGRATION=1` + local `SUPABASE_URL`/`SUPABASE_SERVICE_ROLE_KEY` (from `supabase status -o env`, unquoted) | **Passes** against the local stack (re-verified). |
| Media decoder matrix ×4 (mp3/ogg/m4a/WAV) | native codecs / Chrome | Native probe **executed and passes** on Windows via `flutter run -d windows tool/media_decoder_runtime_probe.dart` (mp3/m4a/wav passed; ogg `unsupported` expected on Windows). `dart run` crashes in the VM FFI transformer — use `flutter run`. Web probe built (`flutter build web -t tool/media_decoder_web_probe.dart`) but could not be driven headlessly here: the app shell only boots Flutter off-root (`/probe` path) and Playwright semantics snapshots showed only the public shell. The `flutter test` cases themselves stay skipped by design (unit tests never register native plugins); coverage of the same fixtures comes from the probes. |

Default `flutter test` still reports 7 skipped because 3 cases are
opt-in-by-design (live local tools / live services) and 4 need a real
platform. Enabling commands:

```powershell
flutter test --no-pub --dart-define=VARIAN_RUN_LOCAL_AGENT_SMOKE=1 --timeout 180s test/features/ai/ai_agent_live_provider_smoke_test.dart
$env:ASSET_LIBRARY_INTEGRATION='1'; $env:SUPABASE_URL='http://127.0.0.1:54331'; $env:SUPABASE_SERVICE_ROLE_KEY='<local service_role dari supabase status -o env>'
flutter test --no-pub test/supabase/asset_library_storage_integration_test.dart
flutter run -d windows tool/media_decoder_runtime_probe.dart
```

Zero unjustified skips. No test was skipped by Phase 4.1 edits.

## Fresh verification evidence (2026-12-09)

```text
dart format --output=none --set-exit-if-changed lib test tool   # 1225 files, 0 changed
flutter analyze --no-pub                                        # No issues found!
flutter test --no-pub --coverage --reporter=compact             # +4070 ~7 All other tests passed!
  coverage/lcov.info                                            # 111671/151785 = 73.57%, 600 files
.venv\Scripts\python.exe -m coverage run --source=tool.ai_3d_worker -m unittest tool.ai_3d_worker.test_worker
                                                                # Ran 16 tests OK; report TOTAL 67% (fail-under=60 pass)
deno test --frozen --lock=deno.lock --allow-env=FAL_KEY --allow-env=FAL_3D_MODEL \
  --allow-env=ALLOWED_ORIGINS --allow-env=BUF_BIGINT_DISABLE --allow-env=SUPABASE_URL supabase/functions
                                                                # ok | 81 passed | 0 failed
npm run test:e2e --prefix e2e                                  # 6 guard tests pass; 1 journey passed (28.7s)
python tool/check_markdown_links.py AGENTS.md                   # Checked 1 document(s)
python -m unittest tool.test_check_markdown_links               # Ran 3 tests OK
flutter build web --release --no-pub                            # Built build\web (107.0s)
flutter build windows --release --no-pub                        # Built varian.exe (102.7s)
flutter build apk --release --no-pub                            # Built app-release.apk 216.7MB (150.8s)
```

Coverage comparison: 70.87% → 73.57% (+4,188 covered lines; denominator
grew by 133 lines from the new `PollInlineEditor`/`show` surfaces). No
regression. Worker coverage unchanged at 67% (Blender modules remain 0%;
demo-provider tests only — pre-existing limitation, not a regression).

## Remaining limitations

- Hermes smoke teardown now passes with bounded dispose + poll-delete
  (see Skipped tests). The underlying Hermes multiplexer still holds
  `gateway.lock` for ~30s after disconnect; affected machine state only.
- Media decoder `flutter test` cases stay skipped by design; equivalent
  fixture coverage comes from the native Windows probe (passing) and,
  when driven manually, the Chrome web probe.
- Android APK is 216.7 MB and six plugins still apply the legacy Kotlin
  Gradle Plugin (build warnings only; pre-existing, unchanged).
- Web/Android builds warn on the missing `CupertinoIcons` font family
  (pre-existing; builds succeed).
- iOS compilation and real-device runtime checks were unavailable on this
  Windows host.
- `gitleaks` is not installed locally; the CI `secrets` job covers it.

## Verdict

**PASS.** Acceptance criteria met: zero unresolved Flutter failures, zero
unjustified skips (7 justified opt-in/platform skips documented; 1 restored
and passing), zero analyzer diagnostics, 81/81 Deno (frozen), 16/16 worker,
critical E2E journey passing, no coverage regression (70.87% → 73.57%), and
Web/Windows/Android release builds passing with existing functionality and
design preserved.
