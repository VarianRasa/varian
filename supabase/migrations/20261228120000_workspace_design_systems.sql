-- Wave 0 Pillar 3: Workspace Design Systems, Project Links, Optimistic Upsert
-- RPC, and Dedicated Cross-Project Asset Storage RLS.
--
-- REVIEW ARTIFACT — inspect exact SQL diff before applying to production
-- (see AGENTS.md safety constraints).

create table if not exists public.workspace_design_systems (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid(),
  source_project_id text references public.projects(id) on delete set null,
  name text not null check (char_length(trim(name)) between 1 and 120),
  version integer not null default 1 check (version >= 1),
  payload_json jsonb not null default '{}'::jsonb
    check (
      jsonb_typeof(payload_json) = 'object'
      and pg_column_size(payload_json) <= 2097152
    ),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists workspace_design_systems_owner_updated_idx
  on public.workspace_design_systems (owner_id, updated_at desc);

create index if not exists workspace_design_systems_source_project_idx
  on public.workspace_design_systems (source_project_id)
  where source_project_id is not null;

create table if not exists public.project_design_system_links (
  project_id text not null references public.projects(id) on delete cascade,
  design_system_id uuid not null references public.workspace_design_systems(id) on delete cascade,
  linked_by uuid not null default auth.uid(),
  created_at timestamptz not null default now(),
  primary key (project_id, design_system_id)
);

create index if not exists project_design_system_links_design_system_idx
  on public.project_design_system_links (design_system_id);

-- Safe UUID parser for Storage RLS path segments so unrelated paths never
-- trigger an invalid_text_representation error during policy evaluation.
create or replace function public.try_parse_design_system_uuid(p_value text)
returns uuid
language sql
immutable
set search_path = public
as $$
  select case
    when p_value is not null
      and p_value ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      then p_value::uuid
    else null
  end;
$$;

revoke all on function public.try_parse_design_system_uuid(text) from public, anon;
grant execute on function public.try_parse_design_system_uuid(text) to authenticated;

create or replace function public.can_read_design_system(p_design_system_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select p_design_system_id is not null
    and public.is_non_anonymous_user()
    and exists (
      select 1
      from public.workspace_design_systems ds
      where ds.id = p_design_system_id
        and (
          ds.owner_id = (select auth.uid())
          or (
            ds.source_project_id is not null
            and public.can_read_project(ds.source_project_id)
          )
          or exists (
            select 1
            from public.project_design_system_links link
            where link.design_system_id = ds.id
              and public.can_read_project(link.project_id)
          )
        )
    );
$$;

revoke all on function public.can_read_design_system(uuid) from public, anon;
grant execute on function public.can_read_design_system(uuid) to authenticated;

create or replace function public.can_edit_design_system(p_design_system_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select p_design_system_id is not null
    and public.is_non_anonymous_user()
    and exists (
      select 1
      from public.workspace_design_systems ds
      where ds.id = p_design_system_id
        and (
          ds.owner_id = (select auth.uid())
          or (
            ds.source_project_id is not null
            and public.can_edit_project(ds.source_project_id)
          )
        )
    );
$$;

revoke all on function public.can_edit_design_system(uuid) from public, anon;
grant execute on function public.can_edit_design_system(uuid) to authenticated;

-- Prevent owner_id or source_project_id hijacking by source-project editors
-- on direct updates.
create or replace function public.prevent_design_system_owner_reassign()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if TG_OP = 'UPDATE'
      and new.owner_id is distinct from old.owner_id
      and old.owner_id <> (select auth.uid()) then
    raise exception using errcode = '42501', message =
      'Only the design system owner can transfer ownership';
  end if;
  if TG_OP = 'UPDATE'
      and new.source_project_id is distinct from old.source_project_id
      and old.owner_id <> (select auth.uid()) then
    raise exception using errcode = '42501', message =
      'Only the design system owner can reassign or detach source_project_id';
  end if;
  return new;
end;
$$;

drop trigger if exists workspace_design_systems_owner_immutable
  on public.workspace_design_systems;

create trigger workspace_design_systems_owner_immutable
  before update of owner_id, source_project_id on public.workspace_design_systems
  for each row
  execute function public.prevent_design_system_owner_reassign();

alter table public.workspace_design_systems enable row level security;
alter table public.project_design_system_links enable row level security;

revoke all on public.workspace_design_systems from public, anon;
grant select, insert, update, delete on public.workspace_design_systems to authenticated;

revoke all on public.project_design_system_links from public, anon;
grant select, insert, update, delete on public.project_design_system_links to authenticated;

drop policy if exists workspace_design_systems_select on public.workspace_design_systems;
create policy workspace_design_systems_select
  on public.workspace_design_systems
  for select to authenticated
  using (
    public.is_non_anonymous_user()
    and public.can_read_design_system(id)
  );

drop policy if exists workspace_design_systems_insert on public.workspace_design_systems;
create policy workspace_design_systems_insert
  on public.workspace_design_systems
  for insert to authenticated
  with check (
    public.is_non_anonymous_user()
    and owner_id = (select auth.uid())
    and (
      source_project_id is null
      or public.can_edit_project(source_project_id)
    )
  );

drop policy if exists workspace_design_systems_update on public.workspace_design_systems;
create policy workspace_design_systems_update
  on public.workspace_design_systems
  for update to authenticated
  using (
    public.is_non_anonymous_user()
    and public.can_edit_design_system(id)
  )
  with check (
    public.is_non_anonymous_user()
    and public.can_edit_design_system(id)
    and (
      source_project_id is null
      or public.can_edit_project(source_project_id)
    )
  );

drop policy if exists workspace_design_systems_delete on public.workspace_design_systems;
create policy workspace_design_systems_delete
  on public.workspace_design_systems
  for delete to authenticated
  using (
    public.is_non_anonymous_user()
    and public.can_edit_design_system(id)
  );

drop policy if exists project_design_system_links_select on public.project_design_system_links;
create policy project_design_system_links_select
  on public.project_design_system_links
  for select to authenticated
  using (
    public.is_non_anonymous_user()
    and public.can_read_project(project_id)
  );

drop policy if exists project_design_system_links_insert on public.project_design_system_links;
create policy project_design_system_links_insert
  on public.project_design_system_links
  for insert to authenticated
  with check (
    public.is_non_anonymous_user()
    and linked_by = (select auth.uid())
    and public.can_edit_project(project_id)
    and public.can_read_design_system(design_system_id)
  );

drop policy if exists project_design_system_links_update on public.project_design_system_links;
create policy project_design_system_links_update
  on public.project_design_system_links
  for update to authenticated
  using (
    public.is_non_anonymous_user()
    and public.can_edit_project(project_id)
  )
  with check (
    public.is_non_anonymous_user()
    and linked_by = (select auth.uid())
    and public.can_edit_project(project_id)
    and public.can_read_design_system(design_system_id)
  );

drop policy if exists project_design_system_links_delete on public.project_design_system_links;
create policy project_design_system_links_delete
  on public.project_design_system_links
  for delete to authenticated
  using (
    public.is_non_anonymous_user()
    and public.can_edit_project(project_id)
  );

-- Optimistic-version upsert RPC for Workspace Design Systems.
create or replace function public.upsert_workspace_design_system(
  p_id uuid,
  p_source_project_id text,
  p_name text,
  p_payload_json jsonb,
  p_expected_version integer default null
)
returns public.workspace_design_systems
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_name text;
  v_existing public.workspace_design_systems;
  v_result public.workspace_design_systems;
begin
  if not public.is_non_anonymous_user() or v_user_id is null then
    raise exception using errcode = '42501', message =
      'Non-anonymous authentication is required to manage design systems.';
  end if;

  v_name := trim(coalesce(p_name, ''));
  if char_length(v_name) < 1 or char_length(v_name) > 120 then
    raise exception using errcode = '22023', message =
      'Design system name must be between 1 and 120 characters.';
  end if;

  if p_payload_json is null
      or jsonb_typeof(p_payload_json) <> 'object'
      or pg_column_size(p_payload_json) > 2097152 then
    raise exception using errcode = '22023', message =
      'Design system payload must be a JSON object of at most 2 MiB.';
  end if;

  if p_source_project_id is not null
      and not public.can_edit_project(p_source_project_id) then
    raise exception using errcode = '42501', message =
      'Editor access to the source project is required.';
  end if;

  if p_id is not null then
    select *
    into v_existing
    from public.workspace_design_systems
    where id = p_id
    for update;
  end if;

  if v_existing.id is not null then
    if not public.can_edit_design_system(v_existing.id) then
      raise exception using errcode = '42501', message =
        'Insufficient permissions to edit this design system.';
    end if;

    if p_source_project_id is distinct from v_existing.source_project_id
        and v_existing.owner_id <> v_user_id then
      raise exception using errcode = '42501', message =
        'Only the design system owner can reassign or detach source_project_id.';
    end if;

    if p_expected_version is null or v_existing.version <> p_expected_version then
      raise exception using errcode = '40001', message =
        format(
          'Design system version conflict: expected %s but current version is %s.',
          coalesce(p_expected_version::text, 'null'),
          v_existing.version
        );
    end if;

    update public.workspace_design_systems
    set name = v_name,
        source_project_id = p_source_project_id,
        payload_json = p_payload_json,
        version = v_existing.version + 1,
        updated_at = now()
    where id = v_existing.id
    returning * into v_result;

    return v_result;
  end if;

  if p_expected_version is not null and p_expected_version <> 0 then
    raise exception using errcode = '40001', message =
      format(
        'Design system version conflict: expected version %s for missing design system.',
        p_expected_version
      );
  end if;

  insert into public.workspace_design_systems (
    id,
    owner_id,
    source_project_id,
    name,
    version,
    payload_json
  ) values (
    coalesce(p_id, gen_random_uuid()),
    v_user_id,
    p_source_project_id,
    v_name,
    1,
    p_payload_json
  )
  returning * into v_result;

  return v_result;
end;
$$;

revoke all on function public.upsert_workspace_design_system(
  uuid,
  text,
  text,
  jsonb,
  integer
) from public, anon;

grant execute on function public.upsert_workspace_design_system(
  uuid,
  text,
  text,
  jsonb,
  integer
) to authenticated;

-- Dedicated cross-project Storage RLS for `assets` bucket under
-- `design-systems/<design_system_id>/...`. Existing `<project_id>/...` and
-- `drawing-paper/<project_id>/...` policies remain untouched.
drop policy if exists design_system_assets_read on storage.objects;
create policy design_system_assets_read on storage.objects
  for select to authenticated
  using (
    bucket_id = 'assets'
    and public.is_non_anonymous_user()
    and split_part(name, '/', 1) = 'design-systems'
    and coalesce(nullif(split_part(name, '/', 3), ''), '') <> ''
    and public.can_read_design_system(
      public.try_parse_design_system_uuid(split_part(name, '/', 2))
    )
  );

drop policy if exists design_system_assets_insert on storage.objects;
create policy design_system_assets_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'assets'
    and public.is_non_anonymous_user()
    and split_part(name, '/', 1) = 'design-systems'
    and coalesce(nullif(split_part(name, '/', 3), ''), '') <> ''
    and public.can_edit_design_system(
      public.try_parse_design_system_uuid(split_part(name, '/', 2))
    )
  );

drop policy if exists design_system_assets_update on storage.objects;
create policy design_system_assets_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'assets'
    and public.is_non_anonymous_user()
    and split_part(name, '/', 1) = 'design-systems'
    and coalesce(nullif(split_part(name, '/', 3), ''), '') <> ''
    and public.can_edit_design_system(
      public.try_parse_design_system_uuid(split_part(name, '/', 2))
    )
  )
  with check (
    bucket_id = 'assets'
    and public.is_non_anonymous_user()
    and split_part(name, '/', 1) = 'design-systems'
    and coalesce(nullif(split_part(name, '/', 3), ''), '') <> ''
    and public.can_edit_design_system(
      public.try_parse_design_system_uuid(split_part(name, '/', 2))
    )
  );

drop policy if exists design_system_assets_delete on storage.objects;
create policy design_system_assets_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'assets'
    and public.is_non_anonymous_user()
    and split_part(name, '/', 1) = 'design-systems'
    and coalesce(nullif(split_part(name, '/', 3), ''), '') <> ''
    and public.can_edit_design_system(
      public.try_parse_design_system_uuid(split_part(name, '/', 2))
    )
  );

notify pgrst, 'reload schema';
