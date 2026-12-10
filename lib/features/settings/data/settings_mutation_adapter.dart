import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../mutation_review/domain/mutation_plan.dart';
import '../domain/settings_models.dart';
import 'settings_repository.dart';

/// Redaction contract for settings diff entries.
///
/// The settings repository accepts no secret material ([SettingsRepository]
/// documents that integrations keep credentials in secure/session stores),
/// but nothing in the repository stops a value JSON from *containing* a
/// field whose value must never be rendered. The planner therefore
/// substitutes [placeholder] for both sides of any entry whose path is
/// sensitive — before the entry reaches a review surface. This class owns
/// the placeholder text and the path-matching rule so presenters and tests
/// agree on exactly what "redacted" looks like.
///
/// Boundary, stated honestly: value-shape detection is a heuristic. It
/// recognizes credentials in known forms (JWTs, HTTP Basic headers,
/// credentialed URLs, high-entropy tokens, hex secrets, and base64 blobs
/// that decode to `user:password`-shaped text) wherever they appear inside
/// a longer string, but an arbitrary credential with no recognizable shape
/// stored under a non-sensitive key cannot be guaranteed detection from its
/// value alone. Explicit redacted paths are the reliable mechanism for
/// those: when a caller knows a value is secret, listing its path is the
/// contract that guarantees redaction.
abstract final class SettingsMutationRedaction {
  /// Replacement shown in place of a sensitive before/after value. Never
  /// `null` (in [MutationDiffEntry] that means "key absent") and never the
  /// raw value.
  static const String placeholder = '[redacted]';

  /// Path segments (normalized below) that always redact. A path is
  /// sensitive when any segment, after normalization, contains one of these
  /// tokens, so `apiToken`, `auth.password`, `credentials.secretKey`,
  /// `api.key`, `x-api-key`, and `accessToken` all redact without the
  /// caller enumerating every JSON key.
  static const List<String> sensitiveTokens = [
    'secret',
    'password',
    'passwd',
    'pwd',
    'passphrase',
    'token',
    'credential',
    'apikey',
    'privatekey',
    'accesskey',
    'sessionkey',
    'authkey',
    'bearer',
    'authorization',
    'cookie',
    'session',
    'jwt',
  ];

  /// Whether a dot-joined JSON [path] must be redacted per [sensitiveTokens].
  ///
  /// A key that itself contains a dot (`api.key`) is indistinguishable from
  /// a nested path in the dot-joined form, so segment matching alone would
  /// miss it: the whole-path normalized form is checked too, which joins
  /// `api` + `key` into the `apikey` token.
  static bool isSensitivePath(String path) {
    if (_pathSegments(path).any((segment) => _isSensitiveSegment(segment))) {
      return true;
    }
    final joined = _normalizedSegment(path);
    return sensitiveTokens.any(joined.contains);
  }

  /// A path is redacted when the caller listed it explicitly in
  /// `redactedPaths` or when [isSensitivePath] matches it. Explicit
  /// segments are normalized with [_normalizedSegment] so `apiKey` matches
  /// the path variants `api_key`, `api.key`, and `x-api-key`. Prefix
  /// (ancestor-or-equal) matching redacts descendants — explicit
  /// `credentials` redacts `credentials.password` — while the earlier
  /// suffix and bare-segment rules are kept for compatibility.
  static bool shouldRedact(String path, Set<String> explicitPaths) {
    if (isSensitivePath(path)) return true;
    final segments = _pathSegments(path);
    final normalizedSegments = [
      for (final segment in segments) _normalizedSegment(segment),
    ];
    for (final explicit in explicitPaths) {
      final explicitSegments = _pathSegments(explicit);
      if (explicitSegments.isEmpty) continue;
      final normalizedExplicitSegments = [
        for (final segment in explicitSegments) _normalizedSegment(segment),
      ];
      // Ancestor-or-equal (prefix) on normalized segments: explicit
      // `credentials` redacts `credentials.password` and deeper; explicit
      // `apiKey` matches the `api_key`/`api.key`/`x-api-key` variants.
      if (_isPathPrefix(normalizedSegments, normalizedExplicitSegments)) {
        return true;
      }
      // Joined-form prefix/contains, mirroring [isSensitivePath]: explicit
      // `homeAddress` must match the path `home.address`, and explicit
      // `webhookUrl` must match `x-webhook-url`, even though no single
      // segment is equal to the explicit form. Joining the normalized
      // segments makes those spellings comparable; a multi-segment
      // explicit still redacts only descendant-or-equal joined paths
      // (prefix), while a single-segment explicit matches anywhere inside
      // the joined path (contains), which also covers prefixed segments.
      // An empty joined explicit (whitespace/separator-only) never matches.
      final joinedPath = normalizedSegments.join();
      final joinedExplicit = normalizedExplicitSegments.join();
      if (joinedExplicit.isNotEmpty) {
        if (normalizedExplicitSegments.length > 1 &&
            joinedPath.startsWith(joinedExplicit)) {
          return true;
        }
        if (normalizedExplicitSegments.length == 1 &&
            joinedPath.contains(joinedExplicit)) {
          return true;
        }
      }
      // Normalized bare-segment variant of the bare rule below: explicit
      // `apiKey` matches a path segment `api_key` at any depth. A plain
      // token segment such as `endpoint` has no separators, so this is
      // exactly the bare rule in that case.
      if (normalizedExplicitSegments.length == 1 &&
          normalizedSegments.contains(normalizedExplicitSegments.single)) {
        return true;
      }
      if (_isPathSuffix(segments, explicitSegments)) return true;
      if (explicitSegments.length == 1 &&
          segments.contains(explicitSegments.single)) {
        return true;
      }
    }
    return false;
  }

  static bool _isPathPrefix(List<String> segments, List<String> prefix) {
    if (prefix.isEmpty || prefix.length > segments.length) return false;
    for (var index = 0; index < prefix.length; index++) {
      if (segments[index] != prefix[index]) return false;
    }
    return true;
  }

  /// Whether an entry's own values carry a sensitive key anywhere inside
  /// them. A map-to-scalar replacement hides the map's keys (and the
  /// credential-shaped keys themselves) from the entry path, so path checks
  /// alone leak those values; this recursive scan over both sides closes
  /// that bypass, checking map keys by shape as well as sensitive keys.
  /// Explicit `redactedPaths` also apply to descendant paths, and a list
  /// value is checked against its own path explicitly, exactly like a map
  /// entry, so an explicit `credentials` entry holding a list redacts.
  /// A scalar string side is checked by shape too: a JWT-shaped string
  /// under a neutral key (`note`) otherwise escapes every key-based check.
  static bool containsSensitiveValue(
    MutationDiffEntry entry,
    Set<String> explicitPaths,
  ) {
    // The entry's own path is a sensitive/explicit path in its own right,
    // not only a prefix for descendants: a scalar entry at an explicit
    // path (including joined forms like `home.address` for explicit
    // `homeAddress`) redacts here just as the planner's path check does.
    if (shouldRedact(entry.path, explicitPaths)) return true;
    if (_valueLooksSensitive(entry.before) ||
        _valueLooksSensitive(entry.after)) {
      return true;
    }
    if (entry.before is Map || entry.before is List) {
      if (_containsSensitiveKey(entry.before, entry.path, explicitPaths)) {
        return true;
      }
    }
    if (entry.after is Map || entry.after is List) {
      if (_containsSensitiveKey(entry.after, entry.path, explicitPaths)) {
        return true;
      }
    }
    return false;
  }

  static bool _containsSensitiveKey(
    Object? value,
    String path,
    Set<String> explicitPaths,
  ) {
    if (value is Map) {
      for (final mapEntry in value.entries) {
        final key = mapEntry.key.toString();
        final childPath = path.isEmpty ? key : '$path.$key';
        // A map key that is itself credential-shaped (a JWT used as a key)
        // leaks through path checks just like a sensitive key name: scan
        // the key's string form too. Ordinary keys (`label`) match no
        // shape and stay visible.
        if (_isSensitiveSegment(key) ||
            _valueLooksSensitive(key) ||
            shouldRedact(childPath, explicitPaths) ||
            _valueLooksSensitive(mapEntry.value)) {
          return true;
        }
        if (_containsSensitiveKey(mapEntry.value, childPath, explicitPaths)) {
          return true;
        }
      }
      return false;
    }
    if (value is List) {
      // A list carries no key of its own, but its path does: an explicit
      // entry for this list's own path must redact it, exactly like a map
      // entry above. Without this check an explicit `credentials` holding
      // a list silently passed [containsSensitiveValue].
      if (shouldRedact(path, explicitPaths)) return true;
      for (final item in value) {
        if (_valueLooksSensitive(item) ||
            _containsSensitiveKey(item, path, explicitPaths)) {
          return true;
        }
      }
    }
    return false;
  }

  /// A bare string item carries no key, so the only signal left is the
  /// value itself: when it reads like a credential (`x-api-key-123`, a
  /// bearer token, a JWT, an HTTP Basic header, a credentialed URL, or a
  /// long high-entropy token), the whole entry redacts. The shape checks
  /// search for the credential *inside* the string, so labels and prose
  /// around it (`backup: <JWT> (lama)`, `header: Basic ...`) cannot smuggle
  /// it past. Display names and ordinary strings do not match these
  /// shapes. Over-redaction here is fail-safe: a rare false positive hides
  /// one display value, while a false negative leaks credential material
  /// onto a review surface.
  static bool _valueLooksSensitive(Object? value) {
    if (value is! String) return false;
    final normalized = _normalizedSegment(value);
    return _isSensitiveSegment(value) ||
        normalized.contains('apikey') ||
        normalized.contains('bearertoken') ||
        _looksLikeJwt(value) ||
        _looksLikeBasicAuth(value) ||
        _looksLikeCredentialedUrl(value) ||
        _looksLikeTokenString(value);
  }

  /// A JWT-shaped substring anywhere in the value: two or three
  /// dot-separated base64 segments, the trailing signature segment
  /// optionally empty (`<header>.<payload>.`), segments of at least 8
  /// characters from the standard (`+/`) or URL-safe (`-_`) base64
  /// alphabets with optional `=` padding. The header need not start with
  /// `eyJ`. Minimum segment lengths keep short dotted prose (`a.b.c`,
  /// `version-1.2.3`) from matching. The whole-string case is just the
  /// substring search succeeding at offset 0.
  static bool _looksLikeJwt(String value) {
    final pattern = RegExp(
      r'[A-Za-z0-9+/=_-]{8,}\.[A-Za-z0-9+/=_-]{8,}(?:\.[A-Za-z0-9+/=_-]*)?',
    );
    return pattern.hasMatch(value);
  }

  /// An HTTP Basic credentials substring anywhere in the value
  /// (`Basic\s+<base64>` as a word-bounded, case-insensitive search, with
  /// a payload of at least 8 base64 characters) so a `header: Basic ...`
  /// label cannot hide it. Prose that merely contains the word "basic"
  /// without a base64-shaped token after it does not redact.
  static bool _looksLikeBasicAuth(String value) {
    final pattern = RegExp(
      r'\bBasic\s+([A-Za-z0-9+/=_-]{8,})',
      caseSensitive: false,
    );
    return pattern.hasMatch(value);
  }

  /// A URL bearing credentials in its userinfo, checked at *every*
  /// `://` occurrence (a credentialed URL nested in a query string still
  /// counts), plus protocol-relative (`//user:password@host`) and
  /// scheme-less (`user:password@host`) forms. The authority ends at the
  /// first `/`, `?`, `#` or `\`, and the userinfo is percent-decoded before
  /// the password check so `user%3Apass@` cannot hide its colon. A colon
  /// in the userinfo means a password is present; a userinfo without one
  /// still redacts when it is not a plausible plain username (longer than
  /// 24 characters, or not identifier-shaped) — token-as-username is a
  /// common credential shape ([fail-safe] over-redaction). A bare
  /// `user@host` whose userinfo is a short identifier stays visible.
  static bool _looksLikeCredentialedUrl(String value) {
    final trimmed = value.trim();
    // Every `scheme://` authority, including nested ones in queries.
    var searchIndex = 0;
    while (true) {
      final schemeEnd = trimmed.indexOf('://', searchIndex);
      if (schemeEnd < 0) break;
      if (_userinfoLooksCredentialed(trimmed, schemeEnd + 3)) return true;
      searchIndex = schemeEnd + 3;
    }
    // Protocol-relative authority at the start of the value.
    if (trimmed.startsWith('//')) {
      if (_userinfoLooksCredentialed(trimmed, 2)) return true;
    }
    // Scheme-less `user:password@host` at the start of the value: the
    // value itself begins with the userinfo, so examine its first
    // authority segment directly.
    if (_userinfoLooksCredentialed(trimmed, 0)) return true;
    return false;
  }

  /// Whether the authority starting at [authorityStart] carries
  /// credential-shaped userinfo. See [_looksLikeCredentialedUrl].
  static bool _userinfoLooksCredentialed(String value, int authorityStart) {
    if (authorityStart < 0 || authorityStart >= value.length) return false;
    var authorityEnd = value.length;
    for (final terminator in const ['/', '?', '#', r'\']) {
      final index = value.indexOf(terminator, authorityStart);
      if (index >= 0 && index < authorityEnd) authorityEnd = index;
    }
    final authority = authorityStart < authorityEnd
        ? value.substring(authorityStart, authorityEnd)
        : '';
    final atIndex = authority.lastIndexOf('@');
    if (atIndex <= 0) return false;
    final rawUserinfo = authority.substring(0, atIndex);
    final userinfo = _percentDecode(rawUserinfo);
    if (userinfo.contains(':')) return true;
    // Token-as-username: no password colon, but the userinfo is too long
    // or too unstructured to be a plausible account name.
    if (userinfo.length > 24) return true;
    return !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(userinfo);
  }

  /// Best-effort percent-decoding for the userinfo check. Malformed
  /// escapes keep the raw text — the colon/length checks still apply.
  static String _percentDecode(String value) {
    try {
      return Uri.decodeComponent(value);
    } on Object {
      return value;
    }
  }

  /// A plain high-entropy credential: a single whitespace-free token of
  /// at least 32 characters from the base64 alphabets (standard `+/=` and
  /// URL-safe `-_`, plus `.`/`~` token punctuation). Three-or-more
  /// character classes (lowercase, uppercase, digit) redact at 32+; a
  /// 1–2-class string redacts at 48+ chars, far beyond an identifier.
  /// Pure hex redacts at 32 chars (a stripped UUID is 36 chars *with*
  /// dashes, so dashless 32/64-char hex is a secret, not an ID). A UUID —
  /// two classes, 36 chars with dashes — stays visible below every
  /// threshold here. Finally, a token that base64-decodes to text
  /// containing `:` (the `user:password` shape) redacts even when its
  /// surface classes are unremarkable. Long-ID false positives are
  /// accepted: hiding one display value beats leaking a credential.
  static bool _looksLikeTokenString(String value) {
    final trimmed = value.trim();
    if (trimmed.length < 32) return false;
    if (RegExp(r'\s').hasMatch(trimmed)) return false;
    if (!RegExp(r'^[A-Za-z0-9+/=_~.-]+$').hasMatch(trimmed)) return false;
    if (_looksLikeUuid(trimmed)) return false;
    var classes = 0;
    if (RegExp(r'[a-z]').hasMatch(trimmed)) classes++;
    if (RegExp(r'[A-Z]').hasMatch(trimmed)) classes++;
    if (RegExp(r'[0-9]').hasMatch(trimmed)) classes++;
    if (classes >= 3) return true;
    if (trimmed.length >= 48) return true;
    if (RegExp(r'^[0-9a-fA-F]+$').hasMatch(trimmed)) return true;
    return _base64DecodesToCredential(trimmed);
  }

  /// Canonical hyphenated UUID shape, exempt from the token heuristics:
  /// it is an identifier, by construction regardless of length.
  static bool _looksLikeUuid(String value) {
    return RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
      r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(value);
  }

  /// Whether [token] base64-decodes (standard or URL-safe, padding
  /// optional) to text containing a `:`. URL-safe tokens are translated
  /// to the standard alphabet first (`dart:convert` has no URL-safe
  /// decoder). Decode failure simply means "not this shape".
  static bool _base64DecodesToCredential(String token) {
    final core = token.replaceAll('=', '');
    if (core.length < 8) return false;
    // base64 encodes 3 bytes per 4 chars; a remainder of 1 can never be
    // valid padded output, so there is nothing to decode.
    if (core.length % 4 == 1) return false;
    final buffer = StringBuffer(core.replaceAll('-', '+').replaceAll('_', '/'));
    while (buffer.length % 4 != 0) {
      buffer.write('=');
    }
    try {
      final decoded = utf8.decode(base64Decode(buffer.toString()));
      return decoded.contains(':');
    } on Object {
      return false;
    }
  }

  static List<String> _pathSegments(String path) {
    return [
      for (final segment in path.split('.'))
        if (segment.trim().isNotEmpty) segment.toLowerCase(),
    ];
  }

  static bool _isPathSuffix(List<String> segments, List<String> suffix) {
    if (suffix.isEmpty || suffix.length > segments.length) return false;
    final offset = segments.length - suffix.length;
    for (var index = 0; index < suffix.length; index++) {
      if (segments[offset + index] != suffix[index]) return false;
    }
    return true;
  }

  static bool _isSensitiveSegment(String segment) {
    final normalized = _normalizedSegment(segment);
    if (normalized.isEmpty) return false;
    for (final token in sensitiveTokens) {
      if (normalized == token || normalized.contains(token)) {
        return true;
      }
    }
    return false;
  }

  /// Lowercases [segment], splits camelCase humps, and strips separators
  /// and whitespace (`-`, `_`, `.`, and space/tab/…) so `apiKey`,
  /// `x-api-key`, `api.key`, `API_KEY`, and ` api key ` all normalize to a
  /// comparable form (`apikey`). Whitespace inside an explicit path
  /// (`home address`) must not defeat the joined-form comparison.
  static String _normalizedSegment(String segment) {
    final buffer = StringBuffer();
    final codes = segment.codeUnits;
    for (var index = 0; index < codes.length; index++) {
      final code = codes[index];
      final isSeparator =
          code == 0x2D ||
          code == 0x5F ||
          code == 0x2E ||
          code == 0x20 ||
          (code >= 0x09 && code <= 0x0D);
      if (isSeparator) continue;
      final isUppercase = code >= 0x41 && code <= 0x5A;
      if (isUppercase && index > 0) {
        final previous = codes[index - 1];
        final previousIsLowerOrDigit =
            (previous >= 0x61 && previous <= 0x7A) ||
            (previous >= 0x30 && previous <= 0x39);
        final previousIsSeparator =
            previous == 0x2D || previous == 0x5F || previous == 0x2E;
        if (previousIsLowerOrDigit && !previousIsSeparator) {
          buffer.writeCharCode(0x5F);
        }
      }
      buffer.writeCharCode(isUppercase ? code + 32 : code);
    }
    return buffer.toString().replaceAll('_', '');
  }
}

/// Typed before/after binding of one settings subject inside a plan.
///
/// Carries the typed values because apply writes [afterValue] (the exact
/// value the caller reviewed) while the plan's diff entries only *display*
/// the change — possibly redacted. Deriving the write payload back from
/// redacted display JSON would corrupt redacted fields, so the two never
/// meet: entries are for review, this binding is for the write.
///
/// [beforeRevision] is the envelope revision captured at plan time and must
/// equal the plan's [SettingsRevisionBasis] revision; the applier rejects
/// plans where the two disagree without writing.
///
/// [redactedPaths] records the caller-supplied explicit redaction paths the
/// planner applied, so apply can re-derive the exact reviewed entries
/// (token-sensitive paths always redact; explicit paths redact too).
@immutable
class SettingsMutationBinding<T> {
  final SettingsScope scope;
  final String subjectId;
  final String setting;
  final T beforeValue;
  final T afterValue;
  final int beforeRevision;
  final Set<String> redactedPaths;

  const SettingsMutationBinding({
    required this.scope,
    required this.subjectId,
    required this.setting,
    required this.beforeValue,
    required this.afterValue,
    required this.beforeRevision,
    this.redactedPaths = const {},
  });

  /// Repository storage key of this binding, used as the plan subject id.
  String keyFor(SettingsRepository repository) =>
      repository.key(scope: scope, subjectId: subjectId, setting: setting);
}

/// Builds settings plans, and applies them, per master spec §5.4.
///
/// Plan building reads the current envelope, captures its revision as the
/// [MutationPlanBasis.settingsRevision] guard, and derives the per-field
/// diff from the before/after value JSON (`codec.encode`). Entries on
/// sensitive paths ([SettingsMutationRedaction]) are substituted with a
/// placeholder so raw secret material never reaches a review surface;
/// the typed binding still carries the real values for the write.
///
/// Apply goes through [SettingsRepository.write] with `expectedRevision`
/// always filled from the plan basis — the repository's serial write queue
/// re-reads and guards inside the queue, so the guard is authoritative and
/// [SettingsConflictException] becomes the named `staleBasis` rejection.
/// Nothing here mutates consumer state optimistically: a rejected apply
/// has written nothing.
abstract final class SettingsMutationPlanner {
  static Future<MutationPlanResult<SettingsMutationBinding<T>>> buildPlan<T>({
    required SettingsRepository repository,
    required SettingsScope scope,
    required String subjectId,
    required T fallback,
    required SettingsCodec<T> codec,
    required T Function(T current) after,
    String setting = 'default',
    String label = 'Settings change',
    Set<String> redactedPaths = const {},
    String? planId,
    DateTime? createdAt,
  }) async {
    final SettingsEnvelope<T> current;
    try {
      current = await repository.read<T>(
        scope: scope,
        subjectId: subjectId,
        fallback: fallback,
        codec: codec,
        setting: setting,
      );
    } on ArgumentError {
      return MutationPlanRejected<SettingsMutationBinding<T>>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'Subject id must not be empty.',
      );
    }

    final T afterValue;
    final Map<String, dynamic>? beforeJson;
    final Map<String, dynamic>? afterJson;
    try {
      afterValue = after(current.value);
      beforeJson = _asJsonMap(codec.encode(current.value));
      afterJson = _asJsonMap(codec.encode(afterValue));
    } on Object {
      return MutationPlanRejected<SettingsMutationBinding<T>>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail:
            'Settings value cannot form a reviewable JSON diff '
            '(the change callback or codec threw).',
      );
    }
    if (beforeJson == null ||
        afterJson == null ||
        !_isEncodableFiniteJson(beforeJson) ||
        !_isEncodableFiniteJson(afterJson)) {
      return MutationPlanRejected<SettingsMutationBinding<T>>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail:
            'Settings value cannot form a reviewable JSON diff '
            '(non-object, unencodable, or non-finite).',
      );
    }

    final rawEntries = MutationDiff.derive(beforeJson, afterJson);
    if (rawEntries.isEmpty) {
      return MutationPlanRejected<SettingsMutationBinding<T>>(
        MutationPlanRejectionReason.noChanges,
      );
    }
    final entries = [
      for (final entry in rawEntries)
        SettingsMutationRedaction.shouldRedact(entry.path, redactedPaths) ||
                SettingsMutationRedaction.containsSensitiveValue(
                  entry,
                  redactedPaths,
                )
            ? entry.copyWith(
                before: SettingsMutationRedaction.placeholder,
                after: SettingsMutationRedaction.placeholder,
              )
            : entry,
    ];

    final binding = SettingsMutationBinding<T>(
      scope: scope,
      subjectId: subjectId.trim(),
      setting: setting,
      beforeValue: current.value,
      afterValue: afterValue,
      beforeRevision: current.revision,
      redactedPaths: Set<String>.unmodifiable(redactedPaths),
    );
    return MutationPlanReady<SettingsMutationBinding<T>>(
      MutationPlan<SettingsMutationBinding<T>>(
        id: planId ?? const Uuid().v4(),
        label: label,
        createdAt: createdAt ?? DateTime.now(),
        entries: entries,
        subjectIds: [binding.keyFor(repository)],
        basisGuard: MutationPlanBasis.settingsRevision(current.revision),
        bindings: [binding],
      ),
    );
  }

  /// Normalizes an encoded settings value to a JSON object snapshot.
  ///
  /// A value codec may legally encode to a scalar or a list; such payloads
  /// cannot form per-field paths with [MutationDiff.derive], which needs
  /// object snapshots, so they reject as `invalidPlanInput` rather than
  /// being wrapped and silently mis-diffed.
  static Map<String, dynamic>? _asJsonMap(Object? encoded) {
    if (encoded is Map<String, dynamic>) return encoded;
    if (encoded is Map) {
      return {
        for (final entry in encoded.entries) entry.key.toString(): entry.value,
      };
    }
    return null;
  }

  /// True when [value] survives `jsonEncode` and holds no non-finite
  /// doubles (NaN/infinity cannot be persisted by the repository either).
  static bool _isEncodableFiniteJson(Object? value) {
    try {
      jsonEncode(value);
    } on Object {
      return false;
    }
    return _isFiniteJson(value);
  }

  static bool _isFiniteJson(Object? value) {
    return switch (value) {
      double number => number.isFinite,
      Map map => map.values.every(_isFiniteJson),
      List list => list.every(_isFiniteJson),
      _ => true,
    };
  }
}

/// Applies settings plans built by [SettingsMutationPlanner].
///
/// Construction injects only the repository seam. [apply] verifies the plan
/// is internally consistent (settings-revision basis, single binding, basis
/// revision equals the binding's captured revision, `subjectIds` equals the
/// binding's storage key, and `entries` equals the redacted diff re-derived
/// from the binding's before/after values) before writing anything;
/// malformed plans reject as `invalidPlanInput` without a write. A valid
/// plan writes via [SettingsRepository.write] with `expectedRevision` taken
/// from the basis: a conflict is the named `staleBasis` rejection, any other
/// persistence failure is `applyFailed` carrying the diagnostic detail.
@immutable
class SettingsMutationApplier {
  final SettingsRepository repository;

  const SettingsMutationApplier({required this.repository});

  Future<MutationApplyResult<SettingsMutationBinding<T>, SettingsEnvelope<T>>>
  apply<T>(
    MutationPlan<SettingsMutationBinding<T>> plan, {
    required SettingsCodec<T> codec,
  }) async {
    final basis = plan.basisGuard;
    if (basis is! SettingsRevisionBasis) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'basis guard is not a settings revision',
      );
    }
    if (plan.bindings.length != 1) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'settings plan must carry exactly one binding',
      );
    }
    final binding = plan.bindings.single;
    if (binding.subjectId.trim().isEmpty || binding.setting.trim().isEmpty) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'binding subject and setting must not be empty',
      );
    }
    if (binding.beforeRevision != basis.revision) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'basis revision does not match binding revision',
      );
    }
    if (plan.entries.isEmpty) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'settings plan must carry at least one entry',
      );
    }
    final String bindingKey;
    try {
      bindingKey = binding.keyFor(repository);
    } on ArgumentError {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'binding subject and setting must not be empty',
      );
    }
    if (!_listEquals(plan.subjectIds, [bindingKey])) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'subjectIds do not match the binding key',
      );
    }
    final expectedEntries = _expectedEntries(binding, codec);
    if (expectedEntries == null ||
        expectedEntries.isEmpty ||
        !_listEquals(plan.entries, expectedEntries)) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'plan entries do not match the re-derived diff',
      );
    }

    try {
      final written = await repository.write<T>(
        envelope: SettingsEnvelope<T>(
          schemaVersion: SettingsRepository.schemaVersion,
          scope: binding.scope,
          subjectId: binding.subjectId,
          revision: basis.revision,
          updatedAt: DateTime.now().toUtc(),
          value: binding.afterValue,
        ),
        codec: codec,
        expectedRevision: basis.revision,
        setting: binding.setting,
      );
      return MutationApplyApplied<
        SettingsMutationBinding<T>,
        SettingsEnvelope<T>
      >(written);
    } on SettingsConflictException {
      return _rejected<T>(MutationPlanRejectionReason.staleBasis);
    } on Object catch (error) {
      return _rejected<T>(
        MutationPlanRejectionReason.applyFailed,
        detail: '${error.runtimeType}',
      );
    }
  }

  /// Best-effort undo of an applied plan: writes the binding's
  /// [SettingsMutationBinding.beforeValue] back with
  /// `expectedRevision` set to the applied envelope's revision.
  ///
  /// This is **not** atomic with any canvas undo and is not a single
  /// HistoryNotifier step: settings live in the persisted repository, so
  /// undo is a fresh guarded write that restores the reviewed before-value
  /// when nothing else touched the subject in the meantime. If the subject
  /// moved on, the guard rejects it as `staleBasis` and nothing changes;
  /// other persistence failures reject as `applyFailed`.
  Future<MutationApplyResult<SettingsMutationBinding<T>, SettingsEnvelope<T>>>
  undo<T>({
    required MutationPlan<SettingsMutationBinding<T>> plan,
    required SettingsCodec<T> codec,
    required SettingsEnvelope<T> appliedEnvelope,
  }) async {
    final basis = plan.basisGuard;
    if (basis is! SettingsRevisionBasis || plan.bindings.length != 1) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'plan is not a single-binding settings plan',
      );
    }
    final binding = plan.bindings.single;
    if (binding.subjectId.trim().isEmpty || binding.setting.trim().isEmpty) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'binding subject and setting must not be empty',
      );
    }
    if (plan.entries.isEmpty) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'settings plan must carry at least one entry',
      );
    }
    final String bindingKey;
    try {
      bindingKey = binding.keyFor(repository);
    } on ArgumentError {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'binding subject and setting must not be empty',
      );
    }
    if (binding.beforeRevision != basis.revision ||
        !_listEquals(plan.subjectIds, [bindingKey])) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'plan binding does not match its basis guard',
      );
    }
    if (appliedEnvelope.scope != binding.scope ||
        appliedEnvelope.subjectId.trim() != binding.subjectId ||
        appliedEnvelope.revision <= basis.revision) {
      return _rejected<T>(
        MutationPlanRejectionReason.invalidPlanInput,
        detail: 'applied envelope does not belong to this plan',
      );
    }

    try {
      final written = await repository.write<T>(
        envelope: SettingsEnvelope<T>(
          schemaVersion: SettingsRepository.schemaVersion,
          scope: binding.scope,
          subjectId: binding.subjectId,
          revision: appliedEnvelope.revision,
          updatedAt: DateTime.now().toUtc(),
          value: binding.beforeValue,
        ),
        codec: codec,
        expectedRevision: appliedEnvelope.revision,
        setting: binding.setting,
      );
      return MutationApplyApplied<
        SettingsMutationBinding<T>,
        SettingsEnvelope<T>
      >(written);
    } on SettingsConflictException {
      return _rejected<T>(MutationPlanRejectionReason.staleBasis);
    } on Object catch (error) {
      return _rejected<T>(
        MutationPlanRejectionReason.applyFailed,
        detail: '${error.runtimeType}',
      );
    }
  }

  /// The redacted diff a faithful planner would have produced for
  /// [binding], or null when its values cannot form one. Re-deriving at
  /// apply time proves the reviewed entries still describe the write.
  List<MutationDiffEntry>? _expectedEntries<T>(
    SettingsMutationBinding<T> binding,
    SettingsCodec<T> codec,
  ) {
    try {
      final beforeJson = SettingsMutationPlanner._asJsonMap(
        codec.encode(binding.beforeValue),
      );
      final afterJson = SettingsMutationPlanner._asJsonMap(
        codec.encode(binding.afterValue),
      );
      if (beforeJson == null ||
          afterJson == null ||
          !SettingsMutationPlanner._isEncodableFiniteJson(beforeJson) ||
          !SettingsMutationPlanner._isEncodableFiniteJson(afterJson)) {
        return null;
      }
      final derived = MutationDiff.derive(beforeJson, afterJson);
      // Re-derive with the planner's exact rule: token-sensitive paths and
      // the binding's recorded explicit paths redact. A tampered binding
      // that *adds* a path to widen redaction can only hide a reviewed
      // change from display — the typed write payload is unchanged — and
      // a binding that drops a path re-derives with the raw value, which
      // cannot match placeholder entries, so both directions fail closed
      // against entries that were reviewed with more redaction than this.
      final redacted = [
        for (final entry in derived)
          SettingsMutationRedaction.shouldRedact(
                    entry.path,
                    binding.redactedPaths,
                  ) ||
                  SettingsMutationRedaction.containsSensitiveValue(
                    entry,
                    binding.redactedPaths,
                  )
              ? entry.copyWith(
                  before: SettingsMutationRedaction.placeholder,
                  after: SettingsMutationRedaction.placeholder,
                )
              : entry,
      ];
      return redacted;
    } on Object {
      return null;
    }
  }

  MutationApplyResult<SettingsMutationBinding<T>, SettingsEnvelope<T>>
  _rejected<T>(MutationPlanRejectionReason reason, {String? detail}) {
    return MutationApplyRejected<
      SettingsMutationBinding<T>,
      SettingsEnvelope<T>
    >(reason, detail: detail);
  }

  static bool _listEquals<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }
}
