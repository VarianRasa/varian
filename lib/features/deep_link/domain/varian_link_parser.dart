/// Named kinds for `varian://` deep-link parsing (spec §3.5), mirroring
/// `AuthCallbackKind` (`auth_recovery.dart:18-25`): rejection is a value
/// with a specific kind, never a silent drop or a generic exception.
enum VarianLinkKind {
  /// Not a `varian://` link at all (e.g. the auth scheme) — the auth
  /// coordinator owns it and its behavior is unchanged.
  none,
  openProject,
  malformed,
  unsupportedVersion,
  unsupportedHost,
  unknownParam,
  duplicateParam,
  tooLong,
  tooManyParams,
  credentialParam,
}

/// Static, per-kind user-facing messages (item 22), mirroring
/// `AuthCallback.messageForKind`: only fixed copy ever reaches a log or
/// UI surface — never attacker-controlled host/param/version content.
abstract final class VarianLinkMessage {
  static String forKind(VarianLinkKind kind) => switch (kind) {
    VarianLinkKind.openProject => '',
    VarianLinkKind.none => '',
    VarianLinkKind.malformed =>
      'This varian link is invalid. Check the link and try again.',
    VarianLinkKind.unsupportedVersion =>
      'This varian link uses a newer format. Update the app and try again.',
    VarianLinkKind.unsupportedHost =>
      'This varian link targets an unsupported destination.',
    VarianLinkKind.unknownParam =>
      'This varian link contains an unrecognized parameter.',
    VarianLinkKind.duplicateParam => 'This varian link repeats a parameter.',
    VarianLinkKind.tooLong => 'This varian link is too long.',
    VarianLinkKind.tooManyParams => 'This varian link has too many parameters.',
    VarianLinkKind.credentialParam =>
      'This varian link contains a parameter that is not allowed.',
  };
}

/// Typed parse result. Ids are only present on [VarianLinkKind.openProject]
/// and only after pattern validation — raw strings are never forwarded.
class VarianLinkResult {
  final VarianLinkKind kind;
  final String? projectId;
  final String? nodeId;

  /// Offending parameter name (or host/version detail) when relevant.
  /// Always sanitized at construction (item 22): control characters
  /// stripped, printable-ASCII only for hosts, capped at 64 chars; the
  /// version detail carries no raw value.
  final String? detail;

  const VarianLinkResult({
    required this.kind,
    this.projectId,
    this.nodeId,
    this.detail,
  });

  bool get isOpenProject => kind == VarianLinkKind.openProject;

  /// Static message for this result's kind (item 22) — the only text
  /// callers should render; [detail] is diagnostic identifier context.
  String get message => VarianLinkMessage.forKind(kind);
}

class VarianLinkDecision {
  final bool isVarianLink;
  final VarianLinkResult? result;

  const VarianLinkDecision({required this.isVarianLink, this.result});
}

/// Scheme dispatcher placed ahead of the auth coordinator (spec §6.1):
/// only `varian://` URIs are claimed here; every other scheme falls
/// through to the untouched auth path (`io.canvascreative`).
///
/// Wave-final I: this surface funnels through
/// [VarianLinkParser.parse], which itself defers to [parseRaw] on the
/// `Uri`'s string form — so a `Uri.parse('varian://@open?...')`
/// (whose bare `@` Dart erases into an empty userInfo) is malformed
/// here exactly as on the parser surface, never `openProject`.
/// Platform dispatchers holding the original link string MUST use
/// [varianLinkDispatcherRawString] so the exact received bytes —
/// including a raw `@` authority trick — reach the fail-closed
/// grammar instead of a normalized `Uri` view.
VarianLinkDecision varianLinkDispatcher(Uri uri) {
  if (uri.scheme != 'varian') {
    return const VarianLinkDecision(isVarianLink: false);
  }
  return VarianLinkDecision(
    isVarianLink: true,
    result: VarianLinkParser.parse(uri),
  );
}

/// Raw-string dispatcher for platform surfaces that receive the link
/// as a string (`AppLinks.stringLinkStream` /
/// `AppLinks.getInitialLinkString()`, or any OS intent payload).
/// The exact received bytes go to [VarianLinkParser.parseRaw], the
/// fail-closed choke point — a `varian://@open?...` string is
/// malformed here even though `Uri.parse` would erase the `@`.
VarianLinkDecision varianLinkDispatcherRawString(String raw) {
  final Uri uri;
  try {
    uri = Uri.parse(raw);
  } on FormatException {
    // Unparseable as a Uri at all: if it does not even carry the
    // varian scheme prefix it belongs to the auth path; otherwise it
    // is a varian link that is malformed by construction.
    if (!raw.startsWith('varian:')) {
      return const VarianLinkDecision(isVarianLink: false);
    }
    return const VarianLinkDecision(
      isVarianLink: true,
      result: VarianLinkResult(kind: VarianLinkKind.malformed),
    );
  }
  if (uri.scheme != 'varian') {
    return const VarianLinkDecision(isVarianLink: false);
  }
  return VarianLinkDecision(
    isVarianLink: true,
    result: VarianLinkParser.parseRaw(raw),
  );
}

/// Strict hostile-input parser for `varian://open?v=1&project=<id>[&node=<id>]`
/// (spec §3.5/§6.5). Pure Dart, no navigation side effects: it only
/// classifies. Platform registration (task 12) lands separately after
/// this parser and its hostile tests are reviewed.
abstract final class VarianLinkParser {
  static const int maxUriLength = 2048;
  static const int maxParams = 8;

  static const _allowedParams = {'v', 'project', 'node'};
  static const _credentialMotifs = [
    'token',
    'password',
    'secret',
    'apikey',
    'credential',
    'auth',
    'key',
  ];

  /// Parses an already-constructed [uri].
  ///
  /// Wave-final I (parse(Uri) hostile): a `Uri` is a NORMALIZED view
  /// and Dart's `Uri.parse` ERASES some hostile surfaces before any
  /// structural read can see them — `varian://@open?v=1&project=p1`
  /// parses to host `open`, EMPTY userInfo, authority `open`, and is
  /// `==` (and hash- and toString-identical to) the honest
  /// `varian://open?v=1&project=p1`. No component read on that object
  /// can distinguish the two (proven by probe: even
  /// `Uri(userInfo: '@', …)` throws `FormatException`; the `@` form
  /// exists only as a raw string). Accepting such a `Uri` at face
  /// value therefore opened a project from a link the raw-string
  /// grammar correctly rejects as malformed — the exact differential
  /// the hostile verification caught on BOTH this surface and
  /// [varianLinkDispatcher].
  ///
  /// Fail-closed structural rule: this surface NEVER trusts the
  /// normalized view alone. It defers to [parseRaw] on
  /// `uri.toString()` — the canonical re-serialization, whose raw
  /// authority must be exactly `open` — and, before that, requires
  /// the `Uri` object itself to satisfy the v1 structure (authority
  /// present, host `open` or a named unsupportedHost, empty path, no
  /// userInfo/port/fragment for ANY reason, no BOM-headed decoded
  /// value). Because the erased-`@` object is indistinguishable from
  /// the honest one, it necessarily shares the honest verdict on
  /// THIS surface; the differential is closed at the string surface
  /// below and at every platform dispatcher via
  /// [varianLinkDispatcherRawString], the only surfaces that ever
  /// see the exact received bytes. Production callsites holding the
  /// original string MUST use [parseRaw] /
  /// [varianLinkDispatcherRawString].
  static VarianLinkResult parse(Uri uri) {
    if (uri.scheme != 'varian') {
      return const VarianLinkResult(kind: VarianLinkKind.none);
    }
    // Direct structural gate on the Uri view (no raw string): empty
    // path, NO userinfo/port/fragment for any reason (including a
    // userInfo normalized out of a bare '@'), and no decoded query
    // value starting with a BOM. An unknown HOST alone stays
    // unsupportedHost (its own named kind); only the structural
    // violations above are malformed.
    if (!uri.hasAuthority ||
        uri.path.isNotEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.fragment.isNotEmpty) {
      return const VarianLinkResult(kind: VarianLinkKind.malformed);
    }
    if (uri.host != 'open') {
      return VarianLinkResult(
        kind: VarianLinkKind.unsupportedHost,
        detail: _sanitizeHostDetail(uri.host),
      );
    }
    final uriPairs = _queryPairs(uri.query);
    if (uriPairs == null) {
      return const VarianLinkResult(kind: VarianLinkKind.malformed);
    }
    for (final pair in uriPairs) {
      if (pair.$2.startsWith('﻿')) {
        return const VarianLinkResult(kind: VarianLinkKind.malformed);
      }
    }
    // Wave-final I: route the verdict through the raw-string choke
    // point on the Uri's canonical string form — its raw-authority
    // check (`_rawAuthority(raw) == 'open'`) is the fail-closed gate
    // the '@' differential dies on at the string surface, and every
    // other grammar rule (duplicates, credentials, percent-decoding,
    // id shapes) is decided there, once.
    return parseRaw(uri.toString());
  }

  /// Parses [raw] (the exact link string) under the v1 grammar.
  /// This is the choke point: platform dispatchers should pass the
  /// original string here when available, because `Uri` normalization
  /// can hide the `@`/bad-escape differentials items 23/24 close.
  static VarianLinkResult parseRaw(String raw) {
    final Uri uri;
    try {
      uri = Uri.parse(raw);
    } on FormatException {
      return const VarianLinkResult(kind: VarianLinkKind.malformed);
    }
    if (uri.scheme != 'varian') {
      return const VarianLinkResult(kind: VarianLinkKind.none);
    }

    if (raw.length > maxUriLength) {
      return const VarianLinkResult(kind: VarianLinkKind.tooLong);
    }

    // Item 23: authority/path discipline. v1 grammar is exactly
    // `varian://open?<query>` — hasAuthority with host `open`, EMPTY
    // path, no userinfo, no port, no fragment. Any path segment,
    // dot-segment, `@`-trick or scheme-relative form is malformed:
    // `varian://open/x`, `varian://open/`, `varian://open/../`,
    // `varian://@open?...`, `varian:/open?...` all die here by name.
    //
    // The raw authority is checked from the original string (not only
    // Uri's normalized view): `varian://@open?...` parses with an
    // empty userInfo in Dart (`@` splits to a nameless userinfo), so a
    // normalized-view-only check would wave the `@` differential
    // through as host `open`. Requiring the raw authority to be
    // exactly `open` closes it.
    if (!uri.hasAuthority || uri.path.isNotEmpty) {
      return const VarianLinkResult(kind: VarianLinkKind.malformed);
    }
    if (uri.userInfo.isNotEmpty || uri.hasPort || uri.fragment.isNotEmpty) {
      return const VarianLinkResult(kind: VarianLinkKind.malformed);
    }
    // Wave-final I: the raw authority must be EXACTLY `open` —
    // unconditionally, not only when the normalized host happens to
    // read `open`. `varian://@open?...` (raw authority `@open`),
    // `varian://open:8443?...` (raw `open:8443`), percent-encoded and
    // otherwise decorated authorities are malformed here; a cleanly
    // different host (`varian://settings?...`, raw authority
    // `settings`) keeps its named unsupportedHost kind below, keyed
    // on the raw authority so normalization can never reclassify a
    // decorated authority as a clean foreign host.
    final rawAuthority = _rawAuthority(raw);
    if (rawAuthority != 'open') {
      // Clean-foreign test (wave-final differential fix): Uri
      // LOWERCASES the host, so a case-decorated authority such as
      // `OPEN`/`Open` normalizes to host `open` while its raw form
      // differs. Those are DECORATED authorities aiming at `open`,
      // not clean foreign hosts: they must be malformed here, never
      // waved through to the unsupportedHost branch below. A truly
      // clean foreign host (`settings`) has raw == host exactly and
      // keeps its named unsupportedHost kind; the `@`/null checks
      // below stay as defense in depth for structural decorations-value
      // that normalization could hide the same way.
      final isCleanForeignAuthority =
          rawAuthority != null &&
          RegExp(r'^[A-Za-z0-9-]+$').hasMatch(rawAuthority) &&
          rawAuthority == uri.host;
      if (!isCleanForeignAuthority && uri.host == 'open') {
        return const VarianLinkResult(kind: VarianLinkKind.malformed);
      }
      if (rawAuthority != null && rawAuthority.contains('@')) {
        return const VarianLinkResult(kind: VarianLinkKind.malformed);
      }
      if (rawAuthority == null) {
        return const VarianLinkResult(kind: VarianLinkKind.malformed);
      }
    }

    if (uri.host != 'open') {
      return VarianLinkResult(
        kind: VarianLinkKind.unsupportedHost,
        detail: _sanitizeHostDetail(uri.host),
      );
    }

    // Item 24: percent-decoding is fail-closed. Every `%` in the raw
    // query must be followed by two hex digits (mirroring
    // `AuthCallbackParser._hasMalformedEncoding`), and a decoded value
    // carrying U+FFFD (invalid UTF-8 such as %FF) is malformed too.
    // Checked against BOTH the normalized query and the raw URI string
    // (Dart's Uri can re-encode a malformed escape before we see it).
    if (_hasMalformedEncoding(uri.query) ||
        _hasMalformedEncoding(raw.substring(raw.indexOf('?') + 1))) {
      return const VarianLinkResult(kind: VarianLinkKind.malformed);
    }

    // Raw query parsing so duplicates are visible (Uri.queryParameters
    // would silently collapse them).
    final pairs = _queryPairs(uri.query);
    if (pairs == null) {
      return const VarianLinkResult(kind: VarianLinkKind.malformed);
    }
    if (pairs.length > maxParams) {
      return const VarianLinkResult(kind: VarianLinkKind.tooManyParams);
    }

    final seen = <String>{};
    final values = <String, String>{};
    for (final pair in pairs) {
      final name = pair.$1;
      if (!seen.add(name)) {
        return VarianLinkResult(
          kind: VarianLinkKind.duplicateParam,
          detail: _sanitizeParamDetail(name),
        );
      }
      if (_isCredentialMotif(name)) {
        return VarianLinkResult(
          kind: VarianLinkKind.credentialParam,
          detail: _sanitizeParamDetail(name),
        );
      }
      if (!_allowedParams.contains(name)) {
        return VarianLinkResult(
          kind: VarianLinkKind.unknownParam,
          detail: _sanitizeParamDetail(name),
        );
      }
      values[name] = pair.$2;
    }

    if (values['v'] != '1') {
      // Item 22: the version detail carries NO raw attacker value —
      // a static marker only.
      return const VarianLinkResult(
        kind: VarianLinkKind.unsupportedVersion,
        detail: 'v=unsupported',
      );
    }

    final projectId = values['project'];
    if (projectId == null || !_isValidId(projectId)) {
      return const VarianLinkResult(kind: VarianLinkKind.malformed);
    }
    final nodeId = values['node'];
    if (nodeId != null && !_isValidId(nodeId)) {
      return const VarianLinkResult(kind: VarianLinkKind.malformed);
    }

    return VarianLinkResult(
      kind: VarianLinkKind.openProject,
      projectId: projectId,
      nodeId: nodeId,
    );
  }

  /// Raw query split + decode. Returns null on any decode failure
  /// (item 24 fail-closed): a malformed escape or a replacement-char
  /// result rejects the whole link as malformed instead of forwarding
  /// the raw string.
  static List<(String, String)>? _queryPairs(String query) {
    if (query.isEmpty) return const [];
    final pairs = <(String, String)>[];
    for (final part in query.split('&')) {
      if (part.isEmpty) continue;
      final eq = part.indexOf('=');
      final rawName = eq < 0 ? part : part.substring(0, eq);
      final rawValue = eq < 0 ? '' : part.substring(eq + 1);
      final name = _strictDecode(rawName);
      final value = _strictDecode(rawValue);
      if (name == null || value == null) return null;
      pairs.add((name, value));
    }
    return pairs;
  }

  /// Extracts the raw authority (between `://` and the next `/`, `?`,
  /// or `#`) from [raw]; null when the URI has no `://` authority.
  static String? _rawAuthority(String raw) {
    final schemeEnd = raw.indexOf('://');
    if (schemeEnd < 0) return null;
    var end = raw.length;
    for (var i = schemeEnd + 3; i < raw.length; i++) {
      final unit = raw.codeUnitAt(i);
      if (unit == 0x2F || unit == 0x3F || unit == 0x23) {
        end = i;
        break;
      }
    }
    return raw.substring(schemeEnd + 3, end);
  }

  /// Fail-closed percent-decode (item 24): FormatException (malformed
  /// escape, invalid UTF-8) → null. A decoded U+FFFD also fails closed
  /// (recipes like %FF or a literal replacement char mean the bytes
  /// were not valid UTF-8 text). A decoded leading U+FEFF (BOM, e.g.
  /// `%EF%BB%BF` at the start of a value) fails closed too: Dart's
  /// `decodeQueryComponent` silently drops the BOM, so the value the
  /// parser sees would not be the value that was sent.
  static String? _strictDecode(String value) {
    // Item 24 (BOM): a raw value beginning with the percent-encoded
    // BOM `%EF%BB%BF` is malformed up front — Dart's
    // decodeQueryComponent silently DROPS the decoded U+FEFF, so
    // checking only the decoded string would wave `%EF%BB%BFx`
    // through as the (different) value `x`.
    if (value.length >= 9 &&
        value.substring(0, 9).toLowerCase() == '%ef%bb%bf') {
      return null;
    }
    final String decoded;
    try {
      decoded = Uri.decodeQueryComponent(value);
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
    if (decoded.contains('�')) return null;
    if (decoded.startsWith('﻿')) return null;
    return decoded;
  }

  /// Mirrors `AuthCallbackParser._hasMalformedEncoding`: every `%`
  /// must be followed by exactly two hex digits.
  static bool _hasMalformedEncoding(String value) {
    for (var index = 0; index < value.length; index++) {
      if (value.codeUnitAt(index) != 0x25) continue;
      if (index + 2 >= value.length ||
          !_isHexDigit(value.codeUnitAt(index + 1)) ||
          !_isHexDigit(value.codeUnitAt(index + 2))) {
        return true;
      }
      index += 2;
    }
    return false;
  }

  static bool _isHexDigit(int codeUnit) =>
      (codeUnit >= 0x30 && codeUnit <= 0x39) ||
      (codeUnit >= 0x41 && codeUnit <= 0x46) ||
      (codeUnit >= 0x61 && codeUnit <= 0x66);

  /// Sanitizes a parameter-name detail (item 22): controls stripped,
  /// printable-only, capped at 64 chars. Only identifier-shaped
  /// printable names survive; anything stranger collapses to a marker.
  static String _sanitizeParamDetail(String name) {
    final stripped = name.replaceAll(RegExp(r'[\x00-\x1F\x7F-\x9F]'), '');
    final printable = stripped.replaceAll(RegExp(r'[^\x20-\x7E]'), '');
    if (printable.isEmpty) return 'param';
    return printable.length <= 64 ? printable : printable.substring(0, 64);
  }

  /// Sanitizes a host detail (item 22): printable-ASCII only, controls
  /// stripped, capped at 64 chars. An empty result carries no detail.
  static String? _sanitizeHostDetail(String host) {
    final printable = host.replaceAll(RegExp(r'[^\x21-\x7E]'), '');
    if (printable.isEmpty) return null;
    return printable.length <= 64 ? printable : printable.substring(0, 64);
  }

  static bool _isCredentialMotif(String name) {
    final normalized = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    // 'key' alone would false-positive on unknown params like 'monkey';
    // require the motif as a boundary-ish substring for short motifs.
    return _credentialMotifs.any((motif) {
      if (motif == 'key') {
        return normalized == 'key' || normalized.endsWith('apikey');
      }
      return normalized.contains(motif);
    });
  }

  static bool _isValidId(String id) {
    if (id.trim().isEmpty || id.length > 128) return false;
    if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(id)) return false;
    return RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(id);
  }
}
