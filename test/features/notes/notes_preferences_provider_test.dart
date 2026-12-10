import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/features/notes/data/local_notes_vault_repository.dart';
import 'package:varian/features/notes/domain/notes_settings.dart';
import 'package:varian/features/notes/state/notes_preferences_provider.dart';
import 'package:varian/features/settings/domain/settings_models.dart';
import 'package:varian/features/settings/state/settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget app(ProviderContainer container) {
    final theme = AppTheme.darkTheme;
    return UncontrolledProviderScope(
      container: container,
      child: WidgetsApp(
        color: const Color(0xFF000000),
        localizationsDelegates: const [
          CreativeStudioLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: CreativeStudioLocalizations.supportedLocales,
        builder: (context, child) =>
            AppThemeScope(data: theme, child: child ?? const SizedBox.shrink()),
      ),
    );
  }

  test('defaults load for a fresh guest subject', () async {
    final prefs = await SharedPreferences.getInstance();
    final repository = SettingsRepository(preferences: prefs);
    final container = ProviderContainer(
      overrides: [settingsRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    final notifier = container.read(notesSettingsProvider.notifier);
    expect(container.read(notesSettingsProvider), NotesSettings.defaults);
    await notifier.ready;
    expect(container.read(notesSettingsProvider), NotesSettings.defaults);
    expect(
      repository.key(
        scope: SettingsScope.device,
        subjectId: localNotesGuestAccountId,
        setting: 'notes',
      ),
      isNotEmpty,
    );
  });

  test('update persists and reloads with a new repository instance', () async {
    final prefs = await SharedPreferences.getInstance();
    final repository = SettingsRepository(preferences: prefs);
    final container = ProviderContainer(
      overrides: [settingsRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    final notifier = container.read(notesSettingsProvider.notifier);
    await notifier.ready;
    const updated = NotesSettings(
      defaultViewMode: NotesDefaultViewMode.split,
      startWithLeftSidebarOpen: false,
      startWithRightSidebarOpen: false,
      sortAlphabeticalByDefault: true,
    );
    await notifier.update(updated);
    expect(container.read(notesSettingsProvider), updated);

    final guestKey = repository.key(
      scope: SettingsScope.device,
      subjectId: localNotesGuestAccountId,
      setting: 'notes',
    );
    expect(prefs.containsKey(guestKey), isTrue, reason: guestKey);

    final reloadedRepository = SettingsRepository(preferences: prefs);
    final envelope = await reloadedRepository.read<NotesSettings>(
      scope: SettingsScope.device,
      subjectId: localNotesGuestAccountId,
      fallback: NotesSettings.defaults,
      codec: const NotesSettingsCodec(),
      setting: 'notes',
    );
    expect(envelope.value, updated);
  });

  test('two subjects stay isolated', () async {
    final prefs = await SharedPreferences.getInstance();
    final repository = SettingsRepository(preferences: prefs);

    await repository.update<NotesSettings>(
      scope: SettingsScope.device,
      subjectId: localNotesGuestAccountId,
      fallback: NotesSettings.defaults,
      codec: const NotesSettingsCodec(),
      change: (_) => const NotesSettings(
        defaultViewMode: NotesDefaultViewMode.reading,
        sortAlphabeticalByDefault: true,
      ),
      setting: 'notes',
    );
    await repository.update<NotesSettings>(
      scope: SettingsScope.user,
      subjectId: 'user-a',
      fallback: NotesSettings.defaults,
      codec: const NotesSettingsCodec(),
      change: (_) => const NotesSettings(
        defaultViewMode: NotesDefaultViewMode.split,
        startWithLeftSidebarOpen: false,
      ),
      setting: 'notes',
    );

    final guest = await repository.read<NotesSettings>(
      scope: SettingsScope.device,
      subjectId: localNotesGuestAccountId,
      fallback: NotesSettings.defaults,
      codec: const NotesSettingsCodec(),
      setting: 'notes',
    );
    final userA = await repository.read<NotesSettings>(
      scope: SettingsScope.user,
      subjectId: 'user-a',
      fallback: NotesSettings.defaults,
      codec: const NotesSettingsCodec(),
      setting: 'notes',
    );
    final userB = await repository.read<NotesSettings>(
      scope: SettingsScope.user,
      subjectId: 'user-b',
      fallback: NotesSettings.defaults,
      codec: const NotesSettingsCodec(),
      setting: 'notes',
    );

    expect(
      guest.value,
      const NotesSettings(
        defaultViewMode: NotesDefaultViewMode.reading,
        sortAlphabeticalByDefault: true,
      ),
    );
    expect(
      userA.value,
      const NotesSettings(
        defaultViewMode: NotesDefaultViewMode.split,
        startWithLeftSidebarOpen: false,
      ),
    );
    expect(userB.value, NotesSettings.defaults);
  });

  testWidgets('provider resolves guest subject through the account key', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final repository = SettingsRepository(preferences: prefs);
    final container = ProviderContainer(
      overrides: [settingsRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(app(container));
    await tester.pump();
    await container.read(notesSettingsProvider.notifier).ready;
    await tester.pump();

    expect(
      container.read(notesSettingsAccountKeyProvider),
      localNotesGuestAccountId,
    );
    final notifier = container.read(notesSettingsProvider.notifier);
    expect(notifier.scope, SettingsScope.device);
    expect(notifier.subjectId, localNotesGuestAccountId);
    expect(notifier.subjectKey, localNotesGuestAccountId);
  });
}
