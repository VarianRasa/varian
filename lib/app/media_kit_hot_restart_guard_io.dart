import 'dart:ffi';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

typedef _MpvSetWakeupCallbackNative =
    Void Function(Pointer<Void> ctx, Pointer<Void> cb, Pointer<Void> d);
typedef _MpvSetWakeupCallbackDart =
    void Function(Pointer<Void> ctx, Pointer<Void> cb, Pointer<Void> d);

/// Clears stale `mpv_set_wakeup_callback` pointers on Windows before
/// `MediaKit.ensureInitialized()` runs `NativeReferenceHolder` cleanup.
/// Without this, sending `quit` to an old `mpv_handle` after hot restart
/// invokes a deleted isolate's `NativeCallable` and crashes the Dart VM.
void disarmMediaKitHotRestartCallbacks() {
  if (!kDebugMode || !Platform.isWindows) return;
  try {
    final refFile = File(
      path.join(
        Directory.systemTemp.path,
        'com.alexmercerind.media_kit.NativeReferenceHolder.$pid',
      ),
    );
    if (!refFile.existsSync()) return;
    final raw = refFile.readAsStringSync().trim();
    final bufferAddress = int.tryParse(raw);
    if (bufferAddress == null || bufferAddress == 0) return;

    final buffer = Pointer<IntPtr>.fromAddress(bufferAddress);
    final libmpv = DynamicLibrary.open('libmpv-2.dll');
    final setWakeupCallback = libmpv
        .lookupFunction<_MpvSetWakeupCallbackNative, _MpvSetWakeupCallbackDart>(
          'mpv_set_wakeup_callback',
        );
    const bufferSize = 512;
    for (var i = 0; i < bufferSize; i++) {
      final handleAddress = (buffer + i).value;
      if (handleAddress != 0) {
        setWakeupCallback(
          Pointer<Void>.fromAddress(handleAddress),
          nullptr,
          nullptr,
        );
      }
    }
  } catch (error) {
    debugPrint('[MediaKitHotRestartGuard] Skipped cleanup: $error');
  }
}
