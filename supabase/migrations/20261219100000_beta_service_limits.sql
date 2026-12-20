-- No billable operation is enabled until an operator sets a verified
-- upper bound per request and a nonzero allowance for that service.
create schema if not exists varian_cost;
revoke all on schema varian_cost from public, anon, authenticated;

create table varian_cost.limits (
  service text primary key,
  ceiling_idr bigint not null default 0 check (ceiling_idr >= 0),
  reserve_idr bigint check (reserve_idr > 0),
  per_minute integer not null default 5 check (per_minute > 0)
);
insert into varian_cost.limits(service) values ('3d'), ('video'), ('meeting');

create table varian_cost.reservations (
  subject uuid not null,
  service text not null references varian_cost.limits,
  booked_at timestamptz not null,
  amount_idr bigint not null check (amount_idr > 0)
);
create index on varian_cost.reservations(subject, service, booked_at);
revoke all on all tables in schema varian_cost from public, anon, authenticated;

create function public.reserve_beta_operation(p_service text, p_subject uuid)
returns text language plpgsql security definer set search_path = ''
as $$
declare
  policy varian_cost.limits%rowtype;
  instant timestamptz;
  spent numeric;
  recent bigint;
begin
  -- Meeting uses the caller's bearer token. AI workers have already
  -- verified the subject via Auth and use the service role.
  if p_subject is null or (auth.role() is distinct from 'service_role' and
    (p_service is distinct from 'meeting' or auth.uid() is distinct from p_subject
      or (auth.jwt()->'app_metadata'->'varian_beta') is distinct from 'true'::jsonb
      or coalesce(auth.jwt()->>'is_anonymous', 'false') <> 'false')) then
    raise insufficient_privilege;
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_subject::text, 0));
  select * into policy from varian_cost.limits where service = p_service for share;
  if not found or policy.reserve_idr is null then return 'paused'; end if;
  instant := clock_timestamp();
  select coalesce(sum(amount_idr), 0),
         count(*) filter (where booked_at > instant - interval '1 minute')
    into spent, recent from varian_cost.reservations
    where subject = p_subject and service = p_service
      and booked_at > instant - interval '720 hours';
  if spent + policy.reserve_idr > policy.ceiling_idr then return 'paused'; end if;
  if recent >= policy.per_minute then return 'rate_limited'; end if;
  insert into varian_cost.reservations values (p_subject, p_service, instant, policy.reserve_idr);
  if (spent + policy.reserve_idr) * 5 >= policy.ceiling_idr::numeric * 4 then
    raise warning 'Beta service % at or above 80 percent of account allowance', p_service;
  end if;
  return 'allowed';
end;
$$;
revoke all on function public.reserve_beta_operation(text, uuid) from public, anon;
grant execute on function public.reserve_beta_operation(text, uuid) to authenticated, service_role;
