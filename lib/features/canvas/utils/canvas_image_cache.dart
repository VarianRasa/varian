import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class CanvasImageCache {
  CanvasImageCache._();
  static final CanvasImageCache instance = CanvasImageCache._();

  final Map<String, ui.Image> _cache = {};
  final Set<String> _loadingKeys = {};
  final List<VoidCallback> _listeners = [];

  void addListener(VoidCallback listener) {
    _listeners.add(listener);
  }

  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
  }

  void _notifyRepaint() {
    for (final listener in List<VoidCallback>.from(_listeners)) {
      try {
        listener();
      } catch (_) {}
    }
  }

  ui.Image? getImage(String? key) {
    if (key == null || key.isEmpty) return null;
    return _cache[key];
  }

  void cacheImage(String key, ui.Image img) {
    _cache[key] = img;
    _notifyRepaint();
  }

  /// Decode Uint8List bytes into ui.Image and cache it immediately
  Future<ui.Image?> decodeAndCacheBytes(String key, Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frameInfo = await codec.getNextFrame();
      final image = frameInfo.image;
      _cache[key] = image;
      _notifyRepaint();
      return image;
    } catch (e) {
      debugPrint('[CanvasImageCache] decodeAndCacheBytes error: $e');
      return null;
    }
  }

  /// Request loading and decoding for given source (Local path, Base64 data URI, or Network URL).
  void requestImage({String? localPath, String? url}) {
    final key = localPath != null && localPath.isNotEmpty ? localPath : url;
    if (key == null || key.isEmpty) return;
    if (_cache.containsKey(key) || _loadingKeys.contains(key)) return;

    _loadingKeys.add(key);
    _decodeSource(key, localPath: localPath, url: url)
        .then((img) {
          _loadingKeys.remove(key);
          if (img != null) {
            _cache[key] = img;
            // Also cache against both localPath and url if both exist
            if (localPath != null && localPath.isNotEmpty) {
              _cache[localPath] = img;
            }
            if (url != null && url.isNotEmpty) _cache[url] = img;
            _notifyRepaint();
          }
        })
        .catchError((err) {
          _loadingKeys.remove(key);
          debugPrint('[CanvasImageCache] Error loading image ($key): $err');
        });
  }

  Future<ui.Image?> _decodeSource(
    String key, {
    String? localPath,
    String? url,
  }) async {
    try {
      Uint8List? bytes;

      // 1. Try Base64 data URI
      if (url != null && url.startsWith('data:image')) {
        final commaIdx = url.indexOf(',');
        final base64Content = commaIdx != -1
            ? url.substring(commaIdx + 1)
            : url;
        bytes = base64Decode(base64Content.trim());
      }
      // 2. Try Local File Path
      else if (localPath != null && localPath.isNotEmpty && !kIsWeb) {
        final file = File(localPath);
        if (await file.exists()) {
          bytes = await file.readAsBytes();
        }
      }
      // 3. Try Remote HTTP/HTTPS URL
      else if (url != null &&
          (url.startsWith('http://') || url.startsWith('https://'))) {
        final res = await http.get(Uri.parse(url));
        if (res.statusCode == 200) {
          bytes = res.bodyBytes;
        }
      }

      if (bytes != null && bytes.isNotEmpty) {
        final codec = await ui.instantiateImageCodec(bytes);
        final frameInfo = await codec.getNextFrame();
        return frameInfo.image;
      }
    } catch (e) {
      debugPrint('[CanvasImageCache] Decode error: $e');
    }
    return null;
  }

  void clear() {
    _cache.clear();
    _loadingKeys.clear();
  }
}
