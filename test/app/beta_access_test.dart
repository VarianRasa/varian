import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/beta_access.dart';
import 'package:varian/features/auth/state/auth_provider.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/features/ai/data/ai_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  User account(Object? claim, {bool anonymous = false}) => User(
    id: 'fixture',
    appMetadata: {'varian_beta': claim},
    userMetadata: const {'varian_beta': true},
    aud: 'authenticated',
    createdAt: '2026-12-19T00:00:00Z',
    isAnonymous: anonymous,
  );

  test('release requires a beta build and a trusted non-guest claim', () {
    bool allowed(User? user) =>
        hasBetaAccess(user, development: false, betaBuild: true);
    expect(allowed(null), isFalse);
    expect(allowed(account(null)), isFalse);
    expect(allowed(account('true')), isFalse);
    expect(allowed(account(true, anonymous: true)), isFalse);
    expect(allowed(account(true)), isTrue);
    expect(
      hasBetaAccess(account(true), development: false, betaBuild: false),
      isFalse,
    );
  });

  test('a denied AI job stops before provider selection', () async {
    final container = ProviderContainer(
      overrides: [betaAccessProvider.overrideWithValue(false)],
    );
    addTearDown(container.dispose);
    final service = container.read(aiServiceProvider);
    final now = DateTime.utc(2026);
    for (final capability in [
      AICapability.textToImage,
      AICapability.imageToVideo,
      AICapability.textTo3D,
    ]) {
      final result = await service.executeJob(
        AIJob(
          id: 'fixture',
          projectId: 'test',
          prompt: 'Test',
          capability: capability,
          createdAt: now,
          updatedAt: now,
        ),
        const [],
      );
      expect(result.status, AIJobStatus.failed);
      expect(result.errorMessage, 'Beta access required.');
    }
  });
}
