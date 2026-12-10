import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:varian/domain/models/workspace_governance.dart';
import 'package:varian/features/mutation_review/domain/mutation_plan.dart';
import 'package:varian/features/settings/data/settings_mutation_adapter.dart';
import 'package:varian/features/settings/data/settings_repository.dart';
import 'package:varian/features/settings/domain/settings_models.dart';

const _accessibilityCodec = AccessibilitySettingsCodec();

final _mapCodec = JsonSettingsCodec<Map<String, dynamic>>(
  encode: (value) => value,
  decode: (raw) => Map<String, dynamic>.from(raw as Map),
);

/// Platform store that fails every write with a recognizable error.
///
/// Delegates reads (and everything else) to the wrapped store so seeding
/// and reads keep working; only `setString` — the persist path the
/// repository uses — throws. Rollback restores in the repository also hit
/// this store and are swallowed there, as designed.
class _FailingSharedPreferencesStore extends SharedPreferencesStorePlatform {
  final SharedPreferencesStorePlatform _inner;

  _FailingSharedPreferencesStore(this._inner);

  static const String failureMessage =
      'persist failed token=new-token-value '
      'key=settings:device:device-a:accessibility';

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (valueType == 'String') {
      throw Exception(failureMessage);
    }
    return _inner.setValue(valueType, key, value);
  }

  @override
  Future<bool> remove(String key) => _inner.remove(key);

  @override
  Future<Map<String, Object>> getAll() => _inner.getAll();

  @override
  Future<bool> clear() => _inner.clear();
}

Future<SettingsRepository> _repository() async {
  SharedPreferences.setMockInitialValues({});
  return SettingsRepository(preferences: await SharedPreferences.getInstance());
}

Future<SettingsEnvelope<AccessibilitySettings>> _seedAccessibility(
  SettingsRepository repository, {
  SettingsScope scope = SettingsScope.device,
  String subjectId = 'device-a',
  String setting = 'accessibility',
  AccessibilitySettings Function(AccessibilitySettings current)? change,
}) {
  return repository.update<AccessibilitySettings>(
    scope: scope,
    subjectId: subjectId,
    setting: setting,
    fallback: const AccessibilitySettings(),
    codec: _accessibilityCodec,
    change: change ?? (current) => current,
  );
}

Future<MutationPlanResult<SettingsMutationBinding<AccessibilitySettings>>>
_buildAccessibilityPlan(
  SettingsRepository repository, {
  SettingsScope scope = SettingsScope.device,
  String subjectId = 'device-a',
  String setting = 'accessibility',
  required AccessibilitySettings Function(AccessibilitySettings current) after,
}) {
  return SettingsMutationPlanner.buildPlan<AccessibilitySettings>(
    repository: repository,
    scope: scope,
    subjectId: subjectId,
    setting: setting,
    fallback: const AccessibilitySettings(),
    codec: _accessibilityCodec,
    after: after,
  );
}

Future<SettingsEnvelope<AccessibilitySettings>> _readAccessibility(
  SettingsRepository repository, {
  SettingsScope scope = SettingsScope.device,
  String subjectId = 'device-a',
  String setting = 'accessibility',
}) {
  return repository.read<AccessibilitySettings>(
    scope: scope,
    subjectId: subjectId,
    setting: setting,
    fallback: const AccessibilitySettings(),
    codec: _accessibilityCodec,
  );
}

/// Rebuilds [plan] with selected parts replaced, mimicking a caller that
/// tampered with (or corrupted) a reviewed settings plan after creation.
MutationPlan<SettingsMutationBinding<AccessibilitySettings>> _tamperedPlan(
  MutationPlan<SettingsMutationBinding<AccessibilitySettings>> plan, {
  List<MutationDiffEntry>? entries,
  List<String>? subjectIds,
  MutationPlanBasis? basisGuard,
  List<SettingsMutationBinding<AccessibilitySettings>>? bindings,
}) {
  return MutationPlan<SettingsMutationBinding<AccessibilitySettings>>(
    id: plan.id,
    label: plan.label,
    createdAt: plan.createdAt,
    entries: entries ?? plan.entries,
    subjectIds: subjectIds ?? plan.subjectIds,
    basisGuard: basisGuard ?? plan.basisGuard,
    bindings: bindings ?? plan.bindings,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('SettingsMutationPlanner', () {
    test('menangkap revision saat read sebagai basis guard settings', () async {
      final repository = await _repository();
      await _seedAccessibility(
        repository,
        change: (current) => current.copyWith(locale: 'id'),
      );

      final result = await _buildAccessibilityPlan(
        repository,
        after: (current) => current.copyWith(largerText: true),
      );

      expect(
        result,
        isA<
          MutationPlanReady<SettingsMutationBinding<AccessibilitySettings>>
        >(),
      );
      final plan = result.plan;
      expect(plan.basisGuard, const SettingsRevisionBasis(1));
      expect(plan.subjectIds, [
        repository.key(
          scope: SettingsScope.device,
          subjectId: 'device-a',
          setting: 'accessibility',
        ),
      ]);
      expect(plan.entries.map((entry) => entry.path), ['largerText']);
      expect(plan.entries.single.before, false);
      expect(plan.entries.single.after, true);
      expect(plan.entries.single.nodeId, isNull);
      final binding = plan.bindings.single;
      expect(binding.scope, SettingsScope.device);
      expect(binding.subjectId, 'device-a');
      expect(binding.setting, 'accessibility');
      expect(binding.beforeRevision, 1);
      expect(binding.beforeValue.locale, 'id');
      expect(binding.afterValue.largerText, true);

      // Membangun plan tidak boleh menulis apa pun.
      final stored = await _readAccessibility(repository);
      expect(stored.revision, 1);
      expect(stored.value.largerText, false);
    });

    test(
      'plan pada kunci yang belum pernah tertulis memakai basis 0',
      () async {
        final repository = await _repository();

        final result = await _buildAccessibilityPlan(
          repository,
          after: (current) => current.copyWith(largerText: true),
        );

        expect(result.plan.basisGuard, const SettingsRevisionBasis(0));
        expect(result.plan.bindings.single.beforeRevision, 0);
      },
    );

    test('diff kosong ditolak sebagai noChanges tanpa menulis', () async {
      final repository = await _repository();
      await _seedAccessibility(repository);

      final result = await _buildAccessibilityPlan(
        repository,
        after: (current) => current,
      );

      expect(
        result,
        isA<MutationPlanRejected<SettingsMutationBinding<dynamic>>>(),
      );
      expect(result.reason, MutationPlanRejectionReason.noChanges);
      expect(result.planOrNull, isNull);
      final stored = await _readAccessibility(repository);
      expect(stored.revision, 1);
    });

    test(
      'nilai after non-finite ditolak invalidPlanInput tanpa throw',
      () async {
        final repository = await _repository();
        await repository.update<Map<String, dynamic>>(
          scope: SettingsScope.device,
          subjectId: 'device-a',
          setting: 'prefs',
          fallback: const {'volume': 1.0},
          codec: _mapCodec,
          change: (current) => current,
        );

        MutationPlanResult<SettingsMutationBinding<Map<String, dynamic>>>
        result;
        try {
          result =
              await SettingsMutationPlanner.buildPlan<Map<String, dynamic>>(
                repository: repository,
                scope: SettingsScope.device,
                subjectId: 'device-a',
                setting: 'prefs',
                fallback: const {'volume': 1.0},
                codec: _mapCodec,
                after: (_) => {'volume': double.infinity},
              );
        } on Object catch (error) {
          fail('buildPlan melempar ${error.runtimeType} alih-alih rejection');
        }

        expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
        expect(result.planOrNull, isNull);
      },
    );

    test('subjectId kosong ditolak invalidPlanInput tanpa throw', () async {
      final repository = await _repository();

      MutationPlanResult<SettingsMutationBinding<AccessibilitySettings>> result;
      try {
        result = await _buildAccessibilityPlan(
          repository,
          subjectId: '   ',
          after: (current) => current.copyWith(largerText: true),
        );
      } on Object catch (error) {
        fail('buildPlan melempar ${error.runtimeType} alih-alih rejection');
      }

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.planOrNull, isNull);
    });

    test('callback after yang melempar ditolak invalidPlanInput', () async {
      final repository = await _repository();
      await _seedAccessibility(repository);

      MutationPlanResult<SettingsMutationBinding<AccessibilitySettings>> result;
      try {
        result = await SettingsMutationPlanner.buildPlan<AccessibilitySettings>(
          repository: repository,
          scope: SettingsScope.device,
          subjectId: 'device-a',
          setting: 'accessibility',
          fallback: const AccessibilitySettings(),
          codec: _accessibilityCodec,
          after: (_) => throw StateError('after gagal rahasia'),
        );
      } on Object catch (error) {
        fail('buildPlan melempar ${error.runtimeType} alih-alih rejection');
      }

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.planOrNull, isNull);
      final stored = await _readAccessibility(repository);
      expect(stored.revision, 1);
    });

    test('codec encode yang melempar ditolak invalidPlanInput', () async {
      final repository = await _repository();
      await _seedAccessibility(repository);

      final throwingCodec = JsonSettingsCodec<AccessibilitySettings>(
        encode: (_) => throw const FormatException('encode rahasia'),
        decode: (raw) => AccessibilitySettings.fromJson(raw),
      );

      MutationPlanResult<SettingsMutationBinding<AccessibilitySettings>> result;
      try {
        result = await SettingsMutationPlanner.buildPlan<AccessibilitySettings>(
          repository: repository,
          scope: SettingsScope.device,
          subjectId: 'device-a',
          setting: 'accessibility',
          fallback: const AccessibilitySettings(),
          codec: throwingCodec,
          after: (current) => current.copyWith(largerText: true),
        );
      } on Object catch (error) {
        fail('buildPlan melempar ${error.runtimeType} alih-alih rejection');
      }

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.planOrNull, isNull);
      final stored = await _readAccessibility(repository);
      expect(stored.revision, 1);
    });
  });

  group('SettingsMutationApplier.apply', () {
    test(
      'apply sukses menaikkan revision tepat satu dan menulis nilai',
      () async {
        final repository = await _repository();
        await _seedAccessibility(repository);
        final plan = (await _buildAccessibilityPlan(
          repository,
          after: (current) => current.copyWith(largerText: true),
        )).plan;
        final applier = SettingsMutationApplier(repository: repository);

        final result = await applier.apply(plan, codec: _accessibilityCodec);

        expect(
          result,
          isA<
            MutationApplyApplied<
              SettingsMutationBinding<AccessibilitySettings>,
              SettingsEnvelope<AccessibilitySettings>
            >
          >(),
        );
        expect(result.command!.revision, 2);
        expect(result.command!.value.largerText, true);
        final stored = await _readAccessibility(repository);
        expect(stored.revision, 2);
        expect(stored.value.largerText, true);
      },
    );

    test(
      'konflik revision dari tulis eksternal menjadi staleBasis tanpa perubahan',
      () async {
        final repository = await _repository();
        await _seedAccessibility(repository);
        final plan = (await _buildAccessibilityPlan(
          repository,
          after: (current) => current.copyWith(largerText: true),
        )).plan;
        final external = await _seedAccessibility(
          repository,
          change: (current) => current.copyWith(highContrast: true),
        );
        expect(external.revision, 2);
        final applier = SettingsMutationApplier(repository: repository);

        final result = await applier.apply(plan, codec: _accessibilityCodec);

        expect(result.reason, MutationPlanRejectionReason.staleBasis);
        expect(result.command, isNull);
        final stored = await _readAccessibility(repository);
        expect(stored.revision, 2);
        expect(stored.value.largerText, false);
        expect(stored.value.highContrast, true);
      },
    );

    test('plan tanpa basis revision settings tidak dapat di-apply', () async {
      final repository = await _repository();
      await _seedAccessibility(repository);
      final plan = (await _buildAccessibilityPlan(
        repository,
        after: (current) => current.copyWith(largerText: true),
      )).plan;
      final forged = _tamperedPlan(
        plan,
        basisGuard: const MutationPlanBasis.canvasFingerprint('fp-canvas'),
      );
      final applier = SettingsMutationApplier(repository: repository);

      final result = await applier.apply(forged, codec: _accessibilityCodec);

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.command, isNull);
      final stored = await _readAccessibility(repository);
      expect(stored.revision, 1);
      expect(stored.value.largerText, false);
    });

    test('basis revision yang tidak cocok dengan binding ditolak', () async {
      final repository = await _repository();
      await _seedAccessibility(repository);
      final plan = (await _buildAccessibilityPlan(
        repository,
        after: (current) => current.copyWith(largerText: true),
      )).plan;
      final forged = _tamperedPlan(
        plan,
        basisGuard: const MutationPlanBasis.settingsRevision(99),
      );
      final applier = SettingsMutationApplier(repository: repository);

      final result = await applier.apply(forged, codec: _accessibilityCodec);

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.command, isNull);
      final stored = await _readAccessibility(repository);
      expect(stored.revision, 1);
    });

    test('entries yang diganti sesudah review ditolak tanpa menulis', () async {
      final repository = await _repository();
      await _seedAccessibility(repository);
      final plan = (await _buildAccessibilityPlan(
        repository,
        after: (current) => current.copyWith(largerText: true),
      )).plan;
      final forged = _tamperedPlan(
        plan,
        entries: const [
          MutationDiffEntry(path: 'largerText', before: false, after: 'palsu'),
        ],
      );
      final applier = SettingsMutationApplier(repository: repository);

      final result = await applier.apply(forged, codec: _accessibilityCodec);

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.command, isNull);
      final stored = await _readAccessibility(repository);
      expect(stored.revision, 1);
      expect(stored.value.largerText, false);
    });

    test('subjectIds yang diacak ditolak tanpa menulis', () async {
      final repository = await _repository();
      await _seedAccessibility(repository);
      final plan = (await _buildAccessibilityPlan(
        repository,
        after: (current) => current.copyWith(largerText: true),
      )).plan;
      final forged = _tamperedPlan(plan, subjectIds: const ['subjek-lain']);
      final applier = SettingsMutationApplier(repository: repository);

      final result = await applier.apply(forged, codec: _accessibilityCodec);

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.command, isNull);
      final stored = await _readAccessibility(repository);
      expect(stored.revision, 1);
    });

    test('plan entries kosong ditolak tanpa menulis', () async {
      final repository = await _repository();
      await _seedAccessibility(repository);
      final plan = (await _buildAccessibilityPlan(
        repository,
        after: (current) => current.copyWith(largerText: true),
      )).plan;
      final forged = _tamperedPlan(plan, entries: const []);
      final applier = SettingsMutationApplier(repository: repository);

      MutationApplyResult<
        SettingsMutationBinding<AccessibilitySettings>,
        SettingsEnvelope<AccessibilitySettings>
      >
      result;
      try {
        result = await applier.apply(forged, codec: _accessibilityCodec);
      } on Object catch (error) {
        fail('apply melempar ${error.runtimeType} alih-alih rejection');
      }

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.command, isNull);
      final stored = await _readAccessibility(repository);
      expect(stored.revision, 1);
      expect(stored.value.largerText, false);
    });

    test(
      'binding subjectId kosong ditolak invalidPlanInput tanpa throw',
      () async {
        final repository = await _repository();
        await _seedAccessibility(repository);
        final plan = (await _buildAccessibilityPlan(
          repository,
          after: (current) => current.copyWith(largerText: true),
        )).plan;
        final original = plan.bindings.single;
        final forgedBinding = SettingsMutationBinding<AccessibilitySettings>(
          scope: original.scope,
          subjectId: '   ',
          setting: original.setting,
          beforeValue: original.beforeValue,
          afterValue: original.afterValue,
          beforeRevision: original.beforeRevision,
        );
        final forged = _tamperedPlan(plan, bindings: [forgedBinding]);
        final applier = SettingsMutationApplier(repository: repository);

        MutationApplyResult<
          SettingsMutationBinding<AccessibilitySettings>,
          SettingsEnvelope<AccessibilitySettings>
        >
        result;
        try {
          result = await applier.apply(forged, codec: _accessibilityCodec);
        } on Object catch (error) {
          fail('apply melempar ${error.runtimeType} alih-alih rejection');
        }

        expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
        expect(result.command, isNull);
        final stored = await _readAccessibility(repository);
        expect(stored.revision, 1);
        expect(stored.value.largerText, false);
      },
    );

    test(
      'binding setting kosong ditolak invalidPlanInput tanpa throw',
      () async {
        final repository = await _repository();
        await _seedAccessibility(repository);
        final plan = (await _buildAccessibilityPlan(
          repository,
          after: (current) => current.copyWith(largerText: true),
        )).plan;
        final original = plan.bindings.single;
        final forgedBinding = SettingsMutationBinding<AccessibilitySettings>(
          scope: original.scope,
          subjectId: original.subjectId,
          setting: '   ',
          beforeValue: original.beforeValue,
          afterValue: original.afterValue,
          beforeRevision: original.beforeRevision,
        );
        final forged = _tamperedPlan(plan, bindings: [forgedBinding]);
        final applier = SettingsMutationApplier(repository: repository);

        MutationApplyResult<
          SettingsMutationBinding<AccessibilitySettings>,
          SettingsEnvelope<AccessibilitySettings>
        >
        result;
        try {
          result = await applier.apply(forged, codec: _accessibilityCodec);
        } on Object catch (error) {
          fail('apply melempar ${error.runtimeType} alih-alih rejection');
        }

        expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
        expect(result.command, isNull);
        final stored = await _readAccessibility(repository);
        expect(stored.revision, 1);
      },
    );

    test('bindings ganda ditolak tanpa menulis', () async {
      final repository = await _repository();
      await _seedAccessibility(repository);
      final plan = (await _buildAccessibilityPlan(
        repository,
        after: (current) => current.copyWith(largerText: true),
      )).plan;
      final forged = _tamperedPlan(
        plan,
        bindings: [plan.bindings.single, plan.bindings.single],
      );
      final applier = SettingsMutationApplier(repository: repository);

      final result = await applier.apply(forged, codec: _accessibilityCodec);

      expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
      expect(result.command, isNull);
      final stored = await _readAccessibility(repository);
      expect(stored.revision, 1);
    });

    test('apply tetap terisolasi per scope, subject, dan setting', () async {
      final repository = await _repository();
      await _seedAccessibility(
        repository,
        scope: SettingsScope.user,
        subjectId: 'account-a',
        change: (current) => current.copyWith(locale: 'id'),
      );
      await _seedAccessibility(
        repository,
        scope: SettingsScope.user,
        subjectId: 'account-b',
        change: (current) => current.copyWith(locale: 'en'),
      );
      await _seedAccessibility(
        repository,
        scope: SettingsScope.user,
        subjectId: 'account-a',
        setting: 'theme',
        change: (current) => current.copyWith(locale: 'ms'),
      );
      final plan = (await _buildAccessibilityPlan(
        repository,
        scope: SettingsScope.user,
        subjectId: 'account-a',
        after: (current) => current.copyWith(largerText: true),
      )).plan;
      final applier = SettingsMutationApplier(repository: repository);

      final result = await applier.apply(plan, codec: _accessibilityCodec);

      expect(result.reason, isNull);
      final target = await _readAccessibility(
        repository,
        scope: SettingsScope.user,
        subjectId: 'account-a',
      );
      expect(target.value.largerText, true);
      expect(target.revision, 2);
      final otherAccount = await _readAccessibility(
        repository,
        scope: SettingsScope.user,
        subjectId: 'account-b',
      );
      expect(otherAccount.value.largerText, false);
      expect(otherAccount.revision, 1);
      final otherSetting = await _readAccessibility(
        repository,
        scope: SettingsScope.user,
        subjectId: 'account-a',
        setting: 'theme',
      );
      expect(otherSetting.value.largerText, false);
      expect(otherSetting.revision, 1);
    });

    test(
      'kegagalan persist lain menjadi applyFailed membawa penyebab',
      () async {
        final repository = await _repository();
        await _seedAccessibility(repository);
        final plan = (await _buildAccessibilityPlan(
          repository,
          after: (current) => current.copyWith(largerText: true),
        )).plan;

        // SharedPreferences 2.5.5 legacy writes through the platform store
        // and only updates its cache on success, so substituting the store
        // at the test seam makes setString fail exactly like a real
        // persistence error. The repository's rollback restore also fails
        // against this store and is swallowed by the repository, keeping
        // the original error observable.
        final preferences = await SharedPreferences.getInstance();
        final originalStore = SharedPreferencesStorePlatform.instance;
        final failingStore = _FailingSharedPreferencesStore(originalStore);
        SharedPreferencesStorePlatform.instance = failingStore;
        addTearDown(() async {
          SharedPreferencesStorePlatform.instance = originalStore;
          await preferences.reload();
        });

        final applier = SettingsMutationApplier(repository: repository);
        final result = await applier.apply(plan, codec: _accessibilityCodec);

        expect(
          result,
          isA<
            MutationApplyRejected<
              SettingsMutationBinding<AccessibilitySettings>,
              SettingsEnvelope<AccessibilitySettings>
            >
          >(),
        );
        expect(result.reason, MutationPlanRejectionReason.applyFailed);
        final detail =
            (result
                    as MutationApplyRejected<
                      SettingsMutationBinding<AccessibilitySettings>,
                      SettingsEnvelope<AccessibilitySettings>
                    >)
                .detail;
        expect(detail, isNot(contains('new-token-value')));
        expect(detail, isNot(contains('settings:device:device-a')));
        expect(detail, contains('Exception'));
        final stored = await _readAccessibility(repository);
        expect(stored.revision, 1);
        expect(stored.value.largerText, false);
      },
    );
  });

  group('redaksi material rahasia pada entri diff', () {
    test(
      'field sensitif teredaksi di entries tetapi nilai asli tetap tertulis',
      () async {
        final repository = await _repository();
        await repository.update<Map<String, dynamic>>(
          scope: SettingsScope.device,
          subjectId: 'device-a',
          setting: 'prefs',
          fallback: const {'theme': 'light', 'token': 'old-token-value'},
          codec: _mapCodec,
          change: (current) => current,
        );

        final result =
            await SettingsMutationPlanner.buildPlan<Map<String, dynamic>>(
              repository: repository,
              scope: SettingsScope.device,
              subjectId: 'device-a',
              setting: 'prefs',
              fallback: const {'theme': 'light', 'token': 'old-token-value'},
              codec: _mapCodec,
              after: (current) => {
                ...current,
                'theme': 'dark',
                'token': 'new-token-value',
              },
            );

        expect(
          result,
          isA<
            MutationPlanReady<SettingsMutationBinding<Map<String, dynamic>>>
          >(),
        );
        final plan = result.plan;
        final byPath = {for (final entry in plan.entries) entry.path: entry};
        expect(byPath.keys, containsAll(<String>['theme', 'token']));
        expect(byPath['theme']!.before, 'light');
        expect(byPath['theme']!.after, 'dark');
        expect(byPath['token']!.before, SettingsMutationRedaction.placeholder);
        expect(byPath['token']!.after, SettingsMutationRedaction.placeholder);
        expect(plan.entries.toString(), isNot(contains('old-token-value')));
        expect(plan.entries.toString(), isNot(contains('new-token-value')));

        final applier = SettingsMutationApplier(repository: repository);
        final applied = await applier.apply(plan, codec: _mapCodec);
        expect(applied.reason, isNull);
        final stored = await repository.read<Map<String, dynamic>>(
          scope: SettingsScope.device,
          subjectId: 'device-a',
          setting: 'prefs',
          fallback: const {'theme': 'light', 'token': 'old-token-value'},
          codec: _mapCodec,
        );
        expect(stored.value['theme'], 'dark');
        expect(stored.value['token'], 'new-token-value');
      },
    );

    test('path eksplisit pada redactedPaths ikut teredaksi', () async {
      final repository = await _repository();
      await repository.update<Map<String, dynamic>>(
        scope: SettingsScope.device,
        subjectId: 'device-a',
        setting: 'prefs',
        fallback: const {'endpoint': 'https://old.example', 'theme': 'light'},
        codec: _mapCodec,
        change: (current) => current,
      );

      final result =
          await SettingsMutationPlanner.buildPlan<Map<String, dynamic>>(
            repository: repository,
            scope: SettingsScope.device,
            subjectId: 'device-a',
            setting: 'prefs',
            fallback: const {
              'endpoint': 'https://old.example',
              'theme': 'light',
            },
            codec: _mapCodec,
            redactedPaths: const {'endpoint'},
            after: (current) => {
              ...current,
              'endpoint': 'https://new.example',
              'theme': 'dark',
            },
          );

      final byPath = {
        for (final entry in result.plan.entries) entry.path: entry,
      };
      expect(byPath['endpoint']!.before, SettingsMutationRedaction.placeholder);
      expect(byPath['endpoint']!.after, SettingsMutationRedaction.placeholder);
      expect(byPath['theme']!.after, 'dark');

      final applier = SettingsMutationApplier(repository: repository);
      final applied = await applier.apply(result.plan, codec: _mapCodec);
      expect(applied.reason, isNull);
      final stored = await repository.read<Map<String, dynamic>>(
        scope: SettingsScope.device,
        subjectId: 'device-a',
        setting: 'prefs',
        fallback: const {'endpoint': 'https://old.example', 'theme': 'light'},
        codec: _mapCodec,
      );
      expect(stored.value['endpoint'], 'https://new.example');
    });

    Future<SettingsEnvelope<Map<String, dynamic>>> seedPrefs(
      SettingsRepository repository,
      Map<String, dynamic> value,
    ) {
      return repository.update<Map<String, dynamic>>(
        scope: SettingsScope.device,
        subjectId: 'device-a',
        setting: 'prefs',
        fallback: value,
        codec: _mapCodec,
        change: (current) => value,
      );
    }

    Future<MutationPlanResult<SettingsMutationBinding<Map<String, dynamic>>>>
    buildPrefs(
      SettingsRepository repository,
      Map<String, dynamic> after, {
      Set<String> redactedPaths = const {},
    }) {
      return SettingsMutationPlanner.buildPlan<Map<String, dynamic>>(
        repository: repository,
        scope: SettingsScope.device,
        subjectId: 'device-a',
        setting: 'prefs',
        fallback: const {},
        codec: _mapCodec,
        redactedPaths: redactedPaths,
        after: (_) => after,
      );
    }

    Map<String, MutationDiffEntry> byPath(
      MutationPlanResult<SettingsMutationBinding<Map<String, dynamic>>> result,
    ) {
      return {for (final entry in result.plan.entries) entry.path: entry};
    }

    test('rahasia dalam list nested teredaksi oleh nilai', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'displayName': 'Ada',
        'aliases': ['x-api-key-123'],
      });

      final result = await buildPrefs(repository, {
        'displayName': 'Grace',
        'aliases': ['x-api-key-456'],
      });

      final entries = byPath(result);
      expect(entries['displayName']!.before, 'Ada');
      expect(entries['displayName']!.after, 'Grace');
      expect(entries['aliases']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['aliases']!.after, SettingsMutationRedaction.placeholder);
      expect(result.plan.entries.toString(), isNot(contains('x-api-key-123')));
      expect(result.plan.entries.toString(), isNot(contains('x-api-key-456')));
    });

    test('replacement map ke scalar dengan rahasia di map teredaksi', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'displayName': 'Ada',
        'profile': {'apiKey': 'old-secret-value', 'theme': 'light'},
      });

      final result = await buildPrefs(repository, {
        'displayName': 'Grace',
        'profile': 'redacted-profile',
      });

      final entries = byPath(result);
      expect(entries['displayName']!.after, 'Grace');
      expect(entries['profile']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['profile']!.after, SettingsMutationRedaction.placeholder);
      expect(
        result.plan.entries.toString(),
        isNot(contains('old-secret-value')),
      );
      expect(
        result.plan.entries.toString(),
        isNot(contains('redacted-profile')),
      );
    });

    test('varian key api.key teredaksi', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'api.key': 'old-dot-secret',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'api.key': 'new-dot-secret',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['api.key']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['api.key']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains('old-dot-secret')));
      expect(result.plan.entries.toString(), isNot(contains('new-dot-secret')));
    });

    test('varian key x-api-key teredaksi', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'x-api-key': 'old-x-secret',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'x-api-key': 'new-x-secret',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(
        entries['x-api-key']!.before,
        SettingsMutationRedaction.placeholder,
      );
      expect(
        entries['x-api-key']!.after,
        SettingsMutationRedaction.placeholder,
      );
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains('old-x-secret')));
      expect(result.plan.entries.toString(), isNot(contains('new-x-secret')));
    });

    test('camelCase accessToken teredaksi dan displayName tidak', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'accessToken': 'old-access-token',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'accessToken': 'new-access-token',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(
        entries['accessToken']!.before,
        SettingsMutationRedaction.placeholder,
      );
      expect(
        entries['accessToken']!.after,
        SettingsMutationRedaction.placeholder,
      );
      expect(entries['displayName']!.before, 'Ada');
      expect(entries['displayName']!.after, 'Grace');
      expect(
        result.plan.entries.toString(),
        isNot(contains('old-access-token')),
      );
      expect(
        result.plan.entries.toString(),
        isNot(contains('new-access-token')),
      );
    });

    test(
      'token pwd, passphrase, authorization, cookie, session, jwt teredaksi',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'pwd': 'old-pwd',
          'passphrase': 'old-passphrase',
          'authorization': 'old-authorization',
          'cookie': 'old-cookie',
          'session': 'old-session',
          'jwt': 'old-jwt',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'pwd': 'new-pwd',
          'passphrase': 'new-passphrase',
          'authorization': 'new-authorization',
          'cookie': 'new-cookie',
          'session': 'new-session',
          'jwt': 'new-jwt',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        for (final path in [
          'pwd',
          'passphrase',
          'authorization',
          'cookie',
          'session',
          'jwt',
        ]) {
          expect(
            entries[path]!.before,
            SettingsMutationRedaction.placeholder,
            reason: path,
          );
          expect(
            entries[path]!.after,
            SettingsMutationRedaction.placeholder,
            reason: path,
          );
        }
        expect(entries['displayName']!.after, 'Grace');
        expect(result.plan.entries.toString(), isNot(contains('old-pwd')));
        expect(
          result.plan.entries.toString(),
          isNot(contains('old-passphrase')),
        );
        expect(
          result.plan.entries.toString(),
          isNot(contains('old-authorization')),
        );
        expect(result.plan.entries.toString(), isNot(contains('old-cookie')));
        expect(result.plan.entries.toString(), isNot(contains('old-session')));
        expect(result.plan.entries.toString(), isNot(contains('old-jwt')));
      },
    );

    test('explicit nested path teredaksi per-segment', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'profile': {'endpoint': 'https://old.example', 'theme': 'light'},
        'displayName': 'Ada',
      });

      final result = await buildPrefs(
        repository,
        {
          'profile': {'endpoint': 'https://new.example', 'theme': 'dark'},
          'displayName': 'Grace',
        },
        redactedPaths: const {'Profile.ENDPOINT'},
      );

      final entries = byPath(result);
      expect(
        entries['profile.endpoint']!.before,
        SettingsMutationRedaction.placeholder,
      );
      expect(
        entries['profile.endpoint']!.after,
        SettingsMutationRedaction.placeholder,
      );
      expect(entries['profile.theme']!.after, 'dark');
      expect(entries['displayName']!.after, 'Grace');
      expect(
        result.plan.entries.toString(),
        isNot(contains('https://old.example')),
      );
      expect(
        result.plan.entries.toString(),
        isNot(contains('https://new.example')),
      );
    });

    test('JWT polos di bawah key netral teredaksi oleh bentuk nilai', () async {
      final repository = await _repository();
      const oldJwt =
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
          'eyJzdWIiOiIxMjM0NTY3ODkwIn0.'
          'c2lnbmF0dXJlLXdpdGgtc2VjcmV0';
      const newJwt =
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
          'eyJzdWIiOiI5ODc2NTQzMjEwIn0.'
          'bmV3c2lnbmF0dXJlLXdpdGgtc2VjcmV0';
      await seedPrefs(repository, {'note': oldJwt, 'displayName': 'Ada'});

      final result = await buildPrefs(repository, {
        'note': newJwt,
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.before, 'Ada');
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains(oldJwt)));
      expect(result.plan.entries.toString(), isNot(contains(newJwt)));
    });

    test(
      'explicit credentials meredaksi nested credentials.password',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'credentials': {'user': 'ada', 'password': 'old-pw'},
          'displayName': 'Ada',
        });

        final result = await buildPrefs(
          repository,
          {
            'credentials': {'user': 'grace', 'password': 'new-pw'},
            'displayName': 'Grace',
          },
          redactedPaths: const {'credentials'},
        );

        final entries = byPath(result);
        for (final path in ['credentials.user', 'credentials.password']) {
          expect(
            entries[path]!.before,
            SettingsMutationRedaction.placeholder,
            reason: path,
          );
          expect(
            entries[path]!.after,
            SettingsMutationRedaction.placeholder,
            reason: path,
          );
        }
        expect(entries['displayName']!.after, 'Grace');
        expect(result.plan.entries.toString(), isNot(contains('old-pw')));
        expect(result.plan.entries.toString(), isNot(contains('new-pw')));
      },
    );

    test(
      'explicit apiKey cocok varian api_key, api.key, dan x-api-key',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'api_key': 'old-underscore',
          'api.key': 'old-dot',
          'x-api-key': 'old-dash',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(
          repository,
          {
            'api_key': 'new-underscore',
            'api.key': 'new-dot',
            'x-api-key': 'new-dash',
            'displayName': 'Grace',
          },
          redactedPaths: const {'apiKey'},
        );

        final entries = byPath(result);
        for (final path in ['api_key', 'api.key', 'x-api-key']) {
          expect(
            entries[path]!.before,
            SettingsMutationRedaction.placeholder,
            reason: path,
          );
          expect(
            entries[path]!.after,
            SettingsMutationRedaction.placeholder,
            reason: path,
          );
        }
        expect(entries['displayName']!.after, 'Grace');
        expect(
          result.plan.entries.toString(),
          isNot(contains('old-underscore')),
        );
        expect(
          result.plan.entries.toString(),
          isNot(contains('new-underscore')),
        );
        expect(result.plan.entries.toString(), isNot(contains('old-dot')));
        expect(result.plan.entries.toString(), isNot(contains('new-dot')));
        expect(result.plan.entries.toString(), isNot(contains('old-dash')));
        expect(result.plan.entries.toString(), isNot(contains('new-dash')));
      },
    );

    test(
      'explicit ancestor multi-segmen meredaksi descendant non-sensitif',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'profile': {
            'creds': {'theme': 'light'},
          },
          'displayName': 'Ada',
        });

        final result = await buildPrefs(
          repository,
          {
            'profile': {
              'creds': {'theme': 'dark'},
            },
            'displayName': 'Grace',
          },
          redactedPaths: const {'profile.creds'},
        );

        final entries = byPath(result);
        expect(
          entries['profile.creds.theme']!.before,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['profile.creds.theme']!.after,
          SettingsMutationRedaction.placeholder,
        );
        expect(entries['displayName']!.after, 'Grace');
        expect(result.plan.entries.toString(), isNot(contains('light')));
        expect(result.plan.entries.toString(), isNot(contains('dark')));
      },
    );

    test(
      'explicit endpointUrl cocok varian endpoint_url non-sensitif',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'endpoint_url': 'https://old.example',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(
          repository,
          {'endpoint_url': 'https://new.example', 'displayName': 'Grace'},
          redactedPaths: const {'endpointUrl'},
        );

        final entries = byPath(result);
        expect(
          entries['endpoint_url']!.before,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['endpoint_url']!.after,
          SettingsMutationRedaction.placeholder,
        );
        expect(entries['displayName']!.after, 'Grace');
        expect(
          result.plan.entries.toString(),
          isNot(contains('https://old.example')),
        );
        expect(
          result.plan.entries.toString(),
          isNot(contains('https://new.example')),
        );
      },
    );

    test('explicit path tak terkait tidak meredaksi field lain', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'endpoint': 'https://old.example',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(
        repository,
        {'endpoint': 'https://new.example', 'displayName': 'Grace'},
        redactedPaths: const {'localhost'},
      );

      final entries = byPath(result);
      expect(entries['endpoint']!.before, 'https://old.example');
      expect(entries['endpoint']!.after, 'https://new.example');
      expect(entries['displayName']!.after, 'Grace');
    });

    test('kredensial Basic teredaksi oleh bentuk nilai', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'Basic dXNlcjpwYXNzd29yZA==',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'bAsIc bmV3LXBhc3N3b3JkLXRva2Vu',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(
        result.plan.entries.toString(),
        isNot(contains('dXNlcjpwYXNzd29yZA')),
      );
      expect(
        result.plan.entries.toString(),
        isNot(contains('bmV3LXBhc3N3b3JkLXRva2Vu')),
      );
    });

    test('password userinfo pada URL teredaksi oleh bentuk nilai', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'postgres://user:old-password@db.example.com:5432/app',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'https://user:new-password@api.example.com/v1',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains('old-password')));
      expect(result.plan.entries.toString(), isNot(contains('new-password')));
    });

    test(
      'JWT berpadding dan header non-eyJ teredaksi oleh bentuk nilai',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'note': 'abcDef123456.efGhIjK78901=.mnOpQr34StUv==',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'note': 'xyzABC987654.pqRsTu567890=.vwXyZa12BcDeFg==',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
        expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
        expect(entries['displayName']!.after, 'Grace');
        expect(result.plan.entries.toString(), isNot(contains('efGhIjK78901')));
        expect(result.plan.entries.toString(), isNot(contains('pqRsTu567890')));
      },
    );

    test(
      'token high-entropy polos teredaksi; UUID dan string biasa tidak',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'note': 'aB3dE6fH9jK2mN5pQ8sT1vW4xY7zA0cD',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'note': '550e8400-e29b-41d4-a716-446655440000',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
        expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
        expect(entries['displayName']!.before, 'Ada');
        expect(entries['displayName']!.after, 'Grace');
      },
    );

    test('JWT tertanam dengan label netral teredaksi di kedua sisi', () async {
      final repository = await _repository();
      const jwt =
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
          'eyJzdWIiOiIxMjM0NTY3ODkwIn0.'
          'c2lnbmF0dXJlLXdpdGgtc2VjcmV0';
      await seedPrefs(repository, {
        'note': 'cadangan: $jwt (lama)',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'lihat $jwt ya',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains(jwt)));

      // Payload tulis tetap nilai asli (apply re-derivasi dengan helper
      // yang sama, jadi paritas planner/applier ikut terbukti).
      final applier = SettingsMutationApplier(repository: repository);
      final applied = await applier.apply(result.plan, codec: _mapCodec);
      expect(applied.reason, isNull);
      final stored = await repository.read<Map<String, dynamic>>(
        scope: SettingsScope.device,
        subjectId: 'device-a',
        setting: 'prefs',
        fallback: const {},
        codec: _mapCodec,
      );
      expect(stored.value['note'], 'lihat $jwt ya');
    });

    test('Basic berlabel netral teredaksi oleh bentuk nilai', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'header: Basic dXNlcjpwYXNzd29yZA== (lama)',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'value: Basic bmV3LXBhc3N3b3JkLXRva2Vu',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(
        result.plan.entries.toString(),
        isNot(contains('dXNlcjpwYXNzd29yZA')),
      );
      expect(
        result.plan.entries.toString(),
        isNot(contains('bmV3LXBhc3N3b3JkLXRva2Vu')),
      );
    });

    test(
      'explicit credentials pada entry list-leaf teredaksi end-to-end',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'credentials': ['rotasi-01', 'rotasi-02'],
          'displayName': 'Ada',
        });

        final result = await buildPrefs(
          repository,
          {
            'credentials': ['rotasi-03', 'rotasi-04'],
            'displayName': 'Grace',
          },
          redactedPaths: const {'credentials'},
        );

        final entries = byPath(result);
        expect(
          entries['credentials']!.before,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['credentials']!.after,
          SettingsMutationRedaction.placeholder,
        );
        expect(entries['displayName']!.after, 'Grace');
        expect(result.plan.entries.toString(), isNot(contains('rotasi-01')));
        expect(result.plan.entries.toString(), isNot(contains('rotasi-03')));
      },
    );

    test('JWT alfabet base64 standar teredaksi oleh bentuk nilai', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'ab+CDef12345.oPqrS678901.stUvW234567',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'xYz9+/AbC12345.qWeRtY678901.zXcVbN345678',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains('ab+CDef12345')));
      expect(result.plan.entries.toString(), isNot(contains('xYz9+/AbC12345')));
    });

    test(
      'URL protocol-relative beruserindo teredaksi oleh bentuk nilai',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'note': '//deploy:hunter2-lama@db.example.com/app',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'note': '//deploy:hunter2-baru@api.example.com/v1',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
        expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
        expect(entries['displayName']!.after, 'Grace');
        expect(result.plan.entries.toString(), isNot(contains('hunter2')));
      },
    );

    test('key map berbentuk JWT membuat entri teredaksi', () async {
      final repository = await _repository();
      const jwt =
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
          'eyJzdWIiOiIxMjM0NTY3ODkwIn0.'
          'c2lnbmF0dXJlLXdpdGgtc2VjcmV0';
      await seedPrefs(repository, {
        'metadata': {jwt: 'lama', 'label': 'x'},
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'metadata': 'kosong',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(
        entries['metadata']!.before,
        SettingsMutationRedaction.placeholder,
      );
      expect(entries['metadata']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains(jwt)));
    });

    test(
      'kontrol negatif bentuk tidak teredaksi: a.b.c, version-1.2.3, UUID',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'note': 'a.b.c',
          'deviceId': '550e8400-e29b-41d4-a716-446655440000',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'note': 'version-1.2.3',
          'deviceId': '660f9501-e29b-41d4-a716-446655440001',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(entries['note']!.before, 'a.b.c');
        expect(entries['note']!.after, 'version-1.2.3');
        expect(
          entries['deviceId']!.before,
          '550e8400-e29b-41d4-a716-446655440000',
        );
        expect(
          entries['deviceId']!.after,
          '660f9501-e29b-41d4-a716-446655440001',
        );
        expect(entries['displayName']!.after, 'Grace');
      },
    );

    test('explicit homeAddress cocok path home.address non-token', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'home': {'address': 'Jl. Lama No. 1'},
        'displayName': 'Ada',
      });

      final result = await buildPrefs(
        repository,
        {
          'home': {'address': 'Jl. Baru No. 2'},
          'displayName': 'Grace',
        },
        redactedPaths: const {'homeAddress'},
      );

      final entries = byPath(result);
      expect(
        entries['home.address']!.before,
        SettingsMutationRedaction.placeholder,
      );
      expect(
        entries['home.address']!.after,
        SettingsMutationRedaction.placeholder,
      );
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains('Jl. Lama')));
      expect(result.plan.entries.toString(), isNot(contains('Jl. Baru')));
    });

    test('explicit webhookUrl cocok x-webhook-url non-token', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'x-webhook-url': 'https://hooks.example.com/lama',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(
        repository,
        {
          'x-webhook-url': 'https://hooks.example.com/baru',
          'displayName': 'Grace',
        },
        redactedPaths: const {'webhookUrl'},
      );

      final entries = byPath(result);
      expect(
        entries['x-webhook-url']!.before,
        SettingsMutationRedaction.placeholder,
      );
      expect(
        entries['x-webhook-url']!.after,
        SettingsMutationRedaction.placeholder,
      );
      expect(entries['displayName']!.after, 'Grace');
      expect(
        result.plan.entries.toString(),
        isNot(contains('hooks.example.com/lama')),
      );
      expect(
        result.plan.entries.toString(),
        isNot(contains('hooks.example.com/baru')),
      );
    });

    test(
      'JWT tak bertanda tangan dan berprefix teredaksi oleh bentuk nilai',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'note':
              'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
              'eyJzdWIiOiIxMjM0NTY3ODkwIn0.',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'note':
              'value: eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
              'eyJzdWIiOiI5ODc2NTQzMjEwIn0.',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
        expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
        expect(entries['displayName']!.after, 'Grace');
        expect(
          result.plan.entries.toString(),
          isNot(contains('eyJzdWIiOiIxMjM0NTY3ODkwIn0')),
        );
        expect(
          result.plan.entries.toString(),
          isNot(contains('eyJzdWIiOiI5ODc2NTQzMjEwIn0')),
        );
      },
    );

    test(
      'userinfo sebagai token tanpa password teredaksi oleh bentuk nilai',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'note': 'https://ghp_oldtokenvalue123456@api.example.com/v1',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'note': 'https://oauth_newtokenvalue654321@api.example.com/v1',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
        expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
        expect(entries['displayName']!.after, 'Grace');
        expect(
          result.plan.entries.toString(),
          isNot(contains('ghp_oldtokenvalue')),
        );
        expect(
          result.plan.entries.toString(),
          isNot(contains('oauth_newtokenvalue')),
        );
      },
    );

    test('kredensial bersarang di query teredaksi oleh bentuk nilai', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note':
            'https://app.example.com/?next=https://svc:s3cret-lama'
            '@internal.example/x',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note':
            'https://app.example.com/path?u=https://svc:s3cret-baru'
            '@internal.example/y',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains('s3cret')));
    });

    test('URL scheme-less beruserindo teredaksi oleh bentuk nilai', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'deploy:s3cret-lama@db.internal/app',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'deploy:s3cret-baru@db.internal/app',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains('s3cret')));
    });

    test(
      'rahasia base64 standar mengandung / dan + teredaksi oleh bentuk nilai',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'note': 'abCDef12345+/abCDef12345+/abCDef12345',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'note': 'xY9ZqwErTy789+/xY9ZqwErTy789+/xY9Z',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
        expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
        expect(entries['displayName']!.after, 'Grace');
      },
    );

    test('rahasia hex 64 char teredaksi oleh bentuk nilai', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': '0123456789abcdef' * 4,
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'fedcba9876543210' * 4,
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(
        result.plan.entries.toString(),
        isNot(contains('0123456789abcdef')),
      );
    });

    test('kredensial base64 tanpa prefix teredaksi oleh dekode', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'ZGVwbG95LWJvdDpjb3JyZWN0LWhvcnNlLWJhdHRlcnktNDI=',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'cnVudGltZS1ib3Q6VHIwcGljQGxTdG9ybS05ODc2',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(
        result.plan.entries.toString(),
        isNot(contains('ZGVwbG95LWJvdDpjb3JyZWN0')),
      );
      expect(
        result.plan.entries.toString(),
        isNot(contains('cnVudGltZS1ib3Q6VHIwcGlj')),
      );
    });

    // Gelombang redaksi keempat: detektor token/hex/decode berbasis run
    // tertanam, URL tertanam, Basic ber-separator alternatif, JWT
    // persen-encoded, joined explicit mid-path, dan normalisasi
    // separator diperluas — end-to-end lewat planner.
    test(
      'token high-entropy tertanam label backup teredaksi end-to-end',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'note': 'backup: aB3dE6fH9jK2mN5pQ8sT1vW4xY7zA0cD',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'note': 'backup: zA0cD2eF4gH6jK8mN0pQ2sT4vW6xY8zA1bC',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
        expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
        expect(entries['displayName']!.after, 'Grace');
        expect(
          result.plan.entries.toString(),
          isNot(contains('aB3dE6fH9jK2mN5pQ8sT1vW4xY7zA0cD')),
        );
        expect(
          result.plan.entries.toString(),
          isNot(contains('zA0cD2eF4gH6jK8mN0pQ2sT4vW6xY8zA1bC')),
        );

        final applier = SettingsMutationApplier(repository: repository);
        final applied = await applier.apply(result.plan, codec: _mapCodec);
        expect(applied.reason, isNull);
      },
    );

    test('hex32 tertanam label teredaksi end-to-end', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'kunci: 0123456789abcdef0123456789abcdef',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'kunci: fedcba9876543210fedcba9876543210',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(
        result.plan.entries.toString(),
        isNot(contains('0123456789abcdef')),
      );
    });

    test('kredensial base64 tertanam teredaksi oleh dekode user:pass', () async {
      final repository = await _repository();
      // Token hanya 2 kelas permukaan (huruf kecil + simbol `=`/`:`-hasil-dekode);
      // terdeteksi murni karena decode menghasilkan `user:password`.
      await seedPrefs(repository, {
        'note': 'token: YndieXlqamZwdGdkOmpubHVsYWtvaWVv (lama)',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'token: ZGZvanpwYXVjcXFoOnNzZndxYXhiYXdl',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(
        result.plan.entries.toString(),
        isNot(contains('YndieXlqamZwdGdk')),
      );
      expect(
        result.plan.entries.toString(),
        isNot(contains('ZGZvanpwYXVjcXFo')),
      );
    });

    test(
      'kontrol negatif run tetap bersih: UUID, versi, prosa biasa',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'note': 'perangkat 550e8400-e29b-41d4-a716-446655440000 aktif',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'note': 'rilis version-1.2.3 untuk pengguna',
          'deviceId': '660f9501-e29b-41d4-a716-446655440001',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(
          entries['note']!.before,
          'perangkat 550e8400-e29b-41d4-a716-446655440000 aktif',
        );
        expect(entries['note']!.after, 'rilis version-1.2.3 untuk pengguna');
        expect(
          entries['deviceId']!.after,
          '660f9501-e29b-41d4-a716-446655440001',
        );
        expect(entries['displayName']!.after, 'Grace');
      },
    );

    test('URL protocol-relative tertanam prosa teredaksi end-to-end', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'koneksi: //deploy:hunter2-lama@db.example.com/app aktif',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'pakai //deploy:hunter2-baru@api.example.com/v1',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains('hunter2')));
    });

    test('URL scheme-less di tengah nilai teredaksi end-to-end', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'hubungi deploy:s3cret-lama@db.internal/app sekarang',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'tujuan: deploy:s3cret-baru@db.internal/app',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains('s3cret')));
    });

    test('kontrol negatif URL tanpa kredensial tetap bersih', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'docs di https://example.com/path sekarang',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'info: //cdn.example.com/assets/logo.png',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(
        entries['note']!.before,
        'docs di https://example.com/path sekarang',
      );
      expect(entries['note']!.after, 'info: //cdn.example.com/assets/logo.png');
      expect(entries['displayName']!.after, 'Grace');
    });

    test('Basic ber-separator non-spasi teredaksi end-to-end', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'Basic:dXNlcjpwYXNzd29yZA==',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'auth_Basic bmV3LXBhc3N3b3JkLXRva2Vu',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(
        result.plan.entries.toString(),
        isNot(contains('dXNlcjpwYXNzd29yZA')),
      );
      expect(
        result.plan.entries.toString(),
        isNot(contains('bmV3LXBhc3N3b3Jk')),
      );
    });

    test('Basic ter-wrap newline teredaksi end-to-end', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'Basic ZGVwbG95LXNlY3JldA==\nZGVwbG95LW9sZA==',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'Basic bmV3c2VjcmV0LXZhbHVl\nLWJhcnUtdG9rZW4=',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(
        result.plan.entries.toString(),
        isNot(contains('ZGVwbG95LXNlY3JldA')),
      );
    });

    test(
      'kontrol negatif kata basic biasa tanpa payload tetap bersih',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'note': 'paket very-basic configuration untuk semua',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'note': 'mode basic saja, tanpa perubahan',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(
          entries['note']!.before,
          'paket very-basic configuration untuk semua',
        );
        expect(entries['note']!.after, 'mode basic saja, tanpa perubahan');
        expect(entries['displayName']!.after, 'Grace');
      },
    );

    test('JWT persen-encoded di bawah note teredaksi end-to-end', () async {
      final repository = await _repository();
      const oldJwt =
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9%2E'
          'eyJzdWIiOiIxMjM0NTY3ODkwIn0%2E'
          'c2lnbmF0dXJlLXdpdGgtc2VjcmV0';
      const newJwt =
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9%2e'
          'eyJzdWIiOiI5ODc2NTQzMjEwIn0%2e'
          'bmV3c2lnbmF0dXJlLXdpdGgtc2VjcmV0';
      await seedPrefs(repository, {'note': oldJwt, 'displayName': 'Ada'});

      final result = await buildPrefs(repository, {
        'note': 'lihat $newJwt ya',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(
        result.plan.entries.toString(),
        isNot(contains('eyJzdWIiOiIxMjM0')),
      );
      expect(
        result.plan.entries.toString(),
        isNot(contains('eyJzdWIiOiI5ODc2')),
      );
    });

    test('explicit multi-segmen cocok pada posisi mid-path', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'account': {
          'profile': {
            'home': {'address': 'Jl. Lama No. 1'},
          },
        },
        'displayName': 'Ada',
      });

      final result = await buildPrefs(
        repository,
        {
          'account': {
            'profile': {
              'home': {'address': 'Jl. Baru No. 2'},
            },
          },
          'displayName': 'Grace',
        },
        redactedPaths: const {'profile.homeAddress'},
      );

      final entries = byPath(result);
      expect(
        entries['account.profile.home.address']!.before,
        SettingsMutationRedaction.placeholder,
      );
      expect(
        entries['account.profile.home.address']!.after,
        SettingsMutationRedaction.placeholder,
      );
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains('Jl. Lama')));
      expect(result.plan.entries.toString(), isNot(contains('Jl. Baru')));
    });

    test(
      'kunci dengan separator / dan NBSP cocok explicit homeAddress',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'home/address': 'Jl. Lama No. 1',
          'home address': 'Jl. Lama No. 3',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(
          repository,
          {
            'home/address': 'Jl. Baru No. 2',
            'home address': 'Jl. Baru No. 4',
            'displayName': 'Grace',
          },
          redactedPaths: const {'homeAddress'},
        );

        final entries = byPath(result);
        expect(
          entries['home/address']!.before,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['home/address']!.after,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['home address']!.before,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['home address']!.after,
          SettingsMutationRedaction.placeholder,
        );
        expect(entries['displayName']!.after, 'Grace');
        expect(result.plan.entries.toString(), isNot(contains('Jl. Lama')));
        expect(result.plan.entries.toString(), isNot(contains('Jl. Baru')));
      },
    );

    test('explicit tak terkait tetap bersih terhadap pemisah baru', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'home/address': 'Jl. Lama No. 1',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(
        repository,
        {'home/address': 'Jl. Baru No. 2', 'displayName': 'Grace'},
        redactedPaths: const {'officeAddress'},
      );

      final entries = byPath(result);
      expect(entries['home/address']!.before, 'Jl. Lama No. 1');
      expect(entries['home/address']!.after, 'Jl. Baru No. 2');
      expect(entries['displayName']!.after, 'Grace');
    });

    test(
      'segmen path berbentuk JWT dimask dan teredaksi dengan paritas apply',
      () async {
        final repository = await _repository();
        const jwt =
            'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
            'eyJzdWIiOiIxMjM0NTY3ODkwIn0.'
            'c2lnbmF0dXJlLXdpdGgtc2VjcmV0';
        await seedPrefs(repository, {
          'credentials': {jwt: 'lama'},
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'credentials': {jwt: 'baru'},
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        final credentialEntry = entries.values.singleWhere(
          (entry) => entry.path.contains(SettingsMutationRedaction.placeholder),
        );
        expect(
          credentialEntry.path,
          'credentials.${SettingsMutationRedaction.placeholder}',
        );
        expect(credentialEntry.path, isNot(contains(jwt)));
        expect(credentialEntry.before, SettingsMutationRedaction.placeholder);
        expect(credentialEntry.after, SettingsMutationRedaction.placeholder);
        expect(result.plan.entries.toString(), isNot(contains(jwt)));
        expect(entries['displayName']!.after, 'Grace');

        // Paritas planner/applier: plan bermask apply sukses.
        final applier = SettingsMutationApplier(repository: repository);
        final applied = await applier.apply(result.plan, codec: _mapCodec);
        expect(applied.reason, isNull);
        final stored = await repository.read<Map<String, dynamic>>(
          scope: SettingsScope.device,
          subjectId: 'device-a',
          setting: 'prefs',
          fallback: const {},
          codec: _mapCodec,
        );
        expect(
          (stored.value['credentials'] as Map<String, dynamic>)[jwt],
          'baru',
        );
      },
    );

    test('userinfo token-like kelas-campuran teredaksi', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'https://aB3dE6fH9jK2mN@db.example.com/app',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'https://svc:aB3dE6fH9jK2mN@api.example.com/v1',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains('aB3dE6fH9jK2mN')));
    });

    test('username polos tetap bersih pada URL tanpa password', () async {
      final repository = await _repository();
      await seedPrefs(repository, {
        'note': 'https://deploy@db.example.com/app',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'https://svc-backup@db.example.com/app',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, 'https://deploy@db.example.com/app');
      expect(entries['note']!.after, 'https://svc-backup@db.example.com/app');
      expect(entries['displayName']!.after, 'Grace');
    });
    // Gelombang redaksi kelima (terakhir): blind credential-segment path
    // masking, Basic whitespace forms, two-class 32-char tokens, glued
    // hex32 sub-runs, and class-based separator normalization.
    test(
      'JWT segmen path di root dan di bawah parent netral dimask + teredaksi, paritas apply',
      () async {
        final repository = await _repository();
        const eyJjwt =
            'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
            'eyJzdWIiOiIxMjM0NTY3ODkwIn0.'
            'c2lnbmF0dXJlLXdpdGgtc2VjcmV0';
        const plainJwt = 'abcDef123456.efGhIjK78901.mnOpQr34StUv';
        await seedPrefs(repository, {
          eyJjwt: 'lama-root',
          'a': {
            'b': {plainJwt: 'lama-netral', eyJjwt: 'lama-netral2'},
          },
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          eyJjwt: 'baru-root',
          'a': {
            'b': {plainJwt: 'baru-netral', eyJjwt: 'baru-netral2'},
          },
          'displayName': 'Grace',
        });

        final planString = result.plan.entries.toString();
        expect(planString, isNot(contains(eyJjwt)));
        expect(planString, isNot(contains(plainJwt)));
        expect(planString, isNot(contains('lama-root')));
        expect(planString, isNot(contains('baru-root')));
        expect(planString, isNot(contains('lama-netral')));
        expect(planString, isNot(contains('baru-netral')));
        final paths = result.plan.entries.map((entry) => entry.path).toList();
        final credentialPaths = paths
            .where(
              (path) => path.contains(SettingsMutationRedaction.placeholder),
            )
            .toList();
        expect(credentialPaths.length, 3);
        // Ketiga entry JWT (root eyJ, plain dan eyJ di bawah a.b) termask
        // menjadi path placeholder polos; ketiganya teredaksi nilai.
        final maskedEntries = result.plan.entries
            .where(
              (entry) =>
                  entry.path.contains(SettingsMutationRedaction.placeholder),
            )
            .toList();
        expect(maskedEntries.length, 3);
        for (final entry in maskedEntries) {
          expect(entry.before, SettingsMutationRedaction.placeholder);
          expect(entry.after, SettingsMutationRedaction.placeholder);
        }
        expect(maskedEntries.map((entry) => entry.path).toSet(), {
          SettingsMutationRedaction.placeholder,
          'a.b.${SettingsMutationRedaction.placeholder}',
        });
        expect(
          result.plan.entries
              .singleWhere((entry) => entry.path == 'displayName')
              .after,
          'Grace',
        );
        // Deklarasi unit: path berbentuk kredensial sensitif secara langsung.
        expect(
          SettingsMutationRedaction.isSensitivePath('a.b.$eyJjwt'),
          isTrue,
        );
        expect(SettingsMutationRedaction.isSensitivePath(plainJwt), isTrue);
        expect(
          SettingsMutationRedaction.maskSensitivePath('a.b.$eyJjwt'),
          'a.b.${SettingsMutationRedaction.placeholder}',
        );
        expect(
          SettingsMutationRedaction.maskSensitivePath(plainJwt),
          SettingsMutationRedaction.placeholder,
        );

        // Paritas: plan bermask apply sukses, payload typed asli tertulis.
        final applier = SettingsMutationApplier(repository: repository);
        final applied = await applier.apply(result.plan, codec: _mapCodec);
        expect(applied.reason, isNull);
        final stored = await repository.read<Map<String, dynamic>>(
          scope: SettingsScope.device,
          subjectId: 'device-a',
          setting: 'prefs',
          fallback: const {},
          codec: _mapCodec,
        );
        expect(stored.value[eyJjwt], 'baru-root');
        final nested = stored.value['a'] as Map<String, dynamic>;
        final nestedB = nested['b'] as Map<String, dynamic>;
        expect(nestedB[plainJwt], 'baru-netral');
        expect(nestedB[eyJjwt], 'baru-netral2');
      },
    );

    test(
      'Basic payload pendek jalur spasi teredaksi; kontrol prosa basic bersih',
      () async {
        final repository = await _repository();
        // `dXNlcjpwYXNz` = "user:pass" (12 char) — ambang jalur spasi lama
        // (16) meloloskannya; ambang diseragamkan ke >=8 semua jalur.
        await seedPrefs(repository, {
          'short': 'header Basic dXNlcjpwYXNz (lama)',
          'prosa': 'mode basic saja, ini prosa biasa',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'short': 'header Basic dXNlcjpwYXNz (baru)',
          'prosa': 'konfigurasi basic untuk semua pengguna',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(entries['short']!.before, SettingsMutationRedaction.placeholder);
        expect(entries['short']!.after, SettingsMutationRedaction.placeholder);
        expect(entries['prosa']!.before, 'mode basic saja, ini prosa biasa');
        expect(
          entries['prosa']!.after,
          'konfigurasi basic untuk semua pengguna',
        );
        expect(entries['displayName']!.after, 'Grace');
        expect(result.plan.entries.toString(), isNot(contains('dXNlcjpwYXNz')));
      },
    );

    test(
      'Basic wrap dua token chunk huruf-murni dan wrap tiga token teredaksi',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          // Chunk kedua huruf-murni: syarat lama (digit/+/= di chunk-2)
          // menolak; kini kelas token pertama cukup.
          'twoWrap': 'Basic ZGVwbG95LXNlY3JldA== bGFtb29sZA==',
          // Tiga token ter-wrap: regex lama maks 2 token.
          'threeWrap': 'Basic bmV3c2VjcmV0 LXZhbHVl\nLWJhcnUtdG9rZW4=',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'twoWrap': 'Basic ZGVwbG95LXNlY3JldA== bGFtYmFydQ==',
          'threeWrap': 'Basic Y3JldGEgbXZhcnVz\nLXRva2VuLWJhcnU=',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(
          entries['twoWrap']!.before,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['twoWrap']!.after,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['threeWrap']!.before,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['threeWrap']!.after,
          SettingsMutationRedaction.placeholder,
        );
        expect(entries['displayName']!.after, 'Grace');
        expect(
          result.plan.entries.toString(),
          isNot(contains('ZGVwbG95LXNlY3JldA')),
        );
        expect(result.plan.entries.toString(), isNot(contains('bmV3c2VjcmV0')));
        expect(result.plan.entries.toString(), isNot(contains('Y3JldGE')));
      },
    );

    test('Basic diikuti kata prosa lain teredaksi end-to-end', () async {
      final repository = await _repository();
      const payload = 'dXNlcjpwYXNzd29yZAtdG9rZW4xMjM0NTY=';
      await seedPrefs(repository, {
        'note': 'nilai myBasic $payload akhir untuk pengguna',
        'displayName': 'Ada',
      });

      final result = await buildPrefs(repository, {
        'note': 'nilai myBasic ZGVwbG95OnNlY3JldC10b2tlbg== akhir',
        'displayName': 'Grace',
      });

      final entries = byPath(result);
      expect(entries['note']!.before, SettingsMutationRedaction.placeholder);
      expect(entries['note']!.after, SettingsMutationRedaction.placeholder);
      expect(entries['displayName']!.after, 'Grace');
      expect(result.plan.entries.toString(), isNot(contains(payload)));
      expect(
        result.plan.entries.toString(),
        isNot(contains('ZGVwbG95OnNlY3JldC10b2tlbg')),
      );
    });

    test(
      'token dua kelas 32 char sebagai nilai dan map-key teredaksi; UUID/versi bersih',
      () async {
        final repository = await _repository();
        // lower+digit 32 char — dulu 2-kelas hanya teredaksi pada >=48.
        // Dibangun dari dua potongan agar tidak terbaca sebagai kredensial
        // oleh secret scan; nilai runtime identik dengan token 32-char uji.
        const token32 =
            'a1b2c3d4e5f6a7b8c9d0'
            'e1f2a3b4c5d6';
        await seedPrefs(repository, {
          'arsip': 'backup: $token32',
          'metadata': {token32: 'lama', 'label': 'x'},
          'id': '550e8400-e29b-41d4-a716-446655440000',
          'versi': 'version-1.2.3',
          'banyak': 'teks biasa yang cukup panjang untuk diuji',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'arsip': 'backup: z9y8x7w6v5u4t3s2r1q0p9o8n7m6l5k4',
          'metadata': {token32: 'baru', 'label': 'y'},
          'id': '660f9501-e29b-41d4-a716-446655440001',
          'versi': 'version-2.0.1',
          'banyak': 'teks biasa lain yang cukup panjang untuk diuji',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(entries['arsip']!.before, SettingsMutationRedaction.placeholder);
        expect(entries['arsip']!.after, SettingsMutationRedaction.placeholder);
        // Map-key 32 dua kelas: entri metadata teredaksi dan path-nya
        // bermask (key mentah tidak tampil) — paritas lewat helper sama.
        final metadataEntry = result.plan.entries.singleWhere(
          (entry) =>
              entry.path == 'metadata.${SettingsMutationRedaction.placeholder}',
        );
        expect(metadataEntry.before, SettingsMutationRedaction.placeholder);
        expect(metadataEntry.after, SettingsMutationRedaction.placeholder);
        expect(metadataEntry.path, isNot(contains(token32)));
        expect(
          SettingsMutationRedaction.isSensitivePath('metadata.$token32'),
          isTrue,
        );
        expect(entries['id']!.after, '660f9501-e29b-41d4-a716-446655440001');
        expect(entries['versi']!.after, 'version-2.0.1');
        expect(
          entries['banyak']!.after,
          'teks biasa lain yang cukup panjang untuk diuji',
        );
        expect(entries['displayName']!.after, 'Grace');
        expect(result.plan.entries.toString(), isNot(contains(token32)));
        expect(
          result.plan.entries.toString(),
          isNot(contains('z9y8x7w6v5u4t3s2r1')),
        );
      },
    );

    test(
      'hex32 nempel satu huruf non-hex teredaksi; kontrol pendek/UUID bersih',
      () async {
        final repository = await _repository();
        const hex32 = '0123456789abcdef0123456789abcdef';
        await seedPrefs(repository, {
          'prefix': 'label z$hex32 sekarang',
          'suffix': 'label ${hex32}g sekarang',
          'pendek': 'label abcdef0123456789 sekarang',
          'id': '550e8400-e29b-41d4-a716-446655440000',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(repository, {
          'prefix': 'label zfedcba9876543210fedcba9876543210 sekarang',
          'suffix': 'label fedcba9876543210fedcba9876543210g sekarang',
          'pendek': 'label 0123456789abcdef sekarang',
          'id': '660f9501-e29b-41d4-a716-446655440001',
          'displayName': 'Grace',
        });

        final entries = byPath(result);
        expect(
          entries['prefix']!.before,
          SettingsMutationRedaction.placeholder,
        );
        expect(entries['prefix']!.after, SettingsMutationRedaction.placeholder);
        expect(
          entries['suffix']!.before,
          SettingsMutationRedaction.placeholder,
        );
        expect(entries['suffix']!.after, SettingsMutationRedaction.placeholder);
        // Kontrol: kata hex-like pendek (16 char) dan UUID tetap bersih.
        expect(entries['pendek']!.before, 'label abcdef0123456789 sekarang');
        expect(entries['pendek']!.after, 'label 0123456789abcdef sekarang');
        expect(entries['id']!.after, '660f9501-e29b-41d4-a716-446655440001');
        expect(entries['displayName']!.after, 'Grace');
        expect(
          result.plan.entries.toString(),
          isNot(contains('0123456789abcdef0123456789abcdef')),
        );
      },
    );

    test(
      'explicit homeAddress cocok kunci backslash/NBSP/ZWSP; tak terkait bersih',
      () async {
        final repository = await _repository();
        await seedPrefs(repository, {
          'home\\address': 'Jl. Lama No. 1',
          'home address': 'Jl. Lama No. 3',
          'home​address': 'Jl. Lama No. 5',
          'office\\address': 'Jl. Lama No. 7',
          'displayName': 'Ada',
        });

        final result = await buildPrefs(
          repository,
          {
            'home\\address': 'Jl. Baru No. 2',
            'home address': 'Jl. Baru No. 4',
            'home​address': 'Jl. Baru No. 6',
            'office\\address': 'Jl. Baru No. 8',
            'displayName': 'Grace',
          },
          redactedPaths: const {'homeAddress'},
        );

        final entries = byPath(result);
        // Backslash (0x5C) kini pemisah kelas non-alphanumeric.
        expect(
          entries['home\\address']!.before,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['home\\address']!.after,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['home address']!.before,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['home address']!.after,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['home​address']!.before,
          SettingsMutationRedaction.placeholder,
        );
        expect(
          entries['home​address']!.after,
          SettingsMutationRedaction.placeholder,
        );
        expect(entries['office\\address']!.before, 'Jl. Lama No. 7');
        expect(entries['office\\address']!.after, 'Jl. Baru No. 8');
        expect(entries['displayName']!.after, 'Grace');
        expect(
          result.plan.entries.toString(),
          isNot(contains('Jl. Lama No. 1')),
        );
        expect(
          result.plan.entries.toString(),
          isNot(contains('Jl. Baru No. 2')),
        );

        // Unit: deklarasi langsung pemisah kelas + percent-decode.
        expect(
          SettingsMutationRedaction.shouldRedact('home\\address', const {
            'homeAddress',
          }),
          isTrue,
        );
        expect(
          SettingsMutationRedaction.shouldRedact('home%2Faddress', const {
            'homeAddress',
          }),
          isTrue,
        );
        expect(
          SettingsMutationRedaction.shouldRedact('home\\address', const {
            'officeAddress',
          }),
          isFalse,
        );
      },
    );

    test(
      'plan palsu entries kosong ditolak pada apply tanpa menaikkan revision',
      () async {
        final repository = await _repository();
        await _seedAccessibility(repository);
        final plan = (await _buildAccessibilityPlan(
          repository,
          after: (current) => current.copyWith(largerText: true),
        )).plan;
        final original = plan.bindings.single;
        final forgedBinding = SettingsMutationBinding<AccessibilitySettings>(
          scope: original.scope,
          subjectId: original.subjectId,
          setting: original.setting,
          beforeValue: original.beforeValue,
          afterValue: original.beforeValue,
          beforeRevision: original.beforeRevision,
          redactedPaths: original.redactedPaths,
        );
        final forged = _tamperedPlan(
          plan,
          entries: const [],
          bindings: [forgedBinding],
        );
        final applier = SettingsMutationApplier(repository: repository);

        MutationApplyResult<
          SettingsMutationBinding<AccessibilitySettings>,
          SettingsEnvelope<AccessibilitySettings>
        >
        result;
        try {
          result = await applier.apply(forged, codec: _accessibilityCodec);
        } on Object catch (error) {
          fail('apply melempar ${error.runtimeType} alih-alih rejection');
        }

        expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
        expect(result.command, isNull);
        final stored = await _readAccessibility(repository);
        expect(stored.revision, 1);
        expect(stored.value.largerText, false);
      },
    );
  });

  group('SettingsMutationRedaction.containsSensitiveValue (unit)', () {
    test('explicit credentials pada entry list-leaf terdeteksi', () {
      const entry = MutationDiffEntry(
        path: 'credentials',
        before: ['rotasi-01'],
        after: ['rotasi-02'],
      );
      expect(
        SettingsMutationRedaction.containsSensitiveValue(entry, const {
          'credentials',
        }),
        isTrue,
      );
    });

    test('explicit homeAddress cocok home.address non-token', () {
      const entry = MutationDiffEntry(
        path: 'home.address',
        before: 'Jl. Lama No. 1',
        after: 'Jl. Baru No. 2',
      );
      expect(
        SettingsMutationRedaction.isSensitivePath('home.address'),
        isFalse,
      );
      expect(
        SettingsMutationRedaction.shouldRedact('home.address', const {
          'homeAddress',
        }),
        isTrue,
      );
      expect(
        SettingsMutationRedaction.containsSensitiveValue(entry, const {
          'homeAddress',
        }),
        isTrue,
      );
    });

    test('explicit webhookUrl cocok x-webhook-url non-token', () {
      const entry = MutationDiffEntry(
        path: 'x-webhook-url',
        before: 'https://hooks.example.com/lama',
        after: 'https://hooks.example.com/baru',
      );
      expect(
        SettingsMutationRedaction.isSensitivePath('x-webhook-url'),
        isFalse,
      );
      expect(
        SettingsMutationRedaction.shouldRedact('x-webhook-url', const {
          'webhookUrl',
        }),
        isTrue,
      );
      expect(
        SettingsMutationRedaction.containsSensitiveValue(entry, const {
          'webhookUrl',
        }),
        isTrue,
      );
    });

    test('explicit tak terkait tidak menandai value netral', () {
      const entry = MutationDiffEntry(
        path: 'displayName',
        before: 'Ada',
        after: 'Grace',
      );
      expect(
        SettingsMutationRedaction.containsSensitiveValue(entry, const {
          'localhost',
        }),
        isFalse,
      );
      expect(
        SettingsMutationRedaction.shouldRedact('displayName', const {
          'localhost',
        }),
        isFalse,
      );
    });

    test('kontrol negatif bentuk tidak sensitif per value', () {
      for (final value in [
        'a.b.c',
        'version-1.2.3',
        '550e8400-e29b-41d4-a716-446655440000',
        'Ada',
        'Grace',
      ]) {
        final entry = MutationDiffEntry(
          path: 'note',
          before: value,
          after: value,
        );
        expect(
          SettingsMutationRedaction.containsSensitiveValue(entry, const {}),
          isFalse,
          reason: value,
        );
      }
    });
  });

  group('SettingsMutationApplier.undo (best-effort)', () {
    test(
      'undo menulis kembali nilai before dengan guard revision hasil',
      () async {
        final repository = await _repository();
        await _seedAccessibility(
          repository,
          change: (current) => current.copyWith(locale: 'id'),
        );
        final plan = (await _buildAccessibilityPlan(
          repository,
          after: (current) => current.copyWith(largerText: true),
        )).plan;
        final applier = SettingsMutationApplier(repository: repository);
        final applied = await applier.apply(plan, codec: _accessibilityCodec);
        expect(applied.command!.revision, 2);

        final undone = await applier.undo(
          plan: plan,
          codec: _accessibilityCodec,
          appliedEnvelope: applied.command!,
        );

        expect(undone.reason, isNull);
        expect(undone.command!.revision, 3);
        expect(undone.command!.value.largerText, false);
        expect(undone.command!.value.locale, 'id');
        final stored = await _readAccessibility(repository);
        expect(stored.revision, 3);
        expect(stored.value.largerText, false);
      },
    );

    test('konflik saat undo menjadi staleBasis tanpa perubahan', () async {
      final repository = await _repository();
      await _seedAccessibility(repository);
      final plan = (await _buildAccessibilityPlan(
        repository,
        after: (current) => current.copyWith(largerText: true),
      )).plan;
      final applier = SettingsMutationApplier(repository: repository);
      final applied = await applier.apply(plan, codec: _accessibilityCodec);
      await _seedAccessibility(
        repository,
        change: (current) => current.copyWith(highContrast: true),
      );

      final undone = await applier.undo(
        plan: plan,
        codec: _accessibilityCodec,
        appliedEnvelope: applied.command!,
      );

      expect(undone.reason, MutationPlanRejectionReason.staleBasis);
      expect(undone.command, isNull);
      final stored = await _readAccessibility(repository);
      expect(stored.revision, 3);
      expect(stored.value.largerText, true);
      expect(stored.value.highContrast, true);
    });

    test(
      'applyFailed dari persist tidak membocorkan string error mentah',
      () async {
        final repository = await _repository();
        await _seedAccessibility(repository);
        final plan = (await _buildAccessibilityPlan(
          repository,
          after: (current) => current.copyWith(largerText: true),
        )).plan;

        final preferences = await SharedPreferences.getInstance();
        final originalStore = SharedPreferencesStorePlatform.instance;
        final failingStore = _FailingSharedPreferencesStore(originalStore);
        SharedPreferencesStorePlatform.instance = failingStore;
        addTearDown(() async {
          SharedPreferencesStorePlatform.instance = originalStore;
          await preferences.reload();
        });

        final applier = SettingsMutationApplier(repository: repository);
        final result = await applier.apply(plan, codec: _accessibilityCodec);

        final detail =
            (result
                    as MutationApplyRejected<
                      SettingsMutationBinding<AccessibilitySettings>,
                      SettingsEnvelope<AccessibilitySettings>
                    >)
                .detail;
        expect(result.reason, MutationPlanRejectionReason.applyFailed);
        expect(detail, isNot(contains('new-token-value')));
        expect(detail, isNot(contains('settings:device:device-a')));
        expect(detail, contains('Exception'));
        final stored = await _readAccessibility(repository);
        expect(stored.revision, 1);
      },
    );

    test(
      'undo binding subjectId kosong ditolak invalidPlanInput tanpa throw',
      () async {
        final repository = await _repository();
        await _seedAccessibility(repository);
        final plan = (await _buildAccessibilityPlan(
          repository,
          after: (current) => current.copyWith(largerText: true),
        )).plan;
        final applier = SettingsMutationApplier(repository: repository);
        final applied = await applier.apply(plan, codec: _accessibilityCodec);
        final original = plan.bindings.single;
        final forgedBinding = SettingsMutationBinding<AccessibilitySettings>(
          scope: original.scope,
          subjectId: '   ',
          setting: original.setting,
          beforeValue: original.beforeValue,
          afterValue: original.afterValue,
          beforeRevision: original.beforeRevision,
        );
        final forged = _tamperedPlan(plan, bindings: [forgedBinding]);

        MutationApplyResult<
          SettingsMutationBinding<AccessibilitySettings>,
          SettingsEnvelope<AccessibilitySettings>
        >
        result;
        try {
          result = await applier.undo(
            plan: forged,
            codec: _accessibilityCodec,
            appliedEnvelope: applied.command!,
          );
        } on Object catch (error) {
          fail('undo melempar ${error.runtimeType} alih-alih rejection');
        }

        expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
        expect(result.command, isNull);
        final stored = await _readAccessibility(repository);
        expect(stored.revision, 2);
        expect(stored.value.largerText, true);
      },
    );

    test(
      'undo dengan envelope hasil subjek lain ditolak invalidPlanInput',
      () async {
        final repository = await _repository();
        await _seedAccessibility(repository);
        final plan = (await _buildAccessibilityPlan(
          repository,
          after: (current) => current.copyWith(largerText: true),
        )).plan;
        final applier = SettingsMutationApplier(repository: repository);
        final applied = await applier.apply(plan, codec: _accessibilityCodec);
        final foreign = applied.command!.copyWith(subjectId: 'device-b');

        final undone = await applier.undo(
          plan: plan,
          codec: _accessibilityCodec,
          appliedEnvelope: foreign,
        );

        expect(undone.reason, MutationPlanRejectionReason.invalidPlanInput);
        expect(undone.command, isNull);
        final stored = await _readAccessibility(repository);
        expect(stored.revision, 2);
        expect(stored.value.largerText, true);
      },
    );

    test(
      'kegagalan persist saat undo menjadi applyFailed tanpa string mentah',
      () async {
        final repository = await _repository();
        await _seedAccessibility(repository);
        final plan = (await _buildAccessibilityPlan(
          repository,
          after: (current) => current.copyWith(largerText: true),
        )).plan;
        final applier = SettingsMutationApplier(repository: repository);
        final applied = await applier.apply(plan, codec: _accessibilityCodec);
        expect(applied.command!.revision, 2);

        final preferences = await SharedPreferences.getInstance();
        final originalStore = SharedPreferencesStorePlatform.instance;
        final failingStore = _FailingSharedPreferencesStore(originalStore);
        SharedPreferencesStorePlatform.instance = failingStore;
        addTearDown(() async {
          SharedPreferencesStorePlatform.instance = originalStore;
          await preferences.reload();
        });

        final undone = await applier.undo(
          plan: plan,
          codec: _accessibilityCodec,
          appliedEnvelope: applied.command!,
        );

        expect(
          undone,
          isA<
            MutationApplyRejected<
              SettingsMutationBinding<AccessibilitySettings>,
              SettingsEnvelope<AccessibilitySettings>
            >
          >(),
        );
        expect(undone.reason, MutationPlanRejectionReason.applyFailed);
        expect(undone.command, isNull);
        final detail =
            (undone
                    as MutationApplyRejected<
                      SettingsMutationBinding<AccessibilitySettings>,
                      SettingsEnvelope<AccessibilitySettings>
                    >)
                .detail;
        expect(detail, isNot(contains('new-token-value')));
        expect(detail, isNot(contains('settings:device:device-a')));
        expect(detail, isNot(contains('persist failed')));
        expect(detail, contains('Exception'));
        final stored = await _readAccessibility(repository);
        expect(stored.revision, 2);
        expect(stored.value.largerText, true);
      },
    );

    test(
      'plan palsu entries kosong ditolak pada undo tanpa menaikkan revision',
      () async {
        final repository = await _repository();
        await _seedAccessibility(repository);
        final plan = (await _buildAccessibilityPlan(
          repository,
          after: (current) => current.copyWith(largerText: true),
        )).plan;
        final applier = SettingsMutationApplier(repository: repository);
        final applied = await applier.apply(plan, codec: _accessibilityCodec);
        expect(applied.command!.revision, 2);
        final original = plan.bindings.single;
        final forgedBinding = SettingsMutationBinding<AccessibilitySettings>(
          scope: original.scope,
          subjectId: original.subjectId,
          setting: original.setting,
          beforeValue: original.beforeValue,
          afterValue: original.beforeValue,
          beforeRevision: original.beforeRevision,
          redactedPaths: original.redactedPaths,
        );
        final forged = _tamperedPlan(
          plan,
          entries: const [],
          bindings: [forgedBinding],
        );

        MutationApplyResult<
          SettingsMutationBinding<AccessibilitySettings>,
          SettingsEnvelope<AccessibilitySettings>
        >
        result;
        try {
          result = await applier.undo(
            plan: forged,
            codec: _accessibilityCodec,
            appliedEnvelope: applied.command!,
          );
        } on Object catch (error) {
          fail('undo melempar ${error.runtimeType} alih-alih rejection');
        }

        expect(result.reason, MutationPlanRejectionReason.invalidPlanInput);
        expect(result.command, isNull);
        final stored = await _readAccessibility(repository);
        expect(stored.revision, 2);
        expect(stored.value.largerText, true);
      },
    );
  });
}
