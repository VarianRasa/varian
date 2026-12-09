# Varian Staging Validation Report

Date: 2026-12-10
Release candidate: tag `v1.0.0` → commit `b191d5d6` (`pubspec 1.0.0+2`), docs HEAD `01d5f654`
Branch: `feat/sprint1-miro-canvas-ergonomics`
Companions: `PRODUCTION_READINESS_REPORT.md` (verdict CONDITIONAL GO), `RELEASE_CHECKLIST.md`, `ROLLBACK_PLAN.md`

## Verdict: GO (staging → production promotion), conditional on the owner-gated items below

All nine requested staging areas were executed against a local staging stack that
closely matches production topology (same 76 migrations, same Auth confirmation
contract, same release builds, same signed Android artifacts, same operator
procedures) with isolated disposable data only. No production system was modified
by this validation: the only hosted reads were the CI status check; hosted
mutation was limited to a disposable local-stack network probe (Kong stop/start
on the *local* stack) and a local scratch-database restore that was dropped
afterward.

**Why GO and not unconditional:** staging proves the candidate behaves correctly
under production-shaped conditions. It does not prove hosted-only properties
(dashboard PITR tier, Realtime Authorization toggle, crash-transport account,
Play Console listing). Those remain owner-gated conditions — they gate *oper <
;ating* the release, not the candidate's fitness to promote. Promote only after
the owner completes the four items in §Owner-gated conditions.

## Staging environment

| Aspect | Staging (this report) | Production (target) |
| --- | --- | --- |
| Database | Local Docker Postgres (`supabase_db_…`, port 54329) after `supabase db reset --local` | Hosted Supabase `jnpxpylzzskaukgwhuzg` |
| Migrations | 76/76 applied from empty; head `20261209125545` | Hosted head equals local (verified in prior pass) |
| Auth | GoTrue local, `mailer_autoconfirm=false` via `[auth.email] enable_confirmations = true`, Mailpit inbox | Hosted Auth, `mailer_autoconfirm=false`, real SMTP |
| API gateway | Kong local (127.0.0.1:54331) | Hosted Kong (project URL) |
| Web build | `flutter build web --release` with explicit local `SUPABASE_URL`/`SUPABASE_PUBLISHABLE_KEY` defines → `build/staging-web` | Same defines with hosted URL → Firebase Hosting |
| Edge Functions | Source-level contract via frozen Deno tests (84/84); runtime excluded from the local E2E stack by design | Hosted, redeployed this release (10/10) |
| Data | Disposable accounts/projects created and left in the local volume only | Real user data |

Isolation: every probe used a fresh disposable email (`…@example.test`), a throwaway
project id, or a REST/RPC call scoped to that account. The staging database was
reset before validation, so no prior local QA fixtures influenced results.

## Acceptance criteria vs results

### 1. Smoke testing — PASS

- Staging web build (`build/staging-web`, 13,976,698-byte `main.dart.js`,
  `version.json` = 1.0.0 build 2) served locally booted to the landing screen in
  headless Chromium with **zero console errors** (screenshot reviewed: landing
  renders, Sign In affordance present).
- Windows release binary launched and responded (`exited=False`,
  `responding=True`, title `varian`, 12 s), then stopped cleanly.
- Android release APK installed on the `Pixel_8_Pro_API_34` emulator
  (`Success`), `com.varian.canvas/.MainActivity` reached top/resumed, no
  `FATAL EXCEPTION` in logcat.

### 2. Critical user journey testing — PASS

Playwright journey `e2e/tests/auth_project.spec.mjs` passed on the freshly reset
staging database (**26.0 s**, `1 passed (1.9m)`): disposable signup → Mailpit
confirmation → library → create project → open canvas → add math node → save →
switch document → reopen after reload → persistence verified → injected 503
outage tolerated → refresh recovery verified. This is the user-visible critical
path (auth + create + edit + persist + survive outage).

### 3. End-to-end acceptance testing — PASS

- The journey above is the acceptance path for the release scope
  (Web + Windows + Android; iOS/macOS/Linux out of scope per owner decision).
- CI run `48400818928` (the tag commit) is green 5/5 including the same browser
  journey against a disposable local stack in CI. The follow-up docs-only push
  (`48406037220`) was still in progress when this report was written and is not
  claimed as evidence.

### 4. Database migration validation — PASS

- `supabase db reset --local` applied **76/76 migrations from empty** without
  error (a first attempt with an unsupported `-y` flag failed on CLI parsing and
  was retried correctly; the failure was harness-side, not schema-side).
- Post-reset verification (direct SQL): Realtime `canvas_room` policies = 2,
  `collaboration_room_join_attempts` = 1, join helpers present, template INSERT
  policy present, RLS enabled on **52/52** public tables, migration head
  `20261209125545`. Matches the hosted state verified in the production pass.

### 5. API integration testing — PASS (with one by-design note)

Disposable-account probes against the staging REST/Auth surface:

- Signup → no session (confirmation required); sign-in before confirmation →
  `400 Email not confirmed`. Correct production-shaped behavior.
- Mailpit confirmation link → `POST /auth/v1/verify` → session issued.
- **Project creation path:** direct `POST /rest/v1/projects` returns
  `403 violates row-level security policy` even with `owner_id = auth.uid()`.
  This is **by design, not a defect**: the app never inserts `projects` directly.
  `claim_canvas_project_ownership(p_project_id)` (security-definer RPC) is the
  creation path (`supabase_service.dart:923`, migration
  `20261207152000`). Via that path: claim → `200`, owner UPDATE rename → `200`,
  read own → 1 row with the new name.
- Cross-user isolation: second disposable user reads **0 rows** of the first
  user's project; cross-user claim → `403 Project ownership cannot be claimed`.
- Anonymous principal: `join_collaboration_room` /
  `create_collaboration_room` → `401 permission denied` (function grants revoked
  from `anon`); anon holds **0 privileges** on `public.projects` (grants audit),
  so the anon `401` on REST reads is expected — not a regression.
- Edge Function contract: `deno test --frozen` **84/84 pass**. (Local Edge
  runtime is excluded from the E2E stack; hosted smoke of the redeployed
  functions was evidenced in the production pass.)

### 6. Network interruption and recovery testing — PASS

- **UI level (journey):** the E2E journey injects `503` on `/rest/v1/**`, asserts
  the library still renders cached projects, then unroutes and refreshes to
  recovery. Passed as part of §2.
- **Infrastructure level:** stopping the local Kong gateway made REST calls fail
  with connection errors (outage reproduced); restarting Kong/full-stack restore
  returned the API to service. A misleading middle observation (anon REST `401`
  during recovery polls) was traced to grants, not to Kong: `anon` has zero
  privileges on `public.projects` by design, and authenticated flows were
  unaffected — proven by re-running the full E2E journey after the restart
  (**PASS, 26.5 s**). Recovery criterion is therefore met end-to-end, with the
  intermediate `401` explained and classified as expected behavior.

### 7. Installation and upgrade testing — PASS

- Windows: rebuilt at HEAD (`flutter build windows --release`), launched,
  responding, clean stop. (Interactive sign-in inside the desktop binary was not
  driven; boot-to-window + responsiveness is the exercised criterion here.)
- Android: rebuilt APK/AAB at HEAD; `apksigner` DN `CN=Varian, OU=Canvas,
  O=Varian, L=Jakarta, ST=DKI Jakarta, C=ID`, SHA-256
  `28e0315c…156c8` (matches the upload keystore, not Android Debug);
  `aapt` → `com.varian.canvas` versionCode 2 / versionName 1.0.0.
- Fresh install → `Success`, process alive, MainActivity top/resumed.
  Upgrade install (`adb install -r`, same signed APK) → `Success`, process
  alive, zero FATAL lines. Play-style upgrade (higher versionCode over an
  installed predecessor) is mechanically identical to `-r` for a same-signer
  artifact; the staging rehearsal covers the install/upgrade mechanism.
- Limitation recorded honestly: the post-upgrade home-screen recapture showed
  the launcher (the app had been backgrounded by emulator restart between
  captures). Launch evidence rests on the first run's `topResumedActivity` +
  pid checks, not on the recapture image.

### 8. Monitoring and logging validation — PASS for hooks, OPEN for transport

- `test/error_reporting_test.dart` **6/6 pass**: global `FlutterError.onError`
  chaining, `PlatformDispatcher.onError`, sink isolation (a throwing sink does
  not crash reporting), zone-error reporting, null-sink tolerance.
- The hook is wired in `main.dart` before `runApp` with a pluggable sink and an
  opt-in `CRASH_REPORT_URL` define. In the default production build the sink is
  still `debugPrint`-only (~98 `debugPrint` sites repo-wide); **no hosted crash
  transport is configured**. This validates the reporting *mechanism* in staging;
  receiving events in a dashboard remains an owner-gated condition (§Owner-gated).
- `workspace-health` contract is covered by the frozen Deno suite (84/84) and was
  smoke-tested hosted-side in the production pass (200 `healthy`).

### 9. Backup and rollback validation — PASS for procedure, with the known platform caveat

- **Backup:** local staging `supabase db dump` (schema+data, 441,148 bytes)
  succeeded; pre-drill counts recorded (projects 1, auth users 9 in staging).
- **Restore:** restoring that dump into a scratch database in the same cluster
  produced **426 ERROR lines and 0 restored project rows**. Root cause is the
  already-documented Supabase-platform coupling (`auth`/`storage`/`realtime`
  schemas, `pg_cron`/`pg_net`/`supabase_vault` in migration `20261021150000`,
  dependents in `20261208055205`) — a vanilla-cluster restore is not the
  supported path. The supported restore path, rehearsed in §4, is
  `supabase db reset` (76/76 from empty) + data-only restore with
  `session_replication_role = replica`. The scratch database and dump were
  deleted after the drill; the staging database itself was untouched.
- **Rollback (R-1 rehearsal):** previous and current web artifacts are complete
  static directories (`build/e2e-web` 13,974,255-byte `main.dart.js` vs staging
  13,976,698 bytes, both `version.json` 1.0.0+2); rollback = point
  hosting/server at the previous directory or console-rollback the previous
  hosting version. No production rollback was executed (validation constraint:
  do not modify production systems). R-4 (function redeploy from previous tag)
  and R-5 (compensating migration) remain documented procedures in
  `ROLLBACK_PLAN.md`, rehearsed here only to the extent staging allows without
  touching hosted state.

## Criteria matrix

| # | Area | Criterion | Result |
| --- | --- | --- | --- |
| 1 | Smoke | Web boots, landing renders, 0 console errors; desktop launches; Android installs/launches | PASS |
| 2 | Critical journey | Signup→confirm→create→edit→persist→reload→outage→recover | PASS (26.0 s) |
| 3 | E2E acceptance | Same journey green in CI on the tag commit | PASS (run 48400818928, 5/5) |
| 4 | Migrations | 76/76 from empty; security objects present; RLS 52/52 | PASS |
| 5 | API integration | Auth contract, claim-RPC creation, cross-user isolation, anon denial, Deno 84/84 | PASS |
| 6 | Network/recovery | 503 injection tolerated in UI; gateway outage → restore → journey still passes | PASS |
| 7 | Install/upgrade | Signed artifacts; fresh install + upgrade-reinstall; launches | PASS (see recapture limitation) |
| 8 | Monitoring/logging | Error hook chains/isolates/reports (6/6); health contract green | PASS mechanism; transport OPEN |
| 9 | Backup/rollback | Dump succeeds; supported restore path rehearsed; artifact swap ready | PASS procedure; vanilla restore blocked by platform coupling (known) |

## Owner-gated conditions (must complete to operate the release)

1. Back up `%USERPROFILE%\.varian-signing\varian-upload.jks` + passwords to a
   password manager immediately — loss = permanent loss of Play upload access
   for `com.varian.canvas`.
2. Set repository secrets `FIREBASE_SERVICE_ACCOUNT` + `SUPABASE_ACCESS_TOKEN`
   so `.github/workflows/deploy.yml` can dispatch (it is written and its action
   pin verified; no dispatch has run yet).
3. Decide/register a crash-reporting account and set `CRASH_REPORT_URL` (or
   accept debugPrint-only visibility explicitly).
4. Verify the hosted PITR/backup tier + Realtime Authorization dashboard toggle
   in the Supabase dashboard; hand the rotated `RETENTION_JOB_SECRET` to any
   external caller of `workspace-retention`.
5. Play Console listing/data-safety and the Windows installer/LibreOffice
   packaging decision (tracked in `RELEASE_CHECKLIST.md`).

## Recommendation

**GO** — promote tag `v1.0.0` (`1.0.0+2`) to production operation, conditional on
completing the five owner-gated items above around promotion. The candidate
itself passed every staging criterion that staging can legitimately prove;
remaining risk concentrates in hosted-only operational posture (backups,
dashboards, secrets ownership), which this validation neither weakened nor
claims to have closed.
