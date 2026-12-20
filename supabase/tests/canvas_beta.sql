-- Run inside a disposable transaction on local Supabase only.
begin;
insert into auth.users (id, is_anonymous)
values ('62197924-6b8d-44f9-bd72-841532eb9ef1', false);
insert into public.projects (id, owner_id)
values ('r0-beta-test', '62197924-6b8d-44f9-bd72-841532eb9ef1');
set local role authenticated;
set local realtime.topic = 'canvas_room:r0-beta-test';

do $$
declare
  fixture jsonb;
  can_send boolean;
  can_receive boolean;
begin
  for fixture in select value from jsonb_array_elements('[
    {"sub":"62197924-6b8d-44f9-bd72-841532eb9ef1","app_metadata":{"varian_beta":true},"allowed":true},
    {"sub":"62197924-6b8d-44f9-bd72-841532eb9ef1","user_metadata":{"varian_beta":true},"allowed":false},
    {"sub":"62197924-6b8d-44f9-bd72-841532eb9ef1","app_metadata":{"varian_beta":"true"},"allowed":false},
    {"sub":"62197924-6b8d-44f9-bd72-841532eb9ef1","is_anonymous":true,"app_metadata":{"varian_beta":true},"allowed":false},
    {"sub":"8cbfda32-4bac-4e2d-9886-5fc21a7cf846","app_metadata":{"varian_beta":true},"allowed":false}
  ]') loop
    perform set_config('request.jwt.claims', (fixture - 'allowed')::text, true);
    can_send := true;
    begin
      insert into realtime.messages (topic, extension, private)
      values ('canvas_room:r0-beta-test', 'broadcast', true);
    exception when insufficient_privilege then
      can_send := false;
    end;
    select exists(select 1 from realtime.messages where topic = 'canvas_room:r0-beta-test')
      into can_receive;
    if can_send <> (fixture->>'allowed')::boolean or can_receive <> can_send then
      raise exception 'unexpected canvas broadcast permissions (send %, read %)', can_send, can_receive;
    end if;
  end loop;
end;
$$;
rollback;
