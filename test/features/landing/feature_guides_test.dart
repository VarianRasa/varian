import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/landing/presentation/feature_guides.dart';
import 'package:varian/features/landing/presentation/guide_media.dart';

void main() {
  test('each article has two distinct frames and three playable examples', () {
    for (final guide in featureGuides) {
      final recording = guide.recording;
      final examples = [recording, ...guide.related];
      expect(examples, hasLength(3));
      expect(examples.toSet(), hasLength(3), reason: guide.slug);
      expect(examples.every((item) => item.hasVideo), isTrue);
      final scenes = guideScenes[recording.slug]!;
      expect(scenes.first.en, isNot(scenes.last.en));
      expect(scenes.first.id, isNot(scenes.last.id));
      final frames = [
        for (final index in [0, 1])
          File(
            'web/guide-scenes/${recording.slug}-$index.webp',
          ).readAsBytesSync(),
      ];
      expect(frames.first, isNot(equals(frames.last)), reason: guide.slug);
    }
  });

  test('Every guide has a unique deep link and both translations', () {
    final slugs = <String>{};
    for (final guide in featureGuides) {
      expect(guide.slug, matches(RegExp(r'^[a-z0-9-]+$')));
      expect(slugs.add(guide.slug), isTrue, reason: guide.slug);
      for (final copy in [guide.title, guide.summary, guide.instructions]) {
        expect(copy.en.trim(), isNotEmpty);
        expect(copy.id.trim(), isNotEmpty);
      }
    }
  });

  test('Guide recordings match all shipped clips and posters', () {
    final clips = featureGuides
        .where((guide) => guide.hasVideo)
        .map((guide) => 'landing-${guide.slug}');
    for (final extension in ['.mp4', '.webp']) {
      final files = Directory('web/feature-videos')
          .listSync()
          .map((file) => file.uri.pathSegments.last)
          .where((name) => name.endsWith(extension));
      expect(files, unorderedEquals(clips.map((slug) => '$slug$extension')));
    }
  });

  test('Search matches names and instructions in both languages', () {
    final guide = featureGuides.singleWhere((item) => item.slug == 'model3d');
    expect(guide.matches('  GLB '), isTrue);
    expect(guide.matches('putar'), isTrue);
    expect(guide.matches('wireframe'), isTrue);
    expect(guide.matches('Inbox'), isFalse);
  });
}
