create extension if not exists pgtap;
begin;
set local search_path = public, extensions;
select plan(19);

select has_table(
  'public',
  'workspace_note_bookmarks',
  'workspace note bookmarks table exists'
);
select ok(
  (select relrowsecurity from pg_class where oid = 'public.workspace_note_bookmarks'::regclass),
  'RLS is enabled for workspace note bookmarks'
);
select ok(
  to_regprocedure('public.is_non_anonymous_user()') is not null,
  'non-anonymous authorization helper exists'
);
select ok(
  (
    select count(*) = 4
      and bool_and(roles = array['authenticated']::name[])
      and bool_and(
        case cmd
          when 'SELECT' then qual like '%is_non_anonymous_user%'
            and qual like '%auth.uid()%'
          when 'INSERT' then with_check like '%is_non_anonymous_user%'
            and with_check like '%auth.uid()%'
          when 'UPDATE' then qual like '%is_non_anonymous_user%'
            and qual like '%auth.uid()%'
            and with_check like '%is_non_anonymous_user%'
            and with_check like '%auth.uid()%'
          when 'DELETE' then qual like '%is_non_anonymous_user%'
            and qual like '%auth.uid()%'
          else false
        end
      )
    from pg_policies
    where schemaname = 'public'
      and tablename = 'workspace_note_bookmarks'
      and policyname in (
        'workspace_note_bookmarks_select',
        'workspace_note_bookmarks_insert',
        'workspace_note_bookmarks_update',
        'workspace_note_bookmarks_delete'
      )
  ),
  'all bookmark policies require a non-anonymous authenticated owner'
);
select ok(
  has_table_privilege('authenticated', 'public.workspace_note_bookmarks', 'SELECT')
    and has_table_privilege('authenticated', 'public.workspace_note_bookmarks', 'INSERT')
    and has_table_privilege('authenticated', 'public.workspace_note_bookmarks', 'UPDATE')
    and has_table_privilege('authenticated', 'public.workspace_note_bookmarks', 'DELETE'),
  'authenticated role retains bookmark DML subject to RLS'
);

insert into auth.users (id, aud, role, email, encrypted_password, is_anonymous)
values
  (
    'f9b5b7d1-589a-4fc0-9b84-8f00e29e7293',
    'authenticated', 'authenticated', 'note-bookmark-anonymous@example.test', '', true
  ),
  (
    'f9b5b7d1-589a-4fc0-9b84-8f00e29e7294',
    'authenticated', 'authenticated', 'note-bookmark-permanent@example.test', '', false
  );

-- Anonymous Auth users use the authenticated database role. Their signed JWT
-- identity must still be rejected by the permanent-account policy predicate.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'f9b5b7d1-589a-4fc0-9b84-8f00e29e7293', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config(
  'request.jwt.claims',
  '{"sub":"f9b5b7d1-589a-4fc0-9b84-8f00e29e7293","role":"authenticated","is_anonymous":true}',
  true
);
select is(auth.jwt() ->> 'is_anonymous', 'true', 'fixture is an anonymous Auth JWT');
select is(auth.uid(), 'f9b5b7d1-589a-4fc0-9b84-8f00e29e7293'::uuid, 'anonymous session has auth.uid');
select ok(not public.is_non_anonymous_user(), 'anonymous Auth JWT fails permanent-user predicate');
select throws_ok(
  $$
    insert into public.workspace_note_bookmarks (
      user_id, bookmark_type, label, search_query, identity_key
    ) values (
      'f9b5b7d1-589a-4fc0-9b84-8f00e29e7293', 'search',
      'Anonymous saved search', 'tag:research', 'anonymous-search-regression'
    )
  $$,
  '42501', null,
  'anonymous authenticated session cannot insert a saved search'
);
select is(
  (select count(*)::integer from public.workspace_note_bookmarks
   where identity_key = 'anonymous-search-regression'),
  0,
  'anonymous authenticated session cannot select saved searches'
);
select lives_ok(
  $$ update public.workspace_note_bookmarks set label = 'Should not update'
     where identity_key = 'anonymous-search-regression' $$,
  'anonymous update affects no saved-search rows'
);
select lives_ok(
  $$ delete from public.workspace_note_bookmarks
     where identity_key = 'anonymous-search-regression' $$,
  'anonymous delete affects no saved-search rows'
);

-- A permanent authenticated user keeps the intended saved-search CRUD access.
select set_config('request.jwt.claim.sub', 'f9b5b7d1-589a-4fc0-9b84-8f00e29e7294', true);
select set_config(
  'request.jwt.claims',
  '{"sub":"f9b5b7d1-589a-4fc0-9b84-8f00e29e7294","role":"authenticated","is_anonymous":false}',
  true
);
select ok(public.is_non_anonymous_user(), 'permanent Auth JWT passes predicate');
select lives_ok(
  $$
    insert into public.workspace_note_bookmarks (
      user_id, bookmark_type, label, search_query, identity_key
    ) values (
      'f9b5b7d1-589a-4fc0-9b84-8f00e29e7294', 'search',
      'Permanent saved search', 'tag:research', 'permanent-search-regression'
    )
  $$,
  'permanent authenticated session can insert saved searches'
);
select is(
  (select count(*)::integer from public.workspace_note_bookmarks
   where identity_key = 'permanent-search-regression'),
  1,
  'permanent authenticated session can select its saved search'
);
select lives_ok(
  $$ update public.workspace_note_bookmarks set label = 'Updated search'
     where identity_key = 'permanent-search-regression' $$,
  'permanent authenticated session can update saved searches'
);
select is(
  (select count(*)::integer from public.workspace_note_bookmarks
   where identity_key = 'permanent-search-regression' and label = 'Updated search'),
  1,
  'permanent update changes the saved search'
);
select lives_ok(
  $$ delete from public.workspace_note_bookmarks
     where identity_key = 'permanent-search-regression' $$,
  'permanent authenticated session can delete saved searches'
);
select is(
  (select count(*)::integer from public.workspace_note_bookmarks
   where identity_key = 'permanent-search-regression'),
  0,
  'permanent delete removes the saved search'
);

set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select ok(
  not has_table_privilege('anon', 'public.workspace_note_bookmarks', 'SELECT')
    and not has_table_privilege('anon', 'public.workspace_note_bookmarks', 'INSERT')
    and not has_table_privilege('anon', 'public.workspace_note_bookmarks', 'UPDATE')
    and not has_table_privilege('anon', 'public.workspace_note_bookmarks', 'DELETE'),
  'unauthenticated anon role has no bookmark table privileges'
);

set local role postgres;
select * from finish();
rollback;
