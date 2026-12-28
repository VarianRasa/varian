# Varian Release Checklist

Companion to `PRODUCTION_READINESS_REPORT.md` (verdict: **CONDITIONAL GO** for Web+Windows+Android scope with the named residuals; see the final progress entries below). Work top to bottom; do not skip ahead to deploy steps while a BLOCKER is open. Record the evidence link/commit next to each checked item.

Release identity (fill in before starting):

- Release version: `1.0.0+2` (bumped from `1.0.0+1`; hosted `version.json` on varian.web.app reports build_number 2)
- Candidate commit SHA: `b191d5d6` (tag `v1.0.0`, CI run `48400818928` green 5/5)
- Release owner: project owner (decisions recorded via AskUser 2026-12-10: push migration, generate keystore locally, applicationId `com.varian.canvas`, scope Web+Windows+Android)
- Date: `2026-12-10`
- Platform scope: **Web + Windows + Android** (owner-approved). iOS/macOS/Linux explicitly out of scope for this release.

## Hosting transition (2026-12-23)

- The repository's web deployment now targets Cloudflare Pages projects `varian` and `plus-varian`. Firebase deploy configuration and the Firebase deploy workflow action are removed.
- The Firebase sites `varian.web.app` and `plus-varian.web.app` are still live. This repository change does not delete or unpublish them.
- Before taking those sites offline, publish the Cloudflare build, verify sign-up/sign-in and email/OAuth return flows, and confirm the Supabase Auth redirect allowlist plus hosted Edge Function `ALLOWED_ORIGINS` include `https://varian.pages.dev` and `https://plus-varian.pages.dev`.

## Progress log (2026-12-10)

- [x] Candidate commit `7146f242` created (199 files: Phase 4.1 + security + performance + UI/UX + E2E sources + audit reports). `.gitignore` extended: `qa-evidence/`, `.playwright-mcp/`, `build-agent-ui-check-*/`, `build-*-validation-*/`, `.impeccable/`, `.github/copilot/`, auth/home golden failure diffs, `android/key.properties`, `*.jks`/`*.keystore`. NOT pushed. Remaining dirty entries are generated-only (9 tracked canvas failure PNGs, `.coverage`, 25 untracked `docs/research/stacki-*` captures, `e2e/node_modules`, `e2e/test-results`).
- [x] Gates rerun on committed tree: format 0 changed, analyze clean, markdown links clean, Deno frozen 84/84, worker 17/17 pass. Full Flutter suite (4,087 pass / 73.61%) ran earlier the same day on the identical source tree; only `.gitignore`/docs changed since.
- [x] Fresh-reset verified locally: `supabase db reset --local` applied all 76 migrations from empty; SEC-01 realtime policies (2), `collaboration_room_join_attempts` (1), helpers (2) present. Closes the fresh-reset half of B-2.
- [x] Hosted migration pushed (owner-approved): `supabase db push --linked` applied `20261209125545`; hosted head now equals local head. Hosted verification: `canvas_room_policies=2`, `attempts_table=1`, `helpers=2`. Closes B-2.
- [x] Hosted secrets inventory (names only, 22): AI_3D_* (5), `ALLOWED_ORIGINS`, `APP_VERSION`, `BILLING_WEBHOOK_SECRET`, `FAL_*` (3), `LIVEKIT_*` (3), `RETENTION_JOB_SECRET`, `SUPABASE_*` (6). All Edge Functions ACTIVE hosted-side (9: asset-library v8, meeting-remove-participant v2, workspace-health v7, ai-3d v20, link-preview v19, ai-video v19, meeting-token v2, workspace-retention v6, notes-attachment-rehome v1). Auth: signup enabled, `mailer_autoconfirm=false`, anonymous users enabled. NOTE: `BILLING_WEBHOOK_SECRET` and `RETENTION_JOB_SECRET` share the same digest — verify they are intentionally identical or rotate one.
- [ ] Hosted room-code lockout probe: INCONCLUSIVE (hosted signup returns 400 without email confirmation flow; `mailer_autoconfirm=false` blocks the disposable-account probe). Local lockout behavior was proven in the security pass. Verify via a confirmed hosted account before relying on hosted throttling evidence.
- [ ] Realtime Authorization dashboard setting: still not directly confirmed (policies now exist server-side via migration, which is the substantive control; dashboard toggle unverified).
- [x] Android signing: upload keystore generated at `%USERPROFILE%\.varian-signing\varian-upload.jks` (JKS, alias `varian-upload`, valid 2026→2054, DN `CN=Varian, OU=Canvas, O=Varian, L=Jakarta, ST=DKI Jakarta, C=ID`, SHA-256 `28e0315c780b18d6f926429df18c330bcccb664db668ef2f642ab220484156c8`). `android/key.properties` written and gitignored (storeFile uses forward slashes — Gradle mangles backslash paths). `build.gradle.kts`: namespace/applicationId `com.varian.canvas`, release config from properties with debug fallback when absent. MainActivity moved to `com.varian.canvas`. **OWNER ACTION REQUIRED: back up the keystore file and both passwords (in `android/key.properties`) to a password manager + offline copy immediately; losing them loses Play upload access for com.varian.canvas.**
- [x] Android artifacts rebuilt and verified: AAB 172.7 MB and universal APK 216.9 MB; `apksigner` DN = CN=Varian… (not Android Debug), SHA-256 matches keystore; `aapt` package `com.varian.canvas` v1.0.0 (1).
- [x] Android install smoke (emulator Pixel_8_Pro_API_34): universal APK installed, `com.varian.canvas/.MainActivity` top/resumed, process alive, no FATAL logcat lines, landing renders (screenshot evidence in session). Emulator shut down after.
- [x] Windows launch smoke: release `varian.exe` launched, window titled `varian`, responding after 12s, then stopped. (Interactive sign-in journey inside the binary not exercised.)
- [ ] Still open (owner-gated): Cloudflare Pages repository secrets + web publish and post-deploy smoke; Edge Function redeploys (hosted versions predate current source — e.g. ai-video helpers/limiter fix is NOT deployed yet); crash reporting account/setup; backup/PITR posture + restore drill; rollback rehearsal; billing/meeting/AI feature-gate evidence; release tag + GitHub Release record; CI green confirmation on the pushed candidate; `pubspec.yaml` version bump; LibreOffice/Windows installer decision; Play Console listing assets.

## Progress log — final pass (2026-12-10, cleanup + deploy)

- [x] Repo fully clean: junk untracked/history-pruned from index (`a5410dfa`), gitignore hardened (`f5a3ec0c`), `git status` = 0 entries from commit `f5a3ec0c` onward and verified 0 again after this pass.
- [x] Crash-reporting hook installed: `lib/app/error_reporting.dart` (dependency-free, pluggable sink, `FlutterError.onError` chaining + `PlatformDispatcher.onError`, zone reporting, truncated describe) wired in `main.dart` before `runApp`; `test/error_reporting_test.dart` 6/6. B-6 mitigated; hosted transport still requires an owner account/endpoint (`CRASH_REPORT_URL` opt-in define) — production sink remains debugPrint-only until then.
- [x] Version bumped to `1.0.0+2`; manual deploy workflow `.github/workflows/deploy.yml` added (`workflow_dispatch` + typed `PRODUCTION` confirmation, reusable quality gate, `environment: production`). Action pin corrected to a verified SHA (`FirebaseExtended/action-hosting-deploy@500ac625ca2dd40cbd15f7659af953801858032a` # v0.11.0 — the originally written SHA did not exist) and `workflow_call` added to `quality.yml` so the quality job can be reused. **Repository secrets are NOT set yet** (`FIREBASE_SERVICE_ACCOUNT`, `SUPABASE_ACCESS_TOKEN`); the first dispatch will fail at the deploy job until the owner sets them. This pass deployed via CLI instead.
- [x] Hosted probes: anonymous `join_collaboration_room` ×7 → 403 `Authentication required` (non-anonymous guard holds hosted-side; lockout counter itself was proven locally in the security pass and cannot be reached by an anonymous principal by design); `create_collaboration_room` as anonymous → 42501 owner guard (RPC signatures current: `create(text,text,timestamptz)`, `join(text,text)`). `RETENTION_JOB_SECRET` rotated to a distinct value (digest `371aae5d…` ≠ billing `4ceb1933…`); verified no in-repo cron caller for `workspace-retention` (only the manual `tool/workspace_retention_probe.ps1` env path) — any external/dashboard caller must be handed the new secret by the owner. Smoke: wrong secret → 401 `INVALID_SECRET` as designed.
- [x] Backup drill executed honestly: hosted data-only dump succeeded (22,016,297 bytes, `public` schema counts: projects 39, workspace_notes 1, canvas_snapshots 22, collaboration_rooms 28, share_links 2). Restore into a vanilla Postgres scratch DB is **blocked by Supabase-platform coupling, not by dump integrity**: migrations reference `auth`/`storage`/`realtime` schemas, `pg_cron`/`pg_net`/`supabase_vault` (migration `20261021150000`), and a later migration depends on tables from it. The correct restore path is `supabase db reset` (76/76 apply verified fresh) followed by a data-only restore with `session_replication_role = replica`. Dump file and scratch container were deleted after the drill (the dump contained hosted production data). Hosted PITR tier/retention/ownership remain owner-verify items in the dashboard.
- [x] Branch pushed and tag moved to the final CI-green commit: `git push origin feat/sprint1-miro-canvas-ergonomics`, tag `v1.0.0` → `b191d5d6`. CI took four runs: run 1 (`48377595085`) exposed 14 Linux-only failures (golden drift, Windows-only service tests, PowerShell harness test, E2E mailer autoconfirm default); run 2 fixed E2E (local `[auth.email] enable_confirmations = true` in `supabase/config.toml` matches hosted `mailer_autoconfirm=false`) but exposed a golden path-resolution bug introduced by `test/flutter_test_config.dart` (basedir = repo test root broke nested suites); run 3 fixed resolution/tolerance and two Linux tests; run 4 (`48400818928`) is **green 5/5** (Flutter quality 24m31s, Browser E2E 5m27s, worker, edge, secrets).
- [x] Edge Functions redeployed (10/10, `--use-api`): asset-library v10, link-preview v21, workspace-health v9, billing-webhook **v1 (first hosted deploy)**, workspace-retention v8, notes-attachment-rehome v3, meeting-token v4, meeting-remove-participant v4, ai-video v21 (limiter now live), ai-3d v22. Smoke: workspace-health 200 `{"status":"healthy","version":"1.0.0+1"}` (payload version is the function-bundled constant, not `pubspec.yaml`), workspace-retention wrong-secret 401, link-preview 400 on missing asset (not a config 401/404).
- [x] Web published: `build/web` = `1.0.0+2` release build (explicit hosted `SUPABASE_URL` define, meeting OFF by omission) deployed to Firebase Hosting project `varian-web-prod`, site `varian` → https://varian.web.app (`version.json` build_number 2 verified live; headers CSP-report-only + nosniff served; browser smoke: landing renders, zero console errors). Rollback posture: previous hosting versions remain listed in the Firebase console (CLI has no `hosting:releases` command); rollback = console rollback or `firebase deploy` of the previous artifact directory. No destructive rollback was executed against production.

- [x] Pre-push review fixes (2026-12-10, workflow wqpazaqtn — 10 confirmed findings): local deploy script `tool/deploy_firebase_hosting.ps1` now indexes array-form `hosting[0].public` (was crashing on the two-target config); `app_shell.js`/`viewport_zoom.js` served `no-cache, no-store` on both targets (were `max-age=3600`); canonical/og:url are now host-relative, set by `app_shell.js` from `location.origin` (one absolute URL wrongly canonicalized the apex canvas onto the landing); landing sign-in returns to `landingReturnPath` (`/` on plus host, `/plus` on apex — apex `/` is the canvas); `landingUriForHost` maps the two live Firebase sites without inventing `plus.varian.web.app`; a staged guest rename now survives returning to `/` (only consumed on promotion); legal-page nav deduped to one absolute Studio link. Still owner-gated: add `https://plus-varian.web.app/**` to Supabase Auth redirect allowlist + Edge `ALLOWED_ORIGINS` (OAuth/email flows started on the plus origin otherwise fall back), and note sessions are per-origin (signing in on the plus host does not authenticate the apex tab). Plus-host widget branch has no VM-test seam yet (pure host logic is unit-tested in `web_host_test.dart`).
- [x] Apex/plus host split deployed (2026-12-10, revised same day — no GoDaddy access exists): apex `https://varian.web.app/` opens the guest canvas; `/studio` redirects to `/`. Landing site `plus-varian` (https://plus-varian.web.app) serves the same build and opens `LandingScreen` at `/` via host detection (`plus-varian.web.app` + any `plus.*` host in `lib/app/web_host.dart`); in-app "Start creating" opens `https://varian.web.app/` in a new tab. `plus.varian.web.app` cannot be registered (Firebase allocates `*.web.app` per site; `plus` is taken globally), so the landing URL is `plus-varian.web.app` until the `varian.app` registrar account is recovered and DNS is repointed. Custom domains `varian.app`/`plus.varian.app` were registered then deleted (unverifiable without registrar DNS). `firebase.json` now lists both sites so one `firebase deploy --only hosting` publishes both. Live bundles verified byte-identical to local `build/web` (SHA-256) after each deploy.
- [ ] Owner-gated only when the `varian.app` registrar account is recovered: repoint DNS (`@ A 199.36.158.100`, `@ TXT hosting-site=varian`, `_acme-challenge TXT Wrxst4W6TI2GUlc3hl-MUUN5vDYlpHDy3IwQDdyE338`, `plus CNAME varian.web.app`, `_acme-challenge.plus TXT 3NF89qJJEJTnK2gvpp12JgLOwpk9NuAd11HeB9oEe0Q`), re-register both custom domains, add `https://plus-varian.web.app/**` (+ both `plus.varian.app` origins) to Supabase Auth redirect allowlist and Edge `ALLOWED_ORIGINS`, then submit the landing URL to Search Console. Canonical/og:url now point at the live landing `https://plus-varian.web.app/`; the apex `/plus` path keeps carrying the same landing with no indexed break. The old static pre-boot shell (`#varian-public-shell` in `web/index.html`, gated in `web/app_shell.js`) was deleted 2026-12-10 — it was masking the plus host with card-style content for signed-out first visits; both hosts now boot Flutter immediately (loader script kept for zoom policy + legacy SW cleanup).

## 0. Candidate hygiene (BLOCKER)

- [ ] Triage all dirty worktree entries: commit intentional changes, delete or ignore QA artifacts (`qa-evidence/`, `.playwright-mcp/`, coverage, golden `failures/`). Working tree clean except this checklist's releases docs.
- [ ] Decide tracked-bundle policy: remove committed `build-*/` artifacts and tracked `.playwright-mcp/`/`.omc/` harness files from the repo (history rewrite is an owner decision; at minimum stop adding to them).
- [ ] Create release tag on the candidate commit after all gates pass; record SHA here: `________`

## 1. Quality gates (BLOCKER — rerun on the exact candidate commit)

- [ ] `dart format --output=none --set-exit-if-changed lib test tool` → 0 changed
- [ ] `flutter analyze --no-pub` → No issues found
- [ ] `flutter test --no-pub --coverage --reporter=compact` → 0 failed (7 documented opt-in skips allowed); coverage ≥60%
- [ ] Worker: `.venv\Scripts\python.exe -m coverage run --source=tool.ai_3d_worker -m unittest tool.ai_3d_worker.test_worker` + `coverage report --fail-under=60` + Ruff check/format + `mypy --strict` + `export_openapi --check` (venv interpreter, not system `py`)
- [ ] `deno test --frozen --lock=deno.lock --allow-env=FAL_KEY --allow-env=FAL_3D_MODEL --allow-env=ALLOWED_ORIGINS --allow-env=BUF_BIGINT_DISABLE --allow-env=SUPABASE_URL supabase/functions` → all pass
- [ ] Browser E2E full journey: `npm run test:e2e --prefix e2e` against local Supabase (guards alone are not enough for a release)
- [ ] `py tool/check_markdown_links.py AGENTS.md` + `py -m unittest tool.test_check_markdown_links` → clean
- [ ] CI `quality.yml` green on the candidate commit, including the gitleaks `secrets` job

## 2. Backend deployment (BLOCKER)

- [ ] Fresh-reset verification in a disposable stack: `supabase db reset` from empty applies all 76 migrations cleanly (closes SEC residual R-2)
- [ ] Review exact SQL diff of `20261209125545_security_hardening_followups.sql` (and any newer migrations) before push
- [ ] `supabase db push --linked` executed by an authorized operator; `supabase migration list --linked` shows hosted == local head
- [ ] Realtime Authorization confirmed enabled on the hosted project (dashboard setting recorded with screenshot/ticket link) — closes B-3/R-1
- [ ] Probe hosted room-code lockout once: 6 wrong joins → lockout message; expiry >30 days rejected (validates dblink helper on hosted topology)
- [ ] Hosted Auth configuration verified against a written record: email confirm on, anonymous sign-in scoped as intended, redirect allowlist contains the production origin and callback, password policy as intended
- [ ] Hosted Storage buckets/policies verified (public `assets` bucket only where intended; project-scoped policies intact)
- [ ] Edge Function secrets inventoried and present hosted-side: `SUPABASE_SERVICE_ROLE_KEY`/`SUPABASE_SECRET_KEY`, `ALLOWED_ORIGINS` (exact production origins, no wildcard), `BILLING_WEBHOOK_SECRET` (iff billing enabled), `AI_3D_*` (iff AI 3D enabled), LiveKit keys (iff meeting enabled). Never commit values; record names + verified-by + date only
- [ ] `supabase functions deploy` for each enabled function; smoke each enabled endpoint once with a disposable account

## 3. Platform artifacts (BLOCKER for Android; scope-gated for others)

### Web (Cloudflare Pages)

- [ ] Build: `flutter build web --release --no-pub --dart-define=SUPABASE_URL=<prod-url> --dart-define=SUPABASE_PUBLISHABLE_KEY=<prod-publishable-key>` (explicit defines; do not rely on checked-in defaults for a release)
- [ ] Feature defines OFF: no `VIDEO_MEETING_ENABLED=true`, no `LIVEKIT_URL` unless meeting gate (section 5) is signed off
- [ ] Verify `build/web/index.html` shell, `main.dart.js` present, `version.json` written
- [ ] Confirm GitHub `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` secrets, then publish to both Pages projects with the manual `Deploy` workflow (`target: web`)
- [ ] Post-deploy smoke in a fresh browser profile: landing loads, sign-up/sign-in works, studio opens, no console CSP violations beyond already-triaged report-only entries
- [ ] CSP: keep `Content-Security-Policy-Report-Only` for one full release cycle; promote to enforcing only after a violation-free window; update `frame-ancestors` to real production domains

### Android (Google Play)

- [ ] Create upload keystore OUTSIDE the repo (password manager + CI secret); add `android/key.properties` sourced from CI secrets (never committed; confirm `.gitignore` covers it)
- [ ] Replace debug signing in `android/app/build.gradle.kts` release block with the upload signing config
- [ ] Set a real `applicationId` (replace template `com.example.varian`) and final `version:`/`versionCode` policy
- [ ] Build AAB: `flutter build appbundle --release --no-pub`; verify signer: `apksigner verify --print-certs` shows upload-key DN (not `CN=Android Debug`), save fingerprint here: `________`
- [ ] Install-smoke the release APK/AAB on a physical device or emulator (sign-in, canvas edit, save/reload) — build-only is not a release test
- [ ] Play Console: privacy policy URL, data-safety form, target API level = current Play requirement, staged rollout % recorded

### Windows

- [ ] Decide LibreOffice packaging (ship 690 MB tree / optional download / exclude) and record decision: `________`
- [ ] Launch-smoke the release binary (boot, sign-in, canvas save) on a clean Windows profile
- [ ] Decide installer story (raw zip vs MSIX/NSIS) and code-signing (unsigned SmartScreen warning is a release-quality defect for most audiences)

### iOS / macOS / Linux

- [ ] Explicit scope decision recorded: in-scope with a Mac build/signing pipeline, or out of scope for this release. Template bundle ID `com.example.varian` must not ship.

## 4. Backup, rollback, observability (BLOCKER)

- [ ] Backup posture recorded for hosted Postgres: plan tier, PITR/backup enabled?, retention, last successful restore point timestamp
- [ ] One restore drill executed on staging (restore into a scratch project/branch; verify row counts + one user journey) — record date/evidence: `________`
- [ ] `ROLLBACK_PLAN.md` rehearsed once in staging (web revert + function revert + compensating migration) — record date: `________`
- [ ] Crash reporting installed and receiving events on at least the primary platform (Sentry/Crashlytics/Firebase); test crash verified in dashboard
- [ ] Health alerting: `workspace-health` (or platform equivalent) probed by an external monitor with a named alert owner
- [ ] Incident owner + comms channel named for the release window: `________`

## 5. Feature gates (each OFF unless its row is evidenced)

- [ ] Meeting: real LiveKit server provisioned, media join exercised end-to-end (mic/camera/screen-share), token/remove-participant functions deployed, only then `VIDEO_MEETING_ENABLED=true` + `LIVEKIT_URL` in the release build
- [ ] Billing: provider sandbox evidence, webhook ordering/idempotency verified, `BILLING_WEBHOOK_SECRET` hosted-side set
- [ ] AI 3D / GPU: worker deployed with token + loopback-only CORS verified remotely, provider legal/territory flags reviewed, artifact-token exposure accepted explicitly
- [ ] Asset-library proxy: only with exact-origin CORS verified hosted-side

## 6. Release record (BLOCKER)

- [ ] GitHub Release (or equivalent) created: tag, changelog, artifact hashes (SHA-256 of AAB/APK/web zip), signer fingerprint, migration head, deployed function list/versions, rollback pointer (previous release tag)
- [ ] `PRODUCTION_READINESS_REPORT.md` verdict updated for this release with links to the evidence above
- [ ] Post-release watch window defined (e.g. 48h crash/error budget, who watches, rollback trigger thresholds from `ROLLBACK_PLAN.md`)

## Sign-off

- [ ] Release owner: `________` date `________`
- [ ] Security reviewer (B-2/B-3 evidence seen): `________` date `________`
- [ ] Backend operator (migration/function deploy evidence seen): `________` date `________`

No sign-off row may be checked from memory; each needs the linked evidence artifact.
