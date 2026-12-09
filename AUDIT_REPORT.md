# Varian codebase audit

Audit date **2026-12-08** · Baseline **ba5521bf** plus tracked working-tree changes.

## Assessment

Hold broad production promotion. The Flutter analyzer is red, the locked Edge Function test command is blocked, and Canvas has independent source-confirmed paths to stale cloud state and inconsistent collaboration replay. The report records 34 findings, including 9 P1, 22 P2 and 3 P3. No P0 was established. This is a code and release-readiness assessment, with deployed Supabase metadata inspected separately from runtime behavior.

P0 means catastrophic, evidenced impact. P1 means credible data loss, service failure, or a blocker for a supported release. P2 means material functional, security, performance, or coverage risk. P3 means lower-impact code or maintenance debt. **Confirmed (source)** means the control flow or contract is established by inspection. It does not claim the failure was reproduced. **Hypothesis** means impact depends on a missing runtime or product-policy fact.

## Architecture and scope

| Area | Entry points and contracts reviewed |
| --- | --- |
| Flutter app and UI | [App composition and routing](lib/main.dart#L139), [design system](design-system/varian/MASTER.md), auth guards, feature providers, landing boot, Canvas editor and semantics. |
| Client persistence and collaboration | [Autosave](lib/features/canvas/state/autosave_controller.dart#L434), [remote service](lib/data/remote/supabase_service.dart#L2674), [CRDT engine](lib/features/collaboration/domain/crdt_engine.dart#L416), local note queue and workspace providers. Required invariants include monotonic revisions, account isolation, causally valid replay, and retryable partial writes. |
| Backend and services | [Supabase config](supabase/config.toml#L1), Edge Function handlers, migration order, billing, notes storage lifecycle, jobs and retry state, [3D worker](tool/ai_3d_worker/app.py#L115), and ComfyUI bridge. Reviewed role and storage boundaries and lifecycle transitions. |
| Shipping and validation | Web bootstrap and CSP, native runners and signing files, Windows CLI, [CI](.github/workflows/quality.yml#L12), dependency locks and deployment tools. |

The inventory covered 2,900 tracked paths. The review traced selected production-critical flows across these areas and included an independent code review. It was sampled within feature families. Generated builds, browser capture contents, historical agent artifacts, individual migrations outside traced contracts, and every Flutter leaf widget did not receive line-by-line review. The largest product subsystems require further targeted passes. File links point into the audited working tree.

## Findings

### F01 · P1 · Confirmed by analyzer · Canvas editor tests use removed APIs

- **Evidence and cause** — The analyzer reports eight errors, including undefined `TableMatrixEditorModal.show` and `PollInlineEditor`, with dynamic assignment errors cascading from those calls. Tests still reference entry points lost during editor changes. [Responsive dialog tests](test/features/canvas/responsive_node_editor_dialog_test.dart#L83) · [Poll test](test/features/canvas/sprint34_node_editors_test.dart#L133) · [Current editor](lib/features/canvas/presentation/widgets/table_matrix_editor_modal.dart#L12)
- **Impact** — Flutter quality is red and the two suites cannot compile. Regression coverage for editor interaction is lost.
- **Remediation and verification** — Exercise the supported editor through the surface and test the expected result at the same widths and states. Run both files, then the analyzer and full suite.

### F02 · P1 · Confirmed by command · Locked Edge Function checks fail before running tests

- **Evidence and cause** — The exact CI command with Deno 2.9.6, a fresh cache and a directory outside the host npm workspace reports a frozen lock mismatch for Supabase JSR/npm resolutions. The initial run under the host npm workspace also hit missing local LiveKit modules. [CI invocation](.github/workflows/quality.yml#L91) · [Lockfile](deno.lock#L1) · [LiveKit import](supabase/functions/meeting-remove-participant/index.ts#L2)
- **Impact** — The combined Edge CI command stops before tests. Individual modules can still pass against the same frozen lock, as recorded below.
- **Remediation and verification** — Define the intended Deno workspace and npm mode, regenerate only the reviewed Edge dependency graph with the pinned SDK, and run the exact CI command with a fresh Deno cache on Linux and Windows.

### F03 · P1 · Confirmed (source) · Canvas autosave can overwrite newer remote work

- **Evidence and cause** — Regular saves and the retry timer can enter cloud sync independently. They share a lifecycle epoch. The write path reads the server revision after preliminary async work and uses that newly fetched revision for the CAS instead of the revision from which the payload descends. [Save scheduling](lib/features/canvas/state/autosave_controller.dart#L434) · [Retry](lib/features/canvas/state/autosave_controller.dart#L724) · [Revision read](lib/data/remote/supabase_service.dart#L2674) · [CAS](lib/data/remote/supabase_service.dart#L2760)
- **Impact** — A delayed snapshot can win after a newer save, or a stale editor can overwrite a newer remote state. Local recovery may remain available. Diverged copies can also interrupt project opening. [Route handling](lib/features/home/presentation/project_route_screen.dart#L293)
- **Remediation and verification** — Serialize or coalesce per-project saves, retain account/project generation and the expected base revision, and send genuine conflicts to the existing recovery UI. Gate old and new requests with fakes and assert the final revision under reordering and two-editor scenarios.

### F04 · P1 · Confirmed (source) · Offline collaboration can discard edits or stall convergence

- **Evidence and cause** — Queue compaction rewrites non-adjacent same-node operations into an earlier slot using the later dot. The peer engine uses an actor high-water counter, so intermediate edits can be treated as already applied. Conflict resolution independently removes all pending local edits for the target, although detection is scoped to a field. The resolution vector can still depend on removed operations. [Compaction](lib/features/collaboration/state/collaboration_session_provider.dart#L38) · [Conflict path](lib/features/collaboration/state/collaboration_session_provider.dart#L2433) · [Replay rules](lib/features/collaboration/domain/crdt_engine.dart#L416)
- **Impact** — Peers can miss unrelated edits or buffer a resolution pending operations that were never sent. A later snapshot may repair some outcomes.
- **Remediation and verification** — Preserve allocated dots and dependencies, coalesce before allocation where safe, and express resolutions as causal operations. Compare full and restored-queue replay projections and vectors across interleaved targets and offline conflict/reconnect cases using fake replicas.

### F05 · P1 · Confirmed (source) · Interrupted note attachment operations can block a move or project deletion

- **Evidence and cause** — The client creates metadata, uploads, finalizes, and writes a cache across separate failure boundaries. Listing shows only ready records. SQL rejects moves and project deletion when unfinished attachment state remains. [Repository workflow](lib/features/notes/data/workspace_note_attachment_repository.dart#L56) · [Listing](lib/features/notes/data/workspace_note_attachment_repository.dart#L120) · [Move guard](supabase/migrations/20261021150000_workspace_note_attachments.sql#L594) · [Project guard](supabase/migrations/20261021150000_workspace_note_attachments.sql#L976)
- **Impact** — Ordinary interruptions can strand invisible rows or objects and block supported project operations. Cache failure after finalization can lead to duplicate retries.
- **Remediation and verification** — Retain the guards, add a durable idempotent attachment intent and recovery or expiry for stalled records, and handle cache failure independently. Inject interruptions at each step with fake storage or disposable Supabase and verify move/delete recovery and absence of duplicate ready objects.

### F06 · P1 · Confirmed (source) · Timed-out 3D work can keep using capacity after the semaphore is released

- **Evidence and cause** — The worker runs inference through `asyncio.to_thread`, times out the awaiting task, releases capacity and cleans or reuses attempt paths. Synchronous model inference can outlive that timeout. [Worker execution](tool/ai_3d_worker/app.py#L241) · [Timeout and cleanup](tool/ai_3d_worker/app.py#L346) · [Provider inference](tool/ai_3d_worker/providers.py#L511)
- **Impact** — Subsequent inference can overlap the previous thread and contend for GPU capacity or artifact paths.
- **Remediation and verification** — Hold capacity until execution exits or isolate providers in terminable processes. Fence attempt paths, progress and finalization. With a blocking fake provider, assert capacity remains occupied until termination and that the old attempt cannot affect the retry.

### F07 · P1 for Cloudflare rollout · Confirmed (source) · Deployment gate always aborts

- **Evidence and cause** — A literal throw occurs before the dry-run branch and Wrangler upload. The checked-in release script has no functioning Dart advisory check. [Deployment gate](scripts/deploy-cloudflare-pages.ps1#L61) · [Upload](scripts/deploy-cloudflare-pages.ps1#L102)
- **Impact** — The documented Cloudflare release path cannot build or publish as written. Active hosting and the path used by past releases were not established.
- **Remediation and verification** — Keep the gate fail-closed and wire a supported advisory check. Use test fixtures for success, detected advisory and scanner outage, then confirm the dry-run path reaches its intended completion without publishing.

### F08 · P2 · Confirmed (source) · Notes queue can starve unrelated projects

- **Evidence and cause** — The drain reads only the oldest 100 and skips retained entries. A decrypt error can occur outside the per-entry catch. [Queue loop](lib/features/notes/data/notes_sync_repository.dart#L170) · [Store query](lib/features/notes/data/notes_local_store.dart#L299)
- **Impact** — A full batch of paused or malformed operations can keep healthy later entries from syncing.
- **Remediation and verification** — Page deterministically across retained entries, isolate per-row failures, and preserve unsynced data. Seed more than 100 blocked rows and verify a later eligible operation still syncs.

### F09 · P2 · Confirmed (source) · Notes editor can publish partially folded CRDT state

- **Evidence and cause** — Opening the editor requests one deltas page of up to 1,000 and can materialize the result. The RPC validates the note revision but does not tie the supplied snapshot to a complete operation frontier. [Editor](lib/features/notes/presentation/notes_editor.dart#L434) · [Provider](lib/features/notes/state/workspace_notes_provider.dart#L403) · [Page cap and materialization](supabase/migrations/20261016120200_notes_crdt_collaboration.sql#L246)
- **Impact** — A heavily edited note can temporarily publish incomplete text. The operation log remains available for recovery.
- **Remediation and verification** — Complete paged catch-up before materialization, guard the operation frontier atomically, and compare against a full fold across more than 1,000 deltas with concurrent arrivals.

### F10 · P2 · Confirmed (source) · Generation submission and state updates lack attempt fencing

- **Evidence and cause** — 3D creation/retry can submit remotely before recording a durable reservation. Poll/cancel/retry can write job state after another transition wins. Video has similar update ordering. Worker completion after awaited preview can supersede cancellation. [3D create](supabase/functions/ai-3d/index.ts#L132) · [3D state](supabase/functions/ai-3d/index.ts#L190) · [Video state](supabase/functions/ai-video/index.ts#L654) · [Worker completion](tool/ai_3d_worker/app.py#L381)
- **Impact** — Competing requests or partial failures can duplicate billable submissions, regress state, or present the wrong attempt result.
- **Remediation and verification** — Reserve a durable attempt before submission, use provider idempotency or reconciliation, and CAS terminal transitions by attempt version. Use fake providers for interruption and delayed completion around cancel/retry.

### F11 · P2 · Confirmed (source) · Worker registry and queue limits do not guarantee retention or backpressure

- **Evidence and cause** — Job metadata lives in the process. Startup and retention depend on in-memory state. The terminal trim does not bound active admission, and queued jobs retain data before getting a semaphore slot. Edge treats worker lookup failure generically. [Worker registry](tool/ai_3d_worker/app.py#L115) · [Admission](tool/ai_3d_worker/app.py#L194) · [Retention](tool/ai_3d_worker/app.py#L678) · [Edge poll](supabase/functions/ai-3d/index.ts#L190)
- **Impact** — Restart or eviction can lose access before artifact expiry. Legitimate queued work can grow memory use without backpressure.
- **Remediation and verification** — Persist status and artifact indexing or reconcile lost jobs explicitly. Bound admission before retaining payloads. Verify restart, pre-expiry lookup, and backpressure in isolated demo tests.

### F12 · P2 · Confirmed (source) · GPU readiness and image reproducibility are unverified by the existing gates

- **Evidence and cause** — Production image inputs use a tag and dependency ranges while CI tests a different worker lock. Authenticated health returns supported provider names without initializing them. Container checks only test HTTP status. [Dockerfile](tool/ai_3d_worker/deployment/trellis2/Dockerfile#L29) · [Health handler](tool/ai_3d_worker/app.py#L168) · [Provider initialization](tool/ai_3d_worker/providers.py#L431) · [Worker CI](.github/workflows/quality.yml#L45)
- **Impact** — Builds can drift and a broken model or CUDA dependency can pass health checks.
- **Remediation and verification** — Pin the deployable image inputs, separate liveness from readiness, compare image manifests and run an isolated staged GPU smoke test including missing-runtime failure.

### F13 · P2 · Confirmed (source and metadata) · Billing event ordering and rollout need closure

- **Evidence and cause** — Missing revisions default to zero and the billing RPC permits distinct event IDs with equal revision to update state. The documented webhook is absent from the linked production function inventory. [Revision parsing](supabase/functions/billing-webhook/helpers.ts#L197) · [Entitlement update](supabase/migrations/20260914010000_create_workspace_billing_entitlements.sql#L174) · [Deployment contract](README.md#L431)
- **Impact** — Reordered valid events can regress entitlements. Provider billing via this integration is unverified in production and is a launch gate if automated billing is required.
- **Remediation and verification** — Require a reliable per-subscription ordering contract or reconcile canonical provider state. Reject conflicting equal versions. Verify with out-of-order sandbox fixtures and record approved endpoint registration before rollout.

### F14 · P2 · Confirmed (source) · Canvas semantics activation invokes the currently selected drawing action

- **Evidence and cause** — The generic “Canvas workspace” button simulates a center tap. That can insert a drawing point or trigger comment and insertion behavior, while the semantics hint lists gestures and Layers. Existing tests assert label and role only. [Semantics](lib/features/canvas/presentation/widgets/canvas_editor_surface.dart#L8489) · [Tool handling](lib/features/canvas/presentation/widgets/canvas_editor_surface.dart#L18334) · [Existing test](test/features/canvas/canvas_top_bar_test.dart#L918)
- **Impact** — A screen-reader activation can mutate the board with no description of what action or position it will use.
- **Remediation and verification** — Make workspace activation focus or describe it, then expose explicitly labeled keyboard and semantic commands. Verify the semantics action under Select and mutation-capable tools, with keyboard and a screen reader.

### F15 · P2 · Confirmed bootstrap path · Fresh signed-out visits bypass the Flutter landing redesign

- **Evidence and cause** — Browser boot leaves fresh signed-out root visits on the static shell. Flutter maps the root and Plus to the redesigned screen, and existing route tests start after Flutter boot. [Boot decision](web/app_shell.js#L24) · [Static content](web/index.html#L216) · [Flutter route](lib/main.dart#L269) · [Widget test](test/features/landing/landing_screen_test.dart#L155)
- **Impact** — The new landing experience is absent from the public root for that visitor path if the redesign was intended there.
- **Remediation and verification** — Define which implementation owns the public root and preserve its design in the deployed output. Verify a fresh profile, signed-in root, auth callbacks, and Plus against release assets.

### F16 · P2 · Confirmed (source) · Landing demo drafts have conflicting lifetime behavior

- **Evidence and cause** — The demo is given a fixed ID and seeded document at each mount, but the root Canvas service retains local autosave. Dispose can trigger a local write. [Live demo](lib/features/landing/presentation/landing_screen.dart#L421) · [Canvas defaults](lib/features/canvas/presentation/widgets/canvas_editor_services.dart#L65) · [Seed precedence](lib/features/canvas/presentation/widgets/canvas_editor_surface.dart#L1047) · [Dispose](lib/features/canvas/presentation/widgets/canvas_editor_surface.dart#L5325)
- **Impact** — Demo edits can appear saved and then disappear on the next visit. A later save can replace the prior local draft.
- **Remediation and verification** — Scope the demo as ephemeral or restore a dedicated draft with explicit reset. Edit, navigate away, revisit and assert the intended state and storage lifecycle.

### F17 · P2 · Hypothesis · Landing preview text can clip at increased text scaling

- **Evidence and cause** — The localized caption has a fixed left position and no right constraint inside a clipped stack. The existing narrow landing widget test runs without increased text scaling. The confirmed overflow in the Live Canvas status row is covered in F27. [Caption](lib/features/landing/presentation/landing_screen.dart#L678) · [Widget test](test/features/landing/landing_screen_test.dart#L169)
- **Impact** — Essential preview text may clip or overflow at narrow widths.
- **Remediation and verification** — If reproduced, constrain and wrap labels with the existing design tokens. Verify 320 and 390 logical pixels at 200% text in English and Indonesian, including visibility and focus order.

### F18 · P2 · Confirmed (source) · Web shell executes mutable third-party JavaScript

- **Evidence and cause** — The boot path injects a GitHub-backed jsDelivr URL without an immutable ref or integrity attribute. Cloudflare CSP allows jsDelivr, and Firebase supplies a report-only policy. [Loader](web/app_shell.js#L70) · [Firebase headers](firebase.json#L22) · [Cloudflare headers](web/_headers#L11)
- **Impact** — The application executes a resource whose contents can change outside a release. Provider or CDN availability can also affect rendering.
- **Remediation and verification** — Vendor or pin the reviewed asset with integrity verification and test cold load, blocked resource behavior and the 3D viewer on release hosting.

### F19 · P2 · Confirmed (source) · Shipping gates omit critical platform and database checks

- **Evidence and cause** — Quality runs Flutter on Ubuntu and omits shipping builds, disposable SQL migration/role tests and the bridge suite. The Firebase script formats/builds mutable input and publishes before its optional commit. The meeting checklist leaves authenticated cross-platform flows unverified. [Quality workflow](.github/workflows/quality.yml#L12) · [Firebase script](tool/deploy_firebase_hosting.ps1#L25) · [Meeting checklist](docs/video-meeting-release-checklist.md#L119)
- **Impact** — Green unit checks would still leave release artifacts, real database enforcement, and shipped platform flows unverified.
- **Remediation and verification** — Build immutable CI artifacts, replay migrations and run SQL and bridge suites in CI. Verify the exact artifact promoted, with disposable auth and meeting smoke checks before enabling the feature.

### F20 · P1 if shipping affected native platforms · Confirmed configuration

- **Evidence and cause** — Standard sandboxed macOS runner entitlements lack outbound client permission. Android release uses a placeholder application ID and debug signing. [macOS release](macos/Runner/Release.entitlements#L5) · [macOS debug](macos/Runner/DebugProfile.entitlements#L5) · [Android Gradle](android/app/build.gradle.kts#L19)
- **Impact** — Sandbox networking can block backend access on macOS. Android store distribution requires an owned identity and release signing. Platform release scope and signed artifacts were not verified.
- **Remediation and verification** — Add the macOS client entitlement and confirm it on a signed build against disposable Supabase. Configure an owned Android application ID and external release signing, then validate the signed bundle through the internal track.

### F21 · P2 · Confirmed (source) · Canvas checkpoints duplicate content and shorten useful history

- **Evidence and cause** — Snapshots include a fresh timestamp in the serialized model. Two persistence paths check for duplicates using full serialization, with the history provider retaining up to 20 checkpoints. [Snapshot creation](lib/features/canvas/state/autosave_controller.dart#L186) · [Checkpoint writes](lib/features/canvas/state/autosave_controller.dart#L379) · [Serialization](lib/domain/models/document.dart#L72) · [Retention](lib/features/history/history_provider.dart#L225)
- **Impact** — Unchanged flushes can churn serialization and I/O while evicting distinct recovery points.
- **Remediation and verification** — Use one checkpoint writer and a canonical content comparison that excludes timestamps. Verify repeated flushes preserve history count and existing distinct revisions.

### F22 · P2 · Confirmed (source) · Trash refresh can leave Notes in a loading state

- **Evidence and cause** — Normal list refresh advances the same generation used by trash. Trash can return early on mismatch before clearing its loading flag. [List generation](lib/features/notes/state/workspace_notes_provider.dart#L603) · [Trash load](lib/features/notes/state/workspace_notes_provider.dart#L644)
- **Impact** — Overlapping actions can leave the trash spinner active until a further refresh.
- **Remediation and verification** — Separate account epoch and per-list request generations. Test refresh overlap and account switch with fake delayed reads.

### F23 · P3 · Confirmed by analyzer and source · Editor ownership and dead code raise change cost

- **Evidence and cause** — The Canvas state class spans over 22,000 lines and owns keyboard actions, rendering, export and gestures. The analyzer identifies ten unused editor/inspector declarations, including matrix, component, and timeline paths. A direct import/export inventory found mutual feature-level coupling, with 24 AI-to-Canvas and 16 Canvas-to-AI declarations. These are directory-level counts. [AI dependency](lib/features/ai/data/agent_cli_session_executor.dart#L11) · [Canvas dependency](lib/features/canvas/utils/canvas_image_cache.dart#L12) · [State class](lib/features/canvas/presentation/widgets/canvas_editor_surface.dart#L323) · [Unused editor](lib/features/canvas/presentation/widgets/canvas_editor_surface.dart#L5745) · [Unused inspector](lib/features/canvas/presentation/widgets/inspector_extended_sections.dart#L820)
- **Impact** — Large changes cross state and UI boundaries, increasing regression and review effort. Frame-time impact remains unmeasured.
- **Remediation and verification** — Remove only verified dead code after restoring tests, and extract existing cohesive command paths in small stages. Give shared data contracts a single owner and reduce mutual imports as the commands move. Run Canvas behavior and visual regression checks and profile representative documents before attributing rendering cost.

### F24 · P3 · Confirmed by inventory · Committed generated outputs dilute source review

- **Evidence and cause** — The inventory has 419 tracked browser capture files, 391 tracked `.omc` files, and 201 files across two tracked build output directories. Ignore rules cover some other output paths. [.gitignore](.gitignore#L29) · [Browser output](.playwright-mcp/) · [Build output](build-varian-auth-review-20261127/)
- **Impact** — Generated churn increases clone and review cost. Captures also warrant a retention and privacy review before distribution. No private-data exposure was established by this inventory.
- **Remediation and verification** — Specify retained release evidence and local-only outputs before removing anything. Use CI upload or a designated evidence store. Verify fresh runs do not create new tracked scratch artifacts.

### F25 · P2 · Hypotheses · Authorization and initial snapshot invariants need explicit contracts

- **Evidence and cause** — 3D create checks project edit access, while subsequent actions check job ownership and polling can refresh artifact links. It is unclear whether product policy preserves artifact access after project membership is revoked. 3D admission checks global availability and project role, while workspace governance models an allow-generation decision. CRDT snapshot SQL locks an existing row before a general upsert, so first-write ordering needs separate validation. [3D rules](supabase/functions/ai-3d/index.ts#L455) · [Job owner lookup](supabase/functions/ai-3d/index.ts#L517) · [Workspace governance](lib/features/ai/domain/ai_governance.dart#L281) · [Snapshot SQL](supabase/migrations/20260909000003_harden_crdt_snapshot_order.sql#L66)
- **Impact** — Conditional risk to expected revocation, governance enforcement or first-snapshot convergence. No production policy violation or data loss was demonstrated.
- **Remediation and verification** — Document role and generation contracts and add disposable role-matrix and normal concurrent-initialization tests. Enforce approved rules at the service boundary and make any snapshot dominance condition atomic.

### F26 · P2 · Confirmed (source) · AI project history mixes jobs when switching projects

- **Evidence and cause** — The root-wide controller stores jobs in a shared list. Restore returns early for an empty target project, UI renders the shared list, and the next save writes all jobs into the target project history. Provider conversation messages use a separate project filter. [Restore and save](lib/features/ai/state/ai_provider.dart#L155) · [Global provider](lib/features/ai/state/ai_provider.dart#L929) · [UI list](lib/features/ai/presentation/ai_panel.dart#L592) · [Storage](lib/data/local/local_storage_service.dart#L1432)
- **Impact** — A user can see prompts and results from the previous project and persist mixed records in local history. External disclosure was not established.
- **Remediation and verification** — Scope job lists by project, validate mixed legacy records, and fence async completion against its original project. Test A → empty B → A, late completion and concurrent clear actions.

### F27 · P2 · Confirmed by Flutter tests · Landing headers overflow on compact layouts

- **Evidence and cause** — The route matrix logs right overflows of 80 pixels under compact defaults and 407 and 341 pixels under accessibility stress, pointing to the fixed rows at lines 166 and 376. The first row and the landing-owned Live Canvas status row lay out horizontal content without a sufficient small-width fallback. [Landing page](lib/features/landing/presentation/landing_screen.dart#L166) · [Demo header](lib/features/landing/presentation/landing_screen.dart#L376) · [Route matrix](test/app/accessibility_route_matrix_test.dart)
- **Impact** — Part of the Flutter landing layout can be off-screen. The static public shell coverage is tracked in F15.
- **Remediation and verification** — Keep the visual hierarchy and tokens, and allow width-aware wrapping and stacking. Run both existing accessibility matrices and inspect focused and visible controls in the release build. The caption-specific risk in F17 remains open.


### F28 · P2 · Confirmed by Deno tests · Link preview smoke test lacks the environment permission required by the HTML path

- **Evidence and cause** — Under CI's allowlist the seven-case handler suite fails on a public IPv6 HTML fixture. The HTML path constructs a favicon URL through `assetUrl`, which reads `SUPABASE_URL`. The exact module passes all seven cases when granted that single named permission with a disposable URL. [CI allowlist](.github/workflows/quality.yml#L99) · [Assertion](supabase/functions/link-preview/index_test.ts#L198) · [Asset URL builder](supabase/functions/link-preview/index.ts#L400)
- **Impact** — Resolving F02 alone leaves a failing test for valid HTML previews. The audit did not observe a production IPv6 outage.
- **Remediation and verification** — Set a disposable base URL and grant its named test permission, or inject the base URL through the existing dependency boundary. Re-run the module with no general environment or network access and then the combined CI command.

### F29 · P2 · Confirmed test failures · Golden output differs from the visual baseline

- **Evidence and cause** — The Windows suite reported pixel differences for authentication and at least four Canvas goldens, including selection/transform, nested clipping, edge repair and HiDPI locked/hidden text. The immediate test failure is a pixel mismatch. The causes of individual image differences and CI-platform parity remain unverified. [Auth golden](test/features/auth/auth_screen_test.dart#L95) · [Canvas goldens](test/features/canvas/canvas_golden_test.dart#L55)
- **Impact** — The current checks cannot certify visual stability. Blanket baseline updates could hide genuine regressions.
- **Remediation and verification** — Compare the current snapshot and its committed baseline on the pinned CI platform, reproduce selected cases by file, and review each intended visual change against the current design before updating any golden.

### F30 · P3 · Confirmed test failure · Signed-out Notes route expectation requires clarification

- **Evidence and cause** — The Windows frame test expects signed-out Notes Canvas to redirect to auth, but the observed route was `/notes/canvas`. The current router uses Notes-specific authorization and a separate matrix explicitly expects offline Notes access without bootstrap or a session. The test suites model different session/bootstrap states and expectations. [Notes guard](lib/main.dart#L201) · [Canvas route](lib/main.dart#L298) · [Windows test](test/app/route_error_screen_test.dart#L256) · [Offline route matrix](test/app/authenticated_route_and_preference_matrix_test.dart#L587)
- **Impact** — Route tests leave ambiguity about supported local access and return paths. The intended behavior for the failing fixture remains open. Server-side authorization remains independently gated.
- **Remediation and verification** — Pin explicit offline, signed-out-with-backend, and signed-in provider fixtures to the intended contract. Check local availability, guarded cloud paths and expected return redirects for each fixture.

### F31 · P1 before enabling an affected worker image · Confirmed dependency matches, production exposure unverified

- **Evidence and cause** — `pip-audit` reported 43 advisory entries across Pillow 12.3.0 and OpenTelemetry API 1.45.1 in the committed lock. Pillow decodes source images in provider paths. Upstream lists Pillow 13.0.0 and OpenTelemetry API 1.45.2 as fixes for the observed entries. The deployed image package inventory and provider-specific exposure were not verified. [Lock pins](tool/ai_3d_worker/requirements.lock#L38) · [Pillow usage](tool/ai_3d_worker/providers.py#L365) · [Pillow security release](https://pillow.readthedocs.io/en/stable/releasenotes/13.0.0.html) · [OpenTelemetry advisory](https://github.com/advisories/GHSA-mf5v-w3w3-f6cg)
- **Impact** — An affected image can carry image-processing memory safety or availability risk where the affected formats or code paths are admitted. Trace-context processing impact depends on runtime instrumentation. The advisory count is a scanner result with potential aliases.
- **Remediation and verification** — Compare the deployed image SBOM to the advisories, bump compatible pins in reviewed worker and GPU image locks, rebuild, rerun the advisory scan and existing demo tests, and exercise ordinary supported image fixtures in staging.

### F32 · P2 · Confirmed build size, performance impact unmeasured · Main Web bundle is large

- **Evidence and cause** — A Flutter 3.44.8 release build produced `main.dart.js` at 13,945,990 bytes raw and 4,086,799 bytes under local gzip level 6. CanvasKit WASM was 7,229,467 bytes raw. The application compiles a large shared entry that directly imports and routes multiple feature families. The unbooted static landing shell already limits public-root startup work. [App imports](lib/main.dart#L1) · [Routes](lib/main.dart#L267) · [Web boot](web/app_shell.js#L24)
- **Impact** — The measured asset size warrants checking cold authenticated loads and deep-link startup. Request size on release hosting, latency, and which variant loads per browser were not measured.
- **Remediation and verification** — Baseline network transfer, startup timings and memory on representative devices before splitting features. Use build size attribution to prioritize deferred loading, and verify that routing and visual behavior remain stable.

### F33 · P2 · Confirmed scanner signals, credential exposure unverified

- **Evidence and cause** — Gitleaks 8.30.1 reported 237 redacted `generic-api-key` matches across local refs: 228 under agent-session artifacts, 6 in two attachment tests, and 3 in a historical build tree. It logged Git stderr and reported scanning 173 commits. Committed session and build outputs make broad matching noisy. Individual values were not authenticated and no active secret was confirmed. [Session artifacts](.omc/state/session-end-jobs/) · [Test context](supabase/functions/notes-attachment-rehome/helpers_test.ts#L62) · [CI secret scan](.github/workflows/quality.yml#L101)
- **Impact** — Current signals need triage before claiming the history is clean. Artifact noise increases the chance a meaningful signal is missed.
- **Remediation and verification** — Privately classify matches by provenance, rotate any credential confirmed live, narrowly allowlist verified fixtures, and exclude future scratch outputs at the source. Repeat the redacted scan on the complete canonical history and resolve the scan diagnostic.

### F34 · P2 · Confirmed test failure · Web zoom verification targets the old boot path

- **Evidence and cause** — The zoom test checks script tags directly in HTML and receives `-1` for both lookups. The page now loads `app_shell.js`, which dynamically appends the zoom policy and async Flutter bootstrap without waiting for the former to load. The policy itself installs observers and adjusts touch action. [HTML entry](web/index.html#L277) · [Boot sequence](web/app_shell.js#L62) · [Zoom policy](web/viewport_zoom.js#L1) · [Failing test](test/web_viewport_zoom_test.dart#L6)
- **Impact** — The existing test provides no assurance of early zoom setup on Flutter routes. Behavior on browser pinch and virtual keyboard remains unverified.
- **Remediation and verification** — Make the initialization order explicit and test the deployed entry path with cold cache, slow script loads, pinch magnification, and the on-screen keyboard. Keep Canvas pointer behavior and the static shell intact.

## Production Supabase inspection

Read-only CLI checks against the linked production project returned **75 matching migration versions**, **nine active Edge Functions**, and RLS enabled on **51 of 51 public tables** and **10 of 10 storage tables**, including ordinary and partitioned tables. The nine functions were asset-library, link-preview, workspace-health, workspace-retention, notes-attachment-rehome, meeting-token, meeting-remove-participant, ai-3d, and ai-video. Billing webhook was absent. For deployed functions explicitly configured in the repository, metadata for gateway JWT verification matched the local overrides. [Supabase configuration](supabase/config.toml#L1) · [Billing deployment instructions](README.md#L430)

Catalog inventory also found 74 public and 8 storage policy records and 119 public SECURITY DEFINER functions. Effective EXECUTE grants included 2 overloads of read_canvas_share for anon and 80 functions for authenticated. These counts are an inventory, and individual grants and function bodies require a role-by-role review. Version parity does not establish matching SQL bodies. Deployed function content, policy predicates, storage enforcement, tenant behavior, secret presence and rotation, provider operation, latency, backups and rollback remain unverified. The inspection accessed migration and catalog metadata only. No migration, deployment or data change was performed.





## Validation

### Static analysis and formatting

- Flutter 3.44.8 / Dart 3.12.2 with locked dependency resolution passed. Dart format checked 1,223 files with zero changes.
- `flutter analyze --no-pub` failed with 27 diagnostics, including 8 errors and 10 warnings. The remaining 9 were informational. [Flutter CI](.github/workflows/quality.yml#L12)
- Python 3.12.13 ran the worker lock in an isolated environment. Ruff lint and formatting, mypy strict over eight files, generated OpenAPI drift check, and guide link checks passed.
- `dart pub outdated --no-dev-dependencies --json` returned 104 package entries, including 27 direct and zero flagged discontinued. Newer versions alone do not establish a defect. OSV Scanner 2.7.1 parsed 289 entries in `pubspec.lock` and reported no matches. It did not support the committed Deno lock format. Python advisory results are in F31. No lockfiles were changed.

### Tests and coverage

- **Flutter suite failed** with 3,685 passed, 167 failed and 7 skipped in 14 minutes 51 seconds. Failures included two Canvas files that did not compile, responsive and semantic assertions, interaction and dialog regressions, and visual comparisons. The largest repeated cluster was the authenticated route/preferences matrix (16 failures). Canvas asset handling, the inspector, the import dialog and the compact route matrix each reported 6 failures. Individual root causes were triaged selectively. The independently executed LCOV gate passed at **70.32%** (106,436/151,363 measured lines). The coverage denominator reflects instrumented code in this run and does not represent complete behavior or platform coverage. The threshold result leaves the red test gate unresolved.

- Worker API and demo provider passed 16 tests and the 60% coverage gate, with **67% overall**. The measurement includes worker test code. `app.py` reached 82%, `providers.py` 56%, and the Blender modules 0%.
- ComfyUI bridge passed 11 tests. Markdown link checker passed 3 unit tests and validated both reports.
- Combined locked Deno suite failed at dependency resolution. Running modules individually with the same frozen lock gave **78 passing cases, one failing case, and one blocked module**. The blocked file was `notes-attachment-rehome/index_test.ts`. With the narrowly scoped test environment change in F28, all seven link-preview handler cases passed. That isolated rerun does not make the checked-in CI command green.

### Build checks

- **Web release passed.** Flutter built the app and its Wasm dry run succeeded. The compiler reported an expected-versus-bundled Cupertino icon font warning. No browser trace, accessibility-device pass, or production upload was performed.
- **Android debug build passed.** Gradle produced the debug APK. Existing plugin Kotlin Gradle Plugin and deprecation warnings remain. Store signing, installation and Android interaction were outside this check.
- **Windows desktop release passed.** The build produced the Release runner executable. The media plugin emitted a CMake developer warning. Packaged installation and authenticated runtime smoke were outside this check.
- **Windows CLI release and CTest passed.** Configured with `VARIAN_BUILD_AGENT_CLI_TESTS=ON`; the single CTest executable passed. This covers the CLI test executable and its unit cases, without claiming packaged app IPC or UI coverage.

### Coverage limits

Verification used temporary copies of tracked files with current tracked modifications overlaid. Untracked workbench files and recordings were preserved in place and omitted from test inputs. Runtime tests used fixtures or disposable test values. Docker was unavailable across the configured contexts, so local Supabase migration replay, SQL contract execution, and authenticated browser QA could not run. iOS, macOS and Linux native builds require host toolchains outside this Windows session. Production provider, payment, meeting, GPU and physical assistive-technology tests were unverified. This audit does not certify all tenants, platforms, or production behavior.









