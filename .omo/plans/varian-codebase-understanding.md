# Read-only plan-review mirror

Review mirror of canonical plan `.omo/plans/varian-codebase-understanding.md`. The original plan is 26KB; the mirror preserves all sections and task contracts but condenses repetitive text for reviewer context. Any discrepancy should be reported against the canonical plan path.

## TL;DR (For humans)

**Who this is for and what changes for them:** The project owner, developers, and future coding agents get a reliable map of what the app does, where behavior lives, and how local data, cloud services, integrations, and permissions interact.

**What you'll get:** An Indonesian guide to app architecture/routes, every feature area, key workflows, data/security boundaries, integrations and worker, platform support, QA evidence, and known limitations.

**Why this approach:** A layered structure links architecture to every feature area, then explains cross-feature workflows and data ownership, keeping local Canvas, cloud projects, collaboration, Notes offline replay, and local Capture guarantees distinct.

**What it will NOT do:** It will not change product code/docs, migrations, settings, or remote systems. It will not claim every UI item is implemented or documentation-only deployment status is live-verified.

**Effort:** Large. **Risk:** Medium, driven by broad feature scope and evidence boundaries. User approved the plan only; execution is separate.

## Scope

Affected user: project owner, developers, future coding agents.

| Row | Ideal state | Reason |
| --- | --- | --- |
| IS-1 | App purpose, startup, shared architecture and route graph explained with source paths. | Shows how users reach major surfaces and how the shell wires them. |
| IS-2 | Every `lib/features/` directory catalogued by user outcome and implementation paths. | Prevents feature omission and makes the source tree navigable. |
| IS-3 | Core journeys connect entry/action, state, service, persistence, outcome and failure boundary. | Explains behavior rather than labels alone. |
| IS-4 | Local projects, cloud-owned projects, collaboration rooms, private Notes and local Capture remain distinct scopes. | Their auth/offline/retry/deletion semantics differ. |
| IS-5 | Integrations, Supabase contracts/functions and 3D worker mapped with trust boundaries/prerequisites. | Backend/provider behavior extends beyond Flutter. |
| IS-6 | Platforms, tests/CI, run paths, limitations and unverified claims clearly separated. | Avoids implying universal availability or production proof. |
| IS-7 | Substantive claims trace to source/tests/migrations or labeled documentation. | Keeps the guide accurate and useful. |

| Gap | Difference today | Reason | Closing tasks |
| --- | --- | --- | --- |
| GAP-1 | No map ties `lib/main.dart`, shared layers, routes and journeys. | Users reconstruct architecture from many files. | 1, 7 |
| GAP-2 | Feature directories and canvas domain types lack unified inventory. | Behavior spans features/domain/services. | 2, 3, 7 |
| GAP-3 | Local/cloud/auth/collaboration/Notes/Capture boundaries can be conflated. | Their state lifecycles differ. | 4, 7 |
| GAP-4 | Provider capabilities and integration limits are fragmented. | UI presence does not prove a configured provider. | 2, 3, 5, 7 |
| GAP-5 | Backend security, worker setup, platform constraints and QA evidence are scattered. | Flutter alone cannot establish trust/deployment requirements. | 5, 6, 7 |
| GAP-6 | No evidence ledger distinguishes inspected code, tests, docs-only and unverified claims. | Needed to calibrate confidence. | 6, 7 |

### Must have

- Explain startup/shell/shared layers/Riverpod/GoRouter/canvas model.
- Inventory every feature directory with outcome/source/state, including relevant data/domain flows.
- Connect project/auth/collaboration/Notes/Capture/canvas/AI/meeting/review/presentation workflows.
- Map data authority, authorization, offline/retry/conflict/expiry/deletion, integrations, Supabase, worker, platforms, tests/CI and evidence levels.
- Deliver one Indonesian guide with paths, symbols and limitations.

### Must NOT have (guardrails, anti-slop, scope boundaries)

Must: explain startup/shell/shared layers/Riverpod/GoRouter/canvas model; inventory every feature directory with outcome/source/state; connect principal project/auth/collaboration/Notes/Capture/canvas/AI/meeting/review/presentation flows; map data authority/authorization/offline/retry/conflict/expiry/deletion; map Supabase functions/schema policies, worker, integrations, platforms and CI/test inventory; deliver one Indonesian guide with paths, symbols and evidence levels.

Must NOT: modify source/tests/docs/config/dependencies/migrations/build outputs; clean up user changes; call providers/Supabase/external services, deploy or use credentials; run tests/builds; infer capabilities from UI/dependencies; claim the whole app works offline; dump every declaration line-by-line.

Extrinsic defaults: spend = no paid/provider use; stack = existing repository only; scale = all existing implemented surface, no hypothetical capacity target; audience = Indonesian owner/developer/future agent; compliance = report existing security contracts, make no legal certification.

## Verification strategy

Test strategy: none for product behavior (read-only request). Verification checks route/feature/function/test inventories, citations and evidence level; do not imply test pass. Evidence directory: `.omo/evidence/varian-codebase-understanding/`. No product or documentation edits; no commit.

## Execution strategy

### Parallel execution waves

| Wave | Todos | Dependency | Outcome |
| --- | --- | --- | --- |
| 1 | 1-6 | None | Inventory independent architecture, feature, workflow, integration and QA areas. |
| 2 | 7 | 1-6 | Synthesize and audit the complete guide. |

### Dependency matrix

| Todo | Depends on | Blocks | Can parallelize with |
| --- | --- | --- | --- |
| 1 | None | 7 | 2, 3, 4, 5, 6 |
| 2 | None | 7 | 1, 3, 4, 5, 6 |
| 3 | None | 7 | 1, 2, 4, 5, 6 |
| 4 | None | 7 | 1, 2, 3, 5, 6 |
| 5 | None | 7 | 1, 2, 3, 4, 6 |
| 6 | None | 7 | 1, 2, 3, 4, 5 |
| 7 | 1-6 | None | None |

### Components / evidence basis

- C1 shell/domain: `lib/main.dart`, `lib/app/`, `lib/domain/models/`.
- C2 creative features: `lib/features/` creative modules and corresponding tests.
- C3 productivity modules: `lib/features/` workspace modules and tests.
- C4 workflows/data scope: local durable storage, home/auth/collaboration/Notes/Capture/history/publishing source and tests.
- C5 integrations/security: Supabase functions/migrations and AI 3D worker.
- C6 validation/limitations: workflow CI, platform adapters, test inventory and docs.
- C7 synthesis: source-backed final Indonesian response plus completeness ledger.

## Todos

- [ ] 1. Map app shell routes and canvas domain model
  What to do / Must NOT do: Explain purpose/startup, Riverpod root, GoRouter paths/redirects, theme/accessibility, shared layers, CanvasDocument/CanvasNode/NodePayload and autosave entrypoint. Enumerate every route/alias/parameter. Do not infer remote readiness from route registration or edit repository files.
  Closes: GAP-1
  Parallelization: Wave 1 | Blocked by: none | Blocks: 7
  References: `lib/main.dart`, `README.md`, `AGENTS.md`, `lib/app/`, `lib/data/`, `lib/domain/models/`, `test/app/`.
  Acceptance: Route list matches `lib/main.dart`; shell/runtime/state and model families explained; claims cite paths/symbols; route guards separated from unverified remote readiness.
  QA scenarios: Happy: read `lib/main.dart`, then `tool.grep({pattern: "GoRoute|path: '/", path: "E:/Flutter Proyek/varian/lib/main.dart"})`; record `app-shell.md`. Failure: compare with `test/app/route_error_screen_test.dart` and `capture_canvas_production_route_test.dart`; label uncovered routes. Evidence `.omo/evidence/varian-codebase-understanding/todo-1.md`.
  Commit: N | no repo edits.
  Recommended task executor category: quick - bounded entrypoint and shared-model survey.
- [ ] 2. Inventory canvas and creative content features
  What to do / Must NOT do: Inspect canvas, AI creative engine, assets, components, diagrams/Mermaid, drawing paper, document editor, charts, media/3D, link/video cards, import/export. Map user outcome, models, state/services, workflows and provider limits; include PDF/file preview, nested boards, timelines, artifacts, provenance. No filename-only inference or omitted existing module.
  Closes: GAP-2, GAP-4
  Parallelization: Wave 1 | Blocked by: none | Blocks: 7
  References: existing directories among `lib/features/{ai,canvas,components,diagrams,mermaid,drawing_paper,document,charts,media,model3d,link_card,video_card,import,export,assets,inspect}/`; `lib/domain/models/`; related `test/features/`, `test/domain/`.
  Acceptance: Every existing creative module including `ai` appears once; behavior cites source/symbol; all 33 node types grouped accurately; content lifecycle and configured/unavailable limits stated.
  QA scenarios: Happy: list feature directories with `tool.glob({pattern: "lib/features/*/", path: "E:/Flutter Proyek/varian"})`; inspect sources via `tool.read` and `tool.grep({pattern: "^class |^final .*Provider", path: "E:/Flutter Proyek/varian/lib/features/ai"})`; write creative inventory. Failure: compare module and test inventories; verify `ai` is explicitly present and record unverified areas. Evidence `.omo/evidence/varian-codebase-understanding/todo-2.md`.
  Commit: N | no repo edits.
  Recommended task executor category: quick - bounded feature-family inventory.
- [ ] 3. Inventory workspace productivity features
  What to do / Must NOT do: Map home/library, auth/onboarding/settings, Notes, Capture, collaboration, meetings, history, publishing, review, presentation/prototype/remote presenter, governance, search, templates/performance. Explain outcomes, routes/integration, data/state/contracts; do not equate domain model with live deployment.
  Closes: GAP-2, GAP-4
  Parallelization: Wave 1 | Blocked by: none | Blocks: 7
  References: existing `lib/features/{home,auth,onboarding,settings,notes,capture,collaboration,meeting,history,publishing,review,presentation,governance,search,templates,performance}/`; related tests and README sections.
  Acceptance: Every existing module including `meeting` once with purpose, source/symbol, integration, state/data, test evidence and unverified limits.
  QA scenarios: Happy: list feature directories using `tool.glob({pattern: "lib/features/*/", path: "E:/Flutter Proyek/varian"})` and test dirs with `tool.glob({pattern: "test/features/*/", path: "E:/Flutter Proyek/varian"})`; inspect `lib/features/meeting/` sources. Failure: compare module list and `lib/main.dart`; verify `meeting` is explicitly covered; log omissions. Evidence `.omo/evidence/varian-codebase-understanding/todo-3.md`.
  Commit: N | no repo edits.
  Recommended task executor category: quick - independent productivity inventory.
- [ ] 4. Trace persistence auth and collaboration workflows
  What to do / Must NOT do: Trace local guest canvas/promotion, durable autosave/recovery/switch/exit, cloud adoption/open/sync, account transitions, collaboration/CRDT/reconnect, Notes encrypted cache/outbox/attachments/replay, Capture handoff/purge, history and published snapshots. Record actor/source-of-truth/state/store/success/access/failure/conflict/retry/tests. Do not claim all-app offline.
  Closes: GAP-3
  Parallelization: Wave 1 | Blocked by: none | Blocks: 7
  References: `lib/main.dart`; `lib/features/canvas/state/autosave_controller.dart`; durable store/session; guest canvas; home project provider/route; auth; collaboration session/CRDT/transport; account-scoped local storage; Notes repository/local store/sync; Capture handoff/repository; history/publishing and relevant tests.
  Acceptance: Every actor/data-scope row names owner/access/success/failure/conflict/offline-retry bounds; distinguishes Canvas/cloud/collab/Notes/Capture; covers account switch, wrong owner, revoked role, divergent snapshot and save failure.
  QA scenarios: Happy: read sources/tests; `tool.grep({pattern: "redirect:|can_edit_project|auth.currentUser", path: "E:/Flutter Proyek/varian/lib/main.dart"})`; write workflow matrix. Failure: compare account/member/route checks to tests; mark absent proof unverified. Evidence `.omo/evidence/varian-codebase-understanding/todo-4.md`.
  Commit: N | no repo edits.
  Recommended task executor category: deep-low - cross-module actor/storage reasoning.
- [ ] 5. Map providers Supabase and worker boundaries
  What to do / Must NOT do: Map AI, Openverse/assets, link/chart sources, codecs, import/export, LiveKit, governance/billing/plugins/retention, Edge Functions/RLS/RPC migrations, 3D worker. Record local/client vs remote, prerequisites, secret owner, authorization, validation, provider and platform bounds. Never access network/deploy/migrate.
  Closes: GAP-4, GAP-5
  Parallelization: Wave 1 | Blocked by: none | Blocks: 7
  References: integration feature modules; `lib/data/remote/`; `supabase/config.toml`; all `supabase/functions/*/index.ts`; migrations/tests; `tool/ai_3d_worker/`; README integration sections.
  Acceptance: Lists all ten Edge Function directories and worker; sources auth/JWT boundaries; capability comes from matrix/contracts; maps secrets/config; labels deployment docs-only unless code/test proves.
  QA scenarios: Happy: enumerate `supabase/functions/*/`; inspect handlers/config/schema/tests/worker. Failure: compare JWT/auth/security checks; record missing evidence without endpoint call. Evidence `.omo/evidence/varian-codebase-understanding/todo-5.md`.
  Commit: N | no repo edits.
  Recommended task executor category: deep-low - integration trust-boundary reasoning.
- [ ] 6. Map platforms tests CI and limitations
  What to do / Must NOT do: Inventory platforms, IO/Web/stub adapters, tests/CI, runbooks and product limitations. Label source-inspected/test-exists-not-run/docs-only/unverified. Do not execute app/tests/builds/services.
  Closes: GAP-5, GAP-6
  Parallelization: Wave 1 | Blocked by: none | Blocks: 7
  References: `.github/workflows/quality.yml`, `AGENTS.md`, `README.md`, `pubspec.yaml`, platform dirs, conditional `lib/`, `test/`, `tool/`.
  Acceptance: Lists platform dirs/CI commands/test inventory without pass claim; records limits and no fresh test/build/live QA.
  QA scenarios: Happy: enumerate test/platform dirs and adapters. Failure: compare CI/docs commands and label mismatches. Evidence `.omo/evidence/varian-codebase-understanding/todo-6.md`.
  Commit: N | no repo edits.
  Recommended task executor category: quick - bounded platform/test inventory.
- [ ] 7. Synthesize guide and audit evidence completeness
  What to do / Must NOT do: Deliver Indonesian layered guide on purpose/architecture/routes, all features, workflows/data ownership, integrations/security/config, platforms/tests/run paths, evidence and limits. Integrate todos 1-6 with exact paths/symbols; no repo docs/source edit or overclaim.
  Closes: GAP-1, GAP-2, GAP-3, GAP-4, GAP-5, GAP-6
  Parallelization: Wave 2 | Blocked by: 1-6 | Blocks: none
  References: draft and todos 1-6; `lib/main.dart`; `lib/features/`, `lib/domain/`, `lib/data/`, `supabase/`, `tool/`, `test/`, CI/docs.
  Acceptance: Covers routes, all 32 modules including `ai` and `meeting`, 33 node types, main workflows/five data scopes, ten Edge Function directories, worker, platforms/tests/limits; coverage ledger maps each IS/GAP to sections and evidence; every claim sourced or labeled.
  QA scenarios: Happy: enumerate feature/function dirs; check citations and evidence. Failure: flag any uncovered feature/route/scope/function/IS or unsupported live/test claim. Evidence `.omo/evidence/varian-codebase-understanding/todo-7.md`.
  Commit: N | no repo edits.
  Recommended task executor category: writing - Indonesian synthesis and evidence audit.

## Final verification wave
> Read-only review of this understanding plan and final guide evidence. Do not execute app/tests/build or touch remote services.
- [ ] F1. Audit plan scope and task completeness
  QA scenario: Happy: read `.omo/plans/varian-codebase-understanding.md`; use `tool.grep({pattern: "^- \\[ \\] [0-9]+\\.|^- \\[ \\] F[0-9]+\\.", path: "E:/Flutter Proyek/varian/.omo/plans/varian-codebase-understanding.md"})`; verify unique sequential task IDs, required sections, and every GAP linked to a todo; record PASS/FAIL per GAP in `.omo/evidence/varian-codebase-understanding/final-plan-audit.md`. Failure: an absent section, malformed/duplicate task ID, or unmapped GAP is FAIL with exact line and must not be approved.
  Recommended task executor category: unspecified-high - verify every IS/GAP and Must-NOT requirement.
- [ ] F2. Audit source citation and evidence levels
  QA scenario: Happy: for each source citation in `.omo/evidence/varian-codebase-understanding/coverage-ledger.md`, use `tool.read` to confirm path and referenced symbol/claim; verify test-exists-not-run/docs-only/unverified labels; record checked count and discrepancies in `.omo/evidence/varian-codebase-understanding/final-citation-audit.md`. Failure: missing source or a docs-only claim labeled as live/source-verified is FAIL with the claim and path.
  Recommended task executor category: unspecified-high - verify code/docs/test classifications and source paths.
- [ ] F3. Manually read guide against repository source
  QA scenario: Happy: inspect the final response directly and compare each paragraph to the cited implementation/migration/worker/CI/test source with `tool.read`; check app purpose, route summary, every feature directory (including `ai` and `meeting`), and data-scope explanation; record checklist pass/fail and source references in `.omo/evidence/varian-codebase-understanding/final-guide-walkthrough.md`. The response itself is the guide; it is intentionally not stored as a repository file. Failure: any mismatched feature behavior, unsupported route claim, or conflated local/cloud guarantee is FAIL with exact response section and minimal correction.
  Recommended task executor category: unspecified-high - read-only guide/source comparison.
- [ ] F4. Verify ideal-state coverage ledger
  QA scenario: Happy: inspect the final response, coverage ledger `.omo/evidence/varian-codebase-understanding/coverage-ledger.md`, and todos' evidence files; assert each IS-1..IS-7 has a section in the response plus todo proof/evidence path; record row-by-row PASS and the matching response heading in `.omo/evidence/varian-codebase-understanding/final-fidelity.md`. The response is the guide; no guide file path is expected. Failure: any ideal-state row without source-backed response coverage is FAIL and blocks handoff.
  Recommended task executor category: unspecified-high - ensure every IS row has evidence and guide section.

## Commit strategy
No commits or product/docs edits. Evidence files only under `.omo/evidence/varian-codebase-understanding/`; guide delivered in response.

## Success criteria
| IS | Todos | Proof | Evidence |
| --- | --- | --- | --- |
| IS-1 | 1, 7 | route/source audit and guide citation ledger | app-shell.md, coverage-ledger.md |
| IS-2 | 2, 3, 7 | directory equality and feature coverage audit, including `ai` and `meeting` | creative-features.md, workspace-features.md |
| IS-3 | 4, 7 | workflow matrix and source references | workflow-matrix.md |
| IS-4 | 4, 7 | distinct ownership/offline semantics | workflow-matrix.md |
| IS-5 | 5, 7 | integration/auth/config evidence | integrations.md |
| IS-6 | 6, 7 | platform/test/docs evidence classifications | platforms-qa.md |
| IS-7 | 1-7 | source/docs/test labels per substantive claim | coverage-ledger.md |

## Plan Consultant gap analysis
Consultant could not run because isolation snapshot exceeds 1 GiB and model routing is unavailable. Parent-side audit covers spend (none), stack (repo only), scale (all existing supported features; no hypothetical target), audience (Indonesian owner/developer), compliance (map existing contracts, no legal certification), all IS/GAP links, and read-only QA scope. Reattempt before reviewer gate if possible.
