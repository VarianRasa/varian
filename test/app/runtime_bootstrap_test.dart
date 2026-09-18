import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/runtime_bootstrap.dart';

void main() {
  testWidgets(
    'renders a visible degraded state when optional bootstrap fails',
    (tester) async {
      final initialization = Completer<void>();

      await tester.pumpWidget(
        ProviderScope(
          child: RuntimeBootstrap(
            initialization: initialization.future,
            child: const MaterialApp(home: Text('LOCAL LIBRARY')),
          ),
        ),
      );
      initialization.completeError(StateError('hidden detail'));
      await tester.pump();

      expect(find.text('LOCAL LIBRARY'), findsOneWidget);
      expect(
        find.text(
          'Cloud services unavailable. Local projects remain available.',
        ),
        findsOneWidget,
      );
      expect(find.text('hidden detail'), findsNothing);
    },
  );

  testWidgets('keeps local UI visible while runtime services initialize', (
    tester,
  ) async {
    final initialization = Completer<void>();

    await tester.pumpWidget(
      ProviderScope(
        child: RuntimeBootstrap(
          initialization: initialization.future,
          child: const MaterialApp(home: Text('LOCAL LIBRARY')),
        ),
      ),
    );

    expect(find.text('LOCAL LIBRARY'), findsOneWidget);

    initialization.complete();
    await tester.pump();

    expect(find.text('LOCAL LIBRARY'), findsOneWidget);
  });
}
