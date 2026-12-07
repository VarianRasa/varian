# Workspace Notes cloud implementation

- The Supabase client provider is a non-reactive singleton lookup and may be null before deferred bootstrap. Notes provider must watch a reactive `authUserProvider` and subscribe to bootstrap readiness, rather than snapshotting the client once.
- Auth ownership should resolve from `currentSession?.user ?? currentUser`, matching `authUserProvider`, and reject anonymous users.
- Keep owner filters and `expectedAccountId` checks in repository. Do not introduce local fallback or deploy migration.
- Keep Notes cloud status distinct from Canvas autosave LOCAL ONLY.
