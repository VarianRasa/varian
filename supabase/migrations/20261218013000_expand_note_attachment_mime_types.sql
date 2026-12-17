begin;

-- Allow any file MIME type up to 25 MiB in the private Notes attachment bucket
-- while keeping strict size, path, ownership, and SHA-256 integrity checks.
update storage.buckets
set allowed_mime_types = null
where id = 'workspace-note-assets';

alter table public.workspace_note_attachments
  drop constraint if exists workspace_note_attachment_verified_metadata;

alter table public.workspace_note_attachments
  add constraint workspace_note_attachment_verified_metadata check (
    (status = 'pending_upload' and mime_type is null and size_bytes is null and sha256 is null)
    or (
      status in ('ready', 'rehome_pending', 'deleting')
      and mime_type is not null
      and length(mime_type) between 3 and 127
      and mime_type ~ '^[a-z0-9][a-z0-9.+_-]{0,63}/[a-z0-9][a-z0-9.+_-]{0,63}$'
      and size_bytes between 1 and 26214400
      and sha256 ~ '^[0-9a-f]{64}$'
    )
  );

create or replace function public.finalize_workspace_note_attachment_upload(
  p_attachment_id uuid,
  p_actor_id uuid,
  p_mime_type text,
  p_size_bytes bigint,
  p_sha256 text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, auth, storage
as $function$
declare
  v_attachment public.workspace_note_attachments%rowtype;
  v_mime text;
begin
  if auth.role() <> 'service_role' then
    raise exception 'workspace_note_attachment_worker_required' using errcode = '42501';
  end if;
  v_mime := lower(btrim(coalesce(p_mime_type, '')));
  if p_attachment_id is null or p_actor_id is null
     or p_size_bytes is null
     or p_size_bytes < 1
     or p_size_bytes > 26214400
     or length(v_mime) not between 3 and 127
     or v_mime !~ '^[a-z0-9][a-z0-9.+_-]{0,63}/[a-z0-9][a-z0-9.+_-]{0,63}$'
     or p_sha256 !~ '^[0-9a-f]{64}$' then
    raise exception 'workspace_note_attachment_verification_invalid' using errcode = '22023';
  end if;

  perform set_config('request.jwt.claim.sub', p_actor_id::text, true);
  select a.* into v_attachment
  from public.workspace_note_attachments a
  join public.workspace_notes n on n.id = a.note_id
  where a.id = p_attachment_id and a.status = 'pending_upload'
    and n.deleted_at is null
    and n.project_id is not distinct from a.project_id
    and n.owner_user_id = a.owner_user_id
    and public.workspace_note_can_edit(a.owner_user_id, a.project_id)
  for update of a;
  if not found then
    raise exception 'workspace_note_attachment_pending_missing' using errcode = 'P0002';
  end if;
  if not exists (
    select 1 from storage.objects o
    where o.bucket_id = 'workspace-note-assets'
      and o.name = v_attachment.storage_path
  ) then
    raise exception 'workspace_note_attachment_object_missing' using errcode = 'P0002';
  end if;

  update public.workspace_note_attachments
  set mime_type = v_mime,
      size_bytes = p_size_bytes,
      sha256 = p_sha256,
      status = 'ready',
      updated_at = now()
  where id = p_attachment_id;
end;
$function$;

commit;
