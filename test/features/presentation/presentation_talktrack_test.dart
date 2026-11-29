import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/presentation/domain/talktrack_recording.dart';
import 'package:varian/features/presentation/presentation_screen.dart';

import '../../test_app.dart';

CanvasDocument _twoFrameDocument() => CanvasDocument(
  projectId: 'talktrack-presentation',
  nodes: [
    CanvasNode(
      id: 'frame-1',
      type: NodeType.frame,
      x: 0,
      y: 0,
      width: 800,
      height: 600,
      payload: FramePayload(name: 'Intro'),
    ),
    CanvasNode(
      id: 'frame-2',
      type: NodeType.frame,
      x: 1200,
      y: 0,
      width: 800,
      height: 600,
      payload: FramePayload(name: 'Details'),
    ),
  ],
  updatedAt: DateTime.utc(2026, 11, 29),
);

void main() {
  testWidgets(
    'records Talktrack keyframes across frame transitions and plays/stops cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      TalktrackRecording? recorded;

      await tester.pumpWidget(
        testApp(
          PresentationScreen(
            document: _twoFrameDocument(),
            onTalktrackRecorded: (recording) => recorded = recording,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final recordButton = find.byKey(
        const ValueKey('presentation-talktrack-record'),
      );
      final playButton = find.byKey(
        const ValueKey('presentation-talktrack-play'),
      );

      expect(recordButton, findsOneWidget);
      expect(playButton, findsNothing);
      expect(
        tester.widget<UiIconButton>(recordButton).tooltip,
        'Record Talktrack',
      );

      await tester.tap(recordButton);
      await tester.pump();

      expect(
        tester.widget<UiIconButton>(recordButton).tooltip,
        'Stop Talktrack',
      );
      expect(find.text('REC TALKTRACK'), findsOneWidget);

      await tester.tap(find.byTooltip('Next Slide (Right Arrow / Space)'));
      await tester.pumpAndSettle();
      expect(find.text('SLIDE 2 / 2: Details'), findsOneWidget);

      await tester.tap(recordButton);
      await tester.pump();

      expect(recorded, isNotNull);
      expect(recorded!.keyframes.length, greaterThanOrEqualTo(2));
      expect(recorded!.keyframes.first.frameId, 'frame-1');
      expect(recorded!.keyframes.last.frameId, 'frame-2');
      expect(find.text('Talktrack saved (2 keyframes)'), findsOneWidget);

      expect(playButton, findsOneWidget);
      expect(tester.widget<UiIconButton>(playButton).tooltip, 'Play Talktrack');

      await tester.tap(playButton);
      await tester.pump();
      expect(tester.widget<UiIconButton>(playButton).tooltip, 'Stop Playback');

      await tester.tap(playButton);
      await tester.pump();
      expect(tester.widget<UiIconButton>(playButton).tooltip, 'Play Talktrack');

      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'plays initialTalktrack to completion and disposes cleanly mid-playback',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final initialTalktrack = TalktrackRecording(
        id: 'tt-initial',
        title: 'Saved Walkthrough',
        createdAt: DateTime.utc(2026, 11, 29),
        durationMs: 200,
        keyframes: const [
          TalktrackKeyframe(
            timestampMs: 0,
            viewport: Viewport(x: 0, y: 0, zoom: 1.0),
            frameId: 'frame-1',
          ),
          TalktrackKeyframe(
            timestampMs: 200,
            viewport: Viewport(x: -600, y: 0, zoom: 1.0),
            frameId: 'frame-2',
          ),
        ],
      );

      await tester.pumpWidget(
        testApp(
          PresentationScreen(
            document: _twoFrameDocument(),
            initialTalktrack: initialTalktrack,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final playButton = find.byKey(
        const ValueKey('presentation-talktrack-play'),
      );
      expect(playButton, findsOneWidget);

      await tester.tap(playButton);
      await tester.pump();
      expect(tester.widget<UiIconButton>(playButton).tooltip, 'Stop Playback');

      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.widget<UiIconButton>(playButton).tooltip, 'Stop Playback');

      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.widget<UiIconButton>(playButton).tooltip, 'Play Talktrack');
      expect(find.text('SLIDE 2 / 2: Details'), findsOneWidget);

      // Start playback again and dispose mid-flight to confirm no timer leaks.
      await tester.tap(playButton);
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.widget<UiIconButton>(playButton).tooltip, 'Stop Playback');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    },
  );
}
