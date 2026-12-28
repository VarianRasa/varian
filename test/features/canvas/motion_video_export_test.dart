import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/motion_clip_exporter.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/presentation/widgets/motion_export_dialog.dart';
import 'package:varian/features/export/data/export_file_saver.dart';
import 'package:varian/features/export/video_export_worker.dart';
import 'package:varian/features/export/video_export_worker_io.dart';
import 'package:varian/features/settings/state/settings_controller.dart';

import '../../test_app.dart';

class _FakeVideoExportWorker extends VideoExportWorker {
  final VideoExportCapability capability;
  final Future<VideoExportResult> Function(VideoExportRequest request)?
  onExport;

  VideoExportRequest? lastRequest;
  String? lastProbedFfmpegPath;
  int probeCount = 0;
  final List<Uint8List> capturedPngFrames = <Uint8List>[];

  _FakeVideoExportWorker({required this.capability, this.onExport});

  @override
  Future<VideoExportCapability> probeCapability({
    String? configuredFfmpegPath,
  }) async {
    probeCount++;
    lastProbedFfmpegPath = configuredFfmpegPath;
    return capability;
  }

  @override
  Future<VideoExportResult> exportVideo(VideoExportRequest request) async {
    lastRequest = request;
    if (onExport != null) {
      return onExport!(request);
    }
    capturedPngFrames.clear();
    request.onProgress?.call(0.0, 'Checking video encoder');
    for (var i = 0; i < request.frameCount; i++) {
      if (request.isCancelled?.call() == true) {
        return VideoExportResult.cancelled(
          format: request.format,
          frameCount: i,
        );
      }
      final frame = await request.renderFramePng(i);
      capturedPngFrames.add(frame);
      final ratio = (i + 1) / request.frameCount;
      request.onProgress?.call(
        0.1 + ratio * 0.8,
        'Encoding frame ${i + 1} of ${request.frameCount}',
      );
    }
    request.onProgress?.call(1.0, 'Done');
    return VideoExportResult.success(
      bytes: Uint8List.fromList([
        0x00,
        0x00,
        0x00,
        0x18,
        0x66,
        0x74,
        0x79,
        0x70,
      ]),
      format: request.format,
      frameCount: request.frameCount,
      durationMs: request.durationMs,
    );
  }
}

void main() {
  CanvasNode buildAnimatedBox() => CanvasNode(
    id: 'video-box',
    type: NodeType.rectangle,
    x: 20,
    y: 20,
    width: 140,
    height: 80,
    payload: ShapePayload(
      label: 'Clip',
      fill: const Color(0xFF2563EB),
      stroke: const Color(0xFF93C5FD),
    ),
  );

  MotionTimelineState buildTimeline() => MotionTimelineState(
    durationSeconds: 0.5,
    tracks: {
      'video-box': MotionTimelineEngine.buildPresetTrack(
        'video-box',
        MotionPreset.fadeSlideUp,
        durationSeconds: 0.5,
      ),
    },
  );

  group('MotionClipExporter.exportVideo', () {
    test(
      'streams exact rendered PNG frames, FPS, even-clamped dimensions, progress, and file save outcome',
      () async {
        final worker = _FakeVideoExportWorker(
          capability: const VideoExportCapability(
            supportedFormats: {VideoExportFormat.mp4, VideoExportFormat.webm},
            reason: 'FFmpeg encoder available.',
          ),
        );
        String? savedFileName;
        String? savedMimeType;
        String? savedDialogTitle;
        Uint8List? savedBytes;
        final fileSaver = ExportFileSaver(
          isWeb: false,
          saveFile:
              ({
                required String fileName,
                required Uint8List bytes,
                required String mimeType,
                String? dialogTitle,
              }) async {
                savedFileName = fileName;
                savedMimeType = mimeType;
                savedDialogTitle = dialogTitle;
                savedBytes = bytes;
                return Uri.file('/tmp/$fileName');
              },
        );

        final progressUpdates = <({double progress, String stage})>[];
        final timeline = buildTimeline();
        final expectedFrames = MotionClipExporter.computeSampleTimestamps(
          durationSeconds: timeline.durationSeconds,
          fps: 10,
          maxFrames: 360,
        ).length;

        final result = await MotionClipExporter.exportVideo(
          baseNodes: [buildAnimatedBox()],
          edges: const [],
          timeline: timeline,
          format: VideoExportFormat.mp4,
          worker: worker,
          configuredFfmpegPath: '/custom/bin/ffmpeg',
          exportFps: 10,
          maxWidth: 321,
          maxHeight: 181,
          fileSaver: fileSaver,
          onProgress: (progress, stage) =>
              progressUpdates.add((progress: progress, stage: stage)),
        );

        expect(result.outcome, ExportSaveOutcome.saved);
        expect(result.format, MotionExportFormat.mp4);
        expect(result.frameCount, expectedFrames);
        expect(result.byteLength, 8);
        expect(result.unavailable, isFalse);
        expect(result.errorMessage, isNull);

        final request = worker.lastRequest!;
        expect(request.format, VideoExportFormat.mp4);
        expect(request.fps, 10);
        expect(request.frameCount, expectedFrames);
        expect(request.width.isEven, isTrue);
        expect(request.height.isEven, isTrue);
        expect(request.width, lessThanOrEqualTo(320));
        expect(request.height, lessThanOrEqualTo(180));
        expect(request.configuredFfmpegPath, '/custom/bin/ffmpeg');

        expect(worker.capturedPngFrames, hasLength(expectedFrames));
        for (final pngBytes in worker.capturedPngFrames) {
          expect(pngBytes.length, greaterThan(8));
          // PNG magic signature: 89 50 4E 47 0D 0A 1A 0A
          expect(
            pngBytes.take(8).toList(),
            equals([137, 80, 78, 71, 13, 10, 26, 10]),
          );
        }

        expect(progressUpdates, isNotEmpty);
        expect(progressUpdates.last.progress, 1.0);
        expect(
          progressUpdates.any((u) => u.stage.contains('Encoding frame')),
          isTrue,
        );

        expect(savedFileName, 'varian-motion.mp4');
        expect(savedMimeType, 'video/mp4');
        expect(savedDialogTitle, contains('MP4'));
        expect(savedBytes, isNotNull);
        expect(savedBytes!.length, 8);
      },
    );

    test(
      'returns structured unavailable result without invoking file saver when worker reports unavailable',
      () async {
        var saveCalled = false;
        final worker = _FakeVideoExportWorker(
          capability: const VideoExportCapability(
            supportedFormats: <VideoExportFormat>{},
            reason: IoVideoExportWorker.missingFfmpegReason,
            recommendedFallback: 'gif',
          ),
          onExport: (request) async => VideoExportResult.unavailable(
            format: request.format,
            errorMessage: IoVideoExportWorker.missingFfmpegReason,
            recommendedFallback: 'gif',
          ),
        );
        final fileSaver = ExportFileSaver(
          isWeb: false,
          saveFile:
              ({
                required String fileName,
                required Uint8List bytes,
                required String mimeType,
                String? dialogTitle,
              }) async {
                saveCalled = true;
                return Uri.file('/tmp/$fileName');
              },
        );

        final result = await MotionClipExporter.exportVideo(
          baseNodes: [buildAnimatedBox()],
          edges: const [],
          timeline: buildTimeline(),
          format: VideoExportFormat.webm,
          worker: worker,
          fileSaver: fileSaver,
        );

        expect(result.outcome, ExportSaveOutcome.failed);
        expect(result.format, MotionExportFormat.webm);
        expect(result.unavailable, isTrue);
        expect(result.recommendedFallback, 'gif');
        expect(result.errorMessage, contains('FFmpeg'));
        expect(saveCalled, isFalse);
      },
    );

    test(
      'returns canceled result without saving when cancelled mid-export',
      () async {
        var saveCalled = false;
        var cancelled = false;
        var frameCalls = 0;
        final worker = _FakeVideoExportWorker(
          capability: const VideoExportCapability(
            supportedFormats: {VideoExportFormat.webm},
            reason: 'WebM ready.',
          ),
          onExport: (request) async {
            for (var i = 0; i < request.frameCount; i++) {
              if (request.isCancelled?.call() == true) {
                return VideoExportResult.cancelled(
                  format: request.format,
                  frameCount: i,
                );
              }
              frameCalls++;
              await request.renderFramePng(i);
              if (i == 1) {
                cancelled = true;
              }
            }
            return VideoExportResult.success(
              bytes: Uint8List.fromList([1, 2, 3]),
              format: request.format,
              frameCount: request.frameCount,
              durationMs: request.durationMs,
            );
          },
        );
        final fileSaver = ExportFileSaver(
          isWeb: false,
          saveFile:
              ({
                required String fileName,
                required Uint8List bytes,
                required String mimeType,
                String? dialogTitle,
              }) async {
                saveCalled = true;
                return Uri.file('/tmp/$fileName');
              },
        );

        final result = await MotionClipExporter.exportVideo(
          baseNodes: [buildAnimatedBox()],
          edges: const [],
          timeline: buildTimeline(),
          format: VideoExportFormat.webm,
          exportFps: 12,
          worker: worker,
          fileSaver: fileSaver,
          isCancelled: () => cancelled,
        );

        expect(result.outcome, ExportSaveOutcome.canceled);
        expect(result.format, MotionExportFormat.webm);
        expect(frameCalls, lessThan(6));
        expect(saveCalled, isFalse);
      },
    );
  });

  group('MotionExportDialog video capability & fallback UX', () {
    testWidgets(
      'Web profile ({webm}) disables MP4 with tooltip, keeps WebM selectable, and shows fallback hint',
      (tester) async {
        MotionExportConfig? result;
        const webCapability = VideoExportCapability(
          supportedFormats: {VideoExportFormat.webm},
          reason:
              'Browser MediaRecorder supports WebM video export. MP4 is unavailable in this browser; use WebM, GIF, or PNG ZIP.',
          recommendedFallback: 'webm',
        );

        await tester.pumpWidget(
          testApp(
            Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    result = await MotionExportDialog.show(
                      context,
                      timeline: const MotionTimelineState(durationSeconds: 3.0),
                      videoCapability: webCapability,
                    );
                  },
                  child: const Text('Open Export'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Export'));
        await tester.pumpAndSettle();

        final mp4Button = tester.widget<UiButton>(
          find.byKey(const ValueKey('motion-export-format-mp4')),
        );
        final webmButton = tester.widget<UiButton>(
          find.byKey(const ValueKey('motion-export-format-webm')),
        );
        expect(mp4Button.onPressed, isNull);
        expect(webmButton.onPressed, isNotNull);

        final mp4Tooltip = tester.widget<Tooltip>(
          find.byKey(const ValueKey('motion-export-format-tooltip-mp4')),
        );
        expect(mp4Tooltip.message, contains('MP4'));
        expect(mp4Tooltip.message, contains('WebM'));

        expect(
          find.byKey(const ValueKey('motion-export-video-fallback-hint')),
          findsOneWidget,
        );
        expect(find.textContaining('GIF'), findsWidgets);
        expect(find.textContaining('PNG ZIP'), findsWidgets);

        await tester.tap(
          find.byKey(const ValueKey('motion-export-format-webm')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('motion-export-confirm')));
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.format, MotionExportFormat.webm);
      },
    );

    testWidgets(
      'Windows without FFmpeg profile ({}) disables both MP4 and WebM with tooltips and shows GIF / PNG ZIP fallback hint',
      (tester) async {
        MotionExportConfig? result;
        const noFfmpegCapability = VideoExportCapability(
          supportedFormats: <VideoExportFormat>{},
          reason: IoVideoExportWorker.missingFfmpegReason,
          recommendedFallback: 'gif',
        );

        await tester.pumpWidget(
          testApp(
            Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    result = await MotionExportDialog.show(
                      context,
                      timeline: const MotionTimelineState(durationSeconds: 3.0),
                      videoCapability: noFfmpegCapability,
                    );
                  },
                  child: const Text('Open Export'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Export'));
        await tester.pumpAndSettle();

        final mp4Button = tester.widget<UiButton>(
          find.byKey(const ValueKey('motion-export-format-mp4')),
        );
        final webmButton = tester.widget<UiButton>(
          find.byKey(const ValueKey('motion-export-format-webm')),
        );
        expect(mp4Button.onPressed, isNull);
        expect(webmButton.onPressed, isNull);

        final mp4Tooltip = tester.widget<Tooltip>(
          find.byKey(const ValueKey('motion-export-format-tooltip-mp4')),
        );
        final webmTooltip = tester.widget<Tooltip>(
          find.byKey(const ValueKey('motion-export-format-tooltip-webm')),
        );
        expect(mp4Tooltip.message, contains('FFmpeg'));
        expect(webmTooltip.message, contains('FFmpeg'));

        final hintFinder = find.byKey(
          const ValueKey('motion-export-video-fallback-hint'),
        );
        expect(hintFinder, findsOneWidget);
        expect(
          find.descendant(
            of: hintFinder,
            matching: find.textContaining('FFmpeg'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: hintFinder,
            matching: find.textContaining('Settings'),
          ),
          findsOneWidget,
        );

        // One-click fallback chip switches to PNG ZIP and confirms cleanly.
        await tester.tap(
          find.byKey(const ValueKey('motion-export-fallback-pngSequenceZip')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('motion-export-confirm')));
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.format, MotionExportFormat.pngSequenceZip);
      },
    );

    testWidgets(
      'Desktop with FFmpeg probes videoExportWorkerProvider live and enables MP4 selection',
      (tester) async {
        MotionExportConfig? result;
        final fakeWorker = _FakeVideoExportWorker(
          capability: const VideoExportCapability(
            supportedFormats: {VideoExportFormat.mp4, VideoExportFormat.webm},
            encoderVersion: 'ffmpeg version 7.1',
            resolvedExecutable: 'C:/ffmpeg/bin/ffmpeg.exe',
            reason: 'FFmpeg encoder available (ffmpeg version 7.1).',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              videoExportWorkerProvider.overrideWithValue(fakeWorker),
              configuredFfmpegExecutablePathProvider.overrideWithValue(
                'C:/ffmpeg/bin/ffmpeg.exe',
              ),
            ],
            child: testApp(
              Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () async {
                      result = await MotionExportDialog.show(
                        context,
                        timeline: const MotionTimelineState(
                          durationSeconds: 3.0,
                        ),
                      );
                    },
                    child: const Text('Open Export'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Export'));
        await tester.pumpAndSettle();

        expect(fakeWorker.probeCount, 1);
        expect(fakeWorker.lastProbedFfmpegPath, 'C:/ffmpeg/bin/ffmpeg.exe');
        expect(
          find.byKey(const ValueKey('motion-export-video-fallback-hint')),
          findsNothing,
        );

        final mp4Button = tester.widget<UiButton>(
          find.byKey(const ValueKey('motion-export-format-mp4')),
        );
        final webmButton = tester.widget<UiButton>(
          find.byKey(const ValueKey('motion-export-format-webm')),
        );
        expect(mp4Button.onPressed, isNotNull);
        expect(webmButton.onPressed, isNotNull);

        await tester.tap(
          find.byKey(const ValueKey('motion-export-format-mp4')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('motion-export-confirm')));
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.format, MotionExportFormat.mp4);
      },
    );
  });
}
