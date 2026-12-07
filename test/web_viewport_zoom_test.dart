import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('web bootstrap preserves user browser zoom', () {
    final index = File('web/index.html').readAsStringSync();
    final viewportPolicy = File('web/viewport_zoom.js').readAsStringSync();

    expect(
      index.indexOf('src="viewport_zoom.js"'),
      lessThan(index.indexOf('src="flutter_bootstrap.js"')),
    );
    expect(viewportPolicy, contains('new MutationObserver'));
    expect(viewportPolicy, contains('maximum-scale'));
    expect(viewportPolicy, contains('user-scalable'));
    expect(viewportPolicy, contains('touchAction'));
    expect(viewportPolicy, contains("'pinch-zoom'"));
    expect(viewportPolicy, contains('visualViewport'));
  });
}
