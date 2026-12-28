import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/export/export_capabilities.dart';
import 'package:varian/features/export/export_presets.dart';
import 'package:varian/features/export/video_export_worker.dart';
import 'package:varian/features/export/video_export_worker_io.dart';
import 'package:varian/features/export/video_export_worker_stub.dart';
import 'package:varian/features/media/data/media_codec_runtime.dart';
import 'package:varian/features/settings/domain/settings_models.dart';
import 'package:varian/features/settings/presentation/settings_screen.dart';
import 'package:varian/features/settings/state/settings_controller.dart';

void main() {
  group('clampEvenDimension', () {
    test('clamps odd dimensions down to even values for yuv420p', () {
      expect(clampEvenDimension(641), 640);
      expect(clampEvenDimension(361), 360);
      expect(clampEvenDimension(1280), 1280);
      expect(clampEvenDimension(720), 720);
      expect(clampEvenDimension(1), 2);
      expect(clampEvenDimension(0), 2);
      expect(clampEvenDimension(-10), 2);
    });
  });

  group('IoVideoExportWorker', () {
    test('clamps odd dimensions to even for yuv420p in FFmpeg args', () {
      final args = IoVideoExportWorker.buildFfmpegArguments(
        width: 641,
        height: 361,
        fps: 24,
        format: VideoExportFormat.mp4,
        outputPath: '/tmp/out.mp4',
      );

      final vfIndex = args.indexOf('-vf');
      expect(vfIndex, greaterThanOrEqualTo(0));
      expect(args[vfIndex + 1], contains('scale=640:360'));
    });

    test('builds MP4 and WebM FFmpeg args with optional audio', () {
      final mp4NoAudio = IoVideoExportWorker.buildFfmpegArguments(
        width: 1280,
        height: 720,
        fps: 30,
        format: VideoExportFormat.mp4,
        outputPath: '/tmp/out.mp4',
      );
      expect(
        mp4NoAudio,
        containsAllInOrder(['-f', 'image2pipe', '-vcodec', 'png']),
      );
      expect(mp4NoAudio, containsAllInOrder(['-framerate', '30']));
      expect(mp4NoAudio, containsAllInOrder(['-c:v', 'libx264']));
      expect(mp4NoAudio, containsAllInOrder(['-pix_fmt', 'yuv420p']));
      expect(mp4NoAudio, containsAllInOrder(['-movflags', '+faststart']));
      expect(mp4NoAudio, contains('-an'));
      expect(mp4NoAudio, isNot(contains('-c:a')));

      final mp4WithAudio = IoVideoExportWorker.buildFfmpegArguments(
        width: 1280,
        height: 720,
        fps: 30,
        format: VideoExportFormat.mp4,
        outputPath: '/tmp/out.mp4',
        audioInputPath: '/tmp/audio.wav',
      );
      expect(mp4WithAudio, containsAllInOrder(['-i', '/tmp/audio.wav']));
      expect(mp4WithAudio, containsAllInOrder(['-c:a', 'aac']));
      expect(mp4WithAudio, contains('-shortest'));
      expect(mp4WithAudio, isNot(contains('-an')));

      final webmWithAudio = IoVideoExportWorker.buildFfmpegArguments(
        width: 641,
        height: 361,
        fps: 24,
        format: VideoExportFormat.webm,
        outputPath: '/tmp/out.webm',
        audioInputPath: '/tmp/audio.ogg',
      );
      expect(webmWithAudio, containsAllInOrder(['-c:v', 'libvpx-vp9']));
      expect(webmWithAudio, containsAllInOrder(['-pix_fmt', 'yuv420p']));
      expect(webmWithAudio, containsAllInOrder(['-c:a', 'libopus']));
      expect(webmWithAudio, contains('-shortest'));
      expect(webmWithAudio, contains('scale=640:360:flags=lanczos'));
    });

    test(
      'streams frames and optional audio to FFmpeg and returns encoded bytes',
      () async {
        late String launchedExecutable;
        late List<String> launchedArgs;
        late Directory createdTempDir;
        final expectedOutputBytes = Uint8List.fromList([0, 0, 0, 24, 102, 116]);
        final fakeFrame = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
        final fakeAudio = Uint8List.fromList([82, 73, 70, 70, 1, 2, 3, 4]);
        late _FakeProcess fakeProcess;

        final worker = IoVideoExportWorker(
          codecProber: ({String? configuredPath}) async =>
              const MediaCodecProbeResult(
                available: true,
                executable: '/usr/bin/ffmpeg',
                version: 'ffmpeg version 7.1',
                source: MediaCodecSource.configured,
                reason: 'ok',
              ),
          createTempDirectory: () async {
            createdTempDir = await Directory.systemTemp.createTemp(
              'varian-video-test-',
            );
            return createdTempDir;
          },
          processStarter:
              (
                String executable,
                List<String> arguments, {
                String? workingDirectory,
                bool runInShell = false,
              }) async {
                launchedExecutable = executable;
                launchedArgs = List<String>.from(arguments);
                final outputPath = arguments.last;
                fakeProcess = _FakeProcess(
                  onStdinClosed: () async {
                    await File(outputPath).writeAsBytes(expectedOutputBytes);
                    fakeProcess.completeExit(0);
                  },
                );
                return fakeProcess;
              },
        );

        final stages = <String>[];
        final result = await worker.exportVideo(
          VideoExportRequest(
            width: 641,
            height: 361,
            fps: 10,
            frameCount: 3,
            format: VideoExportFormat.mp4,
            renderFramePng: (_) async => fakeFrame,
            audioBytes: fakeAudio,
            audioMimeType: 'audio/wav',
            onProgress: (_, stage) => stages.add(stage),
          ),
        );

        expect(result.isSuccess, isTrue);
        expect(result.bytes, equals(expectedOutputBytes));
        expect(result.mimeType, 'video/mp4');
        expect(result.extension, 'mp4');
        expect(result.frameCount, 3);
        expect(result.durationMs, 300);
        expect(launchedExecutable, '/usr/bin/ffmpeg');
        expect(launchedArgs, contains('scale=640:360:flags=lanczos'));
        expect(launchedArgs, contains('-c:a'));
        expect(launchedArgs, contains('aac'));
        expect(fakeProcess.writtenBytes.length, fakeFrame.length * 3);
        expect(stages, isNotEmpty);
        expect(await createdTempDir.exists(), isFalse);
      },
    );

    test('cancellation kills subprocess and returns cancelled', () async {
      late _FakeProcess fakeProcess;
      var cancelled = false;
      var renderedFrames = 0;

      final worker = IoVideoExportWorker(
        codecProber: ({String? configuredPath}) async =>
            const MediaCodecProbeResult(
              available: true,
              executable: '/usr/bin/ffmpeg',
              version: 'ffmpeg version 7.1',
              source: MediaCodecSource.path,
              reason: 'ok',
            ),
        processStarter:
            (
              String executable,
              List<String> arguments, {
              String? workingDirectory,
              bool runInShell = false,
            }) async {
              fakeProcess = _FakeProcess();
              return fakeProcess;
            },
      );

      final result = await worker.exportVideo(
        VideoExportRequest(
          width: 640,
          height: 360,
          fps: 24,
          frameCount: 10,
          format: VideoExportFormat.webm,
          renderFramePng: (index) async {
            renderedFrames++;
            if (index == 2) {
              cancelled = true;
            }
            return Uint8List.fromList([137, 80, 78, 71]);
          },
          isCancelled: () => cancelled,
        ),
      );

      expect(result.cancelled, isTrue);
      expect(result.isSuccess, isFalse);
      expect(fakeProcess.killCount, greaterThanOrEqualTo(1));
      expect(renderedFrames, lessThan(10));
    });

    test(
      'missing FFmpeg returns unavailable with GIF fallback recommendation',
      () async {
        final worker = IoVideoExportWorker(
          codecProber: ({String? configuredPath}) async =>
              const MediaCodecProbeResult(
                available: false,
                reason: 'ffmpeg not found',
              ),
        );

        final capability = await worker.probeCapability();
        expect(capability.isAvailable, isFalse);
        expect(capability.supportedFormats, isEmpty);
        expect(capability.supports(VideoExportFormat.mp4), isFalse);
        expect(capability.supports(VideoExportFormat.webm), isFalse);
        expect(capability.reason, contains('Settings'));
        expect(capability.reason, contains('GIF'));
        expect(capability.recommendedFallback, 'gif');

        final result = await worker.exportVideo(
          VideoExportRequest(
            width: 640,
            height: 360,
            fps: 24,
            frameCount: 2,
            format: VideoExportFormat.mp4,
            renderFramePng: (_) async => Uint8List.fromList([1, 2, 3]),
          ),
        );
        expect(result.unavailable, isTrue);
        expect(result.isSuccess, isFalse);
        expect(result.recommendedFallback, 'gif');
        expect(result.errorMessage, contains('Settings'));
      },
    );

    test(
      'returns structured failure with stderr details when FFmpeg exits non-zero',
      () async {
        late _FakeProcess fakeProcess;
        final worker = IoVideoExportWorker(
          codecProber: ({String? configuredPath}) async =>
              const MediaCodecProbeResult(
                available: true,
                executable: '/usr/bin/ffmpeg',
                version: 'ffmpeg version 7.1',
                source: MediaCodecSource.path,
                reason: 'ok',
              ),
          processStarter:
              (
                String executable,
                List<String> arguments, {
                String? workingDirectory,
                bool runInShell = false,
              }) async {
                fakeProcess = _FakeProcess(
                  stderrText: 'Unknown encoder libx264',
                  onStdinClosed: () async => fakeProcess.completeExit(1),
                );
                return fakeProcess;
              },
        );

        final result = await worker.exportVideo(
          VideoExportRequest(
            width: 640,
            height: 360,
            fps: 24,
            frameCount: 1,
            format: VideoExportFormat.mp4,
            renderFramePng: (_) async => Uint8List.fromList([1, 2, 3]),
          ),
        );

        expect(result.isSuccess, isFalse);
        expect(result.cancelled, isFalse);
        expect(result.unavailable, isFalse);
        expect(result.errorMessage, contains('Unknown encoder libx264'));
        expect(result.recommendedFallback, 'gif');
      },
    );
  });

  group('StubVideoExportWorker & ExportCapabilityRegistry.probeVideo', () {
    test('stub worker reports unavailable with GIF fallback', () async {
      const stub = StubVideoExportWorker();
      final capability = await stub.probeCapability();
      expect(capability.isAvailable, isFalse);
      expect(capability.supportedFormats, isEmpty);
      expect(capability.recommendedFallback, 'gif');

      final result = await stub.exportVideo(
        VideoExportRequest(
          width: 640,
          height: 360,
          fps: 24,
          frameCount: 1,
          format: VideoExportFormat.webm,
          renderFramePng: (_) async => Uint8List(0),
        ),
      );
      expect(result.unavailable, isTrue);
      expect(result.recommendedFallback, 'gif');
    });

    test('ExportCapabilityRegistry.probeVideo reflects worker probe while '
        'preserving static ExportCapabilityRegistry.video', () async {
      expect(ExportCapabilityRegistry.video.isSupported, isFalse);
      expect(
        ExportCapabilityRegistry.forFormat(ExportPresetFormat.video),
        same(ExportCapabilityRegistry.video),
      );

      final supportedWorker = _FakeVideoExportWorker(
        capability: const VideoExportCapability(
          supportedFormats: {VideoExportFormat.mp4, VideoExportFormat.webm},
          encoderVersion: 'ffmpeg 7.1',
          resolvedExecutable: 'C:/ffmpeg/bin/ffmpeg.exe',
          reason: 'FFmpeg ready.',
        ),
      );
      final supported = await ExportCapabilityRegistry.probeVideo(
        worker: supportedWorker,
        configuredFfmpegPath: 'C:/ffmpeg/bin/ffmpeg.exe',
      );
      expect(supported.isSupported, isTrue);
      expect(supported.format, ExportPresetFormat.video);
      expect(supported.reason, 'FFmpeg ready.');
      expect(
        supportedWorker.lastProbedConfiguredPath,
        'C:/ffmpeg/bin/ffmpeg.exe',
      );

      final unavailable = await ExportCapabilityRegistry.probeVideo(
        worker: const StubVideoExportWorker(),
      );
      expect(unavailable.isSupported, isFalse);
      expect(unavailable.format, ExportPresetFormat.video);
    });
  });

  group('VideoEncoderSettings & SettingsScreen Desktop FFmpeg UI', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test(
      'persists and reloads ffmpegExecutablePath via SettingsRepository',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final repo = SettingsRepository(preferences: prefs);
        final notifier = VideoEncoderSettingsNotifier(repo);
        await notifier.ready;
        expect(notifier.state.normalizedFfmpegExecutablePath, isNull);

        await notifier.setFfmpegExecutablePath('  C:/tools/ffmpeg.exe  ');
        expect(
          notifier.state.normalizedFfmpegExecutablePath,
          'C:/tools/ffmpeg.exe',
        );

        final reloadedNotifier = VideoEncoderSettingsNotifier(
          SettingsRepository(preferences: prefs),
        );
        await reloadedNotifier.ready;
        expect(
          reloadedNotifier.state.normalizedFfmpegExecutablePath,
          'C:/tools/ffmpeg.exe',
        );

        await reloadedNotifier.clearFfmpegExecutablePath();
        expect(reloadedNotifier.state.normalizedFfmpegExecutablePath, isNull);
      },
    );

    testWidgets(
      'Desktop settings overview saves FFmpeg path and tests encoder',
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1100, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final prefs = await SharedPreferences.getInstance();
        final repo = SettingsRepository(preferences: prefs);
        final fakeWorker = _FakeVideoExportWorker(
          capability: const VideoExportCapability(
            supportedFormats: {VideoExportFormat.mp4, VideoExportFormat.webm},
            encoderVersion: 'ffmpeg version 7.1',
            resolvedExecutable: 'C:/tools/ffmpeg.exe',
            reason: 'FFmpeg encoder available (ffmpeg version 7.1).',
          ),
        );

        final resolvedTheme = AppTheme.darkTheme;
        final resolvedShadcnTheme = AppTheme.shadcnThemeFor(
          AppColorTheme.slate,
          brightness: resolvedTheme.brightness,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              settingsRepositoryProvider.overrideWithValue(repo),
              videoExportWorkerProvider.overrideWithValue(fakeWorker),
            ],
            child: MaterialApp(
              theme: resolvedTheme,
              localizationsDelegates: const [
                shadcn.ShadcnLocalizations.delegate,
                CreativeStudioLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: CreativeStudioLocalizations.supportedLocales,
              home: shadcn.Theme(
                data: resolvedShadcnTheme,
                child: AppThemeScope(
                  data: resolvedTheme,
                  child: SettingsScreen(onClose: () {}),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('settings-desktop-ffmpeg-section')),
          findsOneWidget,
        );
        expect(find.text('Auto-detect'), findsOneWidget);

        final pathField = find.byKey(
          const ValueKey('settings-ffmpeg-path-field'),
        );
        await tester.ensureVisible(pathField);
        await tester.enterText(pathField, 'C:/tools/ffmpeg.exe');
        await tester.pumpAndSettle();

        final testButton = find.byKey(
          const ValueKey('settings-ffmpeg-test-button'),
        );
        await tester.ensureVisible(testButton);
        await tester.tap(testButton);
        await tester.pumpAndSettle();

        expect(fakeWorker.lastProbedConfiguredPath, 'C:/tools/ffmpeg.exe');
        expect(find.text('FFmpeg ready'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('settings-ffmpeg-status-message')),
          findsOneWidget,
        );

        final persisted = await SettingsRepository(preferences: prefs)
            .read<VideoEncoderSettings>(
              scope: SettingsScope.device,
              subjectId: 'runtime',
              fallback: VideoEncoderSettings.defaults,
              codec: const VideoEncoderSettingsCodec(),
              setting: 'video_encoder',
            );
        expect(
          persisted.value.normalizedFfmpegExecutablePath,
          'C:/tools/ffmpeg.exe',
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}

class _FakeVideoExportWorker extends VideoExportWorker {
  final VideoExportCapability capability;
  String? lastProbedConfiguredPath;

  _FakeVideoExportWorker({required this.capability});

  @override
  Future<VideoExportCapability> probeCapability({
    String? configuredFfmpegPath,
  }) async {
    lastProbedConfiguredPath = configuredFfmpegPath;
    return capability;
  }

  @override
  Future<VideoExportResult> exportVideo(VideoExportRequest request) async =>
      VideoExportResult.unavailable(
        format: request.format,
        errorMessage: capability.reason,
      );
}

class _FakeProcess implements Process {
  final Future<void> Function()? onStdinClosed;
  final String stderrText;
  final Completer<int> _exitCodeCompleter = Completer<int>();
  final BytesBuilder _writtenBytes = BytesBuilder(copy: false);
  late final _FakeIOSink _stdin;
  int killCount = 0;

  _FakeProcess({this.onStdinClosed, this.stderrText = ''}) {
    _stdin = _FakeIOSink(
      onAdd: _writtenBytes.add,
      onClose: () async {
        if (onStdinClosed != null) {
          await onStdinClosed!();
        }
      },
    );
  }

  Uint8List get writtenBytes => _writtenBytes.toBytes();

  void completeExit(int code) {
    if (!_exitCodeCompleter.isCompleted) {
      _exitCodeCompleter.complete(code);
    }
  }

  @override
  Future<int> get exitCode => _exitCodeCompleter.future;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killCount++;
    completeExit(-15);
    return true;
  }

  @override
  int get pid => 4242;

  @override
  Stream<List<int>> get stderr => stderrText.isEmpty
      ? const Stream<List<int>>.empty()
      : Stream<List<int>>.value(utf8.encode(stderrText));

  @override
  IOSink get stdin => _stdin;

  @override
  Stream<List<int>> get stdout => const Stream<List<int>>.empty();
}

class _FakeIOSink implements IOSink {
  final void Function(List<int> data) onAdd;
  final Future<void> Function() onClose;
  final Completer<void> _doneCompleter = Completer<void>();
  bool _closed = false;

  _FakeIOSink({required this.onAdd, required this.onClose});

  @override
  Encoding encoding = utf8;

  @override
  void add(List<int> data) {
    if (_closed) throw StateError('Sink is closed');
    onAdd(data);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      add(chunk);
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await onClose();
    if (!_doneCompleter.isCompleted) {
      _doneCompleter.complete();
    }
  }

  @override
  Future<void> get done => _doneCompleter.future;

  @override
  Future<void> flush() async {}

  @override
  void write(Object? object) => add(encoding.encode('$object'));

  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) =>
      write(objects.join(separator));

  @override
  void writeCharCode(int charCode) => add([charCode]);

  @override
  void writeln([Object? object = '']) => write('$object\n');
}
