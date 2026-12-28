-- Wave 5A: Atelier CMS Collections & Items, Form Submissions Inbox, and
-- Custom Domain / Hosting Registry Columns.
--
-- REVIEW ARTIFACT — inspect exact SQL diff before applying to production
-- (see AGENTS.md safety constraints).

-- ============================================================================
-- 1. public.cms_collections
-- ============================================================================
create table if not exists public.cms_collections (
  id uuid primary key default gen_random_uuid(),
  project_id text not null references public.projects(id) on delete cascade,
  slug text not null
    check (
      slug ~ '^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$'
      and slug !~ '[\x00-\x1f\x7f]'
    ),
  name text not null check (char_length(trim(name)) between 1 and 200),
  schema_json jsonb not null default '{}'::jsonb
    check (
      jsonb_typeof(schema_json) = 'object'
      and pg_column_size(schema_json) <= 524288
    ),
  source_json jsonb not null default '{"kind":"local"}'::jsonb
    check (
      jsonb_typeof(source_json) = 'object'
      and pg_column_size(source_json) <= 65536
    ),
  created_by uuid not null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (project_id, slug)
);

create index if not exists cms_collections_project_updated_idx
  on public.cms_collections (project_id, updated_at desc);

alter table public.cms_collections enable row level security;

revoke all on public.cms_collections from public, anon;
grant select, insert, update, delete on public.cms_collections to authenticated;

drop policy if exists cms_collections_select on public.cms_collections;
create policy cms_collections_select
  on public.cms_collections
  for select to authenticated
  using (
    public.is_non_anonymous_user()
    and (select auth.uid()) is not null
    and public.can_read_project(project_id)
  );

drop policy if exists cms_collections_insert on public.cms_collections;
create policy cms_collections_insert
  on public.cms_collections
  for insert to authenticated
  with check (
    public.is_non_anonymous_user()
    and created_by = (select auth.uid())
    and public.can_edit_project(project_id)
  );

drop policy if exists cms_collections_update on public.cms_collections;
create policy cms_collections_update
  on public.cms_collections
  for update to authenticated
  using (
    public.is_non_anonymous_user()
    and (select auth.uid()) is not null
    and public.can_edit_project(project_id)
  )
  with check (
    public.is_non_anonymous_user()
    and (select auth.uid()) is not null
    and public.can_edit_project(project_id)
  );

drop policy if exists cms_collections_delete on public.cms_collections;
create policy cms_collections_delete
  on public.cms_collections
  for delete to authenticated
  using (
    public.is_non_anonymous_user()
    and (select auth.uid()) is not null
    and public.can_edit_project(project_id)
  );

-- ============================================================================
-- 2. public.cms_items
-- ============================================================================
create table if not exists public.cms_items (
  id uuid primary key default gen_random_uuid(),
  collection_id uuid not null references public.cms_collections(id) on delete cascade,
  project_id text not null references public.projects(id) on delete cascade,
  slug text not null
    check (
      slug ~ '^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$'
      and slug !~ '[\x00-\x1f\x7f]'
    ),
  values_json jsonb not null default '{}'::jsonb
    check (
      jsonb_typeof(values_json) = 'object'
      and pg_column_size(values_json) <= 1048576
    ),
  status text not null default 'draft'
    check (status in ('draft', 'published')),
  published_at timestamptz,
  created_by uuid not null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (collection_id, slug)
);

create index if not exists cms_items_collection_status_idx
  on public.cms_items (collection_id, status, updated_at desc);

create index if not exists cms_items_project_collection_idx
  on public.cms_items (project_id, collection_id);

-- Defense in depth: ensure every cms_item belongs to the same project_id as
-- its parent cms_collection so an editor of another project cannot attach
-- items across project boundaries.
create or replace function public.validate_cms_item_project_match()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_collection_project_id text;
begin
  select c.project_id
  into v_collection_project_id
  from public.cms_collections c
  where c.id = new.collection_id;

  if v_collection_project_id is null
      or v_collection_project_id <> new.project_id then
    raise exception using errcode = '42501', message =
      'CMS item project_id must match parent collection project_id';
  end if;

  new.updated_at := now();
  if new.status = 'published' and new.published_at is null then
    new.published_at := now();
  elsif new.status = 'draft' then
    new.published_at := null;
  end if;

  return new;
end;
$$;

revoke all on function public.validate_cms_item_project_match() from public, anon, authenticated;

drop trigger if exists cms_items_validate_project_match on public.cms_items;
create trigger cms_items_validate_project_match
  before insert or update on public.cms_items
  for each row
  execute function public.validate_cms_item_project_match();

alter table public.cms_items enable row level security;

revoke all on public.cms_items from public, anon;
grant select, insert, update, delete on public.cms_items to authenticated;

drop policy if exists cms_items_select on public.cms_items;
create policy cms_items_select
  on public.cms_items
  for select to authenticated
  using (
    public.is_non_anonymous_user()
    and (select auth.uid()) is not null
    and public.can_read_project(project_id)
  );

drop policy if exists cms_items_insert on public.cms_items;
create policy cms_items_insert
  on public.cms_items
  for insert to authenticated
  with check (
    public.is_non_anonymous_user()
    and created_by = (select auth.uid())
    and public.can_edit_project(project_id)
  );

drop policy if exists cms_items_update on public.cms_items;
create policy cms_items_update
  on public.cms_items
  for update to authenticated
  using (
    public.is_non_anonymous_user()
    and (select auth.uid()) is not null
    and public.can_edit_project(project_id)
  )
  with check (
    public.is_non_anonymous_user()
    and (select auth.uid()) is not null
    and public.can_edit_project(project_id)
  );

drop policy if exists cms_items_delete on public.cms_items;
create policy cms_items_delete
  on public.cms_items
  for delete to authenticated
  using (
    public.is_non_anonymous_user()
    and (select auth.uid()) is not null
    and public.can_edit_project(project_id)
  );

-- ============================================================================
-- 3. public.atelier_form_submissions
--    Edge Function service-role intake ONLY (NO client INSERT grant or policy).
-- ============================================================================
create table if not exists public.atelier_form_submissions (
  id uuid primary key default gen_random_uuid(),
  project_id text not null references public.projects(id) on delete cascade,
  page_id text not null default '' check (char_length(page_id) <= 128),
  form_name text not null check (char_length(trim(form_name)) between 1 and 120),
  payload_json jsonb not null default '{}'::jsonb
    check (
      jsonb_typeof(payload_json) = 'object'
      and pg_column_size(payload_json) <= 65536
    ),
  ip_hash text not null default ''
    check (ip_hash = '' or ip_hash ~ '^[0-9a-f]{64}$'),
  status text not null default 'new'
    check (status in ('new', 'read', 'archived', 'spam')),
  created_at timestamptz not null default now()
);

create index if not exists atelier_form_submissions_project_created_idx
  on public.atelier_form_submissions (project_id, created_at desc);

create index if not exists atelier_form_submissions_project_status_idx
  on public.atelier_form_submissions (project_id, status, created_at desc);

-- Defense in depth: authenticated clients may only triage `status`, never
-- rewrite historical submission payloads or spoof ip_hash / project_id.
create or replace function public.prevent_atelier_form_submission_tamper()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if TG_OP = 'UPDATE' then
    if new.project_id is distinct from old.project_id
        or new.page_id is distinct from old.page_id
        or new.form_name is distinct from old.form_name
        or new.payload_json is distinct from old.payload_json
        or new.ip_hash is distinct from old.ip_hash
        or new.created_at is distinct from old.created_at then
      raise exception using errcode = '42501', message =
        'Form submission payload and metadata are immutable; only status may be updated';
    end if;
  end if;
  return new;
end;
$$;

revoke all on function public.prevent_atelier_form_submission_tamper() from public, anon, authenticated;

drop trigger if exists atelier_form_submissions_immutable_payload
  on public.atelier_form_submissions;
create trigger atelier_form_submissions_immutable_payload
  before update on public.atelier_form_submissions
  for each row
  execute function public.prevent_atelier_form_submission_tamper();

alter table public.atelier_form_submissions enable row level security;

revoke all on public.atelier_form_submissions from public, anon;
revoke insert on public.atelier_form_submissions from authenticated;
grant select, update, delete on public.atelier_form_submissions to authenticated;

drop policy if exists atelier_form_submissions_select on public.atelier_form_submissions;
create policy atelier_form_submissions_select
  on public.atelier_form_submissions
  for select to authenticated
  using (
    public.is_non_anonymous_user()
    and (select auth.uid()) is not null
    and public.can_read_project(project_id)
  );

drop policy if exists atelier_form_submissions_update on public.atelier_form_submissions;
create policy atelier_form_submissions_update
  on public.atelier_form_submissions
  for update to authenticated
  using (
    public.is_non_anonymous_user()
    and (select auth.uid()) is not null
    and public.can_edit_project(project_id)
  )
  with check (
    public.is_non_anonymous_user()
    and (select auth.uid()) is not null
    and public.can_edit_project(project_id)
  );

drop policy if exists atelier_form_submissions_delete on public.atelier_form_submissions;
create policy atelier_form_submissions_delete
  on public.atelier_form_submissions
  for delete to authenticated
  using (
    public.is_non_anonymous_user()
    and (select auth.uid()) is not null
    and public.can_edit_project(project_id)
  );

-- ============================================================================
-- 4. Custom Domain & Hosting Provider columns on project_publishing_destinations
-- ============================================================================
alter table public.project_publishing_destinations
  add column if not exists custom_domain text
    check (
      custom_domain is null
      or (
        char_length(custom_domain) between 3 and 253
        and custom_domain ~* '^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$'
        and custom_domain !~ '[\x00-\x1f\x7f]'
      )
    ),
  add column if not exists domain_verification_token text
    check (
      domain_verification_token is null
      or (
        char_length(domain_verification_token) between 8 and 128
        and domain_verification_token ~ '^[A-Za-z0-9_-]+$'
      )
    ),
  add column if not exists deploy_url text
    check (
      deploy_url is null
      or (
        char_length(deploy_url) <= 2048
        and deploy_url ~* '^https://[^\s<>"'']+$'
        and deploy_url !~ '[\x00-\x1f\x7f]'
      )
    ),
  add column if not exists hosting_provider text
    check (
      hosting_provider is null
      or hosting_provider in ('cloudflare_pages', 'vercel', 'varian_hosted', 'custom')
    );

create unique index if not exists project_publishing_destinations_custom_domain_uidx
  on public.project_publishing_destinations (lower(custom_domain))
  where custom_domain is not null;

notify pgrst, 'reload schema';
