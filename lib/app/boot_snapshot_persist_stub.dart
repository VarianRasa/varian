/// Non-web persist shim: no localStorage exists off-web, so the
/// bounded snapshot payload is accepted-and-discarded. The Dart
/// encoder ([BootSnapshotWriter.encode]) is the authority either way.
void persistBootSnapshotPayload(String payload) {}
