/// Named failures for publishing a canvas snapshot.
///
/// The publish RPC raises server exceptions (`42501` permission,
/// `22023` invalid input, `23505` unique violation). Those raw
/// PostgREST errors must never reach the UI untouched: the client maps
/// them to one of these kinds so the user sees a stable, human-readable
/// reason and tests can pin the contract.
/// [PublishFailureKind.fromServerError] is that mapping.
enum PublishFailureKind {
  /// The caller is not the project owner (`is_project_owner` rejected).
  notOwner,

  /// The destination id failed the server-side format check.
  invalidDestination,

  /// The requested destination is not `production` and the server
  /// migration for destinations has not landed yet, so the publish was
  /// refused client-side instead of silently landing as production.
  unsupportedDestination,

  /// The project already has the maximum number of destinations.
  destinationLimitExceeded,

  /// A snapshot with this (destination, version) already exists.
  versionConflict,

  /// Any other server or transport failure.
  generic;

  /// Maps an arbitrary server/transport [error] to a named kind.
  ///
  /// Matching is by PostgREST code first, then by the stable RPC message
  /// fragments, and never throws: unknown errors degrade to [generic].
  static PublishFailureKind fromServerError(Object? error) {
    final text = error?.toString().toLowerCase() ?? '';
    final code = _codeOf(error);

    if (text.contains('only the project owner can publish')) {
      return PublishFailureKind.notOwner;
    }
    if (code == '23505' ||
        text.contains('duplicate key') ||
        text.contains('published_snapshots_project_destination_version_key') ||
        text.contains('published_snapshots_project_id_version_key')) {
      return PublishFailureKind.versionConflict;
    }
    if (text.contains('publishing destination limit')) {
      return PublishFailureKind.destinationLimitExceeded;
    }
    if (text.contains('published snapshot destination is invalid')) {
      return PublishFailureKind.invalidDestination;
    }
    if (code == '42501' && text.contains('owner')) {
      return PublishFailureKind.notOwner;
    }
    return PublishFailureKind.generic;
  }

  static String? _codeOf(Object? error) {
    // PostgrestException exposes `code`; read it without importing the
    // supabase_flutter package into the domain layer.
    try {
      return (error as dynamic).code as String?;
    } catch (_) {
      return null;
    }
  }

  String get _message => switch (this) {
    PublishFailureKind.notOwner =>
      'Only the project owner can publish a snapshot to this destination.',
    PublishFailureKind.invalidDestination =>
      'That publishing destination name is not valid.',
    PublishFailureKind.unsupportedDestination =>
      'Publishing to a non-production destination is not available yet. Nothing was published.',
    PublishFailureKind.destinationLimitExceeded =>
      'This project already has the maximum of 10 publishing destinations.',
    PublishFailureKind.versionConflict =>
      'This destination already has a snapshot at that version. Publish a new version.',
    PublishFailureKind.generic =>
      'Publishing failed. Check your connection and try again.',
  };
}

/// Exception thrown by the publish client carrying a named
/// [PublishFailureKind]. The raw server error stays available as
/// [cause] for logging, but callers should branch on [kind].
class PublishFailure implements Exception {
  final PublishFailureKind kind;
  final Object? cause;

  const PublishFailure(this.kind, {this.cause});

  String get message => kind._message;

  @override
  String toString() =>
      'PublishFailure.${kind.name}: $message'
      '${cause != null ? ' ($cause)' : ''}';
}
