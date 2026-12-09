# Comprehensive Test Suite Stabilization Plan

> **Execution:** systematic-debugging, test-driven-development, writing-plans,
> executing-plans, requesting-code-review, verification-before-completion.

**Goal:** Resolve the Phase 4.1 baseline (Flutter 3,749 passed / 115 failed /
7 skipped, 70.87% coverage, 19 analyzer items, blocked Deno, missing E2E) to
zero unresolved failures without weakening assertions, deleting tests, or
bypassing frozen checks.

**Architecture:** Fix at existing feature/test boundaries. Classify each
failure before editing. Production fixes only where a reproduced defect is
proven; test-contract updates only where the rendered primitive or documented
behavior changed. Local Supabase + disposable accounts for E2E; frozen Deno
lock retained in CI.

**Tech Stack:** Flutter 3.44.8 / Dart 3.12.2, Python 3.12 (.venv), Deno 2.9.6,
Supabase CLI local stack, Playwright/Chromium, GitHub Actions quality workflow.

**Spec:** `TEST_REPORT.md` (prior QA run), `AUDIT_REPORT.md`,
`REMEDIATION_PLAN.md`, `VERIFICATION_REPORT.md`, `AGENTS.md`.

## Global Constraints

- No test deletion, assertion weakening, unjustified skips, frozen-check
  bypass, production data/infrastructure changes, or unrelated redesigns.
- Preserve feature/data/domain boundaries, Riverpod/routing patterns, design
  system (`AppTokens`/`AppSpacing`/`AppRadius`/`AppMotion`), and UI/UX.
- Reproduce before fixing; focused test file after each batch; fresh full
  verification at the end. No green claim from partial runs.

## Execution Tasks

### Task 1: Reproduce and classify the baseline — DONE

- [x] Fresh JSON-reporter full run on the current worktree: **27 failed /
      7 skipped / 4,422 done** (vs. reported 115 — the worktree already
      contained most remediation; the stale count came from an older
      isolated snapshot). Inventory grouped by signature:
      - Gesture-arena/double-tap deadline (tap spawns, drag-to-size, nested
        inline editors, comment drag pending timer).
      - Stale Material finders (`Dialog`, `TextField`, `TextFormField`,
        `Slider`, `ListTile`, bare `MaterialApp` without shadcn theme)
        after the `UiDialog`/`UiTextField`/`UiSlider` migration.
      - Legacy token constants (`AppTokens.dark/light`) vs. live
        shadcn-derived `context.appTokens`.
      - ShapeDecoration vs. BoxDecoration casts.
      - Missing APIs the tests contractually require
        (`TableMatrixEditorModal.show`, `PollInlineEditor`).
      - Golden drift (auth/home shadows, canvas edge-midpoint handles,
        creative-studio theme, mask-editor dropdown chevron).
      - Production double-paint (frame layout guides) and double-transform
        (projected frame children) defects found during triage.
      - Manifest drift (ComfyUI workflow size/SHA), route-guard change
        (local-only Notes), web bootstrap move (`app_shell.js`).
- [x] Fresh `flutter analyze`: initially 0 issues (worktree already fixed
      the 19 baseline items); subsequent edits kept it at 0 after removing
      5 unused imports introduced by test harness changes.

### Task 2: Analyzer diagnostics — DONE

- [x] Verified 0 issues fresh; removed 5 unused imports created by harness
      migrations. No suppressions added.

### Task 3: Shared widget / compact-layout clusters — DONE

- [x] Migrated stale finders across ~45 test files to the actual primitives
      (`UiDialog`, `UiTextField`, `UiSlider`, `AppInteractiveRow`,
      `testApp` harness) while preserving bounds/labels/behavior assertions.
- [x] Replaced legacy-token assertions with live `context.appTokens` reads.
- [x] Guarded decoration casts for `ShapeDecoration`.
- [x] Regenerated 12 golden baselines after visual diff review (see report).

### Task 4: Canvas / business-logic failures — DONE

- [x] Double-tap deadline flushes in canvas spawn/drag/nested tests.
- [x] Restored `TableMatrixEditorModal.show(...)` (TodoList-pattern dialog
      forwarder) and implemented `PollInlineEditor`.
- [x] Fixed chart-dialog inner-height overflow (16px) in production.
- [x] Fixed frame-guide double-paint and projected-child double-transform
      in `CanvasPainter`; documented the rotated-clip matrix.

### Task 5: Deno lock — DONE

- [x] Reproduced frozen failure, reviewed lock diff (adds JSR
      `@supabase/supabase-js@2.112.3` + npm 2.112.3 packages; 2.116.0
      entries retained; no unintended major upgrades), retained `--frozen`
      in CI, added `--allow-env=SUPABASE_URL`. Frozen suite: **81/81 pass**.

### Task 6: Skipped / flaky — DONE

- [x] Local agent smoke (2): OpenCode passes with
      `--dart-define=VARIAN_RUN_LOCAL_AGENT_SMOKE=1`; Hermes times out in
      teardown because its gateway subprocess outlives `runtime.dispose()`
      and retains a lock (orphan PIDs stopped and profiles cleaned).
      Retained as justified opt-in skip with the concrete defect recorded.
- [x] Media decoder matrix (4): requires a real platform (native codecs /
      Chrome probe); retained with named guard + probe commands.
- [x] Storage integration (1): **restored and passing** against the local
      Supabase stack with `ASSET_LIBRARY_INTEGRATION=1` + local
      `API_URL`/`SERVICE_ROLE_KEY` from `supabase status -o env`.

### Task 7: Browser E2E — DONE

- [x] Playwright runner in `e2e/` (local Supabase only, loopback guard,
      Mailpit confirmation, project create/rename, canvas Math edit, save,
      reload persistence, injected REST outage recovery). CI job
      `browser-e2e` in `.github/workflows/quality.yml`. Fresh run:
      **1 journey + 6 guard tests pass**.

### Task 8: Coverage + full verification — DONE

- [x] Flutter coverage 70.87% → **73.57%** (111,671/151,785 lines).
      New production surfaces (`PollInlineEditor`, `TableMatrixEditorModal.show`)
      are exercised by the existing suites that previously failed to compile.
- [x] Fresh complete verification (see TEST_STABILIZATION_REPORT.md):
      analyze 0, Flutter tests 4,070 passed / 0 failed / 7 skipped,
      worker 16/16 at 67% (≥60% gate), Deno 81/81 frozen, E2E pass,
      format pass, markdown links pass, Web/Windows/Android builds pass.

## Worktree note

Branch `feat/sprint1-miro-canvas-ergonomics` carried extensive pre-existing
user work (landing redesign, canvas surface edits, notes local-only mode,
Deno lock, E2E scaffold). Phase 4.1 changes are layered on that diff and
remain reviewable as a scoped worktree diff; nothing was staged or committed.
