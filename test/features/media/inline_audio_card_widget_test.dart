import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/canvas/presentation/widgets/file_preview/transient_file_source_resolver.dart';
import 'package:varian/features/media/data/transient_media_source_resolver.dart';
import 'package:varian/features/media/inline_audio_card_widget.dart';

import '../../test_app.dart';

void main() {
  testWidgets('missing audio source renders tokenized local error card', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        const Center(
          child: SizedBox(
            width: 320,
            height: 160,
            child: InlineAudioCardWidget(
              title: 'Local track',
              artist: 'Fixture',
              description: 'No media source supplied',
              durationText: '00:00',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Audio unavailable'), findsOneWidget);
    expect(find.byTooltip('Retry'), findsOneWidget);
    final container = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(InlineAudioCardWidget),
            matching: find.byType(Container),
          )
          .first,
    );
    final decoration = container.decoration! as BoxDecoration;
    // Live theme panel token (shadcn-derived), not legacy AppTokens.dark.
    final cardContext = tester.element(find.byType(InlineAudioCardWidget));
    expect(decoration.color, cardContext.appTokens.panel);
    expect(decoration.borderRadius, BorderRadius.circular(AppRadius.control));
    expect(find.byType(Scaffold), findsNothing);
    final card = tester.getRect(find.byType(InlineAudioCardWidget));
    expect(card.width, 320);
    expect(card.height, 160);
    final retry = tester.getRect(find.byTooltip('Retry'));
    expect(retry.left, greaterThanOrEqualTo(card.left));
    expect(retry.right, lessThanOrEqualTo(card.right));
    expect(retry.top, greaterThanOrEqualTo(card.top));
    expect(retry.bottom, lessThanOrEqualTo(card.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact audio card exposes full long track metadata', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 90);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const title =
        'A Very Long Audio Track Name That Cannot Fit In The Compact Canvas Player';
    const artist =
        'A Creative Artist With A Long Name That Needs To Stay Discoverable';
    final sourceRead = Completer<Uint8List?>();
    final sourceResolver = TransientMediaSourceResolver(
      fileResolver: TransientFileSourceResolver(
        projectId: 'local-test-project',
        storageReader:
            ({
              required projectId,
              required storagePath,
              required source,
              required expectedUserId,
              required maxBytes,
            }) => sourceRead.future,
      ),
    );

    await tester.pumpWidget(
      testApp(
        Center(
          child: SizedBox(
            width: 320,
            height: 90,
            child: InlineAudioCardWidget(
              title: title,
              artist: artist,
              description: '',
              durationText: '00:00',
              storagePath: 'workspace/track.mp3',
              sourceResolver: sourceResolver,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byTooltip(title), findsOneWidget);
    expect(find.byTooltip('$artist • 00:00'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    sourceRead.complete(null);
  });
}
