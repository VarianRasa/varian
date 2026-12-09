# Varian Release Checklist

Companion to `PRODUCTION_READINESS_REPORT.md` (verdict: **NO-GO** until every BLOCKER row is checked with evidence). Work top to bottom; do not skip ahead to deploy steps while a BLOCKER is open. Record the evidence link/commit next to each checked item.

Release identity (fill in before starting):

- Release version: `________` (bump from template `1.0.0+1` in `pubspec.yaml`)
- Candidate commit SHA: `________`
- Release owner: `________`
- Date: `________`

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

### Web (Firebase Hosting)

- [ ] Build: `flutter build web --release --no-pub --dart-define=SUPABASE_URL=<prod-url> --dart-define=SUPABASE_PUBLISHABLE_KEY=<prod-publishable-key>` (explicit defines; do not rely on checked-in defaults for a release)
- [ ] Feature defines OFF: no `VIDEO_MEETING_ENABLED=true`, no `LIVEKIT_URL` unless meeting gate (section 5) is signed off
- [ ] Verify `build/web/index.html` shell, `main.dart.js` present, `version.json` written
- [ ] Publish: `firebase deploy --only hosting` (or documented equivalent) by release owner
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
