import 'landing_save_data_stub.dart'
    if (dart.library.js_interop) 'landing_save_data_web.dart';

/// Whether the browser reports Data Saver / reduced-data mode.
///
/// Used by the landing feature videos to suppress autoplay (the clip
/// stays on its poster until an explicit tap), mirroring the
/// reduced-motion gate. Detection rides the Network Information API
/// (`navigator.connection.saveData`), which is Chromium-only today:
/// engines without it report false and the visibility/concurrency
/// gates still bound resource use. Non-web targets always report
/// false.
bool landingSaveDataEnabled() => landingSaveDataEnabledPlatform();
