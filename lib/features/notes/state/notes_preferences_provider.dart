import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/state/auth_provider.dart';
import '../../settings/domain/settings_models.dart';
import '../../settings/state/settings_controller.dart';
import '../data/local_notes_vault_repository.dart';
import '../domain/notes_settings.dart';

const _notesSetting = 'notes';

final class NotesSettingsCodec extends JsonSettingsCodec<NotesSettings> {
  const NotesSettingsCodec() : super(encode: _encode, decode: _decode);

  static Object? _encode(NotesSettings value) => value.toJson();

  static NotesSettings _decode(Object? raw) => NotesSettings.fromJson(raw);
}

/// Resolves the Notes settings subject for the current account.
///
/// Signed-in non-anonymous users keep their own settings under
/// `(SettingsScope.user, user.id)`. Guest, signed-out, and anonymous sessions
/// share `(SettingsScope.device, localNotesGuestAccountId)` consistently.
/// Watching `authUserProvider` through `select` on the derived string keeps
/// provider recreation tied to identity changes only, not token refreshes
/// for the same user.
final notesSettingsAccountKeyProvider = Provider<String>((ref) {
  return ref.watch(
    authUserProvider.select((async) {
      final user = async.asData?.value;
      return (user != null && !user.isAnonymous)
          ? user.id
          : localNotesGuestAccountId;
    }),
  );
});

class NotesSettingsNotifier extends StateNotifier<NotesSettings> {
  NotesSettingsNotifier(
    this._repository, {
    required this.subjectKey,
    required this.scope,
    required this.subjectId,
  }) : super(NotesSettings.defaults) {
    ready = _load();
  }

  final SettingsRepository _repository;

  /// The reconciled account key this notifier was constructed for. Used as
  /// the generation fence so late writes from a previous subject never land
  /// under the current subject.
  final String subjectKey;
  final SettingsScope scope;
  final String subjectId;

  late final Future<void> ready;
  bool _userChanged = false;
  Future<void> _writeQueue = Future<void>.value();

  Future<void> _load() async {
    try {
      final envelope = await _repository.read<NotesSettings>(
        scope: scope,
        subjectId: subjectId,
        fallback: NotesSettings.defaults,
        codec: const NotesSettingsCodec(),
        setting: _notesSetting,
      );
      if (mounted && !_userChanged) state = envelope.value;
    } catch (error) {
      debugPrint('[Notes] Could not load notes settings: $error');
    }
  }

  /// Optimistically applies [settings] and persists it through the
  /// repository write queue. Rolls back to the pre-update value on failure.
  /// Writes always target this notifier's own (scope, subjectId); the
  /// fallback runtime subject is never written.
  Future<void> update(NotesSettings settings) async {
    final previous = state;
    _userChanged = true;
    state = settings;
    final operation = _writeQueue.then((_) async {
      try {
        await ready;
        await _repository.update<NotesSettings>(
          scope: scope,
          subjectId: subjectId,
          fallback: previous,
          codec: const NotesSettingsCodec(),
          change: (_) => settings,
          setting: _notesSetting,
        );
      } catch (error) {
        if (mounted && state == settings) state = previous;
        debugPrint('[Notes] Could not save notes settings: $error');
      }
    });
    _writeQueue = operation.catchError((_) {});
    await operation;
  }
}

final notesSettingsProvider =
    StateNotifierProvider<NotesSettingsNotifier, NotesSettings>((ref) {
      final subjectKey = ref.watch(notesSettingsAccountKeyProvider);
      final isGuest = subjectKey == localNotesGuestAccountId;
      return NotesSettingsNotifier(
        ref.watch(settingsRepositoryProvider),
        subjectKey: subjectKey,
        scope: isGuest ? SettingsScope.device : SettingsScope.user,
        subjectId: subjectKey,
      );
    });

/// Completes once the current subject's notes settings have loaded.
final notesSettingsReadyProvider = FutureProvider<void>((ref) async {
  await ref.read(notesSettingsProvider.notifier).ready;
});
