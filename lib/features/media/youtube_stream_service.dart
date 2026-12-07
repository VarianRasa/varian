import 'dart:convert';
import 'dart:io' show Platform, Process;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

class YouTubeStreamInfo {
  final String streamUrl;
  final String? title;
  final String? author;
  final Map<String, String> httpHeaders;

  const YouTubeStreamInfo({
    required this.streamUrl,
    this.title,
    this.author,
    this.httpHeaders = const {},
  });
}

/// Resolves a direct playable MP4/HLS stream URL for a YouTube [videoId]
/// using YouTube's InnerTube player endpoint (with `yt-dlp` desktop fallback).
class YouTubeStreamService {
  final http.Client _client;

  YouTubeStreamService({http.Client? client})
    : _client = client ?? http.Client();

  Future<YouTubeStreamInfo?> resolveStream(String videoId) async {
    if (videoId.trim().isEmpty) return null;

    const clients =
        <({String clientId, String userAgent, Map<String, dynamic> context})>[
          (
            clientId: '3',
            userAgent:
                'com.google.android.youtube/19.29.37 (Linux; U; Android 14; en_US) gzip',
            context: {
              'clientName': 'ANDROID',
              'clientVersion': '19.29.37',
              'androidSdkVersion': 34,
              'hl': 'en',
              'gl': 'US',
            },
          ),
          (
            clientId: '5',
            userAgent:
                'com.google.ios.youtube/19.29.1 (iPhone16,2; U; CPU iOS 17_5_1 like Mac OS X;)',
            context: {
              'clientName': 'IOS',
              'clientVersion': '19.29.1',
              'deviceMake': 'Apple',
              'deviceModel': 'iPhone16,2',
              'osName': 'iPhone',
              'osVersion': '17.5.1.21F90',
              'hl': 'en',
              'gl': 'US',
            },
          ),
        ];

    for (final client in clients) {
      try {
        final response = await _client
            .post(
              Uri.parse(
                'https://www.youtube.com/youtubei/v1/player?prettyPrint=false',
              ),
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
                'User-Agent': client.userAgent,
                'X-YouTube-Client-Name': client.clientId,
                'X-YouTube-Client-Version':
                    client.context['clientVersion'] as String,
              },
              body: jsonEncode({
                'videoId': videoId,
                'context': {'client': client.context},
              }),
            )
            .timeout(const Duration(seconds: 10));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          continue;
        }
        final decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic>) continue;
        final info = parsePlayerResponse(
          decoded,
          httpHeaders: {'User-Agent': client.userAgent},
        );
        if (info != null) return info;
      } catch (_) {
        continue;
      }
    }

    if (!kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      final ytDlpUrl = await _resolveWithYtDlp(videoId);
      if (ytDlpUrl != null) {
        return YouTubeStreamInfo(streamUrl: ytDlpUrl);
      }
    }
    return null;
  }

  Future<String?> _resolveWithYtDlp(String videoId) async {
    try {
      final result = await Process.run('yt-dlp', [
        '-g',
        '-f',
        'best[ext=mp4]/best',
        '--no-playlist',
        'https://www.youtube.com/watch?v=$videoId',
      ]).timeout(const Duration(seconds: 12));
      if (result.exitCode != 0) return null;
      final lines = result.stdout
          .toString()
          .split(RegExp(r'\r?\n'))
          .map((l) => l.trim())
          .where((l) => l.startsWith('http'))
          .toList();
      return lines.isEmpty ? null : lines.first;
    } catch (_) {
      return null;
    }
  }

  static YouTubeStreamInfo? parsePlayerResponse(
    Map<String, dynamic> json, {
    Map<String, String> httpHeaders = const {},
  }) {
    final details = json['videoDetails'];
    final title = details is Map<String, dynamic>
        ? details['title'] as String?
        : null;
    final author = details is Map<String, dynamic>
        ? details['author'] as String?
        : null;

    final streaming = json['streamingData'];
    if (streaming is! Map<String, dynamic>) return null;

    final formats = streaming['formats'];
    if (formats is List) {
      String? fallbackUrl;
      String? preferredUrl;
      for (final item in formats) {
        if (item is! Map<String, dynamic>) continue;
        final url = item['url'] as String?;
        if (url == null || url.isEmpty) continue;
        final mime = (item['mimeType'] as String? ?? '').toLowerCase();
        final quality = (item['qualityLabel'] as String? ?? '').toLowerCase();
        fallbackUrl ??= url;
        if (mime.contains('video/mp4')) {
          if (quality.contains('720') || quality.contains('480')) {
            preferredUrl = url;
            break;
          }
          preferredUrl ??= url;
        }
      }
      final chosen = preferredUrl ?? fallbackUrl;
      if (chosen != null) {
        return YouTubeStreamInfo(
          streamUrl: chosen,
          title: title,
          author: author,
          httpHeaders: httpHeaders,
        );
      }
    }

    final hls = streaming['hlsManifestUrl'] as String?;
    if (hls != null && hls.isNotEmpty) {
      return YouTubeStreamInfo(
        streamUrl: hls,
        title: title,
        author: author,
        httpHeaders: httpHeaders,
      );
    }
    return null;
  }
}
