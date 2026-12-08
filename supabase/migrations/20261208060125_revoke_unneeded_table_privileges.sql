-- Defense in depth: client roles never need TRUNCATE (bypasses RLS), TRIGGER, or
-- REFERENCES. SELECT/INSERT/UPDATE/DELETE grants and all RLS policies are untouched.
do $$
declare
  t record;
begin
  for t in
    select schemaname, tablename from pg_tables where schemaname = 'public'
  loop
    execute format(
      'revoke truncate, references, trigger on table %I.%I from anon, authenticated',
      t.schemaname, t.tablename
    );
  end loop;
end;
$$;
