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
/// recognizes credentials in known forms (JWTs — including percent-encoded
/// `%2E` separators — HTTP Basic headers, credentialed URLs, embedded
/// high-entropy/hex token runs, and base64 blobs that decode to
/// `user:password`-shaped text) wherever they appear inside a longer
/// string, but an arbitrary credential with no recognizable shape stored
/// under a non-sensitive key cannot be guaranteed detection from its
/// value alone. Redaction by key and by explicit path is the deterministic
/// mechanism: whenever a caller knows a value (or a path segment) is
/// secret, listing its path is the contract that guarantees redaction —
/// and credential-shaped segments inside a displayed path are masked out
/// of the path itself, never rendered raw.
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
    // A credential-shaped *segment* (a JWT used as a map key, a token run,
    // Basic payload, ...) makes the whole path sensitive — not only a
    // token-named `apiKey` segment — because the segment itself is rendered
    // as part of the displayed path.
    final segments = _pathSegments(path);
    if (segments.any(
      (segment) =>
          _isSensitiveSegment(segment) || _valueLooksSensitive(segment),
    )) {
      return true;
    }
    // Credential-shaped path material: a JWT (or Basic/token-shaped key)
    // used as a map key contains dots, so splitting the dot-joined path
    // fragments it and per-segment name checks miss it (`a.b.<JWT>`, a
    // bare non-`eyJ` JWT key). Scan the whole path and each RAW segment
    // (un-lowercased, so character classes survive) with the same
    // value-shape scanner values go through.
    if (_valueLooksSensitive(path)) return true;
    if (path.split('.').any(_valueLooksSensitive)) return true;
    final joined = _normalizedSegment(path);
    return sensitiveTokens.any(joined.contains);
  }

  /// Masks every credential-shaped segment of [path] with [placeholder],
  /// keeping the surrounding segments for review context.
  ///
  /// A map key that is itself credential material (a JWT key) would
  /// otherwise survive in the displayed `path` even when both values are
  /// redacted — both sides of the entry hide the *values*, never the path.
  /// This helper is the single masking rule shared identically by the
  /// planner and by the applier's re-derivation, so a masked path produced
  /// at plan time re-derives byte-for-byte at apply time.
  static String maskSensitivePath(String path) {
    if (path.isEmpty) return path;
    // A credential-shaped map key can itself contain dots (a JWT key), so
    // splitting the dot-joined path on `.` would leave its tail segments
    // visible. Instead, repeatedly replace the LONGEST match of any
    // credential shape inside the string with the placeholder. Sensitive
    // *names* (`accessToken`, `apiKey`) are labels, not credential
    // material, and stay visible for review context — only shape matches
    // (JWT/Basic/credentialed-URL/token-run) mask.
    var masked = path;
    for (var guard = 0; guard < 16; guard++) {
      final span = _longestCredentialSpan(masked);
      if (span == null) break;
      masked =
          masked.substring(0, span.$1) +
          placeholder +
          masked.substring(span.$2);
    }
    return masked;
  }

  /// The longest `[start, end)` span of [value] matching a credential
  /// shape (JWT, Basic payload, credentialed URL authority, token run),
  /// or null when no shape matches. Used by [maskSensitivePath].
  static (int, int)? _longestCredentialSpan(String value) {
    (int, int)? best;
    void considerSpan(int start, int end) {
      final length = end - start;
      if (length <= 0) return;
      if (best == null || length > best!.$2 - best!.$1) {
        best = (start, end);
      }
    }

    void consider(Match? match) {
      if (match == null) return;
      considerSpan(match.start, match.end);
    }

    for (final match in RegExp(
      r'[A-Za-z0-9+/=_-]{8,}(?:\.|%2[eE])[A-Za-z0-9+/=_-]{8,}'
      r'(?:(?:\.|%2[eE])[A-Za-z0-9+/=_-]*)?',
    ).allMatches(value)) {
      // URL-tail guard (same as [_looksLikeJwt]): `//host/path` matches
      // textually but is a path, never a credential span.
      if (match.start + 2 <= value.length &&
          value.substring(match.start, match.start + 2) == '//') {
        continue;
      }
      if (match.start >= 3 &&
          value.substring(match.start - 3, match.start) == '://') {
        continue;
      }
      // A JWT match whose span starts right after a `.` is the tail of a
      // longer dot-joined path: the credential segment begins at that
      // dot's following segment, not at the match start (which may have
      // swallowed a preceding short path segment like `credentials`).
      // When the match start is preceded by `.` inside the path, trim
      // leading segments shorter than the JWT minimum (8) — but never
      // trim the first segment itself when it passed the regex minimum;
      // the regex already required 8+, so trimming only applies to a
      // leading segment ABOVE the path start that regex swallowed via a
      // dot boundary. The mask loop handles the remainder iteratively.
      var start = match.start;
      // When the value contains a dot BEFORE the match (the match is the
      // tail of a dot-joined path), the first matched segment may belong
      // to the path prefix rather than the credential: `credentials` +
      // JWT header both satisfy {8,}. Trim the first segment (and its
      // separator) when a shorter-or-equal prefix segment precedes the
      // real credential segments — determined by checking whether the
      // segment before the match start exists and the match spans 3+
      // segments: the credential needs at most 3 segments, so leading
      // segments beyond the last 3 are path prefix, not credential.
      final text = value.substring(start, match.end);
      final segments = text.split(RegExp(r'\.|%2[eE]', caseSensitive: false));
      // Two plain identifier segments are path labels, not a JWT (same
      // guard as [_looksLikeJwt]).
      if (segments.length == 2 &&
          !segments[0].startsWith('eyJ') &&
          !RegExp(r'[+/=]').hasMatch(segments[0]) &&
          !RegExp(r'[+/=]').hasMatch(segments[1])) {
        continue;
      }
      // A 3-segment match whose middle segment is a JSON-header (`eyJ...`)
      // and whose first segment is a plain lowercase path word
      // (`credentials`) is a 2-segment JWT behind a path prefix: trim the
      // word so the prefix stays visible.
      var trimCount = segments.length - 3;
      if (trimCount == 0 &&
          segments.length == 3 &&
          segments[1].startsWith('eyJ') &&
          RegExp(r'^[a-z]+$').hasMatch(segments[0])) {
        trimCount = 1;
      }
      if (trimCount > 0) {
        var consumed = start;
        for (var i = 0; i < trimCount; i++) {
          consumed += segments[i].length;
          if (consumed < match.end && value[consumed] == '.') {
            consumed++;
          } else if (consumed + 3 <= match.end &&
              value.substring(consumed, consumed + 3).toLowerCase() == '%2e') {
            consumed += 3;
          }
        }
        start = consumed;
      }
      // Extend a span by ALL following dot/%2E-separated segments: the
      // regex match may stop at 2 segments when a `credentials.` prefix
      // was swallowed (3 segments total, trimmed to a 2-segment span),
      // leaving the signature segment visible. Consuming every trailing
      // segment keeps the whole credential masked while the trimmed
      // start keeps the path prefix visible.
      var end = match.end;
      while (true) {
        if (end < value.length && value[end] == '.') {
          final tail = RegExp(
            r'[A-Za-z0-9+/=_-]+',
          ).matchAsPrefix(value, end + 1);
          if (tail != null && tail.end > end + 1) {
            end = tail.end;
            continue;
          }
        } else if (end + 3 <= value.length &&
            value.substring(end, end + 3).toLowerCase() == '%2e') {
          final tail = RegExp(
            r'[A-Za-z0-9+/=_-]+',
          ).matchAsPrefix(value, end + 3);
          if (tail != null && tail.end > end + 3) {
            end = tail.end;
            continue;
          }
        }
        break;
      }
      considerSpan(start, end);
    }
    consider(
      RegExp(
        r'basic\s*[:=(\[]?\s*[A-Za-z0-9+/=_-]+(?:\s+[A-Za-z0-9+/=_-]+)*',
        caseSensitive: false,
      ).firstMatch(value),
    );
    for (final match in RegExp(r'[A-Za-z0-9+/=_%.~-]{32,}').allMatches(value)) {
      final runText = match.group(0)!;
      // A run containing a JWT-shaped `%2E`/dot structure is handled by
      // the JWT span above (which masks exactly the credential, keeping
      // path prefixes); the run span is for dot-free tokens only.
      final runSegments = runText.split(
        RegExp(r'\.|%2[eE]', caseSensitive: false),
      );
      final jwtShapedRun =
          runSegments.length >= 2 &&
          runSegments.take(2).every((seg) => seg.length >= 8);
      if (jwtShapedRun) continue;
      // A run that is a dot-joined path segment sequence ending in a
      // shaped segment (`a.b.<JWT>`, `a.b.<token32>`): the whole
      // dot-joined run must not win over the per-segment scan below,
      // which masks only the credential segment and keeps the neutral
      // path prefix visible. The run still triggers masking when no
      // dot-segment matches on its own (a pure token run fallback).
      final hasDotShapedSegment = runSegments.any(
        (seg) => seg.length >= 8 && _segmentLooksCredentialed(seg),
      );
      if (runSegments.length >= 2 && hasDotShapedSegment) continue;
      if (_looksLikeUuid(runText)) continue;
      consider(match);
    }
    // Credentialed-URL authority span: from the authority start (after
    // `://`, `//`, or a scheme-less candidate start) through the `@`
    // userinfo. Considered only when the userinfo check fires.
    var searchIndex = 0;
    while (searchIndex < value.length) {
      final schemeEnd = value.indexOf('://', searchIndex);
      final slashIndex = value.indexOf('//', searchIndex);
      final int? authorityStart;
      if (schemeEnd >= 0 && (slashIndex < 0 || schemeEnd + 1 <= slashIndex)) {
        authorityStart = schemeEnd + 3;
      } else if (slashIndex >= 0) {
        authorityStart = slashIndex + 2;
      } else {
        break;
      }
      if (_userinfoLooksCredentialed(value, authorityStart)) {
        var authorityEnd = value.length;
        for (final terminator in const ['/', '?', '#', r'\']) {
          final index = value.indexOf(terminator, authorityStart);
          if (index >= 0 && index < authorityEnd) authorityEnd = index;
        }
        final atIndex = value
            .substring(authorityStart, authorityEnd)
            .lastIndexOf('@');
        if (atIndex > 0) {
          final span = (authorityStart, authorityStart + atIndex + 1);
          if (best == null || span.$2 - span.$1 > best!.$2 - best!.$1) {
            best = span;
          }
        }
      }
      searchIndex = authorityStart + 2;
    }
    // (A) A credential-shaped path segment that the span shapes above do
    // not isolate (e.g. a non-`eyJ` JWT whose segments the JWT-span
    // guard rejects as path labels, or a bare Basic/token key): scan
    // each RAW dot-separated segment with the value-shape scanner only
    // (JWT/Basic/URL/token shapes — never the sensitive-name check,
    // which would mask every `token`/`password` label wherever it sits
    // and break the reviewed-path contract for those entries) and mask
    // the whole segment when a shape matches. Sensitive *names* stay
    // visible for review context; credential-shaped segments never do.
    // Deterministic re-derivation at apply time goes through this same
    // helper.
    final segments = value.split('.');
    var offset = 0;
    for (final segment in segments) {
      if (segment.isNotEmpty && _segmentLooksCredentialed(segment)) {
        considerSpan(offset, offset + segment.length);
      }
      offset += segment.length + 1;
    }
    return best;
  }

  /// The display entry for [entry]: when [entry] must redact, BOTH the
  /// before/after values are replaced with [placeholder] AND every
  /// credential-shaped segment of the displayed path is masked (see
  /// [maskSensitivePath]); otherwise the entry is returned unchanged.
  ///
  /// Planner and applier re-derivation both route through this one helper
  /// so the reviewed entries and the apply-time re-derivation can never
  /// diverge on path masking.
  static MutationDiffEntry redactEntry(
    MutationDiffEntry entry,
    Set<String> explicitPaths,
  ) {
    if (shouldRedact(entry.path, explicitPaths) ||
        containsSensitiveValue(entry, explicitPaths)) {
      return entry.copyWith(
        path: maskSensitivePath(entry.path),
        before: placeholder,
        after: placeholder,
      );
    }
    return entry;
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
      // Joined-form contains, mirroring [isSensitivePath]: explicit
      // `homeAddress` must match the path `home.address`, and explicit
      // `webhookUrl` must match `x-webhook-url`, even though no single
      // segment is equal to the explicit form. Joining the normalized
      // segments makes those spellings comparable. For a multi-segment
      // explicit (`home.address`) the joined form contains-matches at ANY
      // position — root (`home.address.x`), mid-path
      // (`account.home.address`), or fused (`myhome.address` join to
      // `myhomeaddress`) — which also covers the prefix (ancestor) case.
      // This direction is deliberate: an explicit with a *prefix*
      // (`x-webhook-url`) still never matches the plainer shorter path
      // (`webhookUrl`), because the longer joined form is not contained in
      // the shorter one; that asymmetry is semantically correct. An empty
      // joined explicit (whitespace/separator-only) never matches.
      final joinedPath = normalizedSegments.join();
      final joinedExplicit = normalizedExplicitSegments.join();
      if (joinedExplicit.isNotEmpty && joinedPath.contains(joinedExplicit)) {
        return true;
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
    if (_isSensitiveSegment(value) ||
        normalized.contains('apikey') ||
        normalized.contains('bearertoken')) {
      return true;
    }
    if (_looksLikeJwt(value) ||
        _looksLikeBasicAuth(value) ||
        _looksLikeCredentialedUrl(value) ||
        _looksLikeTokenString(value)) {
      return true;
    }
    // Percent-encoded payloads: decode once (`%2E`, `%3A`, `%2F`, …)
    // and re-run the shape checks, so an encoded JWT/Basic/URL cannot
    // hide its separators. The raw spelling was already checked above;
    // `_percentDecode` is a no-op without escapes.
    final decoded = _percentDecode(value);
    if (decoded == value) return false;
    return _looksLikeJwt(decoded) ||
        _looksLikeBasicAuth(decoded) ||
        _looksLikeCredentialedUrl(decoded) ||
        _looksLikeTokenString(decoded);
  }

  /// Shape-only credential check for a single raw path segment (before
  /// the dot-join and lowercase of [_pathSegments]): the same
  /// [_valueLooksSensitive] shapes, minus the sensitive-NAME checks
  /// (`_isSensitiveSegment`, `apikey`/`bearertoken` containment) — a
  /// segment named `token` is a label and stays visible, while a
  /// segment that IS a JWT/Basic/token run is credential material and
  /// must be masked out of the displayed path. Used by
  /// [maskSensitivePath] only.
  static bool _segmentLooksCredentialed(String segment) {
    if (_looksLikeJwt(segment) ||
        _looksLikeBasicAuth(segment) ||
        _looksLikeCredentialedUrl(segment) ||
        _looksLikeTokenString(segment)) {
      return true;
    }
    // Same percent-decoded re-check as [_valueLooksSensitive].
    final decoded = _percentDecode(segment);
    if (decoded == segment) return false;
    return _looksLikeJwt(decoded) ||
        _looksLikeBasicAuth(decoded) ||
        _looksLikeCredentialedUrl(decoded) ||
        _looksLikeTokenString(decoded);
  }

  /// A JWT-shaped substring anywhere in the value: two or three
  /// base64 segments separated by a literal `.` OR its percent-encoded
  /// form `%2E`/`%2e` (as it appears inside URLs and list payloads), the
  /// trailing signature segment optionally empty (`<h>.<p>.`), segments
  /// of at least 8 characters from the standard (`+/`) or URL-safe (`-_`)
  /// base64 alphabets with optional `=` padding. The header need not
  /// start with `eyJ`. Minimum segment lengths keep short dotted prose
  /// (`a.b.c`, `version-1.2.3`) from matching.
  static bool _looksLikeJwt(String value) {
    final pattern = RegExp(
      r'[A-Za-z0-9+/=_-]{8,}(?:\.|%2[eE])[A-Za-z0-9+/=_-]{8,}'
      r'(?:(?:\.|%2[eE])[A-Za-z0-9+/=_-]*)?',
    );
    for (final match in pattern.allMatches(value)) {
      // `//example.com/path` matches the shape textually (`/` is a
      // base64 char) but is a URL path, not a JWT: a match starting with
      // `//`, or immediately after `://`, is a URL tail, never a token.
      if (match.start + 2 <= value.length &&
          value.substring(match.start, match.start + 2) == '//') {
        continue;
      }
      if (match.start >= 3 &&
          value.substring(match.start - 3, match.start) == '://') {
        continue;
      }
      final text = value.substring(match.start, match.end);
      final segments = text.split(RegExp(r'\.|%2[eE]', caseSensitive: false));
      // A path-like match (`example.com/path`) has a slash segment
      // structure; a JWT segment never contains `/` as its *only*
      // structural role... guard: first segment carrying a trailing
      // path slash pattern is rejected when a later segment holds a `/`
      // beyond position 0.
      var pathLike = false;
      for (var i = 1; i < segments.length; i++) {
        final seg = segments[i];
        final slashAt = seg.indexOf('/');
        if (slashAt > 0) {
          // `/path` after a dotted host segment = URL path, not base64.
          pathLike = true;
          break;
        }
        if (slashAt == 0 && seg.length > 1 && i == segments.length - 1) {
          pathLike = true;
          break;
        }
      }
      if (pathLike) continue;
      // Mid-run guard: a match whose start is glued to a preceding token
      // character is a fragment of a longer run, not a JWT start — a
      // genuine start sits at a run boundary (string start, whitespace/
      // punctuation, or a `.`/`%2E` separator after a path prefix).
      if (match.start > 0 &&
          RegExp(r'[A-Za-z0-9+/=_-]').hasMatch(value[match.start - 1])) {
        continue;
      }
      // Two plain identifier segments (`credentials.password`,
      // `home.address`) satisfy the {8,} minimums textually but are path
      // labels, not a JWT: a genuine 2-segment match needs either a
      // third (signature) segment or a header segment that decodes to
      // JSON-ish base64 (`eyJ...`). Three-segment matches always pass.
      if (segments.length == 2 &&
          !segments[0].startsWith('eyJ') &&
          !RegExp(r'[+/=]').hasMatch(segments[0]) &&
          !RegExp(r'[+/=]').hasMatch(segments[1])) {
        continue;
      }
      return true;
    }
    return false;
  }

  /// An HTTP Basic credentials substring anywhere in the value: the word
  /// `basic` (case-insensitive, no word boundary required before it, so
  /// `auth_Basic` and `myBasic` count), any of the usual separators after
  /// it (`Basic <b64>`, `Basic:<b64>`, `Basic=<b64>`, `Basic(<b64>)`,
  /// `Basic[<b64>]`), and a base64 payload of at least 8 characters.
  /// Whitespace *inside* the payload (a line-wrapped token) is normalized
  /// away before the length/alphabet check. Every separator form
  /// (space/tab/newline/`:`/`=`/bracket) shares the same ≥8 payload
  /// threshold; the whitespace form additionally requires the FIRST
  /// payload token to carry a base64-material class (digit or
  /// `+`/`/`/`=`), which keeps ordinary prose (`basic configuration
  /// untuk semua`) clean while wrapped multi-token and
  /// followed-by-prose payloads still redact.
  static bool _looksLikeBasicAuth(String value) {
    // Separator-led forms (`Basic:<b64>`, `Basic=<b64>`, `Basic(<b64>)`,
    // `Basic[<b64>]`) bind directly. The whitespace form
    // (`Basic <b64>`, including a line-wrapped payload) is checked
    // below: no requirement on what follows the payload run — a payload
    // meeting the length/alphabet/first-token-class criteria is itself
    // the evidence, so a trailing prose word cannot smuggle it past.
    final separatorPattern = RegExp(
      r'basic\s*[:=(\[]\s*([A-Za-z0-9+/=_-]+(?:\s+[A-Za-z0-9+/=_-]+)*)',
      caseSensitive: false,
    );
    final whitespacePattern = RegExp(
      r'basic\s+([A-Za-z0-9+/=_-]+(?:\s+[A-Za-z0-9+/=_-]+)*)',
      caseSensitive: false,
    );
    bool payloadOk(String? payload) {
      final cleaned = payload?.replaceAll(RegExp(r'\s+'), '') ?? '';
      return cleaned.length >= 8 &&
          RegExp(r'^[A-Za-z0-9+/=_-]+$').hasMatch(cleaned);
    }

    if (separatorPattern
        .allMatches(value)
        .any((match) => payloadOk(match.group(1)))) {
      return true;
    }
    for (final match in whitespacePattern.allMatches(value)) {
      final payloadText = match.group(1) ?? '';
      final tokens = payloadText.split(RegExp(r'\s+'));
      if (tokens.isEmpty) continue;
      // A pure-letters first token reads as an ordinary prose word; a
      // wrapped payload's continuation chunks may be letters-only, but
      // the first chunk must look like base64 material: a digit/`+/=`
      // character class, OR mixed letter case (a genuine base64 chunk
      // of `user:pass` carries mixed case while an ordinary prose word
      // is single-case). The joined length uses the same ≥8 threshold
      // as the separator forms — a 12-char `user:pass` payload cannot
      // hide behind a higher whitespace threshold. Only the first
      // three tokens are scored: a payload is at most a short wrap, and
      // a prose word after a valid first chunk must not be smuggled
      // into the payload length (the `basic configuration ×-digit word`
      // over-read).
      if (!RegExp(r'[0-9+/=]').hasMatch(tokens.first) &&
          !(RegExp(r'[a-z]').hasMatch(tokens.first) &&
              RegExp(r'[A-Z]').hasMatch(tokens.first))) {
        continue;
      }
      if (payloadOk(tokens.first)) return true;
      var joinedPrefix = tokens.first;
      final scoredTokens = tokens.length > 3 ? tokens.sublist(0, 3) : tokens;
      for (var index = 1; index < scoredTokens.length; index++) {
        joinedPrefix += scoredTokens[index];
        if (payloadOk(joinedPrefix)) return true;
      }
    }
    return false;
  }

  /// A URL bearing credentials in its userinfo, checked at *every*
  /// `://` occurrence (a credentialed URL nested in a query string still
  /// counts), at *every* `//` occurrence (protocol-relative authority
  /// embedded anywhere — in prose, after a label, or in a query), and for
  /// scheme-less `user:password@host` substrings anywhere in the value
  /// (delimited by whitespace/quotes/label punctuation). The authority
  /// ends at the first `/`, `?`, `#` or `\`, and the userinfo is
  /// percent-decoded before the checks so `user%3Apass@` cannot hide its
  /// colon. A colon in the userinfo means a password is present; a
  /// password-less userinfo also redacts when it is not a plausible plain
  /// username (longer than 24 characters, not identifier-shaped, or
  /// token-like by class mix — see [_userinfoLooksCredentialed]).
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
    // Every protocol-relative `//` authority anywhere in the value
    // (`note: //user:pass@host`, a query parameter, ...). The `//` of a
    // `scheme://` pair re-checks the same authority harmlessly.
    searchIndex = 0;
    while (true) {
      final slashIndex = trimmed.indexOf('//', searchIndex);
      if (slashIndex < 0) break;
      if (_userinfoLooksCredentialed(trimmed, slashIndex + 2)) return true;
      searchIndex = slashIndex + 2;
    }
    // Scheme-less candidates anywhere: substrings delimited by whitespace
    // or label punctuation (space, quotes, brackets, `=`, `,`, `;`, `:`
    // labels) that themselves look like `user:password@host`. Each
    // candidate start is run through the same userinfo check.
    final candidatePattern = RegExp(r'[^\s"<>()\[\]{}=,;]+');
    for (final candidate in candidatePattern.allMatches(trimmed)) {
      final text = candidate.group(0)!;
      if (!text.contains('@')) continue;
      // A candidate that is the tail of a `scheme://` URL was already
      // checked against its real authority above; re-checking it from an
      // inner start would misread the host as userinfo. Only scheme-less
      // candidates (no `://` before their `@`) belong here.
      final candidateAt = text.indexOf('@');
      final beforeAt = text.substring(0, candidateAt);
      if (beforeAt.contains('://')) continue;
      // Require a host-shaped tail after `@` (non-empty before any `/`
      // path). The authority scan itself stops at the first `/`, so a
      // scheme-less `user:pass@host/path` is still examined correctly.
      final atIndex = text.indexOf('@');
      final tail = text.substring(atIndex + 1);
      final tailAuthority = tail.split('/').first;
      if (tailAuthority.isEmpty) continue;
      if (_userinfoLooksCredentialed(trimmed, candidate.start)) {
        return true;
      }
    }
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
    if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(userinfo)) return true;
    // Short but token-like: 3+ character classes (lower/upper/digit)
    // at 14+ characters is a token wearing a username's clothes, and a
    // well-known token prefix (`ghp_`, `sk-`, ...) is one at any length
    // past 8. Plain single-class usernames (`deploy`, `svc-backup`,
    // `user.name`) keep passing — over-redaction stays fail-safe, not
    // indiscriminate.
    if (_userinfoLooksTokenLike(userinfo)) return true;
    return false;
  }

  /// Whether a colon-less userinfo already reads like a token rather than
  /// an account name: mixed classes (lowercase+uppercase+digit) at 14+
  /// characters, or a known token prefix. See
  /// [_userinfoLooksCredentialed].
  static bool _userinfoLooksTokenLike(String userinfo) {
    final lower = userinfo.toLowerCase();
    const tokenPrefixes = [
      'ghp_',
      'gho_',
      'github_pat_',
      'sk-',
      'sk_',
      'pk-',
      'rk-',
      'xoxb-',
      'xoxp-',
      'glpat-',
      'akia',
    ];
    for (final prefix in tokenPrefixes) {
      if (lower.startsWith(prefix) && userinfo.length > 8) return true;
    }
    if (userinfo.length < 14) return false;
    var classes = 0;
    if (RegExp(r'[a-z]').hasMatch(userinfo)) classes++;
    if (RegExp(r'[A-Z]').hasMatch(userinfo)) classes++;
    if (RegExp(r'[0-9]').hasMatch(userinfo)) classes++;
    return classes >= 3;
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

  /// A high-entropy credential *run* anywhere in the value: a maximal
  /// run of token-alphabet characters (`[A-Za-z0-9+/=_%.~-]`) of at least
  /// 32 characters, bounded by non-token characters (whitespace, quotes,
  /// label punctuation, sentence ends) or the string ends. The same
  /// criteria apply per run — three-or-more character classes (lowercase,
  /// uppercase, digit; the symbol class `+/=` counts as a fourth for runs
  /// of 32–47 chars) redact at 32+; a 2-class alphanumeric (lower+digit,
  /// upper+digit, ...) run redacts at 32+ as well — a 32-char run is far
  /// beyond an ordinary identifier, and a token of that shape hiding
  /// inside prose/label text (`backup: <token32>`) must not slip past
  /// merely for lacking a third class; a 1-class run redacts only at
  /// 48+ chars. Pure hex redacts at 32 chars (a stripped UUID is 36
  /// chars *with* dashes, so dashless 32/64-char hex is a secret, not
  /// an ID); additionally, a hex sub-run of ≥32 chars glued inside a
  /// longer run (`z<hex32>`, `<hex32>g`) redacts — the outer run's
  /// non-hex gluing char must not veto the secret inside it. Finally,
  /// a run that base64-decodes to text containing `:` (the
  /// `user:password` shape) redacts even when its surface classes are
  /// unremarkable. Long-ID false positives are accepted: hiding one
  /// display value beats leaking a credential.
  ///
  /// UUID exemption is whole-run: a hyphenated UUID is one 36-char run
  /// (the `-` is a token character), and it is exempted as a whole — its
  /// 8/4/4/4/12 sub-runs are never evaluated separately, so an identifier
  /// can never surface as a false positive by being split. The
  /// percent-encoded-JWT run (`%2E` separators) is likewise consumed as
  /// one run and left to [_looksLikeJwt].
  static bool _looksLikeTokenString(String value) {
    final runPattern = RegExp(r'[A-Za-z0-9+/=_%.~-]{32,}');
    final hexSubRunPattern = RegExp(r'[0-9a-fA-F]{32,}');
    for (final match in runPattern.allMatches(value)) {
      final run = match.group(0)!;
      if (_looksLikeUuid(run)) continue;
      if (_runLooksLikeToken(run)) return true;
      // (D) A hex secret glued to a non-hex letter/digit inside a longer
      // run: the maximal-run hex check fails, but the hex sub-run of
      // ≥32 chars is still the secret. Short hex-like words and UUID
      // sub-runs (≤12 chars) never reach 32, so the control stays clean.
      if (_hasHexSubRunBeyond(run, hexSubRunPattern)) return true;
    }
    return false;
  }

  /// Whether [run] (a token-alphabet run of ≥32 chars) contains a hex
  /// sub-run of at least 32 characters that is not the whole run —
  /// `z<hex32>` / `<hex32>g`. The full-run case is handled by the hex
  /// branch of [_runLooksLikeToken]; this covers the glued case.
  static bool _hasHexSubRunBeyond(String run, RegExp hexPattern) {
    for (final match in hexPattern.allMatches(run)) {
      if (match.end - match.start >= 32 &&
          !(match.start == 0 && match.end == run.length)) {
        return true;
      }
    }
    return false;
  }

  /// Per-run token criteria; see [_looksLikeTokenString]. [run] is a
  /// maximal token-alphabet run of at least 32 characters.
  static bool _runLooksLikeToken(String run) {
    // Hex secrets redact at 32 regardless of class profile (hex is at
    // most 2 classes: a-f/A-F + digits), before the generic thresholds.
    if (RegExp(r'^[0-9a-fA-F]+$').hasMatch(run)) return true;
    var classes = 0;
    if (RegExp(r'[a-z]').hasMatch(run)) classes++;
    if (RegExp(r'[A-Z]').hasMatch(run)) classes++;
    if (RegExp(r'[0-9]').hasMatch(run)) classes++;
    // Two-class alphanumeric runs redact at 32 (undocumented-identifier
    // length): row (C). A one-class run still needs 48+.
    if (classes >= 2 && RegExp(r'^[A-Za-z0-9]+$').hasMatch(run)) return true;
    if (classes >= 3) return true;
    if (run.length >= 48) return true;
    return _base64DecodesToCredential(run);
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
  /// and whitespace (`-`, `_`, `.`, space/tab/…, plus `/`, `:`, `|`, the
  /// no-break space U+00A0, the zero-width space U+200B, and other
  /// invisible format characters) so `apiKey`, `x-api-key`, `api.key`,
  /// `API_KEY`, `home/address`, `home:address`, `home|address`, and
  /// ` api key ` all normalize to comparable forms (`apikey`,
  /// `homeaddress`). Whitespace inside an explicit path (`home address`)
  /// must not defeat the joined-form comparison.
  static String _normalizedSegment(String segment) {
    final decoded = _percentDecode(segment);
    final buffer = StringBuffer();
    final codes = decoded.codeUnits;
    for (var index = 0; index < codes.length; index++) {
      final code = codes[index];
      if (_isPathSeparator(code)) continue;
      final isUppercase = code >= 0x41 && code <= 0x5A;
      if (isUppercase && index > 0) {
        final previous = codes[index - 1];
        final previousIsLowerOrDigit =
            (previous >= 0x61 && previous <= 0x7A) ||
            (previous >= 0x30 && previous <= 0x39);
        if (previousIsLowerOrDigit && !_isPathSeparator(previous)) {
          buffer.writeCharCode(0x5F);
        }
      }
      buffer.writeCharCode(isUppercase ? code + 32 : code);
    }
    return buffer.toString().replaceAll('_', '');
  }

  /// Whether [code] is a separator stripped by [_normalizedSegment].
  ///
  /// This is a CLASS, not an allowlist: every character that is not a
  /// letter or digit is a separator — punctuation and symbols (`- _ . /
  /// : | \ # @ ~ + % = & ; ,` …), whitespace of every script (ASCII,
  /// NBSP/ZWSP, line/paragraph separators, ideographic space),
  /// invisible format characters (BOM, zero-width joiners, word joiner,
  /// soft hyphen, bidi marks U+200E/200F, Mongolian vowel separator
  /// U+180E), and connector punctuation (fullwidth `_`). Enumerating
  /// separator codepoints one by one guaranteed a miss: a key spelled
  /// `home\address` with a backslash (0x5C) defeated the explicit
  /// `homeAddress` match end-to-end. Treating the whole non-alphanumeric
  /// class as separators keeps every spelling of a key comparable;
  /// letters and digits are never separators, so `homeAddress` still
  /// normalizes to `homeaddress` and a bare display name is unaffected
  /// unless it sits under a sensitive path.
  ///
  /// Percent-encoded separators (`%2F`, `%5F`, `%3A`, …) are decoded to
  /// their characters BEFORE classification by [_percentDecode] in
  /// [_normalizedSegment], so an encoded spelling compares equal to the
  /// plain one.
  static bool _isPathSeparator(int code) {
    // Digits are never separators.
    if (code >= 0x30 && code <= 0x39) return false;
    // ASCII letters are never separators.
    if ((code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A)) {
      return false;
    }
    // Non-ASCII letters (Latin-1 letters, CJK, Cyrillic, …) are not
    // separators either: only the named separator/format ranges below
    // count, so an accented key survives normalization intact.
    if (code > 0x7F) {
      return _isNonAsciiPathSeparator(code);
    }
    // Every remaining ASCII code is punctuation, symbol, whitespace, or
    // control — all separators by class.
    return true;
  }

  /// The non-ASCII separator/format ranges: Unicode spaces (U+00A0,
  /// U+1680, U+2000–200A, U+2028/2029, U+202F, U+205F, U+3000), invisible
  /// format characters (U+00AD soft hyphen, U+200B–200D zero-width,
  /// U+2060 word joiner, U+FEFF BOM, U+200E/200F bidi marks, U+180E
  /// Mongolian vowel separator), separator punctuation (U+00B7 middle
  /// dot, U+00A6 broken bar, U+02CD modifier letter low macron, U+2044
  /// fraction slash, U+2215 division slash, U+30FB katakana middle dot,
  /// U+2010–2015 dashes, U+2063 invisible separator, fullwidth U+FF3F
  /// `_`, U+FF0F `/`, U+FF3C `\`).
  static bool _isNonAsciiPathSeparator(int code) {
    if ((code >= 0x2000 && code <= 0x200A) ||
        code == 0x00A0 ||
        code == 0x1680 ||
        code == 0x2028 ||
        code == 0x2029 ||
        code == 0x202F ||
        code == 0x205F ||
        code == 0x3000) {
      return true;
    }
    if ((code >= 0x200B && code <= 0x200D) ||
        code == 0x2060 ||
        code == 0xFEFF ||
        code == 0x00AD ||
        code == 0x200E ||
        code == 0x200F ||
        code == 0x180E) {
      return true;
    }
    return code == 0x00B7 || // middle dot
        code == 0x00A6 || // broken bar
        code == 0x02CD || // modifier letter low macron (underscore-like)
        code == 0x2044 || // fraction slash
        code == 0x2215 || // division slash
        code == 0x30FB || // katakana middle dot
        (code >= 0x2010 && code <= 0x2015) || // hyphens and dashes
        code == 0x2063 || // invisible separator
        code == 0xFF3F || // fullwidth low line
        code == 0xFF0F || // fullwidth solidus
        code == 0xFF3C; // fullwidth reverse solidus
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
        SettingsMutationRedaction.redactEntry(entry, redactedPaths),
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
          SettingsMutationRedaction.redactEntry(entry, binding.redactedPaths),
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
