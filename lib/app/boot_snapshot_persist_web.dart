import 'package:web/web.dart' as web;

import 'boot_snapshot_writer.dart';

/// Web persist: writes the bounded, secret-scanned payload under the
/// versioned key the index.html hydrator reads before first frame.
/// Storage failures (private mode, quota) are swallowed — the
/// snapshot is a progressive enhancement, never a boot dependency.
void persistBootSnapshotPayload(String payload) {
  try {
    web.window.localStorage.setItem(BootSnapshotWriter.storageKey, payload);
  } on Object {
    // Private mode / quota / disabled storage: keep the static copy.
  }
}
