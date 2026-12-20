-- Local Supabase only. Exercise live policies without persisting any fixtures.
begin;
insert into auth.users(id, is_anonymous)
select ('4b624fb9-9239-4018-be85-00000000000' || n)::uuid, n = 4
from generate_series(1,5) n;

insert into public.projects(id,owner_id)
values ('r1-access-qa','4b624fb9-9239-4018-be85-000000000001');
insert into public.workspace_members(project_id,user_id,role) values
('r1-access-qa','4b624fb9-9239-4018-be85-000000000002','editor'),
('r1-access-qa','4b624fb9-9239-4018-be85-000000000003','viewer'),
('r1-access-qa','4b624fb9-9239-4018-be85-000000000004','editor');
insert into public.canvas_snapshots(project_id,document_data)
values ('r1-access-qa','{}');
insert into storage.objects(bucket_id,name)
values ('assets','r1-access-qa/image.png');

create function pg_temp.check_access(n integer, expected text) returns void
language plpgsql as $$
declare
  project constant text := 'r1-access-qa';
  readable boolean := expected is not null;
  editable boolean := coalesce(expected in ('owner','editor'),false);
  writable boolean := true;
begin
  perform set_config('request.jwt.claims',jsonb_build_object(
    'sub','4b624fb9-9239-4018-be85-00000000000' || n,
    'role','authenticated','is_anonymous',n = 4)::text,true);
  if public.project_role(project) is distinct from expected
    or public.can_read_project(project) is distinct from readable
    or public.can_edit_project(project) is distinct from editable
    or exists(select from public.projects where id=project) <> readable
    or exists(select from public.canvas_snapshots where project_id=project) <> readable
    or exists(select from storage.objects where bucket_id='assets'
      and name=project || '/image.png') <> readable then
    raise exception 'Unexpected read or role for fixture %', n;
  end if;
  update public.canvas_snapshots set revision=revision+1 where project_id=project;
  if found <> editable then raise exception 'Unexpected snapshot write for %',n; end if;
  begin
    insert into storage.objects(bucket_id,name)
    values ('assets',project || '/' || gen_random_uuid() || '.png');
  exception when insufficient_privilege then writable := false;
  end;
  if writable <> editable then raise exception 'Unexpected storage write for %',n; end if;
end;
$$;
set local role authenticated;
select pg_temp.check_access(1,'owner');
select pg_temp.check_access(2,'editor');
select pg_temp.check_access(3,'viewer');
select pg_temp.check_access(4,null);
select pg_temp.check_access(5,null);
reset role;
delete from public.workspace_members where project_id='r1-access-qa'
  and user_id='4b624fb9-9239-4018-be85-000000000002';
set local role authenticated;
select pg_temp.check_access(2,null);
rollback;
