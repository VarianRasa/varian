-- Require non-anonymous authenticated accounts across cloud project, room,
-- meeting, presenter remote, note, and storage boundaries. Anonymous sessions
-- remain scoped strictly to explicit guest endpoints (such as ai-video) and
-- cannot read or mutate persisted user workspaces or claim ownership.

create or replace function public.is_non_anonymous_user()
returns boolean
language sql
stable
set search_path = public
as $$
  select (select auth.uid()) is not null
    and lower(coalesce((select auth.jwt()) ->> 'is_anonymous', 'false')) <> 'true';
$$;

revoke all on function public.is_non_anonymous_user() from public, anon;
grant execute on function public.is_non_anonymous_user() to authenticated, service_role;

create or replace function public.can_comment_project(p_project_id text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_non_anonymous_user()
    and exists (
      select 1
      from public.projects p
      where p.id = p_project_id
        and (
          p.owner_id = (select auth.uid())
          or exists (
            select 1
            from public.workspace_members wm
            where wm.project_id = p.id
              and wm.user_id = (select auth.uid())
              and wm.role in ('owner', 'editor', 'commenter')
          )
        )
    );
$$;

create or replace function public.can_edit_project(p_project_id text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_non_anonymous_user()
    and exists (
      select 1
      from public.projects p
      where p.id = p_project_id
        and (
          p.owner_id = (select auth.uid())
          or exists (
            select 1
            from public.workspace_members wm
            where wm.project_id = p.id
              and wm.user_id = (select auth.uid())
              and wm.role in ('owner', 'editor')
          )
        )
    );
$$;

create or replace function public.can_read_project(p_project_id text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_non_anonymous_user()
    and exists (
      select 1
      from public.projects p
      where p.id = p_project_id
        and (
          p.owner_id = (select auth.uid())
          or exists (
            select 1
            from public.workspace_members wm
            where wm.project_id = p.id
              and wm.user_id = (select auth.uid())
          )
        )
    );
$$;

create or replace function public.is_project_owner(p_project_id text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_non_anonymous_user()
    and exists (
      select 1
      from public.projects p
      where p.id = p_project_id
        and p.owner_id = (select auth.uid())
    );
$$;

create or replace function public.project_role(p_project_id text)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select case
    when not public.is_non_anonymous_user() then null
    when p.owner_id = (select auth.uid()) then 'owner'
    else (
      select wm.role
      from public.workspace_members wm
      where wm.project_id = p.id
        and wm.user_id = (select auth.uid())
    )
  end
  from public.projects p
  where p.id = p_project_id;
$$;

create or replace function public.claim_canvas_project_ownership(p_project_id text)
returns public.projects
language plpgsql
security definer
set search_path = public
as $$
declare
  result public.projects;
begin
  if not public.is_non_anonymous_user() then
    raise exception using errcode = '42501', message = 'Authentication required';
  end if;

  insert into public.projects as project (
    id,
    owner_id,
    updated_by,
    updated_at
  ) values (
    p_project_id,
    auth.uid(),
    auth.uid(),
    now()
  )
  on conflict (id) do update set
    owner_id = coalesce(project.owner_id, excluded.owner_id),
    updated_by = case
      when project.owner_id is null then excluded.updated_by
      else project.updated_by
    end,
    updated_at = case
      when project.owner_id is null then excluded.updated_at
      else project.updated_at
    end
  where project.owner_id is null
     or project.owner_id = auth.uid()
  returning * into result;

  if result.id is null or result.owner_id <> auth.uid() then
    raise exception using errcode = '42501', message = 'Project ownership cannot be claimed';
  end if;
  return result;
end;
$$;

create or replace function public.join_collaboration_room(
  p_room_code text,
  p_display_name text default 'Collaborator'::text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  normalized_code text := trim(coalesce(p_room_code, ''));
  normalized_name text := coalesce(nullif(trim(p_display_name), ''), 'Collaborator');
  room public.collaboration_rooms;
  member_role text;
begin
  if not public.is_non_anonymous_user() then
    raise exception using errcode = '42501', message = 'Authentication required';
  end if;
  if normalized_code !~ '^[0-9]{6}$' then
    raise exception using errcode = '22023', message = 'Room ID must contain six digits';
  end if;

  select * into room
  from public.collaboration_rooms
  where room_code_hash = encode(extensions.digest(normalized_code, 'sha256'), 'hex')
    and revoked_at is null
    and (expires_at is null or expires_at > now())
  limit 1;

  if room.id is null then
    raise exception using errcode = '42501', message = 'Invalid or expired collaboration room ID';
  end if;

  if exists (
    select 1
    from public.collaboration_room_blocks block
    where block.room_id = room.id
      and block.user_id = auth.uid()
  ) then
    raise exception using errcode = '42501', message = 'You were removed from this collaboration room';
  end if;

  if public.is_project_owner(room.project_id) then
    member_role := 'owner';
    insert into public.workspace_members (
      project_id, user_id, role, display_name, last_seen_at
    ) values (
      room.project_id, auth.uid(), 'owner', normalized_name, now()
    )
    on conflict (project_id, user_id) do update
      set role = 'owner',
          display_name = excluded.display_name,
          last_seen_at = now(),
          updated_at = now();
  else
    insert into public.workspace_members (
      project_id, user_id, role, display_name, last_seen_at
    ) values (
      room.project_id, auth.uid(), 'editor', normalized_name, now()
    )
    on conflict (project_id, user_id) do update
      set display_name = excluded.display_name,
          last_seen_at = now(),
          updated_at = now();

    select role into member_role
    from public.workspace_members
    where project_id = room.project_id
      and user_id = auth.uid();
  end if;

  update public.collaboration_rooms
  set last_joined_at = now()
  where id = room.id;

  return jsonb_build_object(
    'id', room.id,
    'project_id', room.project_id,
    'project_name', room.project_name,
    'created_at', room.created_at,
    'expires_at', room.expires_at,
    'role', coalesce(member_role, 'viewer')
  );
end;
$$;

create or replace function public.join_meeting_session(p_meeting_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  session_row public.meeting_sessions;
begin
  if not public.is_non_anonymous_user() then
    raise exception using errcode = '42501', message = 'Authentication required';
  end if;

  select * into session_row
  from public.meeting_sessions
  where id = p_meeting_id;
  if session_row.id is null then
    raise exception using errcode = 'P0002', message = 'Meeting is unavailable';
  end if;
  if public.project_role(session_row.project_id) is null then
    raise exception using errcode = 'P0002', message = 'Meeting is unavailable';
  end if;
  if session_row.status = 'ended' then
    raise exception using errcode = 'P0003', message = 'Meeting has ended';
  end if;
  return to_jsonb(session_row);
end;
$$;

create or replace function public.append_presenter_remote_command(
  p_session_id uuid,
  p_command_id text,
  p_action text,
  p_frame_index integer default null::integer
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  remote_session public.presenter_remote_sessions;
  command_row public.presenter_remote_commands;
begin
  if not public.is_non_anonymous_user() then
    raise exception using errcode = '42501', message = 'Authentication required';
  end if;
  if p_command_id is null or length(trim(p_command_id)) < 8
      or p_action not in ('next', 'previous', 'jump', 'pause', 'resume', 'stop') then
    raise exception using errcode = '22023', message = 'Invalid presenter remote command';
  end if;
  if p_action = 'jump' and p_frame_index is null then
    raise exception using errcode = '22023', message = 'Jump command requires a frame index';
  end if;

  select * into remote_session
  from public.presenter_remote_sessions
  where id = p_session_id
  for update;

  if remote_session.id is null
      or remote_session.revoked_at is not null
      or remote_session.expires_at <= now()
      or not remote_session.consent_granted then
    raise exception using errcode = '42501', message = 'Presenter remote session is expired or revoked';
  end if;
  if auth.uid() <> remote_session.created_by
      and auth.uid() <> remote_session.presenter_id then
    raise exception using errcode = '42501', message = 'User is not a participant in this presenter remote session';
  end if;
  if p_action <> 'stop' and auth.uid() <> remote_session.created_by then
    raise exception using errcode = '42501', message = 'Only the remote controller can send this command';
  end if;

  insert into public.presenter_remote_commands (
    session_id,
    command_id,
    actor_id,
    action,
    frame_index
  ) values (
    remote_session.id,
    trim(p_command_id),
    auth.uid(),
    p_action,
    p_frame_index
  )
  on conflict (session_id, command_id) do nothing
  returning * into command_row;

  if command_row.command_id is null then
    select * into command_row
    from public.presenter_remote_commands
    where session_id = remote_session.id
      and command_id = trim(p_command_id);
  end if;

  if p_action = 'stop' then
    update public.presenter_remote_sessions
    set revoked_at = coalesce(revoked_at, now()),
        consent_granted = false,
        updated_at = now()
    where id = remote_session.id;
  end if;

  return jsonb_build_object(
    'commandId', command_row.command_id,
    'sessionId', command_row.session_id,
    'action', command_row.action,
    'frameIndex', command_row.frame_index,
    'createdAt', command_row.created_at,
    'actorId', command_row.actor_id,
    'projectId', remote_session.project_id
  );
end;
$$;

create or replace function public.grant_presenter_remote_consent(p_session_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  remote_session public.presenter_remote_sessions;
begin
  if not public.is_non_anonymous_user() then
    raise exception using errcode = '42501', message = 'Authentication required';
  end if;

  update public.presenter_remote_sessions
  set consent_granted = true,
      updated_at = now()
  where id = p_session_id
    and presenter_id = auth.uid()
    and revoked_at is null
    and expires_at > now()
  returning * into remote_session;

  if remote_session.id is null then
    raise exception using errcode = '42501', message = 'Presenter remote consent is no longer available';
  end if;

  return jsonb_build_object(
    'sessionId', remote_session.id,
    'projectId', remote_session.project_id,
    'presenterId', remote_session.presenter_id,
    'role', remote_session.role,
    'expiresAt', remote_session.expires_at,
    'consentGranted', remote_session.consent_granted
  );
end;
$$;

alter policy projects_owner_insert
  on public.projects
  with check (
    public.is_non_anonymous_user()
    and owner_id = (select auth.uid())
  );

alter policy workspace_notes_read
  on public.workspace_notes
  using (
    public.is_non_anonymous_user()
    and public.workspace_note_can_read(owner_user_id, project_id)
  );

alter policy workspace_notes_insert
  on public.workspace_notes
  with check (
    public.is_non_anonymous_user()
    and created_by = (select auth.uid())
    and owner_user_id = (select auth.uid())
    and (project_id is null or public.can_edit_project(project_id))
  );

alter policy workspace_notes_update
  on public.workspace_notes
  using (
    public.is_non_anonymous_user()
    and public.workspace_note_can_edit(owner_user_id, project_id)
  )
  with check (
    public.is_non_anonymous_user()
    and public.workspace_note_can_edit(owner_user_id, project_id)
  );

alter policy workspace_notes_delete
  on public.workspace_notes
  using (
    public.is_non_anonymous_user()
    and public.workspace_note_can_edit(owner_user_id, project_id)
  );

alter policy workspace_note_folders_insert
  on public.workspace_note_folders
  with check (
    public.is_non_anonymous_user()
    and ((project_id is null and owner_user_id = (select auth.uid()))
      or (project_id is not null and public.can_edit_project(project_id)))
  );

alter policy workspace_note_preferences_read
  on public.workspace_note_preferences
  using (
    public.is_non_anonymous_user()
    and user_id = (select auth.uid())
    and exists (
      select 1 from public.workspace_notes n
      where n.id = note_id
        and public.workspace_note_can_read(n.owner_user_id, n.project_id)
    )
  );

alter policy workspace_note_preferences_insert
  on public.workspace_note_preferences
  with check (
    public.is_non_anonymous_user()
    and user_id = (select auth.uid())
    and exists (
      select 1 from public.workspace_notes n
      where n.id = note_id
        and public.workspace_note_can_read(n.owner_user_id, n.project_id)
    )
  );

alter policy workspace_note_preferences_delete
  on public.workspace_note_preferences
  using (public.is_non_anonymous_user() and user_id = (select auth.uid()));
