import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/media_kit_hot_restart_guard.dart';

void main() {
  test('disarmMediaKitHotRestartCallbacks is safe when no ref file exists', () {
    expect(disarmMediaKitHotRestartCallbacks, returnsNormally);
  });
}
