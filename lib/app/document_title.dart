/// Browser tab / app-switcher title resolution.
///
/// Pure and platform-free (like [web_host.dart]'s pure half) so it can be
/// unit-tested on the VM. Flutter's `WidgetsApp` turns the generated title
/// into `document.title` on web automatically; this file only decides
/// *what* that title should be for the current route.
library;

/// Title shown when no workspace/project name applies on the apex host.
const String defaultDocumentTitle = 'Varian';

/// Title shown when serving from the Plus landing host (`plus-varian.pages.dev`
/// or `plus.*`) so its browser tab never collides with the apex canvas host.
const String plusDocumentTitle = 'Varian Plus';

/// Separator between the workspace name and the app name.
const String documentTitleSeparator = ' — ';

/// Maximum workspace-name length kept in the title. Matches the boot
/// snapshot title cap so user-controlled names stay bounded everywhere.
const int maxDocumentTitleNameLength = 120;

/// Resolves the document title for [uri].
///
/// Name resolution by path segments:
/// - `/` on the apex host and `/canvas/save` (guest workspace canvas) ->
///   [activeWorkspaceName]. `/` on [isPlusHost] renders the landing surface,
///   so it resolves directly to [plusDocumentTitle].
/// - `/project/:id` and `/share/:id` -> `projectNamesById[id]` with fallback
///   to [activeWorkspaceName].
/// - `/meeting/...` and `/notes/canvas` -> the `projectId` query parameter
///   looked up in [projectNamesById] (both routes carry it as a query).
/// - other `/notes` routes -> [activeNoteName] (the active notes tab).
/// - everything else (`/plus`, `/library`, `/docs`, `/auth`, ...) has no
///   workspace name and falls back to the host app title
///   ([plusDocumentTitle] when [isPlusHost] is true, otherwise
///   [defaultDocumentTitle]).
String documentTitleFor({
  required Uri uri,
  required Map<String, String> projectNamesById,
  String? activeNoteName,
  String? activeWorkspaceName,
  bool isPlusHost = false,
}) {
  final appTitle = isPlusHost ? plusDocumentTitle : defaultDocumentTitle;
  final sanitized = _sanitizeName(
    _resolveName(
      uri,
      projectNamesById,
      activeNoteName,
      activeWorkspaceName,
      isPlusHost: isPlusHost,
    ),
  );
  if (sanitized == null || sanitized.isEmpty || sanitized == appTitle) {
    return appTitle;
  }
  return '$sanitized$documentTitleSeparator$appTitle';
}

String? _resolveName(
  Uri uri,
  Map<String, String> projectNamesById,
  String? activeNoteName,
  String? activeWorkspaceName, {
  required bool isPlusHost,
}) {
  final segments = uri.pathSegments;
  if (segments.isEmpty) return isPlusHost ? null : activeWorkspaceName;
  return switch (segments.first) {
    'canvas' =>
      segments.length > 1 && segments[1] == 'save' ? activeWorkspaceName : null,
    'project' || 'share' =>
      (segments.length > 1 ? projectNamesById[segments[1]] : null) ??
          activeWorkspaceName,
    'meeting' => _projectNameFromQuery(uri, projectNamesById),
    'notes' =>
      segments.length > 1 && segments[1] == 'canvas'
          ? _projectNameFromQuery(uri, projectNamesById)
          : activeNoteName,
    _ => null,
  };
}

String? _projectNameFromQuery(Uri uri, Map<String, String> projectNamesById) {
  final projectId = uri.queryParameters['projectId'];
  if (projectId == null || projectId.isEmpty) return null;
  return projectNamesById[projectId];
}

/// Trims, collapses whitespace runs (including newlines) to single spaces,
/// and caps the length at [maxDocumentTitleNameLength] runes
/// (surrogate-safe). Names are user-controlled, so they are treated as
/// untrusted bounded text — never markup.
String? _sanitizeName(String? raw) {
  if (raw == null) return null;
  final collapsed = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (collapsed.isEmpty) return null;
  if (collapsed.runes.length <= maxDocumentTitleNameLength) return collapsed;
  return String.fromCharCodes(collapsed.runes.take(maxDocumentTitleNameLength));
}
