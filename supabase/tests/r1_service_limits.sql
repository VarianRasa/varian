begin;
do $$
declare
  actor uuid := gen_random_uuid();
  other_actor uuid := gen_random_uuid();
  kind text;
begin
  assert not has_function_privilege('anon', 'public.reserve_beta_operation(text,uuid)', 'execute');
  assert not has_table_privilege('authenticated', 'varian_cost.limits', 'update');
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  update varian_cost.limits set ceiling_idr = 0, reserve_idr = null;
  foreach kind in array array['3d', 'video', 'meeting', 'unknown'] loop
    assert public.reserve_beta_operation(kind, actor) = 'paused';
  end loop;
  update varian_cost.limits set ceiling_idr = 100, reserve_idr = 50, per_minute = 1;
  assert public.reserve_beta_operation('video', actor) = 'allowed';
  assert public.reserve_beta_operation('video', actor) = 'rate_limited';
  assert public.reserve_beta_operation('video', other_actor) = 'allowed';
  update varian_cost.reservations set booked_at = now() - interval '2 minutes' where subject = actor;
  assert public.reserve_beta_operation('video', actor) = 'allowed';
  assert public.reserve_beta_operation('video', actor) = 'paused';
  update varian_cost.reservations set booked_at = now() - interval '31 days' where subject = actor;
  assert public.reserve_beta_operation('video', actor) = 'allowed';
  perform set_config('request.jwt.claims', jsonb_build_object(
    'role', 'authenticated', 'sub', actor, 'user_metadata', jsonb_build_object('varian_beta', true)
  )::text, true);
  begin
    perform public.reserve_beta_operation('meeting', actor);
    raise exception 'user-supplied beta claim was trusted';
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.jwt.claims', jsonb_build_object(
    'role', 'authenticated', 'sub', actor, 'app_metadata', jsonb_build_object('varian_beta', true)
  )::text, true);
  assert public.reserve_beta_operation('meeting', actor) = 'allowed';
  begin
    perform public.reserve_beta_operation('meeting', other_actor);
    raise exception 'cross-account reservation';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.reserve_beta_operation('3d', actor);
    raise exception 'client reserved a worker operation';
  exception when insufficient_privilege then null;
  end;
end;
$$;
rollback;
