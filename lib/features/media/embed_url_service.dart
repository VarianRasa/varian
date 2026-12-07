import 'package:varian/features/link_card/domain/link_url_policy.dart';

enum EmbedProvider { youtube, vimeo, spotify, googleMaps, figma, website }

class EmbedUrlInfo {
  final EmbedProvider provider;
  final Uri url;
  final Uri launchUrl;
  final String? thumbnailUrl;

  const EmbedUrlInfo({
    required this.provider,
    required this.url,
    required this.launchUrl,
    this.thumbnailUrl,
  });

  String get providerLabel => switch (provider) {
    EmbedProvider.youtube => 'YouTube',
    EmbedProvider.vimeo => 'Vimeo',
    EmbedProvider.spotify => 'Spotify',
    EmbedProvider.googleMaps => 'Google Maps',
    EmbedProvider.figma => 'Figma',
    EmbedProvider.website => 'Website',
  };
}

EmbedUrlInfo parseEmbedUrl(String input) {
  final url = normalizeLinkUrl(input);
  final host = url.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  if (host == 'youtube.com' ||
      host == 'm.youtube.com' ||
      host == 'youtu.be' ||
      host == 'youtube-nocookie.com') {
    final videoId = _youtubeVideoId(url);
    return EmbedUrlInfo(
      provider: EmbedProvider.youtube,
      url: url,
      launchUrl: videoId == null
          ? url
          : Uri.parse('https://www.youtube.com/embed/$videoId?rel=0'),
      thumbnailUrl: videoId == null
          ? null
          : 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg',
    );
  }
  if (host == 'vimeo.com' || host == 'player.vimeo.com') {
    return EmbedUrlInfo(
      provider: EmbedProvider.vimeo,
      url: url,
      launchUrl: _vimeoEmbed(url),
    );
  }
  if (host == 'open.spotify.com') {
    return EmbedUrlInfo(
      provider: EmbedProvider.spotify,
      url: url,
      launchUrl: _spotifyEmbed(url),
    );
  }
  if (host == 'google.com' && url.path.startsWith('/maps') ||
      host == 'maps.google.com') {
    return EmbedUrlInfo(
      provider: EmbedProvider.googleMaps,
      url: url,
      launchUrl: url,
    );
  }
  if (host == 'figma.com' || host == 'www.figma.com') {
    return EmbedUrlInfo(
      provider: EmbedProvider.figma,
      url: url,
      launchUrl: Uri.parse(
        'https://www.figma.com/embed?embed_host=share&url=${Uri.encodeComponent(url.toString())}',
      ),
    );
  }
  return EmbedUrlInfo(
    provider: EmbedProvider.website,
    url: url,
    launchUrl: url,
  );
}

String? _youtubeVideoId(Uri url) => extractYouTubeVideoId(url);

String? extractYouTubeVideoId(Uri url) {
  final host = url.host.toLowerCase();
  if (host.contains('youtu.be')) {
    final seg = url.pathSegments.firstOrNull;
    return (seg != null && seg.isNotEmpty) ? seg : null;
  }
  final v = url.queryParameters['v'];
  if (v != null && v.isNotEmpty) return v;
  if (url.pathSegments.length >= 2) {
    final prefix = url.pathSegments.first;
    if (prefix == 'embed' || prefix == 'shorts' || prefix == 'live') {
      final id = url.pathSegments[1];
      return id.isNotEmpty ? id : null;
    }
  }
  return null;
}

Uri _vimeoEmbed(Uri url) {
  final id = url.pathSegments
      .where((part) => int.tryParse(part) != null)
      .lastOrNull;
  return id == null ? url : Uri.parse('https://player.vimeo.com/video/$id');
}

Uri _spotifyEmbed(Uri url) {
  final segments = url.pathSegments;
  return segments.length >= 2
      ? Uri.parse(
          'https://open.spotify.com/embed/${segments[0]}/${segments[1]}',
        )
      : url;
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
  T? get lastOrNull => isEmpty ? null : last;
}
