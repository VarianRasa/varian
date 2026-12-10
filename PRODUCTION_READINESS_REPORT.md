# Varian Production Readiness Report

Date: 2026-12-10
Branch: `feat/sprint1-miro-canvas-ergonomics`
Baseline commit: `ba5521bf9aaa283a87e8166a8f89f42fa1d49028` (`feat(landing): restore landing at root on existing hosting`)
Scope snapshot: HEAD plus uncommitted working-tree changes (392 `git status` entries at assessment time; includes Phase 4.1 test stabilization, security fixes, performance fix, UI/UX fixes, and QA evidence — nothing staged or committed by these assessments)
Prior reports reviewed: `SECURITY_REPORT.md`, `PERFORMANCE_REPORT.md`, `UI_UX_QA_REPORT.md`, `TEST_REPORT.md`, `TEST_STABILIZATION_REPORT.md`, `REMEDIATION_PLAN.md`, `SECURITY_MODEL.md`, `AGENTS.md`, `README.md`

## Verdict: CONDITIONAL GO (final pass, 2026-12-10)

> **Superseded by execution.** This report's original NO-GO verdict stands for the tree as assessed. A subsequent owner-approved execution pass closed the blockers with evidence; the current verdict for the `1.0.0+2` artifacts (tag `v1.0.0` at `b191d5d6`) is **CONDITIONAL GO** for the Web+Windows+Android scope. Closed: B-1 (upload-key signing verified), B-2 (migration pushed + fresh-reset verified), B-4 (branch/tag pushed, CI green 5/5 run `48400818928`, manual deploy workflow written and its action pin verified). Mitigated: B-6 (global error-reporting hook installed; hosted transport still needs an owner account). Partially closed with disclosed limits: B-3 (server-side Realtime policies live; dashboard toggle unverified), B-5 (hosted dump taken; vanilla-Postgres restore blocked by platform coupling — correct path documented; hosted PITR tier unverified). Deployed this pass: all 10 Edge Functions (billing-webhook first hosted deploy v1) and web `1.0.0+2` to Firebase Hosting (https://varian.web.app, browser-smoked, zero console errors). Remaining owner-gated conditions are listed in `RELEASE_CHECKLIST.md` §Progress log — final pass. The body below is the original assessment, preserved unchanged for provenance.

**Do not release to production from this working tree.** The code quality gates are green (see Verification), but release blockers remain in platform signing, hosted-backend deployment, deploy automation, backup/recovery, and observability. None of these were fixed or verified in this assessment, and none can be waived by green tests. A CONDITIONAL GO becomes defensible only after blockers B-1 through B-6 are closed with evidence (see `RELEASE_CHECKLIST.md`).

This report does not deploy anything. No migration was pushed, no function deployed, no hosting publish performed.

## Blockers (must close before any production release)

### B-1. Android release artifacts are signed with the debug key

`android/app/build.gradle.kts` release build type uses `signingConfigs.getByName("debug")` (with an in-file TODO to add a real signing config). Verified this run: `apksigner verify` on the freshly built `app-release.apk` reports `Signer #1 certificate DN: C=US, O=Android, CN=Android Debug`, SHA-256 `aa10381b109f250e517981cf2bc0e23d07e2b1f43b080ece9f1998027146a95e`. No `key.properties`, no upload keystore exists in the repo (and none should be committed). The universal APK (216.9 MB), the AAB (172.7 MB), and the split APKs (arm64 87.3 MB, armeabi-v7a 64.9 MB, x86_64 87.5 MB) all inherit this debug signature. A debug-signed artifact cannot be uploaded to Google Play and must not be distributed as a release. iOS is in the same state by inspection: bundle identifier is still the template placeholder `com.example.varian`, no entitlements/ExportOptions signing assets were found, and iOS was not built (no macOS host).

### B-2. Security migration `20261209125545` is applied only locally

76 migrations exist under `supabase/migrations/`; the local stack has all of them applied (`supabase migration list --local` ends at `20261209125545_security_hardening_followups.sql`, verified this run). That migration carries the SEC-01 Realtime authorization policies and the SEC-02 room-code throttling. It has **not** been pushed to the hosted project, and a fresh-reset (`supabase db reset`) verification was never completed (SECURITY_REPORT residual R-2). Shipping the client without the server half leaves the High findings open on production. The dblink loopback helper in SEC-02 also carries portability caveats if the hosted Postgres topology differs.

### B-3. Realtime Authorization on the hosted project is unverified

SEC-01's fix assumes the migration lands and, ideally, that Realtime Authorization is enabled in the hosted dashboard. Neither was confirmed from this environment (no hosted project access was used, by design of the prior assessments). If Realtime Authorization is disabled hosted-side and the migration is missing, `canvas_room:<projectId>` broadcast remains unauthenticated as before.

### B-4. No deployment pipeline and no release record

The only GitHub workflow is `.github/workflows/quality.yml` (format, analyze, tests, coverage, worker, Deno, browser E2E, secret scan). There is no deploy workflow for Firebase Hosting (web), Windows distribution, Android, Edge Functions, or migrations; `firebase.json` exists (hosting `varian`, public `build/web`, SPA rewrite, hardening headers, report-only CSP) but no automated or documented publish step was found beyond per-feature snippets in `README.md` (`supabase db push --linked`, `supabase functions deploy …`). There are no git tags, no changelog/release-notes process, and `pubspec.yaml` is still at the template `version: 1.0.0+1`. There is no immutable release record tying an artifact to a commit, so provenance and rollback have nothing concrete to reference. The 392-entry dirty worktree compounds this: the release candidate does not exist as a commit.

### B-5. No backup/restore procedure has been executed or documented

Repository-wide search found no rollback, backup, PITR, `pg_dump`, or restore procedure for the hosted database, Storage buckets, or Edge Function configuration (only product-feature mentions of backup/restore in requirements docs). `REMEDIATION_PLAN.md` itself requires "Verify backup recovery, operational ownership, and rollback in staging" before production promotion — that verification has not happened. A migration or function deploy gone wrong would have no rehearsed recovery path.

### B-6. No crash reporting or client observability

`pubspec.yaml`/`pubspec.lock` contain no Sentry, Crashlytics, Firebase Crashlytics, PostHog, or analytics dependency. `lib/main.dart` sets `ErrorWidget.builder` to a fatal-error surface and logs roughly 30 `debugPrint` sites (bootstrap, router save blocks, settings decode, WebView2 init, collaboration start) — useful locally, stripped/empty in release, and sent nowhere. There is no `FlutterError.onError`/`PlatformDispatcher.onError`/`runZonedGuarded` global handler. The Python worker does emit structured JSON logs with request IDs and its OpenAPI schema check passes, and Supabase platform logs exist server-side, but client crashes in production would be invisible. Polling a canvas app blind is not a release posture.

## High items (close or explicitly accept with owner sign-off)

- **H-1. Hosted data unverified.** All database, security, and performance numbers are local-loopback (Docker Supabase). Hosted Auth settings (anonymous sign-in scope, email confirm, redirect allowlist for the production origin), Storage bucket policies, and function secrets (`SUPABASE_SERVICE_ROLE_KEY`, `BILLING_WEBHOOK_SECRET`, `AI_3D_WORKER_TOKEN`, LiveKit keys, provider keys) were not inspected. Edge Functions read many `Deno.env` secrets; their hosted presence/correctness is unproven.
- **H-2. Feature flags must stay off until each gate passes.** Meeting is gated by `VIDEO_MEETING_ENABLED` + `LIVEKIT_URL` (correctly off by default; media join was never exercised against a real LiveKit server). Billing webhook, AI 3D worker, and GPU providers have their own enable flags and legal-approval env gates in `ai-3d`. `REMEDIATION_PLAN.md` requires provider/platform/monitoring checks per feature before enabling. A release build must ship with these off unless each checklist row is evidenced.
- **H-3. Security residuals R-4..R-12 remain.** DNS rebinding against literal-host URL gates, Windows WebView2 without navigation interception, buffered-before-cap reads in comment attachments and PDF inflation, raw URL passthrough in direct link-card media branches, per-isolate rate-limit buckets, worker artifact token in query string (24h TTL), TRELLIS ML dependency reproducibility, and one subagent-thin Edge/worker review track. None is a proven Critical, but they are disclosed risks, not closed items.
- **H-4. Performance residuals R-1..R-10 remain.** Cloud body-search requires opening a note; no frame/heap/cold-start harness; `Image.network` without `cacheWidth`; no pagination on notes/projects lists; production latency unmeasured. The one confirmed bottleneck (notes bodies in list queries, −94.4% bytes) is fixed and measured locally only.

## Area-by-area evaluation

### Production build configuration — FAIL (signing), PASS (buildability)

Fresh release builds this run: web with production `SUPABASE_URL` define succeeds (`main.dart.js` 13,972,855 bytes; total output 78.7 MB; static shell present), Windows release succeeds (`varian.exe` built; release dir 887.7 MB dominated by the untracked local `libreoffice/` tree, 690.3 MB, which is a packaging decision, not source), Android APK + AAB + splits succeed. All three are buildable; none is shippable as-is (B-1). Known build warnings are recorded honestly: Kotlin Gradle Plugin deprecation notices from 6 plugins, and icon font tree-shake notices (the missing `CupertinoIcons` family is expected — the app uses shadcn Lucide icons by design). PowerShell `NativeCommandError` surfacing on Gradle stderr is a shell artifact, not a build failure; artifacts were verified on disk with sizes and timestamps.

### Environment variables and secrets — CONDITIONAL PASS (client), UNVERIFIED (hosted)

Client config is build-time only via `String.fromEnvironment`/`bool.fromEnvironment` (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`/`SUPABASE_ANON_KEY`, `SUPABASE_AUTH_REDIRECT_URL`, `ALLOW_RUNTIME_SUPABASE_CONFIG` default false, asset-library proxy flags, meeting defines). The checked-in defaults point at the hosted project URL with a public publishable key, which is correct for a Supabase client (authorization must come from RLS — and the security pass verified RLS hardening locally). No service-role key, `.env`, `key.properties`, `google-services.json`, or keystore is tracked (`git ls-files` clean; `.gitignore` covers `.env*` except examples). Runtime user-supplied backend config exists for BYOK providers and is now cleared on sign-out (SEC-03 fix). What is **not** verified: hosted Auth/redirect configuration, hosted function secrets, and whether production web builds are always produced with explicit `--dart-define` values rather than relying on defaults (acceptable for the public key, but the release checklist pins the exact commands).

### Dependency management and reproducible builds — PASS with disclosed debt

All four lockfiles are committed and enforced in CI: `pubspec.lock` (`flutter pub get --enforce-lockfile` passes locally; 103 packages have newer incompatible versions available — normal constraint drift, not a failure), `deno.lock` (`--frozen` Deno run passes, 84/84), `e2e/package-lock.json` (`npm ci` in CI), `tool/ai_3d_worker/requirements.lock` (worker installs and tests pass; Pillow 13.0.0 / opentelemetry-api 1.46.1 targeted upgrade landed in the security pass). GitHub Actions are SHA-pinned with `persist-credentials: false`; Dependabot covers npm `/e2e` and the worker Docker path. Debt: pub-ecosystem vulnerability status is inconclusive (OSV probing was inconclusive in the security pass; no local scanner was run this assessment either), the worker lock pins older FastAPI/httpx/starlette than a fresh compile would resolve (scheduled upgrade, R-8), and `deno.lock` retains an older supabase-js entry by design. Toolchain pins: Flutter 3.44.8, Python 3.12, Deno v2.9.6, Supabase CLI 2.116.0 — all matched between CI and this environment.

### CI/CD pipelines — PASS (CI), FAIL (CD)

`quality.yml` runs five jobs: Flutter (format gate, analyze, full tests with coverage gate ≥60%, artifact upload), worker (locked install, markdown-link check, OpenAPI schema check, Ruff lint/format, `mypy --strict` on 8 files, tests with ≥60% coverage), Edge Functions (frozen Deno), browser E2E against a disposable local Supabase (with diagnostics upload on failure), and a full-history gitleaks secret scan. This is a strong verification pipeline. It is **not** a delivery pipeline: no job builds release artifacts, publishes hosting, deploys functions/migrations, or creates a GitHub Release. Deployment is manual and undocumented as a procedure (B-4).

### Database migrations — CONDITIONAL

76 sequential migrations, all applied locally with no drift (`migration list --local` clean). The security follow-up migration is included and locally verified. Open: fresh-reset verification never completed; hosted push never done; no staging rehearsal; no down-migration practice (Supabase migrations here are forward-only, so rollback = compensating migration + restore, see `ROLLBACK_PLAN.md`). The SEC-02 dblink helper assumes a loopback-reachable Postgres — verify on hosted before relying on room-code lockout there.

### Backup and recovery — FAIL

No documented or exercised backup, PITR, restore, or disaster-recovery procedure for Postgres, Storage, or Auth config (B-5). Supabase hosted backups/PITR exist as platform features, but which tier the project has, retention, and restore ownership are all unverified from this environment.

### Logging and observability — FAIL (client), PARTIAL (server)

Client: `debugPrint`-only, no forwarding (B-6). Worker: structured JSON logs (`http_request_completed`, `job_queued/processing/completed/failed` with `request_id`, `duration_ms`, sanitized error codes) — genuinely good. Edge Functions: platform logs only, no app-level telemetry found. No uptime/health probing of the hosted system, no alerting evidence, no dashboards, no SLOs. `workspace-health` function exists with no-disclosure health payloads (tested), which is a foundation, not an observability stack.

### Crash reporting and monitoring — FAIL

None installed (B-6). First production crash would present as user reports only. `ErrorWidget.builder` shows a fatal surface but reports nothing.

### Error recovery and graceful degradation — PASS (locally evidenced)

This is a relative strength: Supabase bootstrap deferred past first frame with route guards (`_hasActiveSupabaseSession` prevents constructing cloud repositories against a null client); legacy migration deferred and failure-tolerant; router blocks navigation when a durable save fails rather than losing work (`Project exit blocked by durable save`); autosave debounced (800 ms); notes save fencing; share/meeting invalid-link states render explicit errors; meeting media controls correctly disabled pre-join; offline/local vault mode for notes; bounded imports (`BoundedZip`) reject oversized archives with explicit errors; worker fails closed without a token (503 with instructions) after SEC-04. Caveat: these behaviors are proven by widget/unit tests and local runtime passes, not by hosted chaos testing.

### Deployment and rollback strategies — FAIL

No pipeline, no tags, no release record, no rollback plan existed before this assessment (B-4, B-5). `ROLLBACK_PLAN.md` (companion to this report) now defines the manual procedure; it has not been rehearsed.

### Scalability and reliability — CONDITIONAL

Stateless client against managed Supabase (Postgres/PostgREST/Auth/Realtime/Storage) scales horizontally at the platform layer. Application-level ceilings are disclosed, not hidden: no list pagination (full corpus fetch per list, mitigated by the notes summary projection), in-memory per-isolate rate limits on Edge Functions, local-first canvas documents with snapshot sync (large-board JSON main-isolate cost unprofiled beyond 1,000 nodes), worker queue capacity behavior fenced by tests but not load-tested, Realtime broadcast authorization dependent on B-2/B-3. No load test, soak test, or hosted latency measurement exists.

### Documentation and release management — CONDITIONAL

Unusually thorough audit trail (`SECURITY_REPORT.md`, `PERFORMANCE_REPORT.md`, `UI_UX_QA_REPORT.md`, `TEST_STABILIZATION_REPORT.md`, `AUDIT_REPORT.md`, `VERIFICATION_REPORT.md`, `REMEDIATION_PLAN.md` with explicit production-promotion criteria), `AGENTS.md` validation commands, `README.md` per-feature deploy snippets, `DESIGN.md` design system. Missing for release management: versioning policy, changelog, release branch/tag process, ownership/on-call, incident runbook, status page. The dirty 392-entry worktree must be triaged into commits (or discarded) before any candidate exists.

### Platform-specific release requirements — FAIL (all native stores), PASS (web hosting config)

- **Web (Firebase Hosting):** `firebase.json` is production-shaped (SPA rewrite, security headers incl. report-only CSP, `no-cache` on `main.dart.js`/`index.html`/`flutter_bootstrap.js`/`version.json`, 1-day cache on static assets). Remaining: publish procedure, CSP promotion from report-only after a clean violation window, custom-domain/TLS verification (platform-provided), and confirming `frame-ancestors` matches the real domains.
- **Android:** debug-signed (B-1), template applicationId `com.example.varian`, universal APK 216.9 MB (Play requires AAB — builds fine at 172.7 MB), no privacy/policy artifacts, no device smoke test (no device/emulator connected; `flutter devices` = Windows/Chrome/Edge). Kotlin-plugin deprecation warnings will become build failures in a future Flutter; schedule plugin upgrades.
- **Windows:** builds; binary never launch-smoked in these passes; 887.7 MB release dir includes the 690 MB untracked LibreOffice tree — decide ship-as-is, optional download, or exclude before calling it a release artifact. No installer (MSIX/NSIS), no code-signing evidence.
- **iOS:** not built (no macOS host in this environment); template bundle ID `com.example.varian`; no signing assets. Treat iOS as out of scope until a Mac pipeline exists.
- **macOS/Linux targets:** directories exist (`macos/`, `linux/`) but no builds were executed or evidenced in any pass. Out of scope until verified.

## Verification executed in this assessment (fresh, 2026-12-10)

| Gate | Command | Result |
| --- | --- | --- |
| Format | `dart format --output=none --set-exit-if-changed lib test tool` | 1,250 files, 0 changed |
| Analyze | `flutter analyze --no-pub` | No issues found |
| Flutter tests + coverage | `flutter test --no-pub --coverage --reporter=compact` | **4,087 passed / 0 failed / 7 skipped**; coverage 73.61% (111,875/151,980), ≥60% gate pass |
| Coverage threshold | `py tool/check_lcov_threshold.py coverage/lcov.info --minimum 60` | 73.61%, pass |
| Worker tests | `.venv\Scripts\python.exe -m coverage run --source=tool.ai_3d_worker -m unittest tool.ai_3d_worker.test_worker` | 17/17 pass in 1.386s |
| Worker coverage | `coverage report --fail-under=60` | 67% total, pass |
| Worker lint/format/types | Ruff check, Ruff format --check (15 files), `mypy --strict` (8 files) | All pass |
| OpenAPI schema | `.venv python -m tool.ai_3d_worker.export_openapi --check` | Current (note: system `py` lacks `httpx`; the venv interpreter is the supported path) |
| Deno Edge tests | `deno test --frozen --lock=deno.lock … supabase/functions` | 84/84 pass |
| E2E runner guards | `npm run test:runner --prefix e2e` | 6/6 pass (full browser journey not re-run; last evidenced pass in prior passes against local stack) |
| Markdown links | `check_markdown_links.py AGENTS.md` + its unit tests | Clean; 3/3 |
| Lockfiles | `flutter pub get --enforce-lockfile`; `--frozen` Deno; `npm ci` (CI) | Pass |
| Web build (prod defines) | `flutter build web --release --no-pub --dart-define=SUPABASE_URL=https://jnpxpylzzskaukgwhuzg.supabase.co` | Pass; `main.dart.js` 13.32 MiB, total 78.7 MB |
| Windows build | `flutter build windows --release --no-pub` | Pass; `varian.exe` built (not launch-smoked) |
| Android builds | `flutter build apk`, `flutter build appbundle` | Pass (APK 216.9 MB, AAB 172.7 MB) — **debug-signed, see B-1** |
| APK signature | `apksigner verify --print-certs` | Verifies v2; signer = Android Debug (blocker) |

The 7 skipped tests are the documented opt-in/platform guards (live agent provider smoke ×2, storage integration ×1, media decoder native matrix ×4), each executed successfully via its own guarded path in prior passes; they are not silent skips.

Not executed this assessment: full browser E2E journey (runner guards only; journey last passed in prior passes and in CI config), hosted Supabase queries of any kind, fresh `supabase db reset`, Windows launch, Android install/device smoke, iOS/macOS/Linux builds, pentest, load test, restore drill, any deploy command.

## Consolidated residuals (disclosed, not waived)

Security R-1..R-12 (hosted Realtime Authorization unverified; fresh-reset unverified; regex-only URL validation; DNS-rebinding exposure; WebView2 navigation interception absent; buffer-before-cap reads; raw-URL media branches; worker dependency pinning lag; committed build bundles; per-isolate rate limits; worker HTTP topology + artifact-token-in-querystring; thin Edge/worker deep-review track). Performance R-1..R-10 (cloud body-search parity; no frame/heap harness; model-mapping cost; image decode sizing; tracked bundles ~250 MB in history — note current tracked `build-*` bundles are smaller but `.playwright-mcp/` (419 files) and `.omc/` (391 files) are tracked and inflate the repo; cold-start cost; pagination; empty-body ambiguity; local-only numbers; LibreOffice packaging). UI/UX R-UI-1..R-6 remainders (Windows launch, Android device, LiveKit media join, dedicated dialog-Escape runtime journey, trusted-OS-pointer drag, worktree hygiene).

## What CONDITIONAL GO requires

1. Commit a clean release candidate (triage the 392 dirty entries; no QA artifacts in source).
2. Real Android signing (upload keystore in CI secrets, `key.properties` from secret, bump `version:` from `1.0.0+1`) and re-verify signer DN; decide iOS scope explicitly (in with Mac pipeline, or formally out).
3. Fresh-reset verify all 76 migrations, push `20261209125545` to hosted, confirm Realtime Authorization enabled, verify hosted Auth/Storage/function-secret configuration against a written record.
4. Execute and record one backup/restore drill (PITR or dump/restore) on staging; rehearse `ROLLBACK_PLAN.md` once.
5. Ship crash reporting (e.g. Sentry/Crashlytics) with release-health on at least one platform, plus basic alerting on `workspace-health`.
6. Publish web build through the documented manual procedure, promote CSP after a report-only window with zero unexplained violations, keep meeting/billing/GPU feature flags off until their individual gates pass.
7. Add a deploy workflow (or a signed manual runbook with named owner) producing tagged, immutable artifacts; record provenance (commit SHA, lockfile hashes, signer fingerprint) per release.

See `RELEASE_CHECKLIST.md` for the executable form and `ROLLBACK_PLAN.md` for recovery.

## Files produced by this assessment

- `PRODUCTION_READINESS_REPORT.md` (this file)
- `RELEASE_CHECKLIST.md`
- `ROLLBACK_PLAN.md`

No production systems were modified. No deployment was performed or approved.

## Update 2026-12-10 (checklist execution, same day)

Owner-approved execution progress (detail in `RELEASE_CHECKLIST.md` progress log):

- Candidate commit `7146f242` created from the dirty tree (source/tests/docs only; QA artifacts, golden failure diffs, and signing material excluded and gitignored). Not pushed.
- Local fresh-reset verified: all 76 migrations apply from empty (`supabase db reset --local`), SEC-01/SEC-02 objects present.
- Hosted migration `20261209125545` pushed with owner approval; hosted head now matches local; hosted objects verified (`canvas_room_policies=2`, attempts table, helpers). **B-2 closed.** Hosted room-code lockout probe remains inconclusive (email-confirmation flow blocks disposable signup probing; `mailer_autoconfirm=false`) — local behavior proven, hosted throttling evidence still open. Realtime Authorization dashboard toggle still not directly confirmed (B-3 narrowed: server-side policies now exist).
- Hosted secrets inventory complete by name (22 secrets); all 9 Edge Functions ACTIVE (versions predate current source — redeploy still required, notably ai-video limiter). Auth: signup on, autoconfirm off, anonymous on. Accessory finding: `BILLING_WEBHOOK_SECRET` and `RETENTION_JOB_SECRET` share a digest — owner to confirm intentional or rotate.
- Android signing implemented: upload keystore generated outside the repo (`%USERPROFILE%\.varian-signing\varian-upload.jks`, SHA-256 `28e0315c…c8`), `applicationId`/`namespace` `com.varian.canvas`, release config wired via gitignored `key.properties` with debug fallback. AAB/APK rebuilt; signer DN verified `CN=Varian, OU=Canvas, O=Varian…`; emulator install + launch smoke passed (landing renders, no FATAL). **B-1 closed, conditional on the owner backing up the keystore and passwords immediately.**
- Windows release binary launch-smoked (responsive window, then stopped). Interactive sign-in inside the binary not exercised.
- Still NO-GO for production publish until: web hosting publish + smoke, Edge Function redeploys, crash reporting, backup/restore drill + rollback rehearsal (B-5), hosted lockout/Auth evidence (B-3 remainder), version bump/tag/release record (B-4 remainder), and CI confirmation on the pushed candidate. No web publish, function deploy, or push was performed in this execution pass beyond the approved single migration.
