-- Fail closed when project_role() returns NULL. SQL's `NULL NOT IN (...)`
-- evaluates to NULL, which PL/pgSQL treats as false in an IF condition.
-- Keep the existing implementations private and expose role-checked wrappers.

alter function public.record_workspace_usage(text, text, bigint, text, jsonb)
  rename to record_workspace_usage_unchecked_internal;
revoke all on function public.record_workspace_usage_unchecked_internal(
  text, text, bigint, text, jsonb
) from public, anon, authenticated, service_role;

create function public.record_workspace_usage(
  p_project_id text,
  p_category text,
  p_delta bigint,
  p_operation_id text,
  p_metadata jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if coalesce(auth.role(), '') <> 'service_role'
      and (
        auth.uid() is null
        or not coalesce(
          public.project_role(p_project_id) in ('owner', 'editor'),
          false
        )
      ) then
    raise exception using errcode = '42501', message = 'Workspace usage access denied';
  end if;
  return public.record_workspace_usage_unchecked_internal(
    p_project_id,
    p_category,
    p_delta,
    p_operation_id,
    p_metadata
  );
end;
$$;

revoke all on function public.record_workspace_usage(
  text, text, bigint, text, jsonb
) from public, anon;
grant execute on function public.record_workspace_usage(
  text, text, bigint, text, jsonb
) to authenticated;

alter function public.authorize_ai_job(text, text, text, bigint)
  rename to authorize_ai_job_unchecked_internal;
revoke all on function public.authorize_ai_job_unchecked_internal(
  text, text, text, bigint
) from public, anon, authenticated, service_role;

create function public.authorize_ai_job(
  p_project_id text,
  p_job_id text,
  p_provider text,
  p_estimated_credits bigint default 1
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null
      or not coalesce(
        public.project_role(p_project_id) in ('owner', 'editor'),
        false
      ) then
    raise exception using errcode = '42501', message = 'AI job authorization denied';
  end if;
  return public.authorize_ai_job_unchecked_internal(
    p_project_id,
    p_job_id,
    p_provider,
    p_estimated_credits
  );
end;
$$;

revoke all on function public.authorize_ai_job(
  text, text, text, bigint
) from public, anon;
grant execute on function public.authorize_ai_job(
  text, text, text, bigint
) to authenticated;

alter function public.authorize_ai_job_v2(text, text, text, text, bigint)
  rename to authorize_ai_job_v2_unchecked_internal;
revoke all on function public.authorize_ai_job_v2_unchecked_internal(
  text, text, text, text, bigint
) from public, anon, authenticated, service_role;

create function public.authorize_ai_job_v2(
  p_project_id text,
  p_job_id text,
  p_provider text,
  p_model text default null,
  p_estimated_credits bigint default 1
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null
      or not coalesce(
        public.project_role(p_project_id) in ('owner', 'editor'),
        false
      ) then
    raise exception using errcode = '42501', message = 'AI job authorization denied';
  end if;
  return public.authorize_ai_job_v2_unchecked_internal(
    p_project_id,
    p_job_id,
    p_provider,
    p_model,
    p_estimated_credits
  );
end;
$$;

revoke all on function public.authorize_ai_job_v2(
  text, text, text, text, bigint
) from public, anon;
grant execute on function public.authorize_ai_job_v2(
  text, text, text, text, bigint
) to authenticated;

-- Keep the signed-in RPC contracts while preventing unauthenticated calls to
-- project membership and workspace governance helpers.
alter policy collaboration_rooms_owner_read
  on public.collaboration_rooms to authenticated;

revoke execute on function public.can_comment_project(text) from anon;
revoke execute on function public.can_edit_project(text) from anon;
revoke execute on function public.can_read_project(text) from anon;
revoke execute on function public.claim_canvas_project_ownership(text) from anon;
revoke execute on function public.is_project_owner(text) from anon;
revoke execute on function public.project_role(text) from anon;

revoke execute on function public.workspace_policy_for(text)
  from public, anon, authenticated;
revoke execute on function public.workspace_usage_for(text)
  from public, anon, authenticated;
revoke execute on function public.normalize_workspace_audit_event()
  from public, anon, authenticated;

-- The function only builds a JSON literal and does not need a mutable path.
alter function public.default_workspace_policy() set search_path = '';
