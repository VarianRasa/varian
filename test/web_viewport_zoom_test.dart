import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('web bootstrap preserves user browser zoom', () {
    // Flutter boots via web/app_shell.js (public landing shell), which
    // appends viewport_zoom.js before flutter_bootstrap.js. index.html
    // itself no longer contains either script tag directly.
    final boot = File('web/app_shell.js').readAsStringSync();
    final viewportPolicy = File('web/viewport_zoom.js').readAsStringSync();

    expect(
      boot.indexOf("'viewport_zoom.js'"),
      lessThan(boot.indexOf("'flutter_bootstrap.js'")),
    );
    expect(viewportPolicy, contains('new MutationObserver'));
    expect(viewportPolicy, contains('maximum-scale'));
    expect(viewportPolicy, contains('user-scalable'));
    expect(viewportPolicy, contains('touchAction'));
    expect(viewportPolicy, contains("'pinch-zoom'"));
    expect(viewportPolicy, contains('visualViewport'));
  });
}
