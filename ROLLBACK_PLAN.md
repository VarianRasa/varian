# Varian Rollback Plan

Companion to `PRODUCTION_READINESS_REPORT.md` and `RELEASE_CHECKLIST.md`. This plan did not exist before the production-readiness assessment; it is **untested until rehearsed once in staging** (checklist section 4). No automatic deployment exists, so every step below is manual and executed by the named release owner.

## Principles

1. **Client rollback is cheap; data rollback is not.** Web hosting can revert in minutes. Database migrations are forward-only; never edit an applied migration — ship a compensating migration.
2. **Prefer feature-flag rollback over artifact rollback** when the defect is in a gated feature (meeting/billing/AI): an older client build without the define cannot call the broken path.
3. **A rollback without a release record is guesswork.** Every rollback requires the previous release's tag + artifact hashes from the release record (`RELEASE_CHECKLIST.md` section 6). If no record exists, stop and reconstruct before touching production.
4. **Announce before acting** in the release comms channel (owner named in the checklist). One operator at a time; no parallel fixes during rollback.

## Triggers (any one authorizes rollback)

- Sign-in broken for real users (auth errors above baseline, confirmed on ≥2 accounts/devices)
- Data-loss or silent-save-failure reports (canvas edits not persisting, notes missing)
- Security incident indicators (unauthorized cross-project access evidence, mass room-join anomalies)
- Crash-free rate below the release budget (once crash reporting exists) or error spike in `workspace-health`
- Edge Function failure blocking core journeys (share, meeting token, billing webhook) with no hotfix within the agreed window

## Rollback procedures

### R-1. Web (Cloudflare Pages) — minutes

1. Identify previous good build artifact (release record hash) or rebuild from the previous tag: `git checkout <prev-tag>`, rebuild web with the same defines as that release.
2. Republish the previous artifact to both Cloudflare Pages projects, `varian` and `plus-varian`, using the manual `Deploy` workflow or `tool/deploy_cloudflare_pages.ps1`. `index.html`/`main.dart.js` are `no-cache`, so clients pick up the revert on next load; already-open tabs keep the old bundle until reload — announce an ASAP reload to affected users if the defect is session-bound.
3. Verify: fresh profile loads landing, sign-in works, studio opens. Record rollback time + commit in the release record.

### R-2. Android — staged-rollout halt + revert submission

1. Halt the staged rollout in Play Console immediately (stops new installs; installed users keep the bad build).
2. Publish the previous AAB as a new release with a **higher** `versionCode` (Play cannot re-serve a lower versionCode). Resume rollout at a conservative % (e.g. 5% → 20% → 100% after smoke).
3. Sideloaded/desktop APK users: publish the previous signed APK through the same channel they received it from; state clearly that they must reinstall manually.

### R-3. Windows desktop — artifact swap

1. Rebuild or retrieve the previous release zip/binaries from the release record.
2. Replace distribution artifact; notify downloaders. There is no auto-update channel today, so rollback completeness depends on the manual channel — record user-notification time.

### R-4. Edge Functions — redeploy previous version

1. From the previous tag, redeploy the affected function(s): `supabase functions deploy <name> --use-api` (per-function; do not redeploy unrelated functions during an incident).
2. If the defect is a bad secret/config, fix the secret first (dashboard/CLI `supabase secrets set`) — redeploying code against bad config changes nothing.
3. Smoke the function with a disposable account before declaring rollback complete.

### R-5. Database migration — compensating migration (slowest, highest care)

1. **Do not** edit or delete the applied migration. Author a new migration (timestamped after the bad one) that reverses the schema/policy change: e.g. restore prior RLS policy text, drop added tables/columns only if data written since is disposable or first exported.
2. Test the compensating migration on a disposable local/staging stack (`supabase db reset` + push + the app-shaped probes from the security pass).
3. Export/backup first: take a current backup/PITR restore point reference before applying (platform backup or `pg_dump` per the recorded posture in checklist section 4), and dump affected tables if the reversal is lossy.
4. Apply with `supabase db push --linked` by the backend operator; verify `migration list --linked`, policy state (`pg_policies`), and one end-to-end user journey.
5. If the bad migration already corrupted data and no clean compensation exists: restore PITR/backup to a point before the migration, replay user data written after the restore point manually from exports/logs, then re-apply a corrected migration. This is a multi-hour operation — escalate to the release owner immediately rather than improvising.

### R-6. Feature-flag emergency shutoff (fastest mid-incident lever)

| Feature | Shutoff | Mechanism |
| --- | --- | --- |
| Meeting | Remove `VIDEO_MEETING_ENABLED`/`LIVEKIT_URL` defines in a web rebuild (R-1) | Client feature gate |
| AI 3D / AI video | Unset provider enables server-side (`AI_3D_ENABLE_*` flags) and/or revoke worker token | Edge env + worker token |
| Billing webhook | Rotate `BILLING_WEBHOOK_SECRET` hosted-side (old signatures stop validating) | Edge secret |
| Asset-library proxy | Unset `ASSET_LIBRARY_PROVIDER_PROXY` in client build | Build define |

## Communication

1. Release owner announces: trigger observed, rollback step started (R-x), expected user impact.
2. On completion: announce restored service, affected window (start/end), and whether user data was touched.
3. Within 24h: write the incident note into the release record (trigger, timeline, which R-step executed, follow-up fix link). A rollback without a written record counts as unrehearsed.

## Rehearsal requirement

Before the first CONDITIONAL GO release: execute R-1 and R-4 end-to-end in staging and R-5 against a staging database clone. Record dates in `RELEASE_CHECKLIST.md` section 4. An unrehearsed rollback plan is a hypothesis, not a plan.

## Known gaps this plan does not close

- No PITR/backup tier has been verified hosted-side yet (see readiness report B-5) — R-5 step 3 depends on checklist section 4 completing.
- No automated deploy means R-2/R-3 user notification is manual and possibly slow.
- Client-side crash visibility (B-6) means trigger detection currently relies on user reports; add dashboard thresholds once crash reporting ships.
