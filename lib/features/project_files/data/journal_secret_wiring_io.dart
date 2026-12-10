import 'dart:async';

import 'journal_secret_store_io.dart';

/// Production wiring for the persistent journal-authentication
/// secret (phase-3 wiring gate).
///
/// Entrypoint contract: production code that fronts a PERSISTENT
/// (disk) project-file store loads the secret ONCE through
/// [loadProductionJournalSecret] and passes the SAME value to the
/// store, the service, and the CLI runner. The secret is minted on
/// first use and reused thereafter (see [JournalSecretStore]), so
/// an apply journaled by one invocation verifies in a later one.
///
/// Fail-closed: when the secret cannot be established (support
/// directory unwritable, existing file malformed/truncated, platform
/// without a writable support dir), this throws a named
/// [JournalSecretFailure]. Entrypoints MUST refuse writes then
/// (CLI: exit 1 `journalSecretUnavailable`; MCP: named error
/// result) — never fall back to an unauthenticated store. Read-only
/// surfaces (`validate`/`show`/`diff`) do not need the secret and
/// keep working through a secret-less read path.
Future<String> loadProductionJournalSecret() async {
  final store = await JournalSecretStore.production();
  return store.loadOrCreate();
}
