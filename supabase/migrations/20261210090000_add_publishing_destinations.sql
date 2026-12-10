-- Stacki Fase 5 (Jalur B): publishing destinations per project.
--
-- REVIEW ARTIFACT — do not apply to production until the exact diff has
-- been reviewed and approved (see AGENTS.md safety constraints). The
-- client slice ships ahead of this migration: until it is applied, the
-- publish RPC keeps its old signature and every snapshot is `production`.
--
-- What changes, and why:
--   * A registry table records which destinations exist per project so
--     the "<= 10 destinations per project" limit can be enforced
--     server-side under a row lock. Counting distinct destination ids
--     from snapshots cannot count destinations without snapshots and
--     races between concurrent publishers.
--   * published_snapshots.destination_id defaults to 'production', so
--     every existing row keeps its meaning. Version uniqueness becomes
--     per-destination: UNIQUE(project_id, destination_id, version).
--   * publish_canvas_snapshot gains p_destination_id. Share-link side
--     effects (insert/revoke share_links, projects.is_shared) run ONLY
--     for destination_id = 'production'. Publishing to any other
--     destination inserts the snapshot row and nothing else, so it can
--     never revoke or replace the production share link.
--   * read_canvas_share is otherwise unchanged (body copied from the
--     last definition, 20261130145405_add_comment_pin_appearance.sql)
--     and only adds the `destinationId` jsonb key for snapshots.

create table if not exists public.project_publishing_destinations (
  project_id text not null references public.projects(id) on delete cascade,
  destination_id text not null
    check (
      destination_id ~ '^[a-z0-9][a-z0-9_-]{0,63}$'
    ),
  display_name text not null default '',
  created_by uuid not null default auth.uid(),
  created_at timestamptz not null default now(),
  primary key (project_id, destination_id)
);

alter table public.project_publishing_destinations enable row level security;

drop policy if exists project_publishing_destinations_owner_read
  on public.project_publishing_destinations;

create policy project_publishing_destinations_owner_read
  on public.project_publishing_destinations
  for select to authenticated
  using (public.is_project_owner(project_id));

revoke all on public.project_publishing_destinations from anon;
grant select on public.project_publishing_destinations to authenticated;

-- Backfill the built-in destination for every project that exists today.
insert into public.project_publishing_destinations (
  project_id,
  destination_id,
  display_name,
  created_by
)
select
  p.id,
  'production',
  'Production',
  p.owner_id
from public.projects p
on conflict (project_id, destination_id) do nothing;

alter table public.published_snapshots
  add column if not exists destination_id text not null default 'production';

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'published_snapshots_destination_check'
      and conrelid = 'public.published_snapshots'::regclass
  ) then
    alter table public.published_snapshots
      add constraint published_snapshots_destination_check
      check (destination_id ~ '^[a-z0-9][a-z0-9_-]{0,63}$');
  end if;

  if not exists (
    select 1
    from pg_constraint
    where conname = 'published_snapshots_project_destination_fk'
      and conrelid = 'public.published_snapshots'::regclass
  ) then
    alter table public.published_snapshots
      add constraint published_snapshots_project_destination_fk
      foreign key (project_id, destination_id)
      references public.project_publishing_destinations (project_id, destination_id)
      on delete restrict;
  end if;
end;
$$;

-- Defense in depth: a snapshot's destination is part of its identity and
-- must never be reassigned after insert.
create or replace function public.prevent_published_snapshot_destination_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if TG_OP = 'UPDATE'
      and new.destination_id is distinct from old.destination_id then
    raise exception using errcode = '42501', message =
      'Published snapshot destination cannot be changed';
  end if;
  return new;
end;
$$;

drop trigger if exists published_snapshot_destination_immutable
  on public.published_snapshots;

create trigger published_snapshot_destination_immutable
  before update of destination_id on public.published_snapshots
  for each row
  execute function public.prevent_published_snapshot_destination_change();

-- Version numbering becomes per-destination. The old project-global
-- unique constraint is dropped by its default Postgres name.
alter table public.published_snapshots
  drop constraint if exists published_snapshots_project_id_version_key;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'published_snapshots_project_destination_version_key'
      and conrelid = 'public.published_snapshots'::regclass
  ) then
    alter table public.published_snapshots
      add constraint published_snapshots_project_destination_version_key
      unique (project_id, destination_id, version);
  end if;
end;
$$;

create index if not exists published_snapshots_project_destination_version_idx
  on public.published_snapshots (project_id, destination_id, version desc);

-- Ensure every project that already has snapshots has a production row,
-- even if it somehow has no owner_id yet.
insert into public.project_publishing_destinations (
  project_id,
  destination_id,
  display_name,
  created_by
)
select distinct
  s.project_id,
  'production',
  'Production',
  p.owner_id
from public.published_snapshots s
join public.projects p on p.id = s.project_id
where s.destination_id = 'production'
on conflict (project_id, destination_id) do nothing;

drop function if exists public.publish_canvas_snapshot(
  text,
  text,
  integer,
  jsonb,
  text,
  timestamptz,
  timestamptz,
  text,
  text,
  boolean,
  boolean,
  text,
  text,
  text
);

create or replace function public.publish_canvas_snapshot(
  p_project_id text,
  p_snapshot_id text,
  p_version integer,
  p_document_data jsonb,
  p_published_by text,
  p_published_at timestamptz,
  p_expires_at timestamptz,
  p_access text,
  p_download_policy text,
  p_embed_enabled boolean,
  p_watermark_enabled boolean,
  p_password_digest text,
  p_content_hash text,
  p_token_hash text,
  p_destination_id text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_share_link_id uuid;
  v_destination_id text;
  v_destination_count integer;
begin
  if auth.uid() is null then
    raise exception using errcode = '42501', message =
      'Sign in is required before publishing a canvas snapshot.';
  end if;
  if not public.is_project_owner(p_project_id) then
    raise exception using errcode = '42501', message =
      'Only the project owner can publish a canvas snapshot';
  end if;
  if p_snapshot_id is null or length(trim(p_snapshot_id)) = 0 then
    raise exception using errcode = '22023', message =
      'Published snapshot ID is required';
  end if;
  if p_version is null or p_version <= 0 then
    raise exception using errcode = '22023', message =
      'Published snapshot version must be positive';
  end if;
  if p_document_data is null or jsonb_typeof(p_document_data) <> 'object' then
    raise exception using errcode = '22023', message =
      'Published snapshot document is invalid';
  end if;
  if p_access is null or p_access not in ('link', 'password', 'private') then
    raise exception using errcode = '22023', message =
      'Published snapshot access policy is invalid';
  end if;
  if p_download_policy is null
      or p_download_policy not in ('allowed', 'disabled', 'exportOnly') then
    raise exception using errcode = '22023', message =
      'Published snapshot download policy is invalid';
  end if;
  if p_content_hash is null or length(trim(p_content_hash)) <> 64 then
    raise exception using errcode = '22023', message =
      'Published snapshot content hash is invalid';
  end if;
  if p_access = 'password' then
    if p_password_digest is null
        or lower(trim(p_password_digest)) !~ '^[0-9a-f]{64}$' then
      raise exception using errcode = '22023', message =
        'Password digest is required for protected snapshots';
    end if;
  elsif p_password_digest is not null then
    raise exception using errcode = '22023', message =
      'Password digest is only valid for protected snapshots';
  end if;
  if p_access = 'private' and p_token_hash is not null then
    raise exception using errcode = '22023', message =
      'Private snapshots cannot have a share token';
  end if;
  if p_access <> 'private' then
    if p_token_hash is null
        or lower(trim(p_token_hash)) !~ '^[0-9a-f]{64}$' then
      raise exception using errcode = '22023', message =
        'A share token is required for public snapshots';
    end if;
  end if;

  -- Destination handling. The value is normalized exactly like the
  -- client-side PublishingDestinationId (trim + lowercase). A missing
  -- or blank value means the built-in production destination, which
  -- keeps pre-destination callers working.
  v_destination_id := lower(coalesce(trim(p_destination_id), ''));
  if v_destination_id = '' then
    v_destination_id := 'production';
  end if;
  if v_destination_id !~ '^[a-z0-9][a-z0-9_-]{0,63}$' then
    raise exception using errcode = '22023', message =
      'Published snapshot destination is invalid';
  end if;

  -- Serialize destination decisions per project, then enforce the
  -- registry limit under the same lock: counting without a lock races
  -- between concurrent publishers.
  perform 1
  from public.projects
  where id = p_project_id
  for update;

  if not exists (
    select 1
    from public.project_publishing_destinations
    where project_id = p_project_id
      and destination_id = v_destination_id
  ) then
    select count(*)
    into v_destination_count
    from public.project_publishing_destinations
    where project_id = p_project_id;
    if v_destination_count >= 10 then
      raise exception using errcode = '22023', message =
        'Publishing destination limit reached for this project';
    end if;
    insert into public.project_publishing_destinations (
      project_id,
      destination_id,
      display_name,
      created_by
    ) values (
      p_project_id,
      v_destination_id,
      v_destination_id,
      auth.uid()
    );
  end if;

  insert into public.published_snapshots (
    id,
    project_id,
    destination_id,
    version,
    document_data,
    published_by,
    published_at,
    expires_at,
    access,
    download_policy,
    embed_enabled,
    watermark_enabled,
    password_digest,
    content_hash
  ) values (
    trim(p_snapshot_id),
    p_project_id,
    v_destination_id,
    p_version,
    p_document_data,
    coalesce(nullif(trim(p_published_by), ''), auth.uid()::text),
    coalesce(p_published_at, now()),
    p_expires_at,
    p_access,
    p_download_policy,
    coalesce(p_embed_enabled, false),
    coalesce(p_watermark_enabled, false),
    case when p_password_digest is null then null
      else lower(trim(p_password_digest)) end,
    lower(trim(p_content_hash))
  );

  -- Share-link side effects belong to production only. Publishing to
  -- any other destination must never revoke, replace, or flag the
  -- production share link.
  if v_destination_id = 'production' and p_access = 'private' then
    update public.share_links
    set revoked_at = now()
    where project_id = p_project_id
      and revoked_at is null;
  elsif v_destination_id = 'production' then
    insert into public.share_links (
      project_id,
      token_hash,
      expires_at,
      created_by,
      published_snapshot_id
    ) values (
      p_project_id,
      lower(trim(p_token_hash)),
      p_expires_at,
      auth.uid(),
      trim(p_snapshot_id)
    ) returning id into v_share_link_id;

    update public.projects
    set is_shared = p_access <> 'private',
        updated_at = now(),
        updated_by = auth.uid()
    where id = p_project_id;
  end if;

  return jsonb_build_object(
    'snapshot_id', trim(p_snapshot_id),
    'share_link_id', v_share_link_id,
    'destination_id', v_destination_id
  );
end;
$$;

revoke execute on function public.publish_canvas_snapshot(
  text,
  text,
  integer,
  jsonb,
  text,
  timestamptz,
  timestamptz,
  text,
  text,
  boolean,
  boolean,
  text,
  text,
  text,
  text
) from public, anon;

grant execute on function public.publish_canvas_snapshot(
  text,
  text,
  integer,
  jsonb,
  text,
  timestamptz,
  timestamptz,
  text,
  text,
  boolean,
  boolean,
  text,
  text,
  text,
  text
) to authenticated;

-- read_canvas_share: body copied verbatim from the last definition
-- (20261130145405_add_comment_pin_appearance.sql) except for the added
-- `destinationId` key in the snapshot response. read_canvas_share only
-- ever serves snapshots reached through a share link, and only the
-- production destination creates share links, so no behavior changes
-- for existing links.
create or replace function public.read_canvas_share(
  p_project_id text,
  p_token_hash text,
  p_password_digest text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_project_shared boolean;
  v_link_snapshot_id text;
  v_link_expires_at timestamptz;
  v_snapshot public.published_snapshots%rowtype;
  v_state jsonb;
  v_document jsonb;
  v_comments jsonb;
  v_result jsonb;
begin
  if p_token_hash is null
      or lower(trim(p_token_hash)) !~ '^[0-9a-f]{64}$' then
    raise exception using errcode = '42501', message =
      'Invalid or expired canvas share link';
  end if;
  if p_password_digest is not null
      and lower(trim(p_password_digest)) !~ '^[0-9a-f]{64}$' then
    raise exception using errcode = '42501', message =
      'Invalid or expired canvas share link';
  end if;

  select
    project.is_shared,
    link.published_snapshot_id,
    link.expires_at
  into
    v_project_shared,
    v_link_snapshot_id,
    v_link_expires_at
  from public.projects project
  join public.share_links link on link.project_id = project.id
  where project.id = p_project_id
    and link.token_hash = lower(trim(p_token_hash))
    and link.revoked_at is null
    and (link.expires_at is null or link.expires_at > now())
  limit 1;

  if not found or not coalesce(v_project_shared, false) then
    raise exception using errcode = '42501', message =
      'Invalid or expired canvas share link';
  end if;

  if v_link_snapshot_id is not null then
    select *
    into v_snapshot
    from public.published_snapshots snapshot
    where snapshot.id = v_link_snapshot_id
      and snapshot.project_id = p_project_id;

    if not found then
      raise exception using errcode = '42501', message =
        'Invalid or expired canvas share link';
    end if;
    if v_snapshot.access = 'private'
        or (v_snapshot.expires_at is not null
            and v_snapshot.expires_at <= now())
        or (v_link_expires_at is not null
            and v_link_expires_at <= now()) then
      raise exception using errcode = '42501', message =
        'Invalid or expired canvas share link';
    end if;

    if v_snapshot.access = 'password'
        and (p_password_digest is null
          or v_snapshot.password_digest <> lower(trim(p_password_digest))) then
      return jsonb_build_object(
        'requiresPassword', true,
        'snapshotId', v_snapshot.id
      );
    end if;

    return jsonb_build_object(
      'projectId', v_snapshot.project_id,
      'destinationId', v_snapshot.destination_id,
      'document', v_snapshot.document_data,
      'comments', '[]'::jsonb,
      'crdt', '{}'::jsonb,
      'snapshotId', v_snapshot.id,
      'version', v_snapshot.version,
      'access', v_snapshot.access,
      'downloadPolicy', v_snapshot.download_policy,
      'embedEnabled', v_snapshot.embed_enabled,
      'watermarkEnabled', v_snapshot.watermark_enabled
    );
  end if;

  select
    crdt.state_json,
    snapshot.document_data
  into
    v_state,
    v_document
  from public.projects project
  left join public.canvas_crdt_snapshots crdt
    on crdt.project_id = project.id
  left join public.canvas_snapshots snapshot
    on snapshot.project_id = project.id
  where project.id = p_project_id
  limit 1;

  if v_state -> 'document' is not null then
    v_document := v_state -> 'document';
    v_comments := coalesce(v_state -> 'comments', '[]'::jsonb);
  else
    select coalesce(
      jsonb_agg(
        jsonb_build_object(
          'id', comment.id,
          'feedbackThreadId', comment.feedback_thread_id,
          'nodeId', comment.node_id,
          'nodeOffsetX', comment.node_offset_x,
          'nodeOffsetY', comment.node_offset_y,
          'authorId', comment.author_id,
          'authorName', comment.author_name,
          'text', comment.text,
          'x', comment.x,
          'y', comment.y,
          'colorValue', comment.color_value,
          'isPinned', comment.is_pinned,
          'cardOffsetX', comment.card_offset_x,
          'cardOffsetY', comment.card_offset_y,
          'resolved', comment.resolved,
          'createdAt', comment.created_at,
          'editedAt', comment.edited_at,
          'replies', comment.replies,
          'mentions', comment.mentions,
          'reactions', comment.reactions,
          'attachments', comment.attachments,
          'labels', comment.labels,
          'assigneeId', comment.assignee_id,
          'assigneeName', comment.assignee_name,
          'dueDate', comment.due_date,
          'watchers', comment.watchers
        ) order by comment.created_at
      ),
      '[]'::jsonb
    )
    into v_comments
    from public.comments comment
    where comment.project_id = p_project_id;
  end if;

  if v_document is null then
    raise exception using errcode = '42501', message =
      'Invalid or expired canvas share link';
  end if;

  v_result := jsonb_build_object(
    'projectId', p_project_id,
    'document', v_document,
    'comments', coalesce(v_comments, '[]'::jsonb),
    'crdt', coalesce(v_state -> 'crdt', '{}'::jsonb)
  );
  return v_result;
end;
$$;

revoke execute on function public.read_canvas_share(text, text, text)
from public;
grant execute on function public.read_canvas_share(text, text, text)
to anon, authenticated;

notify pgrst, 'reload schema';
