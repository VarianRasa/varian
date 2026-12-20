import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Local development stays usable offline. Hosted operations are independently
/// authorized by the server using the authenticated user's app metadata.
bool hasBetaAccess(
  User? user, {
  bool development = kDebugMode,
  bool betaBuild = const bool.fromEnvironment('VARIAN_BETA'),
}) =>
    development ||
    (betaBuild &&
        user != null &&
        !user.isAnonymous &&
        user.appMetadata['varian_beta'] == true);
