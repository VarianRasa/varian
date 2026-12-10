alter table public.comments
  add column if not exists color_value bigint,
  add column if not exists is_pinned boolean not null default false,
  add column if not exists card_offset_x double precision,
  add column if not exists card_offset_y double precision,
  add column if not exists node_offset_x double precision,
  add column if not exists node_offset_y double precision;

create or replace function public.get_canvas_crdt_delta(
  p_project_id text,
  p_version_vector jsonb default '{}'::jsonb
)
returns table (
  snapshot jsonb,
  operation jsonb
)
language sql
security invoker
set search_path = public
as $$
  with current_snapshot as (
    select jsonb_build_object(
      'projectId', s.project_id,
      'state', s.state_json,
      'version', s.version_vector,
      'updatedAt', s.updated_at
    ) as snapshot
    from public.canvas_crdt_snapshots s
    where s.project_id = p_project_id
      and public.can_read_project(p_project_id)
  ),
  legacy_snapshot as (
    select jsonb_build_object(
      'projectId', s.project_id,
      'state', jsonb_build_object(
        'document', s.document_data,
        'crdt', '{}'::jsonb,
        'comments', coalesce(
          (
            select jsonb_agg(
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
                'reactions', comment.reactions
              ) order by comment.created_at
            )
            from public.comments comment
            where comment.project_id = s.project_id
          ),
          '[]'::jsonb
        )
      ),
      'version', '{}'::jsonb,
      'updatedAt', s.updated_at
    ) as snapshot
    from public.canvas_snapshots s
    where s.project_id = p_project_id
      and public.can_read_project(p_project_id)
      and not exists (
        select 1
        from public.canvas_crdt_snapshots current_state
        where current_state.project_id = p_project_id
      )
  )
  select delta.snapshot, delta.operation
  from (
    select current_snapshot.snapshot, null::jsonb as operation, 0 as sort_order
    from current_snapshot
    union all
    select legacy_snapshot.snapshot, null::jsonb as operation, 0 as sort_order
    from legacy_snapshot
    union all
    select null::jsonb as snapshot, o.operation_json as operation, 1 as sort_order
    from public.canvas_crdt_operations o
    where o.project_id = p_project_id
      and public.can_read_project(p_project_id)
      and coalesce((p_version_vector ->> o.actor_id)::bigint, 0) < o.actor_counter
  ) as delta
  order by delta.sort_order, delta.operation;
$$;

grant execute on function public.get_canvas_crdt_delta(text, jsonb)
to authenticated;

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

create or replace function public.read_canvas_share(
  p_project_id text,
  p_token_hash text
)
returns jsonb
language sql
security definer
set search_path = public
as $$
  select public.read_canvas_share(p_project_id, p_token_hash, null);
$$;

revoke execute on function public.read_canvas_share(text, text, text)
from public;
grant execute on function public.read_canvas_share(text, text, text)
to anon, authenticated;

revoke execute on function public.read_canvas_share(text, text)
from public;
grant execute on function public.read_canvas_share(text, text)
to anon, authenticated;

notify pgrst, 'reload schema';
