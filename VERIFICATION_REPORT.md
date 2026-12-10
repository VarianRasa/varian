# Independent post-remediation verification

**Date:** 2026-12-08 (Asia/Jakarta)  
**Repository:** E:\Flutter Proyek\varian  
**Base commit:** ba5521bf9aaa283a87e8166a8f89f42fa1d49028  
**Outcome:** The remediation evidence does not establish that the audit findings were resolved. One finding is partially fixed; the remaining 33 are unresolved. No finding was verified fully fixed, found to be a false positive, or established as a remediation-caused production regression.

## Scope and patch identity

Reviewed AUDIT_REPORT.md, REMEDIATION_PLAN.md, the current implementation, tracked Git diff, and the available remediation changes. There is no separate remediation-results document in the repository. The only post-audit candidate remediation I could attribute from the available history is a two-test-file diff for F01:

- test/features/canvas/responsive_node_editor_dialog_test.dart
- test/features/canvas/sprint34_node_editors_test.dart

The exact candidate patch was captured outside the checkout as a patch file with SHA-256:

6b869a8af32f6c3f35a26ec524ecdd97608f0cfe339e4168346ec13de8fb1d7c

The repository’s current tracked worktree diff has 26 paths. Most are dirty changes already present when the audit plan was authored: notably the landing-screen implementation, editor/design metadata and generated failure images. The plan explicitly defines its baseline as commit ba5521bf plus tracked working-tree changes. Those pre-existing changes are not credited as post-audit remediation. There are also numerous untracked captures and local outputs. They were not included in the tracked patch artifact. No production application, schema, migration, API, or dependency file was changed by the two-file candidate remediation.

The test changes remove the obsolete PollInlineEditor test and update the table test to construct TableMatrixEditorModal through a helper. The current Canvas caller uses the embedded editor path. The reviewer and fresh tests found that the helper does not exercise that path and that several adapted assertions still fail.

### Classification meaning

- **VERIFIED** means the original finding’s remediation and root-cause correction are independently demonstrated.
- **PARTIALLY FIXED** means part of the original failure is corrected, but an acceptance condition or the affected behavior still fails.
- **UNRESOLVED** means remediation is absent, incomplete, or lacks evidence; unresolved hypotheses remain hypotheses.
- **REGRESSION** means a new defect is attributable to remediation.
- **FALSE POSITIVE** means fresh evidence disproves the original finding.

## Finding classifications and evidence

### F01 · P1 · PARTIALLY FIXED — obsolete Canvas test APIs

**Evidence:** The test changes remove references to TableMatrixEditorModal.show and PollInlineEditor, eliminating the prior analyzer compile errors. Fresh responsive test execution still fails four cases: one 44 px checkbox-size expectation measures 16 px, and three geometry checks cannot find a Material Dialog. The helper opens the standalone modal via showUiDialog; the live Canvas caller at [canvas_editor_surface.dart:11808](lib/features/canvas/presentation/widgets/canvas_editor_surface.dart#L11808) uses embedded editing. The modal defaults to standalone mode at [table_matrix_editor_modal.dart:12](lib/features/canvas/presentation/widgets/table_matrix_editor_modal.dart#L12). The complementary node-editor suite passes 7 tests.

**Root cause and impact:** Removed APIs were replaced, but the replacement tests do not match the production editor entry point and retain stale assumptions about the dialog shell/actions. Flutter analysis no longer has the previous undefined-symbol errors, yet editor layout and behavior coverage remains unreliable and the suite is red.

**Next step:** Test through the real embedded Canvas path; assert draft changes separately from explicit save/cancel; inspect actual pointer and semantics bounds for the checkbox. Re-run both suites, analysis, and full tests.

### F02 · P1 · UNRESOLVED — locked Deno Edge tests stop before execution

**Evidence:** Re-ran the quality workflow’s exact Deno command from an isolated copy outside the host npm workspace using Deno 2.9.6. It exits 1 with “The lockfile is out of date” and lists new Supabase JSR/npm resolutions before tests run. A run in the user-profile temp path separately stopped because livekit-server-sdk@2.15.0 was unavailable in node_modules. CI still invokes the command at [quality.yml:91](.github/workflows/quality.yml#L91); deno.lock is unchanged.

**Root cause and impact:** The pinned lock/workspace resolution is inconsistent in a clean checkout, and host npm context can affect package resolution. The combined Edge test gate remains non-reproducible.

**Next step:** Define the intended Deno/npm workspace and lock semantics; regenerate only the reviewed dependency graph, then run the exact pinned command with a fresh cache on Linux and Windows.

### F03 · P1 · UNRESOLVED — Canvas autosave can overwrite newer remote work

**Evidence:** The autosave scheduling, retry, revision read and compare-and-set paths cited in the audit remain unchanged in the current diff: [autosave_controller.dart:434](lib/features/canvas/state/autosave_controller.dart#L434), [autosave_controller.dart:724](lib/features/canvas/state/autosave_controller.dart#L724), [supabase_service.dart:2674](lib/data/remote/supabase_service.dart#L2674), and [supabase_service.dart:2760](lib/data/remote/supabase_service.dart#L2760). An independent reviewer confirmed that writes can still derive the CAS revision from a later server read rather than the snapshot’s base revision.

**Root cause and impact:** Save/retry requests are not serialized or fenced by the payload’s original revision. A delayed or stale editor can replace newer remote work.

**Next step:** Serialize/coalesce per project, preserve account/project generation and base revision, and reproduce reordered saves and two-editor conflicts with deterministic fakes.

### F04 · P1 · UNRESOLVED — offline collaboration can discard edits or stall convergence

**Evidence:** The queue compaction and conflict-resolution paths remain unchanged at [collaboration_session_provider.dart:38](lib/features/collaboration/state/collaboration_session_provider.dart#L38) and [collaboration_session_provider.dart:2433](lib/features/collaboration/state/collaboration_session_provider.dart#L2433); replay uses actor high-water counters at [crdt_engine.dart:416](lib/features/collaboration/domain/crdt_engine.dart#L416). The independent source review confirmed the compaction/drop paths remain.

**Root cause and impact:** Non-adjacent edits may be rewritten into an earlier causal slot, and conflict resolution can remove queued local operations outside the field being resolved. Peers can miss edits or wait for operations that are never sent.

**Next step:** Preserve dots/dependencies and represent resolution causally. Compare full versus restored-queue projections and vectors across interleaved edits and reconnects.

### F05 · P1 · UNRESOLVED — interrupted attachments can block moves/deletes

**Evidence:** Attachment metadata, storage upload, finalization, and cache operations still cross independent failure boundaries at [workspace_note_attachment_repository.dart:56](lib/features/notes/data/workspace_note_attachment_repository.dart#L56). Listing still exposes ready records only at [workspace_note_attachment_repository.dart:120](lib/features/notes/data/workspace_note_attachment_repository.dart#L120); SQL guards still reject unfinished state at [migration line 594](supabase/migrations/20261021150000_workspace_note_attachments.sql#L594) and [line 976](supabase/migrations/20261021150000_workspace_note_attachments.sql#L976). No relevant file changed.

**Root cause and impact:** There is no durable reconciliation/expiry path for partial attachment state. Interrupted work can become invisible while blocking a supported project move or deletion; retry after cache failure can duplicate work.

**Next step:** Keep authorization guards, add idempotent recovery/expiry, and inject failures at every client/storage/database step using isolated storage or disposable Supabase.

### F06 · P1 · UNRESOLVED — timed-out 3D work can outlive released capacity

**Evidence:** The worker still wraps synchronous inference in asyncio.to_thread and wait_for at [app.py:360](tool/ai_3d_worker/app.py#L360), while inference remains in [providers.py:511](tool/ai_3d_worker/providers.py#L511). No worker code changed. The fresh worker suite passed its 16 demo-provider tests at 67% coverage, but it does not establish that a timed-out thread has stopped before its semaphore slot/path is reused.

**Root cause and impact:** Timing out the awaiting coroutine does not terminate the synchronous worker thread. Subsequent work can overlap it or reuse artifact paths while old inference continues.

**Next step:** Hold capacity until work exits or isolate it in a terminable process; use a blocking fake to test timeout, capacity, retry fencing, and artifact isolation.

### F07 · P1 for Cloudflare rollout · UNRESOLVED — deployment gate aborts

**Evidence:** The checked-in script still throws before the dry-run/upload branch at [deploy-cloudflare-pages.ps1:62](scripts/deploy-cloudflare-pages.ps1#L62); upload remains below it at [line 102](scripts/deploy-cloudflare-pages.ps1#L102). No deployment-script change is present.

**Root cause and impact:** The release path contains an unconditional abort in place of a functioning advisory scan. The documented Cloudflare release path cannot complete.

**Next step:** Keep the gate fail-closed, wire the supported scanner, then verify success, detected advisory, scanner outage, and dry-run completion without publishing.

### F08 · P2 · UNRESOLVED — Notes queue can starve unrelated projects

**Evidence:** The drain still reads a limited oldest batch and retains blocked entries at [notes_sync_repository.dart:170](lib/features/notes/data/notes_sync_repository.dart#L170); the store query remains bounded at [notes_local_store.dart:299](lib/features/notes/data/notes_local_store.dart#L299). No queue code or tests were remediated.

**Root cause and impact:** A fixed oldest-page batch can be occupied by paused/malformed entries, and decryption failure can escape the per-row catch. Healthy later operations can remain unsynced.

**Next step:** Page deterministically across retained rows and isolate per-row failures; test more than 100 blocked rows followed by an eligible operation.

### F09 · P2 · UNRESOLVED — Notes can publish partially folded CRDT state

**Evidence:** Editor loading still requests deltas at [notes_editor.dart:434](lib/features/notes/presentation/notes_editor.dart#L434), provider materialization is at [workspace_notes_provider.dart:403](lib/features/notes/state/workspace_notes_provider.dart#L403), and the migration still caps the page/materializes at [migration line 246](supabase/migrations/20261016120200_notes_crdt_collaboration.sql#L246). These files do not appear in remediation changes.

**Root cause and impact:** The materialized snapshot is not tied atomically to a complete operation frontier. A large or concurrently edited note can publish incomplete text while its operation log remains available.

**Next step:** Complete paged catch-up and atomically guard the frontier; compare the result with a full fold beyond 1,000 deltas under concurrent arrival.

### F10 · P2 · UNRESOLVED — generation job submission/state is not attempt-fenced

**Evidence:** 3D submission/state transitions remain at [ai-3d/index.ts:132](supabase/functions/ai-3d/index.ts#L132) and [line 190](supabase/functions/ai-3d/index.ts#L190); video transition code remains at [ai-video/index.ts:654](supabase/functions/ai-video/index.ts#L654); worker completion remains at [app.py:381](tool/ai_3d_worker/app.py#L381). No Edge/worker lifecycle code changed.

**Root cause and impact:** Remote submit can precede durable reservation and asynchronous transitions are not consistently fenced by attempt identity. Retries/cancels can duplicate billable jobs or regress terminal state.

**Next step:** Reserve before submit, use provider idempotency/reconciliation, and CAS terminal transitions by attempt. Test interruption and delayed completion around cancel/retry.

### F11 · P2 · UNRESOLVED — worker registry/backpressure do not guarantee retention

**Evidence:** Registry/admission/retention remain in [app.py:115](tool/ai_3d_worker/app.py#L115), [app.py:194](tool/ai_3d_worker/app.py#L194), and [app.py:678](tool/ai_3d_worker/app.py#L678); Edge polling remains at [ai-3d/index.ts:190](supabase/functions/ai-3d/index.ts#L190). Fresh demo tests pass, but no restart, eviction-before-artifact-expiry, or admission-pressure test was added.

**Root cause and impact:** Job metadata is process-local, active admission is not bounded by terminal trimming, and queued payloads can consume memory before semaphore admission. Restart/eviction can lose job lookup and queues can grow without backpressure.

**Next step:** Persist/reconcile job state, bound admission before retaining payloads, and test restart/retention/backpressure in the isolated demo path.

### F12 · P2 · UNRESOLVED — GPU readiness and image reproducibility are unverified

**Evidence:** The production image still uses tag/range inputs at [Trellis Dockerfile:29](tool/ai_3d_worker/deployment/trellis2/Dockerfile#L29); health reports provider names at [app.py:168](tool/ai_3d_worker/app.py#L168) without the provider initialization path at [providers.py:431](tool/ai_3d_worker/providers.py#L431). CI still validates a different lock at [quality.yml:45](.github/workflows/quality.yml#L45).

**Root cause and impact:** Health is not a model/CUDA readiness check and the deployed image inputs can drift from the tested worker dependencies. A broken production provider can pass the available health check.

**Next step:** Pin deployable inputs; separate liveness/readiness; compare manifests and run staged GPU smoke/failure checks. This verification did not access a GPU staging deployment.

### F13 · P2 · UNRESOLVED — billing ordering and rollout need closure

**Evidence:** Revision parsing and entitlement SQL remain at [helpers.ts:197](supabase/functions/billing-webhook/helpers.ts#L197) and [migration line 174](supabase/migrations/20260914010000_create_workspace_billing_entitlements.sql#L174); the deployment contract remains at [README.md:431](README.md#L431). Source is unchanged. The production function inventory from the original audit was not queried again during this verification.

**Root cause and impact:** Missing revisions default to zero and distinct events can share a revision; deployed endpoint availability/registration was not closed. Reordered events can regress entitlements, and production billing behavior remains unverified.

**Next step:** Define canonical ordering/reconciliation and reject conflicting equal versions. Test out-of-order provider fixtures and confirm the approved production endpoint inventory before billing rollout.

### F14 · P2 · UNRESOLVED — semantic Canvas activation can invoke the selected drawing action

**Evidence:** The generic semantics activation remains at [canvas_editor_surface.dart:8489](lib/features/canvas/presentation/widgets/canvas_editor_surface.dart#L8489), and selected-tool handling remains at [line 18334](lib/features/canvas/presentation/widgets/canvas_editor_surface.dart#L18334). The existing test at [canvas_top_bar_test.dart:918](test/features/canvas/canvas_top_bar_test.dart#L918) checks role/label rather than side effects. No semantics behavior was remediated.

**Root cause and impact:** A generic screen-reader activation is translated into a center tap, whose behavior depends on the currently selected tool. It can mutate the board without a described target/action.

**Next step:** Make activation focus/describe the workspace and expose named commands. Verify Select and mutating tools with semantic actions, keyboard, and a screen reader.

### F15 · P2 · UNRESOLVED — fresh signed-out root visits bypass the Flutter landing

**Evidence:** The bootstrap decision remains at [app_shell.js:24](web/app_shell.js#L24), the static root content at [index.html:216](web/index.html#L216), and Flutter routing at [main.dart:269](lib/main.dart#L269). The release Web build passed, but it does not exercise fresh-profile hosting/auth routing.

**Root cause and impact:** The public shell retains fresh signed-out root traffic while the redesigned landing is in Flutter. If the redesign is intended for the public root, that visitor path misses it.

**Next step:** Decide which implementation owns the public root and smoke-test fresh signed-out, signed-in, callback, and Plus paths against release assets.

### F16 · P2 · UNRESOLVED — landing demo persistence has conflicting lifetimes

**Evidence:** The landing demo still seeds a fixed ID at [landing_screen.dart:421](lib/features/landing/presentation/landing_screen.dart#L421); Canvas local autosave and seed precedence remain at [canvas_editor_services.dart:65](lib/features/canvas/presentation/widgets/canvas_editor_services.dart#L65) and [canvas_editor_surface.dart:1047](lib/features/canvas/presentation/widgets/canvas_editor_surface.dart#L1047); disposal remains at [line 5325](lib/features/canvas/presentation/widgets/canvas_editor_surface.dart#L5325). No post-audit change addressed this behavior.

**Root cause and impact:** A seeded demo and persistent local autosave share lifecycle behavior. A visitor can see edits as saved and then lose them or overwrite a prior local draft on remount.

**Next step:** Define ephemeral versus persisted demo semantics; test edit, navigate away, revisit, reset, and storage state.

### F17 · P2 · UNRESOLVED (hypothesis) — landing caption may clip at high text scale

**Evidence:** Caption layout remains at [landing_screen.dart:678](lib/features/landing/presentation/landing_screen.dart#L678). The fresh route matrix exercises accessibility scaling but fails earlier on the confirmed landing header overflows; it does not establish this caption-specific condition.

**Root cause and impact:** Fixed positioning inside a clipped stack may constrain localized preview text. Clipping is not independently reproduced, so this remains a hypothesis rather than a confirmed defect.

**Next step:** Test 320/390 widths at 200% scale in English and Indonesian and record caption visibility/focus order; constrain/wrap only if reproduced.

### F18 · P2 · UNRESOLVED — web shell executes mutable third-party JavaScript

**Evidence:** The boot loader still injects the GitHub-backed jsDelivr resource without immutable ref/integrity at [app_shell.js:70](web/app_shell.js#L70); CSP still permits jsDelivr at [web/_headers:11](web/_headers#L11) and Firebase headers remain report-only at [firebase.json:22](firebase.json#L22). No asset/CSP remediation is in the post-audit diff.

**Root cause and impact:** Runtime code is fetched from a mutable external URL and depends on CDN/provider availability. This leaves release behavior exposed to upstream changes and outages.

**Next step:** Vendor or pin the reviewed asset with integrity, then verify blocked/cold-load behavior and the 3D viewer on release hosting.

### F19 · P2 · UNRESOLVED — shipping gates omit release/database checks

**Evidence:** Quality workflow scope remains at [quality.yml:12](.github/workflows/quality.yml#L12), Firebase publication ordering at [deploy_firebase_hosting.ps1:25](tool/deploy_firebase_hosting.ps1#L25), and the meeting release checklist at [line 119](docs/video-meeting-release-checklist.md#L119). This verification ran local tests/builds only; no deployment or disposable database rollout was performed.

**Root cause and impact:** CI does not prove immutable promoted artifacts, migration/role enforcement, or the supported platform meeting matrix. Green local tests would not close those release boundaries.

**Next step:** Build immutable artifacts, replay clean/upgrade migrations and role tests, verify artifact provenance, and complete disposable auth/meeting smoke checks before enabling those features.

### F20 · P1 if affected native platforms ship · UNRESOLVED (scope conditional)

**Evidence:** macOS entitlements remain at [Release.entitlements:5](macos/Runner/Release.entitlements#L5) and [DebugProfile.entitlements:5](macos/Runner/DebugProfile.entitlements#L5); Android still has placeholder identity/debug signing at [build.gradle.kts:19](android/app/build.gradle.kts#L19). No native configuration change is in the candidate remediation. Native release scope was not provided/verified.

**Root cause and impact:** macOS client networking entitlement and Android owned identity/release signing may be absent. This is a launch blocker only if those platforms are in the shipped scope.

**Next step:** Confirm platform scope; build and validate signed artifacts with the required entitlement and owned signing identity for each included platform.

### F21 · P2 · UNRESOLVED — Canvas checkpoints duplicate content and shorten history

**Evidence:** Snapshot creation includes a fresh timestamp at [autosave_controller.dart:186](lib/features/canvas/state/autosave_controller.dart#L186), duplicate checks are in both checkpoint paths at [line 379](lib/features/canvas/state/autosave_controller.dart#L379), serialization includes it at [document.dart:72](lib/domain/models/document.dart#L72), and history retains 20 entries at [history_provider.dart:225](lib/features/history/history_provider.dart#L225). No checkpoint change was made.

**Root cause and impact:** Full serialized equality treats timestamp-only changes as new content. Repeated flushes can churn I/O and evict useful recovery points.

**Next step:** Consolidate checkpoint writing and compare canonical document content excluding timestamps; assert repeated flushes preserve distinct history.

### F22 · P2 · UNRESOLVED — Notes trash refresh can remain loading

**Evidence:** Shared generation increment remains at [workspace_notes_provider.dart:603](lib/features/notes/state/workspace_notes_provider.dart#L603); trash stale-response return remains at [line 644](lib/features/notes/state/workspace_notes_provider.dart#L644). No provider code or overlap test changed.

**Root cause and impact:** A list refresh can invalidate trash’s request generation; the stale trash request returns before clearing its loading state. The spinner can persist until another refresh.

**Next step:** Separate account epoch from per-list generations and test delayed refresh overlap and account switching.

### F23 · P3 · UNRESOLVED — Canvas ownership/dead declarations increase change cost

**Evidence:** Canvas editor state remains very large, beginning at [canvas_editor_surface.dart:323](lib/features/canvas/presentation/widgets/canvas_editor_surface.dart#L323). Fresh analysis reports unused editor/inspector declarations including lines 5745, 5782, 5798, 5814, 15040, 15060, and 20226 in that file and lines 390, 820, and 876 in inspector_extended_sections.dart. No extraction/removal change was made.

**Root cause and impact:** A broad state/UI owner and unused paths increase coupling and review/regression cost. No frame-time regression was measured by this verification.

**Next step:** After tests are trustworthy, remove only proven dead paths and extract cohesive commands incrementally with behavior/golden checks.

### F24 · P3 · UNRESOLVED — generated outputs remain tracked

**Evidence:** Current Git diff still includes modified Canvas/quality failure screenshots. Git status also contains untracked browser captures and local build artifacts. The audit inventory found tracked browser captures, .omc data, and build outputs. No cleanup or retention policy change is attributable to remediation.

**Root cause and impact:** Generated artifacts are stored alongside source, expanding review/clone churn and creating a retention/privacy review need. The inventory did not establish private-data exposure.

**Next step:** Decide which release evidence must be retained; move ordinary captures/build outputs to CI/evidence storage and verify a clean run leaves source status clean.

### F25 · P2 · UNRESOLVED (hypotheses) — authorization and first snapshot contracts

**Evidence:** The 3D authorization/job paths remain at [ai-3d/index.ts:455](supabase/functions/ai-3d/index.ts#L455) and [line 517](supabase/functions/ai-3d/index.ts#L517); governance is modeled at [ai_governance.dart:281](lib/features/ai/domain/ai_governance.dart#L281); snapshot ordering SQL remains at [migration line 66](supabase/migrations/20260909000003_harden_crdt_snapshot_order.sql#L66). These files were not remediated. Live role behavior and first-write race were not exercised in a disposable database here.

**Root cause and impact:** Product policy for post-revocation artifact access/generation governance and atomic dominance of concurrent first snapshots is not explicit. No production authorization violation or data loss was demonstrated; both remain hypotheses.

**Next step:** Specify policy contracts and test role matrices plus concurrent initial snapshots in a disposable Supabase environment; enforce the approved policy at the service boundary.

### F26 · P2 · UNRESOLVED — AI job history mixes projects

**Evidence:** Restore/save still share a root controller at [ai_provider.dart:155](lib/features/ai/state/ai_provider.dart#L155) and [line 929](lib/features/ai/state/ai_provider.dart#L929); the UI reads the shared list at [ai_panel.dart:592](lib/features/ai/presentation/ai_panel.dart#L592), while storage writes history at [local_storage_service.dart:1432](lib/data/local/local_storage_service.dart#L1432). No state or UI change was made.

**Root cause and impact:** Jobs are not scoped by project, and restoring an empty project can retain prior jobs. A user can see prior-project prompts/results and persist mixed history locally; external disclosure is not established.

**Next step:** Scope job lists and late completions by project; test A → empty B → A, delayed completion, and clear races.

### F27 · P2 · UNRESOLVED — compact landing header overflows

**Evidence:** Fresh accessibility route matrix execution reports six failures across compact routes; RenderFlex overflows are 80 px at [landing_screen.dart:166](lib/features/landing/presentation/landing_screen.dart#L166) and 341 px at [line 376](lib/features/landing/presentation/landing_screen.dart#L376), with the matrix also reporting 407 px under accessibility stress. Desktop route cases pass. The landing source diff was part of the audit baseline, not a post-audit remediation.

**Root cause and impact:** Fixed horizontal rows lack a small-width fallback. Content is clipped/off-screen on compact layouts.

**Next step:** Preserve current design tokens/hierarchy while wrapping or stacking at narrow widths; rerun both route matrices and visually inspect focused controls at release sizes.

### F28 · P2 · UNRESOLVED — link-preview test lacks SUPABASE_URL permission

**Evidence:** The committed CI allowlist at [quality.yml:99](.github/workflows/quality.yml#L99) omits SUPABASE_URL while [link-preview/index.ts:400](supabase/functions/link-preview/index.ts#L400) reads it while constructing favicon URLs; the affected HTML fixture is at [index_test.ts:198](supabase/functions/link-preview/index_test.ts#L198). The clean exact Deno command stops at F02 before tests. A direct attempt in the profile temp path was contaminated by parent bun-types; therefore there is no fresh, valid standalone F28 execution in this verification.

**Root cause and impact:** The test path requires an environment permission/value not granted by the committed command. Once F02 is fixed, the link-preview test can still fail before deployment behavior is tested.

**Next step:** Inject a disposable base URL or add only the named permission, then run the module with no general environment/network grants and rerun the exact combined CI command.

### F29 · P2 · UNRESOLVED — Canvas golden baselines mismatch

**Evidence:** Fresh focused Canvas golden execution reports four pixel mismatches, including selection/transform at 1.29% (2,593 px), edge repair, nested clipping, and locked/hidden/text HiDPI. The committed baselines at [canvas_golden_test.dart:55](test/features/canvas/canvas_golden_test.dart#L55) were not updated by remediation. The test generated failure images only in the isolated snapshot.

**Root cause and impact:** Current rendered output differs from committed baselines; the individual causes/platform parity remain unproven. Visual stability is not certified.

**Next step:** Reproduce on pinned CI platform, compare each current render to its baseline, and update only after design review confirms intended visual changes.

### F30 · P3 · UNRESOLVED — signed-out Notes route expectation differs

**Evidence:** Fresh [route_error_screen_test.dart](test/app/route_error_screen_test.dart#L271) run fails one case: expected /auth, observed /notes/canvas. Router guards are at [main.dart:201](lib/main.dart#L201) and [line 298](lib/main.dart#L298); the offline route matrix has a different explicit expectation at [authenticated_route_and_preference_matrix_test.dart:587](test/app/authenticated_route_and_preference_matrix_test.dart#L587). No route behavior or fixture change was made.

**Root cause and impact:** The tests model different auth/bootstrap states or intended offline access. This is a confirmed test-contract disagreement, not proof that the route behavior itself is wrong. Local availability/return-route behavior remains ambiguous.

**Next step:** Define and test explicit offline, signed-out-with-backend, and signed-in fixtures, including guarded cloud actions and redirects.

### F31 · P1 before affected worker image rollout · UNRESOLVED — worker advisory signals not triaged

**Evidence:** Pillow 12.3.0 and OpenTelemetry API 1.45.1 remain pinned at [requirements.lock:38](tool/ai_3d_worker/requirements.lock#L38); Pillow decode path remains at [providers.py:365](tool/ai_3d_worker/providers.py#L365). Fresh demo-worker tests pass but do not establish whether deployed GPU images contain/admit affected paths. No deployed SBOM was available.

**Root cause and impact:** The committed lock has the audit’s reported advisory matches; production image exposure and exploitability remain unknown. An affected image can carry image-processing or availability risk.

**Next step:** Compare each deployed image SBOM to the advisories, update reviewed compatible pins, rebuild, rescan, and test supported image inputs before rollout.

### F32 · P2 · UNRESOLVED — Web application bundle is large

**Evidence:** Fresh release build succeeded. Current main.dart.js is 13,945,990 bytes raw and 4,087,122 bytes gzip; CanvasKit WASM is 7,229,467 bytes. This confirms the size finding; startup latency/network transfer was not measured and no split/optimization remediation exists.

**Root cause and impact:** The shared Flutter entry includes multiple feature families. Large assets may slow cold authenticated/deep-link startup; actual user timing and transfer remain unmeasured.

**Next step:** Capture cold authenticated load, network transfer, and memory on representative devices; use attribution before considering deferred loading and verify route/UI stability.

### F33 · P2 · UNRESOLVED — redacted secret-scanner signals remain untriaged

**Evidence:** The audit’s redacted 237 generic-api-key matches remain the only evidence available; this verification did not repeat gitleaks or inspect raw values. No secret-scan triage/allowlist change is present, and no active credential was confirmed by the audit.

**Root cause and impact:** Agent-session/build artifacts make scanning noisy, increasing the chance of missing a real credential. Exposure is not established.

**Next step:** Privately classify provenance, rotate only a confirmed live credential, narrow allowlists to verified fixtures, and rescan complete canonical history while preserving redaction.

### F34 · P2 · UNRESOLVED — Web zoom test targets the former boot path

**Evidence:** Fresh [web_viewport_zoom_test.dart:10](test/web_viewport_zoom_test.dart#L10) execution fails because expected script lookup returns -1. Current shell still loads [index.html:277](web/index.html#L277), bootstrap dynamically adds scripts at [app_shell.js:62](web/app_shell.js#L62), and zoom policy remains in [viewport_zoom.js:1](web/viewport_zoom.js#L1).

**Root cause and impact:** The test inspects script tags in static HTML rather than the dynamic shipped bootstrap. It gives no assurance of initialization order on Flutter routes; pinch/keyboard behavior remains unverified.

**Next step:** Test the deployed entry point with cold cache and slow script loading, then exercise browser pinch magnification and virtual keyboard behavior.

## Fresh verification commands and results

All commands that generate artifacts ran in isolated copies under the system temp directory or E:\Temp; no application source/dependency files were edited in this verification. The primary test snapshot was:

C:\Users\MP2N2\AppData\Local\Temp\varian-verification-ccc494432d224d0995d8ef46e8155ec8

- flutter pub get --enforce-lockfile — passed in snapshot.
- dart format --output=none --set-exit-if-changed lib test tool — passed; 1,223 files scanned, 0 changed.
- flutter analyze — exit 1 with 19 info/warning diagnostics (10 warnings, 9 infos); 0 analyzer errors.
- flutter test --no-pub --reporter expanded test/features/canvas/responsive_node_editor_dialog_test.dart — failed, 4 cases.
- flutter test --no-pub --reporter expanded test/features/canvas/sprint34_node_editors_test.dart — passed, 7 tests.
- flutter test --no-pub --reporter expanded test/app/accessibility_route_matrix_test.dart — failed, 6 compact layout cases; desktop cases passed.
- flutter test --no-pub --reporter expanded test/app/route_error_screen_test.dart — failed, 1 route expectation case.
- flutter test --no-pub --reporter expanded test/web_viewport_zoom_test.dart — failed, 1 test.
- flutter test --no-pub --reporter compact test/features/canvas/canvas_golden_test.dart — failed, 4 Canvas goldens.
- flutter test --no-pub --coverage --reporter compact — failed: 3,695 passed, 168 failed, 7 skipped; measured line coverage 70.67%.
- Flutter release Web build — passed in 94.3 seconds. Flutter emitted a font asset warning for CupertinoIcons; no build failure.
- Python 3.12.13 worker lock install and coverage suite — passed: 16 tests, 67% coverage (above the 60% gate). The demo-provider suite is in-process and does not validate GPU production timeout/deployment behavior.
- Deno 2.9.6 exact CI command — failed before tests due frozen lock mismatch in a clean path; profile-temp attempt also lacked the LiveKit npm module.
- A direct standalone link-preview Deno attempt was not a valid F28 verification because the host’s parent bun-types polluted type resolution; the clean frozen command remains blocked by F02.

The full Flutter output is at C:\Users\MP2N2\AppData\Local\Temp\varian-verification-full-flutter-test.log; coverage output is in the isolated snapshot’s coverage/lcov.info. The separate clean Deno snapshot was E:\Temp\varian-deno-1fb396e520f14f62961c50a737d006fc.

## Regression risk, compatibility, and coverage limits

- **Candidate remediation regression risk:** The two-file test patch cannot change shipped application behavior, APIs, database state, or dependency resolution. It does leave the responsive editor suite red and does not test the actual embedded Canvas entry point; risk to CI trust and test coverage is high until revised.
- **Existing UI and functionality:** No UI or production behavior change is attributable to this test-only candidate patch. The large landing-screen diff is part of the dirty audit baseline; its preservation relative to the commit cannot be judged as a post-remediation change. Fresh compact route tests still reproduce visible overflow (F27).
- **Architecture/API compatibility:** No app API, route, schema, or public contract changes are attributable to candidate remediation. The release Web build verifies compilation of the current snapshot, not hosted auth, callback, or production API compatibility.
- **Data integrity/concurrency/security:** No fixes are present for autosave, CRDT, attachments, generation fencing, authorization hypotheses, or secret triage. The passing worker tests cover the demo provider and are not evidence for GPU/provider concurrency or deployed retention.
- **External and platform validation not performed:** No live Supabase re-query, migration replay, provider sandbox, GPU staging, Cloudflare/Firebase publish, hosted browser smoke, signed macOS/Android artifact, or real assistive-technology session was performed. The audit’s historical production metadata remains historical evidence, not a fresh post-remediation state check.
- **Hypotheses:** F17 and F25 remain explicitly unconfirmed. F20 is conditional on native release scope. F31 production exposure and F33 credential validity remain unknown. These are not marked false positives.
- **No false positive established:** The current evidence does not disprove an audit finding. No new production regression is attributable to the test-only candidate patch.

The detailed historical impact, root-cause analysis, and remediation recommendations remain in [AUDIT_REPORT.md](AUDIT_REPORT.md), ordered work and acceptance gates remain in [REMEDIATION_PLAN.md](REMEDIATION_PLAN.md). This verification does not certify the codebase as ready to ship while the listed release gates and unresolved findings remain.

## Assess-patch-risk result

This assessment is bound to the exact two-file candidate patch SHA above, not the entire dirty worktree. The risk validator accepted the JSON below. Recommendation: revise. Impact if wrong is moderate (test/CI trust only), regression likelihood is high because the changed responsive suite fails, protection is partial, recoverability is easy, and confidence is high for this bounded patch. No auto-merge recommendation is made.

<details>
<summary>Validated patch-risk JSON</summary>
<pre>
{
  "schemaVersion": 1,
  "patch": {
    "repository": "E:\\Flutter Proyek\\varian",
    "sourceType": "patch_file",
    "base": "ba5521bf9aaa283a87e8166a8f89f42fa1d49028",
    "head": "working-tree snapshot captured 2026-12-08; no commit created",
    "changedFiles": [
      "test/features/canvas/responsive_node_editor_dialog_test.dart",
      "test/features/canvas/sprint34_node_editors_test.dart"
    ],
    "sha256": "6b869a8af32f6c3f35a26ec524ecdd97608f0cfe339e4168346ec13de8fb1d7c"
  },
  "recommendation": "revise",
  "workflowLabel": "revise",
  "impact": {
    "rationale": "The assessed diff changes only Flutter widget tests, so it cannot alter shipped runtime behavior; it can leave CI red and provide misleading coverage for Canvas editing.",
    "rating": "moderate"
  },
  "regressionLikelihood": {
    "rationale": "The responsive suite fails four assertions at the exact assessed snapshot, and its helper does not use the production embedded editor contract.",
    "rating": "high"
  },
  "regressionProtection": {
    "rationale": "The changed test files execute and expose stale assertions, but there is no passing end-to-end test of the embedded production table editor; the complementary node editor suite passes.",
    "rating": "partial",
    "exactHeadChecksPassed": false
  },
  "recoverability": {
    "rationale": "The patch changes test files only and can be reverted without persistent state, migrations, or runtime rollout.",
    "rating": "easy"
  },
  "confidence": {
    "rationale": "The exact two-file patch is hashed and the changed suites were freshly executed from a clean snapshot with the tracked diff overlaid.",
    "rating": "high"
  },
  "applicability": {
    "rationale": "Both files are checked-in Flutter test suites and the patch changes CI-executed test behavior.",
    "status": "confirmed"
  },
  "statusQuoRisk": {
    "rationale": "The current test baseline remains red and important editor behavior is not reliably certified until the assertions match the supported widget entry point.",
    "rating": "high"
  },
  "autoMergeExclusions": [
    "other"
  ],
  "affectedRuntimeRoots": [
    "Flutter test suite: test/features/canvas/responsive_node_editor_dialog_test.dart",
    "Flutter test suite: test/features/canvas/sprint34_node_editors_test.dart"
  ],
  "importantCallers": [
    "canvas_editor_surface.dart:11808-11819 embedded table editor",
    "table_matrix_editor_modal.dart:12-24 constructor and embedding contract",
    "test/features/canvas/responsive_node_editor_dialog_test.dart:_showTableEditor"
  ],
  "riskDrivers": [
    "Four failures remain in the changed responsive node editor suite.",
    "The test helper opens a standalone modal while the supported Canvas path uses embedded editing.",
    "The patch removes the obsolete PollInlineEditor test; the retained PollInteractionDialog test covers a different supported surface."
  ],
  "protectiveFactors": [
    "No production source, public API, dependency, migration, or persisted state changes are included in this exact remediation patch.",
    "The existing PollInteractionDialog behavior test still passes.",
    "The test-only patch is directly reversible."
  ],
  "materialBoundaries": [
    {
      "counterexample": "The changed helper constructs TableMatrixEditorModal with the default embedded=false under showUiDialog; current tests then search for Material Dialog and the embedded Save & Close label and fail.",
      "runtimeRoot": "Canvas table editor rendered through the embedded path in canvas_editor_surface.dart",
      "result": "contradicted",
      "id": "responsive_table_editor",
      "invariant": "Responsive tests should exercise the same table edit contract used by the Canvas caller and assert visible, reachable actions.",
      "legitimateControl": "The live Canvas caller passes embedded=true and the current modal renders standalone and embedded footer branches separately."
    },
    {
      "counterexample": "The changed test measures a 16 px semantics element and fails its 44 px expectation, but the test does not perform a hit test against the full production embedded row.",
      "runtimeRoot": "Table checkbox row and its Shadcn checkbox callback",
      "result": "unresolved",
      "id": "checkbox_target",
      "invariant": "The action exposed to accessibility activation and pointer hit testing should meet the asserted minimum target.",
      "legitimateControl": "The row itself has a minimum height and wraps the checkbox in an onChange callback; a caller-level tap/semantics test is needed to establish the complete hit target."
    }
  ],
  "validation": [
    {
      "protects": "Changed responsive table editor layout, save, and checkbox assertions; 4 tests fail.",
      "status": "failed",
      "name": "flutter test --no-pub --reporter expanded test/features/canvas/responsive_node_editor_dialog_test.dart"
    },
    {
      "protects": "Supported node editor interactions, including PollInteractionDialog; 7 tests pass.",
      "status": "passed",
      "name": "flutter test --no-pub --reporter expanded test/features/canvas/sprint34_node_editors_test.dart"
    },
    {
      "protects": "Dart analysis; 19 info/warning diagnostics remain and no analyzer errors were reported.",
      "status": "failed",
      "name": "flutter analyze"
    },
    {
      "protects": "Dart formatting; 1,223 files scanned, 0 changed.",
      "status": "passed",
      "name": "dart format --output=none --set-exit-if-changed lib test tool"
    }
  ],
  "unknowns": [
    {
      "decisionCritical": true,
      "summary": "The intended contract for Canvas embedded versus standalone table editing is not documented in a dedicated test contract."
    },
    {
      "decisionCritical": true,
      "summary": "A full pointer/semantics hit test of the actual embedded checkbox row was not run."
    },
    {
      "decisionCritical": false,
      "summary": "The repository worktree contains unrelated pre-existing modifications; this assessment is bound only to the hashed two-file post-audit candidate patch."
    }
  ],
  "evidencePlan": []
}
</pre>
</details>

