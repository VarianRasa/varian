/// Named failures for parsing or validating a publishing destination id.
///
/// Publishing destinations are the Stacki Fase 5 "Jalur B" concept: a
/// project can publish immutable snapshots to up to
/// [PublishingDestinationLimits.maxDestinationsPerProject] destinations.
/// The server registry is the source of truth for custom destinations;
/// this client-side value object only guarantees a well-formed id, and the
/// ≤10 limit is enforced authoritatively by the publish RPC under a row
/// lock (see the destinations migration). Client validation is a mirror,
/// never the authority.
enum PublishingDestinationFailure {
  empty,
  invalidCharacters,
  tooLong,
  duplicate,
  limitExceeded,
}

/// Immutable, normalized publishing destination identifier.
///
/// Ids are lowercase `a-z0-9` with `-`/`_` separators, 1–64 characters,
/// starting with an alphanumeric. Normalization trims whitespace and
/// lowercases, so `' Staging '` and `'staging'` are the same destination.
class PublishingDestinationId {
  final String value;

  /// Creates an id from [rawInput] after normalizing and validating it,
  /// so no unvalidated value can ever exist. Prefer [tryParse] at trust
  /// boundaries where a named failure is preferable to an exception.
  factory PublishingDestinationId.validated(String rawInput) {
    final parsed = tryParse(rawInput);
    if (parsed is PublishingDestinationParseSuccess) return parsed.id;
    final failure = (parsed as PublishingDestinationParseFailure).failure;
    throw ArgumentError.value(
      rawInput,
      'rawInput',
      'Invalid publishing destination id (${failure.name})',
    );
  }

  const PublishingDestinationId._valid(this.value);

  static final RegExp _pattern = RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$');

  static const String productionValue = 'production';

  /// The built-in destination every project already publishes to. Existing
  /// snapshots and local storage keys written before destinations existed
  /// belong here.
  static const PublishingDestinationId production =
      PublishingDestinationId._valid(productionValue);

  bool get isProduction => value == productionValue;

  /// Normalizes raw user input the same way [tryParse] does, without
  /// validating it. Prefer [tryParse] at trust boundaries.
  static String normalize(String raw) => raw.trim().toLowerCase();

  /// Parses [raw] into a normalized id, or returns a
  /// [PublishingDestinationParseFailure] carrying the named reason.
  static PublishingDestinationParseResult tryParse(String raw) {
    final normalized = normalize(raw);
    if (normalized.isEmpty) {
      return const PublishingDestinationParseFailure(
        PublishingDestinationFailure.empty,
      );
    }
    if (normalized.length > 64) {
      return const PublishingDestinationParseFailure(
        PublishingDestinationFailure.tooLong,
      );
    }
    if (!_pattern.hasMatch(normalized)) {
      return const PublishingDestinationParseFailure(
        PublishingDestinationFailure.invalidCharacters,
      );
    }
    return PublishingDestinationParseSuccess(
      PublishingDestinationId._valid(normalized),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PublishingDestinationId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// Result of [PublishingDestinationId.tryParse]: either a valid id or a
/// named failure. Parsing never throws.
sealed class PublishingDestinationParseResult {
  const PublishingDestinationParseResult();
}

class PublishingDestinationParseSuccess
    extends PublishingDestinationParseResult {
  final PublishingDestinationId id;
  const PublishingDestinationParseSuccess(this.id);
}

class PublishingDestinationParseFailure
    extends PublishingDestinationParseResult {
  final PublishingDestinationFailure failure;
  const PublishingDestinationParseFailure(this.failure);
}

/// Per-project destination limits, mirrored on the client from the server
/// registry rule. The count includes the built-in `production`
/// destination: 10 total means production plus at most 9 custom ones.
class PublishingDestinationLimits {
  PublishingDestinationLimits._();

  static const int maxDestinationsPerProject = 10;

  /// Returns a named failure when [destinations] cannot be offered for a
  /// single project (duplicates after normalization, or more than
  /// [maxDestinationsPerProject] entries), or null when it is valid.
  static PublishingDestinationFailure? validateOffered(
    Iterable<PublishingDestinationId> destinations,
  ) {
    final seen = <PublishingDestinationId>{};
    for (final destination in destinations) {
      if (!seen.add(destination)) {
        return PublishingDestinationFailure.duplicate;
      }
    }
    if (seen.length > maxDestinationsPerProject) {
      return PublishingDestinationFailure.limitExceeded;
    }
    return null;
  }
}
