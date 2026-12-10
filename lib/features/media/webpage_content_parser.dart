import 'package:varian/features/link_card/data/link_preview_parser.dart';

enum WebpageBlockKind { heading, paragraph, listItem, code, link }

class WebpageBlock {
  final WebpageBlockKind kind;
  final String text;
  final Uri? linkUri;

  const WebpageBlock({required this.kind, required this.text, this.linkUri});
}

class ParsedWebpageContent {
  final LinkPreviewMetadata metadata;
  final List<WebpageBlock> blocks;

  const ParsedWebpageContent({required this.metadata, required this.blocks});
}

/// Extracts metadata and readable page blocks (headings, paragraphs, bullets,
/// code blocks, and clickable links) from raw HTML for in-card website preview.
ParsedWebpageContent parseWebpageContent({
  required String html,
  required Uri finalUri,
}) {
  final metadata = parseLinkPreviewHtml(html: html, finalUri: finalUri);
  final stripped = html
      .replaceAll(
        RegExp(
          r'<(script|style|noscript|svg|template)\b[^>]*>[\s\S]*?</\1>',
          caseSensitive: false,
        ),
        ' ',
      )
      .replaceAll(RegExp(r'<!--[\s\S]*?-->'), ' ');

  final blocks = <WebpageBlock>[];
  final seen = <String>{};
  final blockPattern = RegExp(
    r'<(h[1-3]|p|li|pre|blockquote)\b[^>]*>([\s\S]*?)</\1>|<a\b([^>]*)>([\s\S]*?)</a>',
    caseSensitive: false,
  );

  for (final match in blockPattern.allMatches(stripped)) {
    if (blocks.length >= 60) break;
    final tag = match.group(1)?.toLowerCase();
    if (tag != null) {
      final inner = match.group(2) ?? '';
      final text = _cleanHtmlText(inner);
      if (text.length < 3) continue;
      if (!seen.add(text)) continue;

      final linkMatch = RegExp(
        r'''<a\b[^>]*href\s*=\s*["']([^"']+)["']''',
        caseSensitive: false,
      ).firstMatch(inner);
      Uri? linkUri;
      if (linkMatch != null) {
        linkUri = _resolveHttpUri(finalUri, linkMatch.group(1)!);
      }

      final kind = switch (tag) {
        'h1' || 'h2' || 'h3' => WebpageBlockKind.heading,
        'li' => WebpageBlockKind.listItem,
        'pre' => WebpageBlockKind.code,
        _ => WebpageBlockKind.paragraph,
      };
      blocks.add(WebpageBlock(kind: kind, text: text, linkUri: linkUri));
      continue;
    }

    final attrs = match.group(3) ?? '';
    final inner = match.group(4) ?? '';
    final hrefMatch = RegExp(
      r'''href\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(attrs);
    if (hrefMatch == null) continue;
    final linkUri = _resolveHttpUri(finalUri, hrefMatch.group(1)!);
    if (linkUri == null) continue;
    final text = _cleanHtmlText(inner);
    if (text.length < 3 || text.length > 120) continue;
    if (!seen.add('a:$text:${linkUri.toString()}')) continue;
    blocks.add(
      WebpageBlock(kind: WebpageBlockKind.link, text: text, linkUri: linkUri),
    );
  }

  return ParsedWebpageContent(metadata: metadata, blocks: blocks);
}

Uri? _resolveHttpUri(Uri base, String rawHref) {
  final trimmed = rawHref.trim();
  if (trimmed.isEmpty ||
      trimmed.startsWith('#') ||
      trimmed.toLowerCase().startsWith('javascript:')) {
    return null;
  }
  try {
    final resolved = base.resolve(trimmed);
    if (resolved.scheme == 'http' || resolved.scheme == 'https') {
      return resolved;
    }
  } catch (_) {
    return null;
  }
  return null;
}

String _cleanHtmlText(String raw) {
  return raw
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
