import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/varian_logo.dart';
import 'package:varian/features/canvas/presentation/widgets/made_with_varian_badge.dart';

import '../../test_app.dart';

void main() {
  testWidgets('badge lights after one continuous second and resets on exit', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(const Center(child: MadeWithVarianBadge())),
    );
    final badge = find.byType(MadeWithVarianBadge);
    expect(find.byType(VarianBrandMark), findsOneWidget);
    double opacity() => tester
        .widget<AnimatedOpacity>(
          find.descendant(of: badge, matching: find.byType(AnimatedOpacity)),
        )
        .opacity;
    expect(opacity(), .48);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(badge));
    await tester.pump(const Duration(milliseconds: 500));
    expect(opacity(), .48);
    await mouse.moveTo(Offset.zero);
    await tester.pump(const Duration(milliseconds: 100));
    await mouse.moveTo(tester.getCenter(badge));
    await tester.pump(const Duration(milliseconds: 999));
    expect(opacity(), .48);
    await tester.pump(const Duration(milliseconds: 1));
    expect(opacity(), 1);
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(opacity(), .48);
  });

  testWidgets('native badge opens the in-app landing route', (tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Center(child: MadeWithVarianBadge()),
        ),
        GoRoute(path: '/plus', builder: (_, _) => const Text('Landing')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.themeForPalette(AppColorTheme.slate),
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(MadeWithVarianBadge));
    await tester.pumpAndSettle();
    expect(find.text('Landing'), findsOneWidget);
  });
}
