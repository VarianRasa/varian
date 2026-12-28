import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/domain/models/workspace_design_system.dart';
import 'package:varian/features/ai/domain/ai_canvas_agent_tools.dart';
import 'package:varian/features/ai/domain/mcp_tool_registry.dart';
import 'package:varian/features/ai/state/varian_mcp_server_provider.dart';
import 'package:varian/features/canvas/domain/deck_template_composer.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/canvas/presentation/painters/node_painter.dart';
import 'package:varian/features/canvas/presentation/widgets/deck_present_overlay.dart';
import 'package:varian/features/canvas/presentation/widgets/presentation_fullscreen.dart';
import 'package:varian/features/canvas/presentation/widgets/presenter_projector_sync.dart';
import 'package:varian/features/canvas/presentation/widgets/presenter_projector_sync_io.dart'
    show IoPresenterProjectorBridge;
import 'package:varian/features/canvas/presentation/widgets/upcoming_studio_views.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/canvas/utils/canvas_image_cache.dart';
import 'package:varian/features/components/state/design_system_provider.dart';
import 'package:varian/features/export/video_export_worker.dart';
import 'package:varian/features/media/domain/image_background_remover.dart';
import 'package:varian/features/presentation/domain/audience_session.dart';
import 'package:varian/features/presentation/domain/presenter_remote_controller.dart';
import 'package:varian/features/presentation/domain/remote_presenter_control.dart';
import 'package:varian/features/presentation/domain/talktrack_recording.dart';

import '../../test_app.dart';

class _FakeVideoExportWorker extends VideoExportWorker {
  final List<Uint8List> renderedFrames = <Uint8List>[];
  VideoExportRequest? lastRequest;
  final Completer<void> exportCompleted = Completer<void>();

  @override
  Future<VideoExportCapability> probeCapability({
    String? configuredFfmpegPath,
  }) async => const VideoExportCapability(
    supportedFormats: {VideoExportFormat.mp4, VideoExportFormat.webm},
    reason: 'Fake test encoder',
  );

  @override
  Future<VideoExportResult> exportVideo(VideoExportRequest request) async {
    lastRequest = request;
    for (var i = 0; i < request.frameCount; i++) {
      renderedFrames.add(await request.renderFramePng(i));
    }
    if (!exportCompleted.isCompleted) {
      exportCompleted.complete();
    }
    return VideoExportResult.success(
      bytes: Uint8List.fromList(const [0, 0, 0, 24, 102, 116, 121, 112]),
      format: request.format,
      frameCount: request.frameCount,
      durationMs: request.durationMs,
    );
  }
}

Future<({int statusCode, String body, String? contentType})> _httpGet(
  String url,
) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse(url));
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    return (
      statusCode: response.statusCode,
      body: body,
      contentType: response.headers.contentType?.mimeType,
    );
  } finally {
    client.close(force: true);
  }
}

List<CanvasNode> _buildTwoSlideDeck() {
  final slide1Group = DeckTemplateComposer.compose(
    format: WorkspaceDeckFormat.slide16x9,
    template: WorkspaceDeckTemplate.titleHero,
    theme: WorkspaceDeckTheme.midnight,
    existingFrames: const [],
    fallbackCenterWorld: Offset.zero,
    generateId: () => 's1-${UniqueKey().hashCode}',
  );
  final s1 = slide1Group.first.copyWith(
    id: 'slide-1',
    payload: (slide1Group.first.payload as FramePayload).copyWith(
      name: 'Opening Slide',
      speakerNotes: 'Welcome everyone to Q4 review.',
    ),
  );
  final s1Children = [
    for (final n in slide1Group.skip(1)) n.copyWith(parentId: s1.id),
  ];
  final s2 = s1.copyWith(
    id: 'slide-2',
    x: s1.x + s1.width + 64,
    payload: (s1.payload as FramePayload).copyWith(
      name: 'Metrics Slide',
      speakerNotes: 'Highlight +42% YoY growth.',
    ),
  );
  return [s1, ...s1Children, s2];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Allow real 127.0.0.1 loopback HTTP checks for Desktop projector tests.
  HttpOverrides.global = null;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Desktop Fullscreen & Loopback Projector Sync (IO)', () {
    test('fullscreen helpers handle headless test environment safely', () async {
      expect(isBrowserFullscreenSupported, isTrue);
      // Window manager plugin is not attached in widget tests; calls must not throw.
      await expectLater(toggleBrowserFullscreen(), completes);
      await expectLater(exitBrowserFullscreen(), completes);
      expect(isBrowserFullscreenActive, isFalse);
    });

    test(
      'IoPresenterProjectorBridge serves HTML, live JSON state, and closes cleanly',
      () async {
        expect(isProjectorWindowSupported, isTrue);
        final bridge = IoPresenterProjectorBridge(
          'deck-wave4b-test',
          autoLaunchBrowser: false,
        );
        addTearDown(bridge.closeAsync);

        var audienceReadyCalls = 0;
        bridge.openProjectorWindow(onAudienceReady: () => audienceReadyCalls++);

        final url = await bridge.waitUntilProjectorReady();
        expect(url, isNotNull);
        expect(url, startsWith('http://127.0.0.1:'));
        expect(url, endsWith('/projector/deck-wave4b-test'));
        expect(bridge.projectorUrl, url);
        expect(bridge.isWindowOpen, isTrue);

        // 1. HTML viewer shell
        final htmlResp = await _httpGet(url!);
        expect(htmlResp.statusCode, HttpStatus.ok);
        expect(htmlResp.contentType, 'text/html');
        expect(htmlResp.body, contains('Varian Audience Projector'));
        expect(htmlResp.body, contains('EventSource'));

        // 2. Push slide frame + overlay state and fetch /state
        final samplePng = Uint8List.fromList(const [137, 80, 78, 71, 13, 10]);
        bridge.sendSlideFrame(
          pngBytes: samplePng,
          width: 960,
          height: 540,
          blackout: false,
          title: 'Architecture Slide',
        );
        bridge.sendOverlayState({
          'laser': {'x': 0.4, 'y': 0.6},
          'laserColor': '#ef4444',
        });

        final stateResp = await _httpGet('$url/state');
        expect(stateResp.statusCode, HttpStatus.ok);
        expect(stateResp.contentType, 'application/json');
        expect(audienceReadyCalls, 1);

        final stateJson = jsonDecode(stateResp.body) as Map<String, dynamic>;
        expect(stateJson['sessionId'], 'deck-wave4b-test');
        expect(stateJson['closed'], isFalse);
        final slide = stateJson['slide'] as Map<String, dynamic>;
        expect(slide['title'], 'Architecture Slide');
        expect(slide['width'], 960);
        expect(slide['blackout'], isFalse);
        expect(
          slide['imageDataUrl'],
          'data:image/png;base64,${base64Encode(samplePng)}',
        );
        final overlay = stateJson['overlay'] as Map<String, dynamic>;
        expect((overlay['laser'] as Map)['x'], 0.4);

        // 3. Unknown path returns 404
        final baseUri = Uri.parse(url);
        final missingResp = await _httpGet(
          'http://127.0.0.1:${baseUri.port}/unknown',
        );
        expect(missingResp.statusCode, HttpStatus.notFound);

        // 4. Clean close stops server and clears URL
        await bridge.closeAsync();
        expect(bridge.isWindowOpen, isFalse);
        expect(bridge.projectorUrl, isNull);
      },
    );
  });

  group('AudienceSessionController (Q&A, Polls, Reactions, Dwell Analytics)', () {
    test(
      'supports Q&A upvote/pin/answer ordering, poll vote-switching, dwell time, and wire sync',
      () async {
        var now = DateTime.utc(2026, 12, 28, 10, 0, 0);
        final transport = LocalAudienceBroadcastTransport();
        addTearDown(transport.dispose);

        final presenter = AudienceSessionController(
          sessionId: 'sess-1',
          localParticipantId: 'presenter',
          transport: transport,
          clock: () => now,
        );
        final peer = AudienceSessionController(
          sessionId: 'sess-1',
          localParticipantId: 'attendee-1',
          transport: transport,
          clock: () => now,
        );
        addTearDown(presenter.dispose);
        addTearDown(peer.dispose);

        // Dwell analytics
        presenter.enterSlide(0, slideId: 'slide-1', slideTitle: 'Intro');
        now = now.add(const Duration(seconds: 12));
        presenter.enterSlide(1, slideId: 'slide-2', slideTitle: 'Roadmap');
        now = now.add(const Duration(seconds: 5));
        presenter.finalizeCurrentSlideDwell();

        expect(presenter.slideMetrics[0]?.viewCount, 1);
        expect(presenter.slideMetrics[0]?.totalDwellMs, 12000);
        expect(presenter.slideMetrics[1]?.totalDwellMs, 5000);

        // Q&A submit, deduped upvote, pin, answer
        final q1 = presenter.submitQuestion(
          text: 'Will this support offline mode?',
          authorName: 'Maya',
          slideIndex: 1,
        );
        final q2 = presenter.submitQuestion(
          text: 'What is the launch timeline?',
          authorName: 'Leo',
          slideIndex: 1,
        );
        expect(presenter.upvoteQuestion(q2.id, voterId: 'u1'), isTrue);
        expect(presenter.upvoteQuestion(q2.id, voterId: 'u1'), isFalse);
        expect(presenter.upvoteQuestion(q2.id, voterId: 'u2'), isTrue);
        expect(presenter.questions.first.id, q2.id);

        // Pinning q1 moves it ahead of higher-upvoted q2.
        presenter.togglePinQuestion(q1.id, pinned: true);
        expect(presenter.questions.first.id, q1.id);

        // Marking q2 answered reduces unanswered count.
        expect(presenter.unansweredQuestionCount, 2);
        presenter.markQuestionAnswered(q2.id, answered: true);
        expect(presenter.unansweredQuestionCount, 1);

        // Poll create, vote, vote-switch, and close
        final poll = presenter.createPoll(
          question: 'Favorite studio?',
          options: const ['Decks', 'Motion', 'Dev Studio'],
        );
        final opt0 = poll.options[0].id;
        final opt1 = poll.options[1].id;
        expect(
          presenter.votePoll(pollId: poll.id, optionId: opt0, voterId: 'v1'),
          isTrue,
        );
        expect(
          presenter.votePoll(pollId: poll.id, optionId: opt1, voterId: 'v1'),
          isTrue,
        );
        expect(presenter.activePoll!.options[0].votes, 0);
        expect(presenter.activePoll!.options[1].votes, 1);
        expect(presenter.activePoll!.percentageFor(opt1), 1.0);

        expect(presenter.closePoll(poll.id), isTrue);
        expect(
          presenter.votePoll(pollId: poll.id, optionId: opt0, voterId: 'v2'),
          isFalse,
        );

        // Reactions + TTL
        presenter.sendReaction('🔥', slideIndex: 1);
        expect(presenter.activeReactions().length, 1);
        expect(presenter.slideMetrics[1]?.reactionCount, 1);

        // Wait microtask for LocalAudienceBroadcastTransport delivery to peer.
        await Future<void>.delayed(Duration.zero);
        expect(peer.questions.length, 2);
        expect(peer.polls.length, 1);
        expect(peer.polls.first.isOpen, isFalse);
        expect(peer.recentReactions.length, 1);

        // Snapshot round-trip
        final restored = AudienceSessionController(sessionId: 'sess-1');
        addTearDown(restored.dispose);
        restored.loadFromJson(presenter.toJson());
        expect(restored.questions.length, 2);
        expect(restored.polls.length, 1);
        expect(restored.slideMetrics[0]?.totalDwellMs, 12000);
      },
    );
  });

  group('Unified DeckPresentOverlay (Remote + Talktrack + Audience)', () {
    testWidgets(
      'handles remote commands, records & exports Talktrack video, and runs Live Audience tab',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final allNodes = _buildTwoSlideDeck();
        final slides = allNodes
            .where((n) => n.type == NodeType.frame && n.parentId == null)
            .toList();

        final remoteSession = PresenterRemoteSession(
          sessionId: 'rem-4b',
          projectId: 'proj-1',
          presenterId: 'host-1',
          role: PresenterRemoteRole.presenter,
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          consentGranted: true,
        );
        final remoteStream = StreamController<PresenterRemoteCommand>();
        addTearDown(remoteStream.close);

        final remoteResults = <PresenterRemoteCommandResult>[];
        TalktrackRecording? recordedTalktrack;
        TalktrackRecording? exportedTalktrack;
        final audienceController = AudienceSessionController(
          sessionId: 'aud-4b',
        );
        addTearDown(audienceController.dispose);

        await tester.pumpWidget(
          testApp(
            DeckPresentOverlay(
              allPageNodes: allNodes,
              slides: slides,
              remoteSession: remoteSession,
              remoteCommands: remoteStream.stream,
              onRemoteCommand: remoteResults.add,
              onTalktrackRecorded: (rec) => recordedTalktrack = rec,
              onExportTalktrackVideo: (rec) async {
                exportedTalktrack = rec;
                return VideoExportResult.success(
                  bytes: Uint8List.fromList(const [0, 0, 0, 24]),
                  format: VideoExportFormat.mp4,
                  frameCount: rec.keyframes.length,
                  durationMs: rec.durationMs,
                );
              },
              audienceController: audienceController,
              onClose: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('deck-present-remote-badge')),
          findsOneWidget,
        );
        expect(find.text('1 / 2'), findsOneWidget);

        // 1. Start Talktrack recording
        await tester.tap(
          find.byKey(const ValueKey('deck-present-talktrack-record-btn')),
        );
        await tester.pumpAndSettle();

        // 2. Remote clicker advances to slide 2
        remoteStream.add(
          PresenterRemoteCommand(
            commandId: 'cmd-next-1',
            sessionId: remoteSession.sessionId,
            projectId: remoteSession.projectId,
            action: PresenterRemoteAction.next,
            createdAt: DateTime.now().toUtc(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('2 / 2'), findsOneWidget);
        expect(remoteResults.single.applied, isTrue);

        // 3. Stop Talktrack recording & verify keyframes captured both slides
        await tester.tap(
          find.byKey(const ValueKey('deck-present-talktrack-record-btn')),
        );
        await tester.pumpAndSettle();
        expect(recordedTalktrack, isNotNull);
        expect(recordedTalktrack!.keyframes.length, 2);
        expect(recordedTalktrack!.keyframes.first.frameId, 'slide-1');
        expect(recordedTalktrack!.keyframes.last.frameId, 'slide-2');

        // 4. Export Talktrack video button invokes callback cleanly
        await tester.tap(
          find.byKey(const ValueKey('deck-present-talktrack-export-btn')),
        );
        await tester.pumpAndSettle();
        expect(exportedTalktrack, isNotNull);
        expect(exportedTalktrack!.keyframes.length, 2);

        // 5. Open Live Audience tab, submit Q&A, create quick poll, and vote
        await tester.tap(
          find.byKey(const ValueKey('deck-present-audience-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deck-present-audience-panel')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const ValueKey('deck-present-audience-q-input')),
          'Can we share the PDF deck?',
        );
        await tester.tap(
          find.byKey(const ValueKey('deck-present-audience-q-submit')),
        );
        await tester.pumpAndSettle();
        expect(audienceController.questions.length, 1);
        expect(
          audienceController.questions.first.text,
          'Can we share the PDF deck?',
        );

        await tester.tap(
          find.byKey(const ValueKey('deck-present-create-quick-poll-btn')),
        );
        await tester.pumpAndSettle();
        expect(audienceController.activePoll, isNotNull);
        final firstOptId = audienceController.activePoll!.options.first.id;
        await tester.tap(
          find.byKey(ValueKey('audience-poll-option-$firstOptId')),
        );
        await tester.pumpAndSettle();
        expect(audienceController.activePoll!.options.first.votes, 1);
      },
    );

    test(
      'DeckPresentOverlay.exportTalktrackToVideo rasterizes slides via DeckExportService into VideoExportWorker',
      () async {
        final allNodes = _buildTwoSlideDeck();
        final slides = allNodes
            .where((n) => n.type == NodeType.frame && n.parentId == null)
            .toList();
        final fakeWorker = _FakeVideoExportWorker();
        final recorder = TalktrackRecorderController();
        recorder.start(
          initialViewport: const Viewport(),
          frameId: slides.first.id,
          caption: 'Opening Slide',
        );
        recorder.recordViewport(
          const Viewport(),
          frameId: slides.last.id,
          caption: 'Metrics Slide',
          timestampMsOverride: 1000,
        );
        recorder.stop(endTimestampMsOverride: 1500);
        final recording = recorder.buildRecording(
          id: 'tt-export-1',
          title: 'Demo Talktrack',
        );

        final result = await DeckPresentOverlay.exportTalktrackToVideo(
          recording: recording,
          slides: slides,
          allPageNodes: allNodes,
          renderTokens: CanvasRenderTokens.dark,
          videoExportWorker: fakeWorker,
          pixelRatio: 0.5,
        );

        expect(result.isSuccess, isTrue);
        expect(fakeWorker.lastRequest, isNotNull);
        expect(fakeWorker.renderedFrames.length, greaterThanOrEqualTo(2));
        expect(fakeWorker.renderedFrames.first.take(4), [137, 80, 78, 71]);
      },
    );
  });

  group('Canva Photo Tools (Background Remover, Filter Presets, NodePainter)', () {
    test(
      'ImageBackgroundRemover removes border backdrop while keeping subject & enclosed hole opaque',
      () {
        // 24x24 white backdrop, red hollow square frame at [6..17, 6..17] with white interior [10..13, 10..13]
        final src = img.Image(width: 24, height: 24, numChannels: 4);
        img.fill(src, color: img.ColorRgba8(255, 255, 255, 255));
        for (var y = 6; y <= 17; y++) {
          for (var x = 6; x <= 17; x++) {
            final inHole = x >= 10 && x <= 13 && y >= 10 && y <= 13;
            if (!inHole) {
              src.setPixelRgba(x, y, 220, 40, 40, 255);
            }
          }
        }

        final inputPng = Uint8List.fromList(img.encodePng(src));
        final outputPng = ImageBackgroundRemover.removeBackgroundPng(
          inputPng,
          tolerance: 32,
          feather: 8,
        );
        final decoded = img.decodePng(outputPng)!;

        // Outer corner backdrop is removed (alpha == 0).
        expect(decoded.getPixel(0, 0).a, 0);
        expect(decoded.getPixel(23, 23).a, 0);
        // Red subject pixel remains fully opaque.
        expect(decoded.getPixel(8, 8).a, 255);
        // Enclosed white interior hole is NOT connected to border, so it stays opaque.
        expect(decoded.getPixel(11, 11).a, 255);
      },
    );

    test(
      'ImageFilterPresetCatalog & NodePainter render all shape masks and mockup frames cleanly',
      () async {
        expect(
          ImageFilterPresetCatalog.presets.map((p) => p.id),
          containsAll(const [
            'vivid',
            'editorial',
            'mono',
            'warmFilm',
            'coolStudio',
            'highContrast',
          ]),
        );

        const rect = Rect.fromLTWH(0, 0, 200, 140);
        expect(
          NodePainter.buildImageShapeMaskPath(ImageShapeMask.none, rect),
          isNull,
        );
        for (final mask in ImageShapeMask.values) {
          if (mask == ImageShapeMask.none) continue;
          final path = NodePainter.buildImageShapeMaskPath(mask, rect);
          expect(path, isNotNull);
          expect(path!.getBounds().isEmpty, isFalse);
        }

        // Paint each mockup frame + shape mask + filter preset onto offscreen canvas.
        final cache = CanvasImageCache();
        for (final frame in ImageMockupFrame.values) {
          final node = CanvasNode(
            id: 'img-${frame.name}',
            type: NodeType.image,
            x: 0,
            y: 0,
            width: 220,
            height: 160,
            payload: ImagePayload(
              shapeMask: frame == ImageMockupFrame.none
                  ? ImageShapeMask.star
                  : ImageShapeMask.roundedRect,
              filterPresetId: 'vivid',
              mockupFrame: frame,
              hasShadow: true,
              strokeColor: const Color(0xFF38BDF8),
              strokeWidth: 1.5,
            ),
          );
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, 240, 180));
          NodePainter.paint(
            canvas,
            node,
            renderTokens: CanvasRenderTokens.dark,
            imageCache: cache,
          );
          final picture = recorder.endRecording();
          final image = await picture.toImage(64, 48);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          picture.dispose();
          expect(bytes, isNotNull);
          expect(bytes!.lengthInBytes, greaterThan(0));
        }
      },
    );
  });

  group('AI Deck Generator MCP Tool & DecksFormatToolbarStrip', () {
    test(
      'generate_deck is registered as a write tool and builds Brand Kit slides via MCP registry',
      () async {
        expect(
          aiCanvasAgentTools.any((tool) => tool.name == 'generate_deck'),
          isTrue,
        );
        expect(aiCanvasWriteToolNames.contains('generate_deck'), isTrue);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        final registry = container.read(mcpToolRegistryProvider);

        // Blocked when read-only
        await expectLater(
          () => registry.invokeTool(
            'generate_deck',
            {'markdown': '# Launch\n## Summary\n- Fast'},
            externalIde: true,
            allowWrites: false,
          ),
          throwsA(isA<McpJsonRpcException>()),
        );

        // Succeeds when writes enabled (markdown mode + explicit starter brandKitId)
        final mdResult = await registry.invokeTool(
          'generate_deck',
          {
            'markdown':
                '# Q4 Product Review\nShipping faster together\n\n## Key Metrics\n- +42% YoY ARR\n- 99.95% Uptime\nNotes: Call out reliability gains.\n\n## Next Steps\n- Ship Wave 4\n- Launch Mobile Remote',
            'format': 'instagramStory',
            'brandKitId': 'emerald',
          },
          externalIde: true,
          allowWrites: true,
        );

        expect(mdResult['ok'], isTrue);
        expect(mdResult['format'], 'instagramStory');
        expect(mdResult['brandKitId'], 'starter.emerald');
        expect(mdResult['slideCount'], 3);
        final nodesAfterMd = container.read(documentNodesProvider);
        final slideFrames = nodesAfterMd
            .where((n) => n.type == NodeType.frame && n.parentId == null)
            .toList();
        expect(slideFrames.length, 3);
        expect(slideFrames.first.width, 540.0); // 1080 * 0.5
        expect(slideFrames.first.height, 960.0); // 1920 * 0.5
        expect(
          (slideFrames.first.payload as FramePayload).background,
          Color(WorkspaceDeckTheme.emerald.backgroundArgb),
        );

        // Structured title + slides mode appends non-overlapping slides
        final structResult = await registry.invokeTool(
          'generate_deck',
          {
            'title': 'Board Update',
            'slides': [
              {
                'title': 'Executive Summary',
                'bullets': ['Revenue on track', 'Margins expanded'],
                'speakerNotes': 'Keep intro crisp.',
              },
              {
                'title': 'Customer Quote',
                'quote': 'Varian replaced three tools for our team.',
                'quoteAttribution': 'VP Design',
              },
            ],
          },
          externalIde: true,
          allowWrites: true,
        );
        expect(structResult['ok'], isTrue);
        expect(structResult['slideCount'], 2);
        expect(
          container
              .read(documentNodesProvider)
              .where((n) => n.type == NodeType.frame && n.parentId == null)
              .length,
          5,
        );
      },
    );

    testWidgets(
      'DecksFormatToolbarStrip exposes vectorPdf export, Generate Deck, Sync Masters, and Brand Kit cascade',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final slide = _buildTwoSlideDeck().first;
        final container = ProviderContainer();
        addTearDown(container.dispose);

        var generateClicks = 0;
        var syncMasterClicks = 0;
        DeckExportFormat? chosenExport;
        WorkspaceBrandKit? appliedKit;
        bool? appliedAll;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: DecksFormatToolbarStrip(
                    nodes: [slide],
                    selectedNodeIds: {slide.id},
                    onInsertDeckFrame: (_) {},
                    onGenerateDeck: () => generateClicks++,
                    onSyncSlideMasters: () => syncMasterClicks++,
                    onApplyBrandKit: (kit, {required applyAll}) {
                      appliedKit = kit;
                      appliedAll = applyAll;
                    },
                    onExportDeck: (fmt) => chosenExport = fmt,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('decks-studio-generate-deck-btn')),
        );
        await tester.pumpAndSettle();
        expect(generateClicks, 1);

        await tester.tap(
          find.byKey(const ValueKey('decks-studio-sync-masters-btn')),
        );
        await tester.pumpAndSettle();
        expect(syncMasterClicks, 1);

        // Brand Kit selector updates selectedBrandKitIdProvider & fires callback
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-brand-kit-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-brand-kit-starter.coral')),
        );
        await tester.pumpAndSettle();
        expect(container.read(selectedBrandKitIdProvider), 'starter.coral');
        expect(appliedKit?.id, 'starter.coral');
        expect(appliedAll, isFalse);

        // Export menu includes Vector Print PDF
        await tester.tap(find.byKey(const ValueKey('decks-studio-export-btn')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('decks-studio-export-vector-pdf')),
        );
        await tester.pumpAndSettle();
        expect(chosenExport, DeckExportFormat.vectorPdf);
      },
    );
  });
}
