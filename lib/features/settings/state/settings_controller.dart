import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../export/video_export_worker.dart';
import '../data/settings_repository.dart';
import '../domain/settings_models.dart';

export '../data/settings_repository.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository();
});

final settingsReadinessProvider = FutureProvider<void>((ref) async {
  await ref
      .read(settingsRepositoryProvider)
      .read<SettingsScope>(
        scope: SettingsScope.device,
        subjectId: 'runtime',
        fallback: SettingsScope.device,
        codec: const JsonSettingsCodec<SettingsScope>(
          encode: _encodeScope,
          decode: _decodeScope,
        ),
        setting: 'readiness',
      );
});

final settingsReadinessStateProvider = Provider<AsyncValue<void>>((ref) {
  return ref.watch(settingsReadinessProvider);
});

final settingsReadyProvider = Provider<bool>((ref) {
  return ref.watch(settingsReadinessProvider).hasValue;
});

final settingsReadinessErrorProvider = Provider<Object?>((ref) {
  return ref.watch(settingsReadinessProvider).error;
});

class VideoEncoderSettingsNotifier extends StateNotifier<VideoEncoderSettings> {
  final SettingsRepository _repository;
  final Completer<void> _readyCompleter = Completer<void>();

  static const _subjectId = 'runtime';
  static const _setting = 'video_encoder';
  static const _codec = VideoEncoderSettingsCodec();

  VideoEncoderSettingsNotifier(this._repository)
    : super(VideoEncoderSettings.defaults) {
    unawaited(_load());
  }

  Future<void> get ready => _readyCompleter.future;

  Future<void> _load() async {
    try {
      final envelope = await _repository.read<VideoEncoderSettings>(
        scope: SettingsScope.device,
        subjectId: _subjectId,
        fallback: VideoEncoderSettings.defaults,
        codec: _codec,
        setting: _setting,
      );
      if (mounted) {
        state = envelope.value;
      }
    } catch (error) {
      debugPrint('[Settings] Could not load video encoder settings: $error');
    } finally {
      if (!_readyCompleter.isCompleted) {
        _readyCompleter.complete();
      }
    }
  }

  Future<void> setFfmpegExecutablePath(String? path) async {
    final trimmed = path?.trim();
    final next = VideoEncoderSettings(
      ffmpegExecutablePath: trimmed == null || trimmed.isEmpty ? null : trimmed,
    );
    state = next;
    try {
      await _repository.update<VideoEncoderSettings>(
        scope: SettingsScope.device,
        subjectId: _subjectId,
        fallback: VideoEncoderSettings.defaults,
        codec: _codec,
        setting: _setting,
        change: (_) => next,
      );
    } catch (error) {
      debugPrint('[Settings] Could not save video encoder settings: $error');
    }
  }

  Future<void> clearFfmpegExecutablePath() => setFfmpegExecutablePath(null);
}

final videoEncoderSettingsProvider =
    StateNotifierProvider<VideoEncoderSettingsNotifier, VideoEncoderSettings>(
      (ref) =>
          VideoEncoderSettingsNotifier(ref.watch(settingsRepositoryProvider)),
    );

final configuredFfmpegExecutablePathProvider = Provider<String?>(
  (ref) => ref.watch(
    videoEncoderSettingsProvider.select(
      (settings) => settings.normalizedFfmpegExecutablePath,
    ),
  ),
);

final videoExportWorkerProvider = Provider<VideoExportWorker>(
  (ref) => createPlatformVideoExportWorker(
    configuredFfmpegPath: ref.watch(configuredFfmpegExecutablePathProvider),
  ),
);

Object _encodeScope(SettingsScope scope) => scope.name;

SettingsScope _decodeScope(Object? raw) => SettingsScope.values.firstWhere(
  (scope) => scope.name == raw?.toString(),
  orElse: () => SettingsScope.device,
);
