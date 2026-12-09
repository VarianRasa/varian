# Varian Security Assessment Report

Date: 2026-12-09
Branch: `feat/sprint1-miro-canvas-ergonomics`
Baseline commit: `ba5521bf9aaa283a87e8166a8f89f42fa1d49028`
Scope snapshot: HEAD plus uncommitted working-tree changes (297 `git status` entries at report time; worktree was already dirty before this assessment and also contains Phase 4.1 test-stabilization and coverage work)

## Executive summary

No Critical finding was proven exploitable in the reviewed code. The assessment confirmed two High findings (unauthorized canvas Realtime broadcast channel, brute-forceable collaboration room codes with optional expiry), several Medium findings, and a set of Low/hardening items. Fixes for the High and Medium findings, plus selected Low items, were implemented in this working tree and verified with regression tests and fresh full gates. Items not fixed are listed explicitly as residuals; nothing below claims production deployment, because no migration or Edge Function was pushed to the hosted Supabase project from this worktree.

Verification after fixes (fresh runs, 2026-12-09):

- `flutter analyze --no-pub`: No issues found.
- `dart format --output=none --set-exit-if-changed lib test tool`: 0 changed (1,247 files).
- `flutter test --no-pub --coverage`: 4,077 passed, 0 failed, 7 skipped by design; line coverage 73.57% (111,733/151,868).
- Python worker: 17/17 unit tests pass, coverage 67% (`--fail-under=60`), `ruff check` and `ruff format --check` pass, `mypy --strict` passes on the 8 CI files.
- Deno: `deno test --frozen --lock=deno.lock ... supabase/functions`: 84 passed, 0 failed (81 baseline plus 3 new ai-video limiter tests).
- Browser E2E: runner guard tests 6/6 and 1 journey passed against the local Supabase stack with a clean shell environment.
- Markdown links: `tool/check_markdown_links.py AGENTS.md` passes.
- Release builds: web, Windows, and APK (216.9 MB) all build successfully.

## Scope and method

Scope: the full repository as present in the working tree (Flutter/Dart client, Supabase migrations and Edge Functions under `supabase/`, Python FastAPI worker under `tool/ai_3d_worker/`, E2E harness under `e2e/`, GitHub Actions workflows, and dependency locks). Exposure model: internet-facing collaborative SaaS. The Supabase publishable key is public by design, so all authorization must come from Auth, RLS, RPCs, storage policies, and Edge Function checks, per the threat model in `SECURITY_MODEL.md`.

Method: threat-model-driven review (`security-model`, `security-review`, `deep-security-review` skills), with parallel subagent audits for auth/session/database, secrets/dependencies/CI, client input handling, and Edge/worker surfaces. Confirmed findings required reproducible evidence: local Postgres inspection (`pg_policies`, grants, buckets), a live room-code probe against the local stack, an inline worker fail-open reproduction, and OSV lookups for Python/npm/Deno dependencies. Local secret scanners (`gitleaks`, `trufflehog`, `osv-scanner`, `trivy`) were not installed; the CI `secrets` job (gitleaks) remains the committed-secret control. Pub-ecosystem OSV results were inconclusive and are not claimed as clean evidence.

Limitations: the hosted production Supabase project was not queried or modified. One subagent track (Edge functions/worker depth review) returned empty output twice, so a few functions received only orchestrator spot-checks (auth and CORS) rather than exhaustive review; see residual R-12. Client-side findings F1-F9 were confirmed from code paths; not every path was runtime-validated.

## Findings

### SEC-01 High: canvas Realtime broadcast channel had no server authorization

Location (before fix): `lib/data/remote/supabase_service.dart` subscribed to the public channel `canvas_room:<projectId>` and broadcast full cursor/comment payloads (`cursor_move`, `new_comment`). No `realtime.messages` policy existed for `canvas_room:*` (the notes channels in `20261016120200_notes_crdt_collaboration.sql` were correctly scoped by contrast). Local database inspection confirmed only the notes policies existed.

Impact: if Realtime Authorization is disabled or legacy-permissive on the hosted project, anyone who learns a project ID can read/inject spoofed cursor and comment traffic. Persisted writes remain gated by RLS, which bounds the impact.

Fix: migration `supabase/migrations/20261209125545_security_hardening_followups.sql` adds `public.canvas_room_realtime_topic_can_read()` (SECURITY DEFINER, `can_read_project` on the topic suffix) and `canvas_room_realtime_read`/`canvas_room_realtime_send` policies on `realtime.messages` for `authenticated`, restricted to `extension='broadcast'`. Verified locally: `pg_policies` shows both policies after `supabase db push --local`. Residual: confirm Realtime Authorization is enabled on the hosted project (see R-1).

### SEC-02 High: 6-digit collaboration room codes were brute-forceable, expiry optional

Location (before fix): `create_collaboration_room` generated a 6-digit code (`floor(random()*900000+100000)`, stored SHA-256 hashed) with `p_expires_at` defaulting to null (never expires); `join_collaboration_room` granted `role='editor'` on hash match with no counter, delay, or lockout. The UI offered a "Never" expiry option.

Evidence (before fix): the probe script created a far-future room and joined successfully; no throttling existed to observe.

Fix (same migration): `create_collaboration_room` now defaults null expiry to 7 days, rejects expiry in the past and beyond 30 days (`22023`). `join_collaboration_room` records failed attempts in `public.collaboration_room_join_attempts` via the autonomous `_record_failed_room_join` helper (dblink loopback; see R-2 for portability caveats) and locks the (user, code-hash) pair after 5 failures in 15 minutes (`42501`). Successful joins do not clear the counter. Probe evidence (after fix): wrong-code attempts 1-5 returned `Invalid or expired collaboration room ID`; attempts 6-7 returned `Too many failed room join attempts. Try again later.`; correct join returned 200 with role `editor`; far-future expiry (2099) returned `22023`. The row for the wrong code remains at `attempt_count=5, locked=true`, as designed (per code-hash). Note the UI still offers "Never"; the server now converts that choice to 7 days, and rejects anything over 30 days.

### SEC-03 Medium: native BYOK provider keys survived account sign-out

Location (before fix): `lib/data/remote/backend_config.dart` `clearAccountScopedBackendConfig` removed only `cfg_user_name`/`cfg_user_name_owner`. Native builds write `openai_api_key`, `video_api_key`, `video_bridge_token`, `wan_hf_token`, and `three_d_api_key` to `FlutterSecureStorage`, so the next account on a shared device inherited the previous account's provider secrets.

Fix: the same cleanup now also deletes those five secure-storage keys (best-effort per key, native only) and the legacy plaintext prefs (`cfg_openai_key`, `cfg_video_key`, `cfg_video_bridge_token`, `cfg_wan_hf_token`, `cfg_three_d_api_key`), inside the existing owner fence. Non-secret configuration is intentionally retained. Web secret handling was already cleared via `clearWebBackendConfigSession()` before this call. Regression test: `test/data/backend_config_account_cleanup_test.dart` (2 tests: cleanup removes secrets for the matching owner; cleanup for a different expected user touches nothing).

### SEC-04 Medium: Python 3D worker failed open with an empty token and wildcard CORS by default

Location (before fix): `tool/ai_3d_worker/app.py` defaulted the worker token to empty, and `_require_auth` returned immediately when the token was empty; CORS defaulted to `"*"`. Reproduction (before fix, inline Python with no `VARIAN_3D_WORKER_TOKEN`): empty token, `cors_origins=['*']`, unauthenticated request allowed. Docker entrypoint/compose already required token and CORS, so the Docker path was safer than a direct `uvicorn` launch.

Fix: the worker now fails closed (HTTP 503 with setup instructions) when the token is empty, unless the explicit loopback-demo opt-in `AI_3D_ALLOW_INSECURE_NO_AUTH=true` is set. Default CORS origins are now the loopback app origins (`127.0.0.1:20131`, `localhost:20131`, `127.0.0.1:20130`, `localhost:20130`) instead of `"*"`. `start_worker.ps1` refuses a non-loopback bind without a token and warns on the loopback demo opt-in. Regression tests in `test_worker.py`: empty token fails closed, opt-in allows, wildcard origin is not reflected. Worker suite: 17/17 pass, coverage 67%.

### SEC-05 Medium: collaborator-stored URLs reached WebViews/iframes without normalization

Location (before fix): payload JSON was used verbatim. Native `embed_webview_screen.dart` used unrestricted JavaScript and loaded the raw URL with no navigation interception; the web iframe (`inline_embed_frame_web.dart`) had no `sandbox` and allowed `clipboard-write`; raw fallbacks existed in the embed screen, inline embed card, and link card. Bounds: no JS bridge existed, and live preview defaults off, which kept this at Medium rather than High.

Fix: new non-throwing wrapper `tryNormalizeLinkUrl` in `lib/features/link_card/domain/link_url_policy_common.dart` (wraps the existing `normalizeLinkUrl`: absolute http/https, no userinfo, rejects localhost and private literal IP hosts). Embed screens, the stub frame, the Windows WebView widget, the inline embed card, and the link card now resolve through it and show an "Invalid embed URL" state instead of falling back to the raw value. Native and stub navigation delegates only allow normalized URLs. The web iframe now sets `sandbox="allow-scripts allow-presentation allow-popups allow-popups-to-escape-sandbox"` (via `setAttribute`, because `sandbox` is a read-only token list in `package:web` 1.1.1) and drops `clipboard-write`. Regression test: `tryNormalizeLinkUrl returns null instead of raw stored values` in `link_url_policy_test.dart` (rejects `javascript:`, `file:`, localhost, private IPs, credentialed URLs, garbage). Residuals: Windows WebView2 has no navigation interception hook in this codebase (R-5); literal-host checks do not stop DNS rebinding (R-4).

### SEC-06 Medium: auto-fetch of collaborator media bypassed the public-host gate

Location (before fix): `link_card_widget.dart` fell back to the raw `imageUrl`/favicon for `Image.network`; `comment_attachment_preview.dart` accepted any `http(s)` prefix and read local paths via `XFile(rawUri).readAsBytes()`; `inline_website_preview_widget.dart` followed redirects and buffered whole bodies. The hardened reference path (`link_preview_service.dart`: DNS public check, redirect revalidation, 1 MiB cap, 8 s timeout) existed but was not applied here.

Fix: image/favicon/thumbnail loads now require `tryNormalizeLinkUrl` (or the existing preview-proxy URI revalidated through it). Comment attachments: `data:` payloads capped at 25 MiB, http(s) only when normalized (public literal gate), 20 s timeout, 25 MiB body cap, and local filesystem paths are never read from the persisted `uri` field. The website preview now follows at most 3 redirects manually, revalidating each hop, and streams the body with a 2 MiB cap. Residuals: the comment-attachment `http.get` path buffers before the size check (partial mitigation, R-6); direct video/audio/pdf branches of the link card still pass the raw URL into downstream widgets (R-7); DNS rebinding remains possible for literal-only gates (R-4). Trade-off to note: path-only local comment attachments from the picker no longer preview/download; network and small `data:` attachments still work.

### SEC-07 Medium: unbounded decompression/parsing on file import

Location (before fix): image-bundle and PPTX import decoded whole ZIPs before filtering; PDF import had a 50 MiB compressed cap but no inflated-output or page-count limits; JSON import had no count cap at that layer. Other paths were already bounded (Draw.io 2 MiB/12k cells, notes import limits, document-package archive, vector payloads).

Fix: new `BoundedZip` (`lib/features/import/bounded_zip.dart`: 2,048 entries, 64 MiB per entry, 256 MiB total, enforced from central-directory declared sizes before content reads; `readEntry` verifies inflated length). Image-bundle import adds a 50 MiB compressed cap; PPTX import caps slides at 256 and uses bounded reads; document-package decode rejects entries over 512 MiB and totals over 1 GiB before reading assets and verifies embedded asset lengths. PDF import caps pages at 512 and inflated streams at 64 MiB, but the check runs after inflation (partial mitigation, R-6). Regression tests: `test/features/import/bounded_zip_test.dart` (small bundle accepted; oversized entry rejected; entry-count overflow rejected; compressed-cap enforced).

### SEC-08 Medium: anonymous ai-video creates could burn provider quota

Location (before fix): `supabase/functions/ai-video/index.ts` `authenticate()` did not check `is_anonymous`, and its rate limit was per user ID only. The client signs in anonymously (`signInAnonymously()`), so re-minted anonymous identities reset the bucket. Polling was already owner-scoped. Note the 20261207 migration intentionally allows anonymous users only this guest endpoint, so anonymous access itself was not removed.

Fix: the limiter now also charges an `ip:<cf-connecting-ip>` bucket (10 creates/minute; `cf-connecting-ip` is platform-assigned and not client-spoofable), in addition to the per-subject 5/minute. The logic was extracted to a testable `CreateRateLimiter` in `helpers.ts` that checks both buckets before charging either (a rejected request consumes no quota); months-old behaviour — no IP header means subject bucket only — is preserved. Regression tests: 3 new Deno tests (subject bound, re-minted identities bound per IP, window reset). Deno suite: 84/84 pass. Residual: in-memory buckets are per-isolate (R-10).

### SEC-09 Medium: vulnerable worker dependencies (Pillow, opentelemetry-api)

Evidence (before fix, OSV API): `pillow==12.3.0` matched 62 advisories (including DoS-class issues, e.g. infinite loop in MIC/TIFF handling); `opentelemetry-api==1.45.1` matched GHSA-mf5v-w3w3-f6cg / CVE-2026-126360 (Low, fixed in 1.45.2). FastAPI, httpx, starlette, uvicorn, npm `@playwright/test`, and direct Deno deps returned no OSV hits; pub-ecosystem OSV probing was inconclusive. Pillow is used by the worker's preview/image handling.

Fix: `requirements.txt` range widened to `Pillow>=10,<14`; lock regenerated with `uv pip compile --upgrade-package pillow --upgrade-package opentelemetry-api` only (full upgrade intentionally not taken): `pillow==13.0.0`, `opentelemetry-api==1.46.1`, all other pins unchanged. Installed into `.venv` (Python 3.12.13); worker suite passes. Note: a fresh full compile today resolves newer FastAPI/httpx/starlette/uvicorn than the lock contains; pinning those is a scheduled upgrade, not part of this fix (R-8).

### SEC-10 Medium (fixed in migration): anonymous insert into private workspace note templates

Location (before fix): `workspace_note_templates_insert` (`20261208055205`) allowed anonymous inserts for private templates; the project branch was safe via `can_edit_project`.

Fix: the follow-up migration alters the policy to require `public.is_non_anonymous_user()` in addition to `created_by = auth.uid()` and the existing owner/project-ed
...[truncated 14019 chars]
