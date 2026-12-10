import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/data/remote/backend_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const providerKeys = [
    'openai_api_key',
    'video_api_key',
    'video_bridge_token',
    'wan_hf_token',
    'three_d_api_key',
  ];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('sign-out cleanup removes native BYOK secrets', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cfg_user_name', 'Alice');
    await prefs.setString('cfg_user_name_owner', 'user-1');
    await prefs.setString('cfg_openai_key', 'legacy-secret');
    await prefs.setString('cfg_video_key', 'legacy-secret');
    for (final key in providerKeys) {
      await FlutterSecureStorage().write(key: key, value: 'secret-$key');
    }

    await clearAccountScopedBackendConfig(expectedAccountId: 'user-1');

    expect(prefs.getString('cfg_user_name'), isNull);
    expect(prefs.getString('cfg_user_name_owner'), isNull);
    expect(prefs.getString('cfg_openai_key'), isNull);
    expect(prefs.getString('cfg_video_key'), isNull);
    for (final key in providerKeys) {
      expect(
        await FlutterSecureStorage().read(key: key),
        isNull,
        reason: 'provider secret $key must be deleted on account cleanup',
      );
    }
  });

  test('cleanup for a different owner leaves config untouched', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cfg_user_name', 'Bob');
    await prefs.setString('cfg_user_name_owner', 'user-2');
    await FlutterSecureStorage().write(key: 'openai_api_key', value: 'keep-me');

    await clearAccountScopedBackendConfig(expectedAccountId: 'user-1');

    expect(prefs.getString('cfg_user_name'), 'Bob');
    expect(prefs.getString('cfg_user_name_owner'), 'user-2');
    expect(await FlutterSecureStorage().read(key: 'openai_api_key'), 'keep-me');
  });
}
