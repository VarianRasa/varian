import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'video_export_worker.dart';

/// Browser [VideoExportWorker] powered by `HTMLCanvasElement.captureStream` and
/// `MediaRecorder` with real `Blob.arrayBuffer()` byte materialization.
class WebVideoExportWorker extends VideoExportWorker {
  const WebVideoExportWorker();

  static const _webmMimeCandidates = <String>[
    'video/webm;codecs=vp9,opus',
    'video/webm;codecs=vp9',
    'video/webm;codecs=vp8,opus',
    'video/webm;codecs=vp8',
    'video/webm',
  ];

  static const _mp4MimeCandidates = <String>[
    'video/mp4;codecs=avc1.42E01E,mp4a.40.2',
    'video/mp4;codecs=avc1',
    'video/mp4',
  ];

  static String? _selectSupportedMime(VideoExportFormat format) {
    final candidates = switch (format) {
      VideoExportFormat.webm => _webmMimeCandidates,
      VideoExportFormat.mp4 => _mp4MimeCandidates,
    };
    for (final candidate in candidates) {
      try {
        if (web.MediaRecorder.isTypeSupported(candidate)) {
          return candidate;
        }
      } on Object {
        return null;
      }
    }
    return null;
  }

  @override
  Future<VideoExportCapability> probeCapability({
    String? configuredFfmpegPath,
  }) async {
    final supported = <VideoExportFormat>{};
    final webmMime = _selectSupportedMime(VideoExportFormat.webm);
    if (webmMime != null) supported.add(VideoExportFormat.webm);
    final mp4Mime = _selectSupportedMime(VideoExportFormat.mp4);
    if (mp4Mime != null) supported.add(VideoExportFormat.mp4);

    if (supported.isEmpty) {
      return const VideoExportCapability(
        supportedFormats: <VideoExportFormat>{},
        reason:
            'Browser MediaRecorder video encoding is unavailable. Export GIF or PNG ZIP instead.',
        recommendedFallback: 'gif',
      );
    }

    final preferredMime = webmMime ?? mp4Mime!;
    final reason = supported.contains(VideoExportFormat.mp4)
        ? 'Browser MediaRecorder supports WebM and MP4 video export.'
        : 'Browser MediaRecorder supports WebM video export (MP4 requires Varian Desktop with FFmpeg or GIF fallback).';

    return VideoExportCapability(
      supportedFormats: supported,
      encoderVersion: 'Browser MediaRecorder ($preferredMime)',
      reason: reason,
    );
  }

  @override
  Future<VideoExportResult> exportVideo(VideoExportRequest request) async {
    if (request.frameCount <= 0 ||
        request.fps <= 0 ||
        request.width <= 0 ||
        request.height <= 0) {
      return VideoExportResult.failure(
        format: request.format,
        errorMessage:
            'Video export requires positive dimensions, FPS, and frame count.',
        recommendedFallback: 'gif',
      );
    }

    if (request.isCancelled?.call() == true) {
      return VideoExportResult.cancelled(format: request.format);
    }

    final selectedMime = _selectSupportedMime(request.format);
    if (selectedMime == null) {
      return VideoExportResult.unavailable(
        format: request.format,
        errorMessage:
            '${request.format.label} is not supported by this browser\'s MediaRecorder. Export WebM or GIF instead.',
        recommendedFallback: 'gif',
      );
    }

    final width = clampEvenDimension(request.width);
    final height = clampEvenDimension(request.height);
    final canvas = web.HTMLCanvasElement()
      ..width = width
      ..height = height;
    final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
    if (ctx == null) {
      return VideoExportResult.failure(
        format: request.format,
        errorMessage:
            'Could not initialize 2D canvas context for video export.',
        recommendedFallback: 'gif',
      );
    }

    final videoStream = canvas.captureStream(request.fps);
    final combinedStream = web.MediaStream();
    for (final track in videoStream.getVideoTracks().toDart) {
      combinedStream.addTrack(track);
    }

    web.AudioContext? audioContext;
    web.AudioBufferSourceNode? audioSource;
    web.MediaRecorder? recorder;
    final chunks = <web.Blob>[];
    final stopCompleter = Completer<void>();
    String? recorderError;

    try {
      final audioBytes = request.audioBytes;
      if (audioBytes != null && audioBytes.isNotEmpty) {
        audioContext = web.AudioContext();
        final audioCopy = Uint8List.fromList(audioBytes);
        final decoded = await audioContext
            .decodeAudioData(audioCopy.buffer.toJS)
            .toDart;
        final destination = audioContext.createMediaStreamDestination();
        audioSource = audioContext.createBufferSource();
        audioSource.buffer = decoded;
        audioSource.connect(destination);
        for (final track in destination.stream.getAudioTracks().toDart) {
          combinedStream.addTrack(track);
        }
      }

      recorder = web.MediaRecorder(
        combinedStream,
        web.MediaRecorderOptions(mimeType: selectedMime),
      );
      recorder.ondataavailable = (web.Event evt) {
        final blobEvt = evt as web.BlobEvent;
        final data = blobEvt.data;
        if (data.size > 0) chunks.add(data);
      }.toJS;
      recorder.onerror = (web.Event _) {
        recorderError = 'Browser MediaRecorder failed while encoding video.';
        if (!stopCompleter.isCompleted) {
          stopCompleter.complete();
        }
      }.toJS;
      recorder.onstop = (web.Event _) {
        if (!stopCompleter.isCompleted) {
          stopCompleter.complete();
        }
      }.toJS;

      request.onProgress?.call(0.05, 'Starting browser video recorder');
      recorder.start(250);
      audioSource?.start(0);

      final frameDelayMs = (1000 / request.fps).round().clamp(1, 1000);
      var renderedFrames = 0;

      for (var index = 0; index < request.frameCount; index++) {
        if (request.isCancelled?.call() == true) {
          _stopSafely(recorder, audioSource);
          return VideoExportResult.cancelled(
            format: request.format,
            frameCount: renderedFrames,
            durationMs: _durationForFrames(renderedFrames, request.fps),
          );
        }

        final pngBytes = await request.renderFramePng(index);
        if (request.isCancelled?.call() == true) {
          _stopSafely(recorder, audioSource);
          return VideoExportResult.cancelled(
            format: request.format,
            frameCount: renderedFrames,
            durationMs: _durationForFrames(renderedFrames, request.fps),
          );
        }
        if (pngBytes.isEmpty) {
          _stopSafely(recorder, audioSource);
          return VideoExportResult.failure(
            format: request.format,
            frameCount: renderedFrames,
            durationMs: _durationForFrames(renderedFrames, request.fps),
            errorMessage: 'Rendered frame $index was empty.',
            recommendedFallback: 'gif',
          );
        }

        final frameBlob = web.Blob(
          [pngBytes.toJS].toJS,
          web.BlobPropertyBag(type: 'image/png'),
        );
        final bitmap = await web.window.createImageBitmap(frameBlob).toDart;
        try {
          ctx.clearRect(0, 0, width, height);
          ctx.drawImage(bitmap, 0, 0, width, height);
        } finally {
          bitmap.close();
        }

        renderedFrames = index + 1;
        final progress = 0.05 + (renderedFrames / request.frameCount) * 0.80;
        request.onProgress?.call(
          progress.clamp(0.0, 0.85),
          'Encoding frame $renderedFrames of ${request.frameCount}',
        );

        await Future<void>.delayed(Duration(milliseconds: frameDelayMs));
      }

      request.onProgress?.call(0.90, 'Finalizing ${request.format.label}');
      _stopSafely(recorder, audioSource);
      await stopCompleter.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () {},
      );

      if (recorderError != null) {
        return VideoExportResult.failure(
          format: request.format,
          frameCount: renderedFrames,
          durationMs: _durationForFrames(renderedFrames, request.fps),
          errorMessage: recorderError!,
          recommendedFallback: 'gif',
        );
      }

      if (chunks.isEmpty) {
        return VideoExportResult.failure(
          format: request.format,
          frameCount: renderedFrames,
          durationMs: _durationForFrames(renderedFrames, request.fps),
          errorMessage: 'Browser MediaRecorder produced no video data.',
          recommendedFallback: 'gif',
        );
      }

      final outputBlob = web.Blob(
        chunks.toJS,
        web.BlobPropertyBag(type: request.format.mimeType),
      );
      final arrayBuffer = await outputBlob.arrayBuffer().toDart;
      final bytes = Uint8List.fromList(arrayBuffer.toDart.asUint8List());
      if (bytes.isEmpty) {
        return VideoExportResult.failure(
          format: request.format,
          frameCount: renderedFrames,
          durationMs: _durationForFrames(renderedFrames, request.fps),
          errorMessage: 'Browser MediaRecorder produced an empty video file.',
          recommendedFallback: 'gif',
        );
      }

      request.onProgress?.call(1.0, 'Video export complete');
      return VideoExportResult.success(
        bytes: bytes,
        format: request.format,
        frameCount: renderedFrames,
        durationMs: _durationForFrames(renderedFrames, request.fps),
      );
    } on Object catch (error) {
      _stopSafely(recorder, audioSource);
      return VideoExportResult.failure(
        format: request.format,
        errorMessage: 'Browser video export failed: $error',
        recommendedFallback: 'gif',
      );
    } finally {
      for (final track in combinedStream.getVideoTracks().toDart) {
        try {
          track.stop();
        } catch (_) {}
      }
      for (final track in combinedStream.getAudioTracks().toDart) {
        try {
          track.stop();
        } catch (_) {}
      }
      if (audioContext != null) {
        try {
          await audioContext.close().toDart;
        } catch (_) {}
      }
    }
  }

  static void _stopSafely(
    web.MediaRecorder? recorder,
    web.AudioBufferSourceNode? audioSource,
  ) {
    try {
      audioSource?.stop();
    } catch (_) {}
    try {
      if (recorder != null && recorder.state != 'inactive') {
        recorder.stop();
      }
    } catch (_) {}
  }

  static int _durationForFrames(int frameCount, int fps) =>
      fps > 0 && frameCount > 0 ? ((frameCount / fps) * 1000).round() : 0;
}

VideoExportWorker createPlatformVideoExportWorker({
  String? configuredFfmpegPath,
}) => const WebVideoExportWorker();
