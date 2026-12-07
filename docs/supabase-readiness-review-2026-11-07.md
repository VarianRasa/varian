# Varian Supabase Readiness Review

**Checked:** 2026-11-07  
**Project:** `varian` (`jnpxpylzzskaukgwhuzg`)  
**Status:** PARTIAL; Realtime and migration reconciliation remain release blockers.

## Project state

Supabase project metadata reported `ACTIVE_HEALTHY`, region `ap-southeast-1`, PostgreSQL `17.6.1.155`. Service health reported Auth, DB, DB user, pooler, REST, Storage, and PgBouncer healthy. Realtime remained `UNHEALTHY` with `Service health check failed`.

An earlier turn reported that the Chief of Staff restored the project. This review did not restore, pause, or otherwise change remote state.

## Deployed versus local migrations

The deployed migration history contained 53 entries and ended at version `20261016105349` (`rename_workspace_notes_with_links`). The local `supabase/migrations/` directory contained 62 files, ending at `20261021150000_workspace_note_attachments.sql`.

Nine local migration versions after the deployed endpoint were absent from the returned history:

- `20261016120000_notes_project_folders_favorites.sql`
- `20261016120100_workspace_note_history.sql`
- `20261016120150_notes_import_rpc.sql`
- `20261016120200_notes_crdt_collaboration.sql`
- `20261016120300_notes_offline_key_envelopes.sql`
- `20261021120000_workspace_notes_daily_date.sql`
- `20261021130000_workspace_note_templates.sql`
- `20261021140000_workspace_notes_canvas.sql`
- `20261021150000_workspace_note_attachments.sql`

Two deployed version/name conflicts need reconciliation before any migration push:

| Version | Deployed history name | Local migration file |
| --- | --- | --- |
| `20260909000000` | `collaboration_members_presence` | `20260909000000_add_feedback_thread_id_to_comments.sql` |
| `20260909000001` | `harden_collaboration_membership` | `20260909000001_add_comment_edited_at.sql` |

The local files at those conflicting versions alter `public.comments` (`feedback_thread_id` and `edited_at`). Deployed history also lists collaboration migrations at `20260910000001` and `20260910000002`, matching local files at those versions. This indicates migration-history drift; the history listing does not expose applied SQL, so it cannot prove exact deployed schema equivalence.

Git reported branch `main`, 288 modified files and 321 untracked files. Under `supabase/migrations/`, Git reported 59 untracked files and one modified tracked migration: `20260907000000_create_collaboration_crdt.sql`. Its worktree diff adds `feedback_thread_id` and `edited_at` columns to `public.canvas_snapshots`, changes CRDT delta ordering, and changes comment JSON fields. These counts are a time-sensitive worktree snapshot, not a clean release artifact.

**Gate:** reconcile the two version/name conflicts, inspect the modified historical migration, and review the nine unapplied versions against a non-production database before any deployment action. No migration push was attempted.

## Realtime authorization evidence

A read-only database-catalog query found:

- `realtime.messages`: RLS enabled, not forced; no policies were returned for this table.
- `public.meeting_sessions`: RLS enabled, not forced; one `SELECT` policy for `authenticated` using `project_role(project_id) IS NOT NULL`; table appears in the `supabase_realtime` publication.
- `public.workspace_notes`: RLS enabled; current policies restrict select/update/delete to `owner_user_id = auth.uid()`.
- `public.workspace_note_canvas_boards`: no relation row was returned.

Local migration sources describe newer behavior, but the corresponding migrations are not in the deployed history:

- `supabase/migrations/20260915070000_create_meeting_sessions.sql:28-48` enables RLS, limits session reads to project members, and adds `meeting_sessions` to `supabase_realtime`.
- `supabase/migrations/20261016120000_notes_project_folders_favorites.sql:90-111` defines note access through owner or project membership.
- `supabase/migrations/20261016120200_notes_crdt_collaboration.sql:48-84` defines topic-scoped Broadcast read/send policies for `realtime.messages`.
- `supabase/migrations/20261021140000_workspace_notes_canvas.sql:966-1000` defines similar canvas-topic policies.

Supabase documents that RLS policies on `realtime.messages` control Broadcast and Presence topic access, while Postgres Changes delivery follows the subscribed table's RLS policies ([Realtime Authorization](https://supabase.com/docs/guides/realtime/authorization), checked 2026-11-07). Thus, current catalog evidence does not show the local Broadcast authorization policies deployed. The Realtime service is unhealthy, so channel joins, message delivery, and authorization outcomes remain **runtime-unverified**. No live WebSocket test was run.

## Checks and limits

- Read project metadata, service health, and migration history once each.
- Ran one SELECT-only catalog query for RLS flags, policies, and publication membership.
- Inspected local migration filenames, relevant SQL, and targeted Git status/diff.
- No table data was queried. No secrets were read. No migration, SQL write, deployment, test, build, or remote configuration change was performed.
- Supabase's [Observability documentation](https://supabase.com/docs/guides/observability), checked 2026-11-07, recommends using project data/logs and detection checks to investigate service issues. This review did not inspect service logs, so it identifies the unhealthy service but not its cause.

## Result

Project and database are available, but production readiness is not established. Realtime health and channel authorization need runtime verification after service recovery; migration history and the dirty local migration tree need reconciliation before migration deployment.
