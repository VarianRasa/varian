import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as web;

const supportsPlatformVideoFrameThumbnail = true;

Future<Uint8List?> createPlatformVideoFrameThumbnail({
  required String sourceKey,
  Uint8List? sourceBytes,
  String? sourceFileName,
  int positionMs = 0,
  int maxDimension = 320,
}) async {
  String? blobUrl;
  String? targetUrl;
  if (sourceBytes != null && sourceBytes.isNotEmpty) {
    final blob = web.Blob(
      [sourceBytes.toJS].toJS,
      web.BlobPropertyBag(type: _mimeType(sourceFileName, sourceKey)),
    );
    blobUrl = web.URL.createObjectURL(blob);
    targetUrl = blobUrl;
  } else {
    final trimmed = sourceKey.trim();
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('blob:')) {
      targetUrl = trimmed;
    }
  }
  if (targetUrl == null || targetUrl.isEmpty) return null;

  final video = web.HTMLVideoElement()
    ..muted = true
    ..playsInline = true
    ..preload = 'auto';
  if (targetUrl.startsWith('http://') || targetUrl.startsWith('https://')) {
    video.crossOrigin = 'anonymous';
  }

  StreamSubscription<web.Event>? loadedSub;
  StreamSubscription<web.Event>? errorSub;
  StreamSubscription<web.Event>? seekedSub;
  try {
    final loaded = Completer<bool>();
    loadedSub = video.onLoadedData.listen((_) {
      if (!loaded.isCompleted) loaded.complete(true);
    });
    errorSub = video.onError.listen((_) {
      if (!loaded.isCompleted) loaded.complete(false);
    });
    video.src = targetUrl;
    video.load();

    final ok = await loaded.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => false,
    );
    if (!ok || video.videoWidth <= 0 || video.videoHeight <= 0) return null;

    final duration = video.duration;
    final seekTarget = positionMs > 0
        ? positionMs / 1000.0
        : (duration.isFinite && duration > 0.2
              ? math.min(0.15, duration * 0.1)
              : 0.0);
    if (seekTarget > 0.01 && (!duration.isFinite || seekTarget < duration)) {
      final seeked = Completer<void>();
      seekedSub = video.onSeeked.listen((_) {
        if (!seeked.isCompleted) seeked.complete();
      });
      video.currentTime = seekTarget;
      await seeked.future.timeout(
        const Duration(milliseconds: 1500),
        onTimeout: () {},
      );
    }

    final width = video.videoWidth;
    final height = video.videoHeight;
    if (width <= 0 || height <= 0) return null;
    final longest = math.max(width, height);
    final scale = maxDimension > 0 && longest > maxDimension
        ? maxDimension / longest
        : 1.0;
    final targetWidth = math.max(1, (width * scale).round());
    final targetHeight = math.max(1, (height * scale).round());
    final canvas = web.HTMLCanvasElement()
      ..width = targetWidth
      ..height = targetHeight;
    final context = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
    if (context == null) return null;
    context.drawImage(
      video,
      0,
      0,
      targetWidth.toDouble(),
      targetHeight.toDouble(),
    );
    final dataUrl = canvas.toDataURL('image/png');
    const prefix = 'data:image/png;base64,';
    if (!dataUrl.startsWith(prefix)) return null;
    final decoded = base64Decode(dataUrl.substring(prefix.length));
    return decoded.isEmpty ? null : decoded;
  } catch (_) {
    return null;
  } finally {
    await seekedSub?.cancel();
    await loadedSub?.cancel();
    await errorSub?.cancel();
    video.pause();
    video.removeAttribute('src');
    video.load();
    if (blobUrl != null) {
      web.URL.revokeObjectURL(blobUrl);
    }
  }
}

String _mimeType(String? sourceFileName, String sourceKey) {
  final raw = (sourceFileName ?? sourceKey).split('?').first.toLowerCase();
  if (raw.endsWith('.webm')) return 'video/webm';
  if (raw.endsWith('.mov')) return 'video/quicktime';
  if (raw.endsWith('.m4v')) return 'video/x-m4v';
  return 'video/mp4';
}
