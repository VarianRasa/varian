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

/// Typed parse result. Ids are only present on [VarianLinkKind.openProject]
/// and only after pattern validation — raw strings are never forwarded.
class VarianLinkResult {
  final VarianLinkKind kind;
  final String? projectId;
  final String? nodeId;

  /// Offending parameter name (or host/version detail) when relevant.
  final String? detail;

  const VarianLinkResult({
    required this.kind,
    this.projectId,
    this.nodeId,
    this.detail,
  });

  bool get isOpenProject => kind == VarianLinkKind.openProject;
}

class VarianLinkDecision {
  final bool isVarianLink;
  final VarianLinkResult? result;

  const VarianLinkDecision({required this.isVarianLink, this.result});
}

/// Scheme dispatcher placed ahead of the auth coordinator (spec §6.1):
/// only `varian://` URIs are claimed here; every other scheme falls
/// through to the untouched auth path (`io.canvascreative`).
VarianLinkDecision varianLinkDispatcher(Uri uri) {
  if (uri.scheme != 'varian') {
    return const VarianLinkDecision(isVarianLink: false);
  }
  return VarianLinkDecision(
    isVarianLink: true,
    result: VarianLinkParser.parse(uri),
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

  static VarianLinkResult parse(Uri uri) {
    if (uri.scheme != 'varian') {
      return const VarianLinkResult(kind: VarianLinkKind.none);
    }

    final raw = uri.toString();
    if (raw.length > maxUriLength) {
      return const VarianLinkResult(kind: VarianLinkKind.tooLong);
    }

    // No userinfo, port, or fragment in v1.
    if (uri.userInfo.isNotEmpty || uri.hasPort || uri.fragment.isNotEmpty) {
      return const VarianLinkResult(kind: VarianLinkKind.malformed);
    }

    if (uri.host != 'open') {
      return VarianLinkResult(
        kind: VarianLinkKind.unsupportedHost,
        detail: uri.host,
      );
    }

    // Raw query parsing so duplicates are visible (Uri.queryParameters
    // would silently collapse them).
    final pairs = _queryPairs(uri.query);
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
          detail: name,
        );
      }
      if (_isCredentialMotif(name)) {
        return VarianLinkResult(
          kind: VarianLinkKind.credentialParam,
          detail: name,
        );
      }
      if (!_allowedParams.contains(name)) {
        return VarianLinkResult(
          kind: VarianLinkKind.unknownParam,
          detail: name,
        );
      }
      values[name] = pair.$2;
    }

    if (values['v'] != '1') {
      return VarianLinkResult(
        kind: VarianLinkKind.unsupportedVersion,
        detail: 'v=${values['v']}',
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

  static List<(String, String)> _queryPairs(String query) {
    if (query.isEmpty) return const [];
    final pairs = <(String, String)>[];
    for (final part in query.split('&')) {
      if (part.isEmpty) continue;
      final eq = part.indexOf('=');
      final rawName = eq < 0 ? part : part.substring(0, eq);
      final rawValue = eq < 0 ? '' : part.substring(eq + 1);
      pairs.add((_safeDecode(rawName), _safeDecode(rawValue)));
    }
    return pairs;
  }

  static String _safeDecode(String value) {
    try {
      return Uri.decodeQueryComponent(value);
    } on FormatException {
      return value;
    }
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
