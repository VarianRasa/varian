begin;

-- Migrations run non-interactively as the postgres role; postgres_fdw's
-- password_required=false user mapping option requires a superuser, so
-- re-assert that option as supabase_admin when the server is created.
-- Guarded: on hosted Supabase the migration role may already be
-- supabase_admin, in which case the alter is a no-op re-set.

-- Failed-join accounting must survive the outer function's rollback
-- (PostgREST rolls back the request transaction when
-- join_collaboration_room raises). The loopback postgres_fdw server below
-- points back at this same database over the local socket, whose remote
-- user mapping is supabase_admin, the sole superuser on hosted Postgres.
-- Writes through the foreign table commit in the remote transaction,
-- independently of the local rollback, which provides the autonomous
-- transaction semantics the counter needs. The socket is internal-only
-- on hosted Supabase, so this does not expose a network listener.
create extension if not exists postgres_fdw with schema extensions;
create extension if not exists dblink with schema extensions;
grant usage on schema extensions to authenticator, service_role;
grant execute on function extensions.dblink_connect(text, text) to authenticator, service_role;
grant execute on function extensions.dblink_exec(text, text) to authenticator, service_role;
grant execute on function extensions.dblink_disconnect(text) to authenticator, service_role;

do $fdw$
begin
  if not exists (select 1 from pg_foreign_server where srvname = 'varian_loopback') then
    execute format(
      'create server varian_loopback foreign data wrapper postgres_fdw '
      'options (host ''/run/postgresql'', dbname %L)',
      current_database()
    );
    execute 'create user mapping for supabase_admin server varian_loopback options (user ''supabase_admin'')';
    execute 'create user mapping for authenticator server varian_loopback options (user ''supabase_admin'')';
    execute 'create user mapping for postgres server varian_loopback options (user ''supabase_admin'')';
    execute 'create user mapping for service_role server varian_loopback options (user ''supabase_admin'')';
    execute 'create user mapping for anon server varian_loopback options (user ''supabase_admin'')';
    execute 'create user mapping for authenticated server varian_loopback options (user ''supabase_admin'')';
    -- password_required=false is superuser-only and must be ADDED (not
    -- SET — SET reports "option not found" on this build). Apply it only
    -- when the migration session is already a superuser.
    if (select rolsuper from pg_roles where rolname = session_user) then
      execute 'alter user mapping for authenticator server varian_loopback options (add password_required ''false'')';
      execute 'alter user mapping for postgres server varian_loopback options (add password_required ''false'')';
      execute 'alter user mapping for service_role server varian_loopback options (add password_required ''false'')';
      execute 'alter user mapping for anon server varian_loopback options (add password_required ''false'')';
      execute 'alter user mapping for authenticated server varian_loopback options (add password_required ''false'')';
      execute 'alter user mapping for supabase_admin server varian_loopback options (add password_required ''false'')';
    end if;
  end if;
end;
$fdw$;

-- Workspace note templates: the insert policy previously allowed anonymous
-- users to create rows scoped to their own ephemeral uid. Require a real
-- (non-anonymous) authenticated account for every insert branch.
alter policy workspace_note_templates_insert
  on public.workspace_note_templates
  with check (
    public.is_non_anonymous_user()
    and created_by = (select auth.uid())
    and (
      (project_id is null and owner_user_id = (select auth.uid()))
      or (
        project_id is not null
        and owner_user_id = (select auth.uid())
        and public.can_edit_project(project_id)
      )
    )
  );

-- Canvas room realtime: broadcast topics are `canvas_room:<project_id>`.
-- Receive requires project read access; send (cursor/comment broadcast)
-- requires project read access as well because comment persistence is
-- separately RLS-gated and the broadcast channel is ephemeral presence.
create or replace function public.canvas_room_realtime_topic_can_read()
returns boolean
language plpgsql
stable
security definer
set search_path = pg_catalog, public, auth
as $function$
declare
  v_topic text;
  v_project_id text;
begin
  v_topic := realtime.topic();
  if v_topic !~ '^canvas_room:.+$' then return false; end if;
  v_project_id := substring(v_topic from 13);
  if v_project_id is null or length(trim(v_project_id)) = 0 then
    return false;
  end if;
  return public.can_read_project(v_project_id);
end;
$function$;
revoke all on function public.canvas_room_realtime_topic_can_read()
  from public, anon;
grant execute on function public.canvas_room_realtime_topic_can_read()
  to authenticated;

do $realtime_policies$
begin
  if to_regclass('realtime.messages') is not null
     and to_regprocedure('realtime.topic()') is not null then
    execute 'drop policy if exists canvas_room_realtime_read on realtime.messages';
    execute 'create policy canvas_room_realtime_read on realtime.messages for select to authenticated using (extension = ''broadcast'' and public.canvas_room_realtime_topic_can_read())';
    execute 'drop policy if exists canvas_room_realtime_send on realtime.messages';
    execute 'create policy canvas_room_realtime_send on realtime.messages for insert to authenticated with check (extension = ''broadcast'' and public.canvas_room_realtime_topic_can_read())';
  end if;
end;
$realtime_policies$;

-- Collaboration room attempt accounting. Failed and successful join attempts
-- are counted per (user, room_code_hash); after the threshold inside the
-- window the account is locked out of that room code until the window passes.
create table if not exists public.collaboration_room_join_attempts (
  user_id uuid not null,
  room_code_hash text not null,
  window_started_at timestamptz not null default now(),
  attempt_count integer not null default 0,
  locked_until timestamptz,
  updated_at timestamptz not null default now(),
  primary key (user_id, room_code_hash)
);

-- Foreign table over the loopback FDW server. postgres_fdw commits the
-- remote transaction when the local statement completes, but if the
-- local transaction later rolls back the remote write is rolled back
-- too (postgres_fdw is not autonomous across local rollback). The counter
-- therefore uses dblink with an explicit connection below, which commits
-- the remote transaction immediately. This foreign table is retained for
-- inspection and for the case where dblink is unavailable.
create schema if not exists fdw_loopback;
drop foreign table if exists fdw_loopback.collaboration_room_join_attempts;
create foreign table fdw_loopback.collaboration_room_join_attempts (
  user_id uuid,
  room_code_hash text,
  window_started_at timestamptz,
  attempt_count integer,
  locked_until timestamptz,
  updated_at timestamptz
) server varian_loopback
options (schema_name 'public', table_name 'collaboration_room_join_attempts');
grant usage on schema fdw_loopback to authenticator, service_role, anon, authenticated;
grant select, insert, update, delete on fdw_loopback.collaboration_room_join_attempts
  to authenticator, service_role;

-- Records a failed room join. join_collaboration_room raises after calling
-- this helper, and PostgREST rolls back the whole request transaction, so
-- the increment must commit independently. dblink_exec runs the upsert in
-- its own remote transaction (autocommit), which survives the outer
-- rollback because it is a separate connection.
create or replace function public._record_failed_room_join(
  p_user_id uuid,
  p_room_code_hash text,
  p_max_attempts integer,
  p_window interval
)
returns void
language plpgsql
security definer
set search_path = public, extensions
as $record$
declare
  v_conn text := 'varian_dblink_conn';
  v_pw text := (select rolpassword from pg_authid where rolname = 'supabase_admin');
begin
  -- dblink does not consult postgres_fdw user mappings; the SCRAM
  -- verifier stored for supabase_admin is presented as the password
  -- over the loopback scram-sha-256 rule, which authenticates without
  -- the plaintext ever leaving the server.
  perform extensions.dblink_connect(
    v_conn,
    format('dbname=%I user=supabase_admin host=127.0.0.1 password=%s', current_database(), v_pw)
  );
  perform extensions.dblink_exec(
    v_conn,
    format(
      'insert into public.collaboration_room_join_attempts '
      '(user_id, room_code_hash, attempt_count, locked_until, window_started_at, updated_at) '
      'values (%L::uuid, %L, 1, case when %s <= 1 then now() + interval %L end, now(), now()) '
      'on conflict (user_id, room_code_hash) do update set '
      'attempt_count = least(case '
      'when now() - public.collaboration_room_join_attempts.window_started_at >= interval %L '
      'then 1 else public.collaboration_room_join_attempts.attempt_count + 1 end, %s), '
      'window_started_at = case '
      'when now() - public.collaboration_room_join_attempts.window_started_at >= interval %L '
      'then now() else public.collaboration_room_join_attempts.window_started_at end, '
      'locked_until = case '
      'when least(case '
      'when now() - public.collaboration_room_join_attempts.window_started_at >= interval %L '
      'then 1 else public.collaboration_room_join_attempts.attempt_count + 1 end, %s) >= %s '
      'then now() + interval %L '
      'when now() - public.collaboration_room_join_attempts.window_started_at >= interval %L '
      'then null else public.collaboration_room_join_attempts.locked_until end, '
      'updated_at = now()',
      p_user_id::text,
      p_room_code_hash,
      p_max_attempts,
      p_window::text,
      p_window::text,
      p_max_attempts,
      p_window::text,
      p_window::text,
      p_max_attempts,
      p_max_attempts,
      p_window::text,
      p_window::text
    )
  );
  perform extensions.dblink_disconnect(v_conn);
end;
$record$;
revoke all on function public._record_failed_room_join(uuid, text, integer, interval)
  from public, anon, authenticated;
grant execute on function public._record_failed_room_join(uuid, text, integer, interval)
  to authenticator, service_role;
-- The dblink loopback credentials check keys off the session superuser
-- bit of the SECURITY DEFINER owner. Migrations create functions owned
-- by the migration role (postgres locally, non-superuser), so reassign
-- ownership to supabase_admin, the sole superuser on hosted Postgres,
-- where permitted; a no-op guard keeps the migration portable.
do $owner$
begin
  if (select rolsuper from pg_roles where rolname = session_user) then
    execute 'alter function public._record_failed_room_join(uuid, text, integer, interval) owner to supabase_admin';
  end if;
exception
  when insufficient_privilege then null;
  when object_not_in_prerequisite_state then null;
  when others then null;
end;
$owner$;
alter table public.collaboration_room_join_attempts enable row level security;
revoke all on public.collaboration_room_join_attempts from public, anon, authenticated;

create or replace function public.create_collaboration_room(
  p_project_id text,
  p_project_name text default 'Untitled Project',
  p_expires_at timestamptz default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  generated_code text;
  created_room public.collaboration_rooms;
  attempt_count integer := 0;
  normalized_name text := coalesce(nullif(trim(p_project_name), ''), 'Untitled Project');
  effective_expires_at timestamptz := coalesce(
    p_expires_at,
    now() + interval '7 days'
  );
begin
  if auth.uid() is null then
    raise exception using errcode = '42501', message = 'Authentication required';
  end if;
  if not public.is_project_owner(p_project_id) then
    raise exception using errcode = '42501', message = 'Only the project owner can create a collaboration room';
  end if;
  if effective_expires_at <= now() then
    raise exception using errcode = '22023', message = 'Room expiration must be in the future';
  end if;
  if effective_expires_at > now() + interval '30 days' then
    raise exception using errcode = '22023', message = 'Room expiration must be within 30 days';
  end if;

  update public.collaboration_rooms
  set revoked_at = now()
  where project_id = p_project_id
    and revoked_at is null;

  loop
    generated_code := floor(random() * 900000 + 100000)::bigint::text;
    begin
      insert into public.collaboration_rooms (
        project_id,
        room_code_hash,
        project_name,
        created_by,
        expires_at
      ) values (
        p_project_id,
        encode(extensions.digest(generated_code, 'sha256'), 'hex'),
        normalized_name,
        auth.uid(),
        effective_expires_at
      )
      returning * into created_room;
      exit;
    exception
      when unique_violation then
        attempt_count := attempt_count + 1;
        if attempt_count >= 10 then
          raise exception using errcode = '55000', message = 'Could not generate a unique collaboration room ID';
        end if;
    end;
  end loop;

  insert into public.workspace_members (
    project_id,
    user_id,
    role,
    display_name,
    last_seen_at
  ) values (
    p_project_id,
    auth.uid(),
    'owner',
    'Host',
    now()
  )
  on conflict (project_id, user_id) do update
    set role = 'owner',
        last_seen_at = now(),
        updated_at = now();

  return jsonb_build_object(
    'id', created_room.id,
    'project_id', created_room.project_id,
    'project_name', created_room.project_name,
    'room_code', generated_code,
    'created_at', created_room.created_at,
    'expires_at', created_room.expires_at,
    'role', 'owner'
  );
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
  code_hash text;
  attempt_row public.collaboration_room_join_attempts%rowtype;
  max_attempts constant integer := 5;
  window_length constant interval := interval '15 minutes';
begin
  if not public.is_non_anonymous_user() then
    raise exception using errcode = '42501', message = 'Authentication required';
  end if;
  if normalized_code !~ '^[0-9]{6}$' then
    raise exception using errcode = '22023', message = 'Room ID must contain six digits';
  end if;

  code_hash := encode(extensions.digest(normalized_code, 'sha256'), 'hex');

  -- Read the counter without inserting a local placeholder: a local
  -- insert would hold an uncommitted speculative tuple for this key and
  -- deadlock against the FDW remote write below. The counter row is
  -- created by _record_failed_room_join on the first failure.
  select * into attempt_row
  from public.collaboration_room_join_attempts
  where user_id = auth.uid()
    and room_code_hash = code_hash;

  if found then
    if attempt_row.locked_until is not null and attempt_row.locked_until > now() then
      raise exception using errcode = '42501', message = 'Too many failed room join attempts. Try again later.';
    end if;
    if now() - attempt_row.window_started_at >= window_length then
      update public.collaboration_room_join_attempts
      set window_started_at = now(),
          attempt_count = 0,
          locked_until = null,
          updated_at = now()
      where user_id = auth.uid()
        and room_code_hash = code_hash
      returning * into attempt_row;
    end if;
  end if;

  select * into room
  from public.collaboration_rooms
  where room_code_hash = code_hash
    and revoked_at is null
    and (expires_at is null or expires_at > now())
  limit 1;

  if room.id is null then
    perform public._record_failed_room_join(auth.uid(), code_hash, max_attempts, window_length);
    raise exception using errcode = '42501', message = 'Invalid or expired collaboration room ID';
  end if;

  -- Correct code while not locked: allow the join but keep the failure
  -- counter row, so spraying a different wrong code afterwards still
  -- accumulates toward lockout for that code.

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

revoke all on function public.join_collaboration_room(text, text) from public, anon;
grant execute on function public.join_collaboration_room(text, text) to authenticated;
revoke all on function public.create_collaboration_room(text, text, timestamptz) from public, anon;
grant execute on function public.create_collaboration_room(text, text, timestamptz) to authenticated;

commit;
