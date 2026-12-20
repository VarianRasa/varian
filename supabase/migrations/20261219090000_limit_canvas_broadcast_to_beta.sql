-- Restrict only live canvas broadcasts. Existing project membership checks,
-- note channels and regular project sync retain their own authorization.
create policy canvas_beta_restriction on realtime.messages
  as restrictive for all to authenticated
  using (
    extension <> 'broadcast' or realtime.topic() !~ '^canvas_room:'
    or (
      ((select auth.jwt()) -> 'app_metadata' -> 'varian_beta') = 'true'::jsonb
      and ((select auth.jwt()) ->> 'is_anonymous') is distinct from 'true'
    )
  );
