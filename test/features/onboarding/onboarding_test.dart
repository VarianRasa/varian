import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/features/onboarding/state/onboarding_provider.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'onboarding can be skipped and resumed without blocking local state',
    () async {
      final first = OnboardingNotifier();
      await first.load();
      expect(first.state.shouldShow, isTrue);

      await first.skip();
      expect(first.state.shouldShow, isFalse);

      final restored = OnboardingNotifier();
      await restored.load();
      expect(restored.state.shouldShow, isFalse);

      await restored.resume();
      expect(restored.state.shouldShow, isTrue);
      expect(restored.state.step, 0);

      first.dispose();
      restored.dispose();
    },
  );
}
