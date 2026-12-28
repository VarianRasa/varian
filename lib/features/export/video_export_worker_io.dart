import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../media/data/media_codec_runtime.dart';
import 'video_export_worker.dart';

typedef VideoExportProcessStarter =
    Future<Process> Function(
      String executable,
      List<String> arguments, {
      String? workingDirectory,
      bool runInShell,
    });

typedef VideoExportCodecProber =
    Future<MediaCodecProbeResult> Function({String? configuredPath});

/// Desktop/IO [VideoExportWorker] backed by system or configured FFmpeg.
class IoVideoExportWorker extends VideoExportWorker {
  final String? defaultConfiguredFfmpegPath;
  final MediaCodecRuntime codecRuntime;
  final VideoExportCodecProber? codecProber;
  final VideoExportProcessStarter processStarter;
  final Duration timeout;
  final Duration pollInterval;
  final Future<Directory> Function()? createTempDirectory;

  const IoVideoExportWorker({
    this.defaultConfiguredFfmpegPath,
    this.codecRuntime = const MediaCodecRuntime(),
    this.codecProber,
    this.processStarter = _defaultProcessStarter,
    this.timeout = const Duration(minutes: 5),
    this.pollInterval = const Duration(milliseconds: 50),
    this.createTempDirectory,
  });

  static const missingFfmpegReason =
      'FFmpeg not found — configure the FFmpeg path in Settings or export GIF / PNG ZIP instead.';

  static Future<Process> _defaultProcessStarter(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    bool runInShell = false,
  }) => Process.start(
    executable,
    arguments,
    workingDirectory: workingDirectory,
    runInShell: runInShell,
  );

  /// Builds deterministic FFmpeg CLI arguments for PNG pipe streaming and
  /// optional audio muxing.
  static List<String> buildFfmpegArguments({
    required int width,
    required int height,
    required int fps,
    required VideoExportFormat format,
    required String outputPath,
    String? audioInputPath,
  }) {
    final evenWidth = clampEvenDimension(width);
    final evenHeight = clampEvenDimension(height);
    final safeFps = fps < 1 ? 1 : fps;
    final hasAudio = audioInputPath != null && audioInputPath.trim().isNotEmpty;

    final args = <String>[
      '-y',
      '-hide_banner',
      '-loglevel',
      'error',
      '-f',
      'image2pipe',
      '-vcodec',
      'png',
      '-framerate',
      '$safeFps',
      '-i',
      'pipe:0',
      if (hasAudio) ...['-i', audioInputPath],
      '-vf',
      'scale=$evenWidth:$evenHeight:flags=lanczos',
    ];

    switch (format) {
      case VideoExportFormat.mp4:
        args.addAll(const [
          '-c:v',
          'libx264',
          '-pix_fmt',
          'yuv420p',
          '-preset',
          'medium',
          '-crf',
          '20',
          '-movflags',
          '+faststart',
        ]);
      case VideoExportFormat.webm:
        args.addAll(const [
          '-c:v',
          'libvpx-vp9',
          '-pix_fmt',
          'yuv420p',
          '-crf',
          '30',
          '-b:v',
          '0',
        ]);
    }

    if (hasAudio) {
      switch (format) {
        case VideoExportFormat.mp4:
          args.addAll(const ['-c:a', 'aac', '-b:a', '192k', '-shortest']);
        case VideoExportFormat.webm:
          args.addAll(const ['-c:a', 'libopus', '-b:a', '128k', '-shortest']);
      }
    } else {
      args.add('-an');
    }

    args.add(outputPath);
    return args;
  }

  @override
  Future<VideoExportCapability> probeCapability({
    String? configuredFfmpegPath,
  }) async {
    final effectivePath = _normalizePath(
      configuredFfmpegPath ?? defaultConfiguredFfmpegPath,
    );
    final probe = await (codecProber != null
        ? codecProber!(configuredPath: effectivePath)
        : codecRuntime.probe(configuredPath: effectivePath));

    if (probe.available &&
        probe.executable != null &&
        probe.executable!.trim().isNotEmpty) {
      final versionLabel = probe.version?.trim();
      return VideoExportCapability(
        supportedFormats: const {VideoExportFormat.mp4, VideoExportFormat.webm},
        encoderVersion: versionLabel == null || versionLabel.isEmpty
            ? null
            : versionLabel,
        resolvedExecutable: probe.executable,
        reason: versionLabel != null && versionLabel.isNotEmpty
            ? 'FFmpeg encoder available ($versionLabel).'
            : 'FFmpeg encoder available at ${probe.executable}.',
      );
    }

    return const VideoExportCapability(
      supportedFormats: <VideoExportFormat>{},
      reason: missingFfmpegReason,
      recommendedFallback: 'gif',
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

    request.onProgress?.call(0.0, 'Checking video encoder');
    final capability = await probeCapability(
      configuredFfmpegPath: request.configuredFfmpegPath,
    );
    if (!capability.supports(request.format) ||
        capability.resolvedExecutable == null) {
      return VideoExportResult.unavailable(
        format: request.format,
        errorMessage: capability.reason,
        recommendedFallback: capability.recommendedFallback ?? 'gif',
      );
    }

    Directory? tempDir;
    Process? process;
    try {
      tempDir = await (createTempDirectory != null
          ? createTempDirectory!()
          : Directory.systemTemp.createTemp('varian-video-export-'));

      String? audioInputPath;
      final audioBytes = request.audioBytes;
      if (audioBytes != null && audioBytes.isNotEmpty) {
        final ext = _audioExtension(request.audioMimeType);
        audioInputPath = '${tempDir.path}${Platform.pathSeparator}audio$ext';
        await File(audioInputPath).writeAsBytes(audioBytes, flush: true);
      }

      final outputPath =
          '${tempDir.path}${Platform.pathSeparator}output.${request.format.extension}';
      final arguments = buildFfmpegArguments(
        width: request.width,
        height: request.height,
        fps: request.fps,
        format: request.format,
        outputPath: outputPath,
        audioInputPath: audioInputPath,
      );

      process = await processStarter(
        capability.resolvedExecutable!,
        arguments,
        workingDirectory: tempDir.path,
        runInShell: false,
      );

      final stderrFuture = process.stderr
          .transform(utf8.decoder)
          .join()
          .catchError((_) => '');
      final stdoutDrain = process.stdout.drain<void>().catchError((_) {});

      var renderedFrames = 0;
      var stdinBroken = false;
      for (var index = 0; index < request.frameCount; index++) {
        if (request.isCancelled?.call() == true) {
          await _terminateProcess(process);
          return VideoExportResult.cancelled(
            format: request.format,
            frameCount: renderedFrames,
            durationMs: _durationForFrames(renderedFrames, request.fps),
          );
        }

        final pngBytes = await request.renderFramePng(index);
        if (request.isCancelled?.call() == true) {
          await _terminateProcess(process);
          return VideoExportResult.cancelled(
            format: request.format,
            frameCount: renderedFrames,
            durationMs: _durationForFrames(renderedFrames, request.fps),
          );
        }

        if (pngBytes.isEmpty) {
          await _terminateProcess(process);
          return VideoExportResult.failure(
            format: request.format,
            frameCount: renderedFrames,
            durationMs: _durationForFrames(renderedFrames, request.fps),
            errorMessage: 'Rendered frame $index was empty.',
            recommendedFallback: 'gif',
          );
        }

        try {
          process.stdin.add(pngBytes);
          await process.stdin.flush();
        } on Object {
          stdinBroken = true;
          break;
        }

        renderedFrames = index + 1;
        final progress = 0.05 + (renderedFrames / request.frameCount) * 0.80;
        request.onProgress?.call(
          progress.clamp(0.0, 0.85),
          'Encoding frame $renderedFrames of ${request.frameCount}',
        );
      }

      if (!stdinBroken) {
        try {
          await process.stdin.close();
        } on Object {
          // Ignore broken pipe while closing; exitCode + stderr report cause.
        }
      }

      request.onProgress?.call(0.90, 'Finalizing ${request.format.label}');

      final deadline = DateTime.now().add(timeout);
      late final int exitCode;
      while (true) {
        final tick = await Future.any<Object?>([
          process.exitCode,
          Future<void>.delayed(pollInterval),
        ]);
        if (tick is int) {
          exitCode = tick;
          break;
        }
        if (request.isCancelled?.call() == true) {
          await _terminateProcess(process);
          return VideoExportResult.cancelled(
            format: request.format,
            frameCount: renderedFrames,
            durationMs: _durationForFrames(renderedFrames, request.fps),
          );
        }
        if (DateTime.now().isAfter(deadline)) {
          await _terminateProcess(process);
          return VideoExportResult.failure(
            format: request.format,
            frameCount: renderedFrames,
            durationMs: _durationForFrames(renderedFrames, request.fps),
            errorMessage: 'FFmpeg video export timed out.',
            recommendedFallback: 'gif',
          );
        }
      }

      await stdoutDrain;
      final stderrText = (await stderrFuture).trim();
      if (exitCode != 0) {
        return VideoExportResult.failure(
          format: request.format,
          frameCount: renderedFrames,
          durationMs: _durationForFrames(renderedFrames, request.fps),
          errorMessage: stderrText.isEmpty
              ? 'FFmpeg exited with status code $exitCode.'
              : stderrText,
          recommendedFallback: 'gif',
        );
      }

      final outputFile = File(outputPath);
      if (!await outputFile.exists()) {
        return VideoExportResult.failure(
          format: request.format,
          frameCount: renderedFrames,
          durationMs: _durationForFrames(renderedFrames, request.fps),
          errorMessage: 'FFmpeg completed without producing an output file.',
          recommendedFallback: 'gif',
        );
      }
      final encodedBytes = await outputFile.readAsBytes();
      if (encodedBytes.isEmpty) {
        return VideoExportResult.failure(
          format: request.format,
          frameCount: renderedFrames,
          durationMs: _durationForFrames(renderedFrames, request.fps),
          errorMessage: 'FFmpeg produced an empty video file.',
          recommendedFallback: 'gif',
        );
      }

      request.onProgress?.call(1.0, 'Video export complete');
      return VideoExportResult.success(
        bytes: encodedBytes,
        format: request.format,
        frameCount: renderedFrames,
        durationMs: _durationForFrames(renderedFrames, request.fps),
      );
    } on ProcessException catch (error) {
      return VideoExportResult.unavailable(
        format: request.format,
        errorMessage:
            'Could not launch FFmpeg (${error.message}). Configure the FFmpeg path in Settings or export GIF / PNG ZIP instead.',
        recommendedFallback: 'gif',
      );
    } on Object catch (error) {
      if (process != null) {
        await _terminateProcess(process);
      }
      return VideoExportResult.failure(
        format: request.format,
        errorMessage: 'Video export failed: $error',
        recommendedFallback: 'gif',
      );
    } finally {
      if (tempDir != null) {
        try {
          await tempDir.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  Future<void> _terminateProcess(Process process) async {
    try {
      process.kill(ProcessSignal.sigterm);
    } catch (_) {}
    try {
      await process.stdin.close().timeout(const Duration(milliseconds: 250));
    } catch (_) {}
    try {
      await process.exitCode.timeout(const Duration(seconds: 2));
    } catch (_) {
      try {
        process.kill(ProcessSignal.sigkill);
      } catch (_) {}
    }
  }

  static int _durationForFrames(int frameCount, int fps) =>
      fps > 0 && frameCount > 0 ? ((frameCount / fps) * 1000).round() : 0;

  static String? _normalizePath(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  static String _audioExtension(String? mimeType) {
    final normalized = mimeType?.trim().toLowerCase() ?? '';
    return switch (normalized) {
      'audio/wav' || 'audio/x-wav' || 'audio/wave' => '.wav',
      'audio/mpeg' || 'audio/mp3' => '.mp3',
      'audio/webm' => '.webm',
      'audio/ogg' => '.ogg',
      'audio/aac' || 'audio/mp4' || 'audio/m4a' => '.m4a',
      _ => '.wav',
    };
  }
}

VideoExportWorker createPlatformVideoExportWorker({
  String? configuredFfmpegPath,
}) => IoVideoExportWorker(defaultConfiguredFfmpegPath: configuredFfmpegPath);
