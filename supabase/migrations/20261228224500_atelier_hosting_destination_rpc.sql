-- Owner-gated RPC for recording Atelier static-site hosting deployments
-- (`deploy_url`, optional `custom_domain`, `hosting_provider`) in
-- `public.project_publishing_destinations` so published Atelier sites are
-- automatically authorized by the `form-submit` Edge Function CORS gate.

create or replace function public.upsert_atelier_hosting_destination(
  p_project_id text,
  p_destination_id text,
  p_display_name text,
  p_deploy_url text,
  p_hosting_provider text,
  p_custom_domain text default null
)
returns public.project_publishing_destinations
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_destination_id text;
  v_display_name text;
  v_deploy_url text;
  v_provider text;
  v_custom_domain text;
  v_dest_count integer;
  v_exists boolean;
  v_result public.project_publishing_destinations;
begin
  if not public.is_non_anonymous_user() or v_user_id is null then
    raise exception using errcode = '42501', message =
      'Non-anonymous authentication is required.';
  end if;

  if p_project_id is null or not public.is_project_owner(p_project_id) then
    raise exception using errcode = '42501', message =
      'Only the project owner can register publishing destinations.';
  end if;

  v_destination_id := lower(trim(coalesce(p_destination_id, '')));
  if v_destination_id !~ '^[a-z0-9][a-z0-9_-]{0,63}$'
      or v_destination_id ~ '[\x00-\x1f\x7f]' then
    raise exception using errcode = '22023', message =
      'Invalid destination_id.';
  end if;

  v_display_name := left(
    regexp_replace(trim(coalesce(p_display_name, v_destination_id)), '[\x00-\x1f\x7f]', '', 'g'),
    120
  );

  v_deploy_url := trim(coalesce(p_deploy_url, ''));
  if char_length(v_deploy_url) = 0
      or char_length(v_deploy_url) > 2048
      or v_deploy_url !~* '^https://[^\s<>"'']+$'
      or v_deploy_url ~ '[\x00-\x1f\x7f]' then
    raise exception using errcode = '22023', message =
      'Invalid HTTPS deploy_url.';
  end if;

  v_provider := lower(trim(coalesce(p_hosting_provider, '')));
  if v_provider not in ('cloudflare_pages', 'vercel', 'varian_hosted', 'custom') then
    raise exception using errcode = '22023', message =
      'Invalid hosting_provider.';
  end if;

  if p_custom_domain is not null and trim(p_custom_domain) <> '' then
    v_custom_domain := lower(trim(p_custom_domain));
    if char_length(v_custom_domain) not between 3 and 253
        or v_custom_domain !~* '^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$'
        or v_custom_domain ~ '[\x00-\x1f\x7f]' then
      raise exception using errcode = '22023', message =
        'Invalid custom_domain.';
    end if;
  else
    v_custom_domain := null;
  end if;

  -- Serialize destination registration per project to enforce the <= 10 cap.
  perform 1 from public.projects where id = p_project_id for update;

  select exists(
    select 1
    from public.project_publishing_destinations
    where project_id = p_project_id
      and destination_id = v_destination_id
  ) into v_exists;

  if not v_exists then
    select count(*)
    into v_dest_count
    from public.project_publishing_destinations
    where project_id = p_project_id;

    if v_dest_count >= 10 then
      raise exception using errcode = '54000', message =
        'Maximum of 10 publishing destinations per project reached.';
    end if;
  end if;

  insert into public.project_publishing_destinations (
    project_id,
    destination_id,
    display_name,
    created_by,
    deploy_url,
    custom_domain,
    hosting_provider
  ) values (
    p_project_id,
    v_destination_id,
    v_display_name,
    v_user_id,
    v_deploy_url,
    v_custom_domain,
    v_provider
  )
  on conflict (project_id, destination_id) do update
  set display_name = excluded.display_name,
      deploy_url = excluded.deploy_url,
      custom_domain = coalesce(excluded.custom_domain, public.project_publishing_destinations.custom_domain),
      hosting_provider = excluded.hosting_provider
  returning * into v_result;

  return v_result;
end;
$$;

revoke all on function public.upsert_atelier_hosting_destination(
  text,
  text,
  text,
  text,
  text,
  text
) from public, anon;

grant execute on function public.upsert_atelier_hosting_destination(
  text,
  text,
  text,
  text,
  text,
  text
) to authenticated;

notify pgrst, 'reload schema';
