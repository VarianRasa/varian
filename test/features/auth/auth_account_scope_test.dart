import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/features/auth/state/auth_provider.dart';

void main() {
  test(
    'clears account-scoped collaboration, profile, and return state',
    () async {
      SharedPreferences.setMockInitialValues({
        'ccs_collaboration_room_project-1': jsonEncode({
          'id': 'room-1',
          'projectId': 'project-1',
          'projectName': 'Local project',
          'roomCode': '123456',
        }),
        'cfg_user_name': 'Previous account',
        'auth_return_path': '/meeting/room?projectId=project-1',
      });

      await clearAccountScopedAuthState();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ccs_collaboration_room_project-1'), isNull);
      expect(prefs.getString('cfg_user_name'), isNull);
      expect(prefs.getString('auth_return_path'), isNull);
    },
  );
}
