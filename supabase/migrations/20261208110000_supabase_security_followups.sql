begin;

-- Trigger helpers are not RPC endpoints. Keep their execution rights on
-- triggers only, and keep the scope helper available to the authenticated
-- rename RPC that calls it.
revoke all on function public.workspace_note_folder_delete_rehome()
  from public, anon, authenticated;
revoke all on function public.workspace_note_folders_scope_guard()
  from public, anon, authenticated;
revoke all on function public.workspace_notes_scope_guard()
  from public, anon, authenticated;

create or replace function public.workspace_notes_rename_scope(
  p_owner uuid,
  p_project text
)
returns boolean
language sql
stable
security invoker
set search_path = pg_catalog, public, auth
as $function$
  select public.is_non_anonymous_user() and case
    when p_project is null then p_owner = (select auth.uid())
    else public.can_edit_project(p_project)
  end;
$function$;
revoke all on function public.workspace_notes_rename_scope(uuid, text)
  from public, anon;
grant execute on function public.workspace_notes_rename_scope(uuid, text)
  to authenticated;

commit;
