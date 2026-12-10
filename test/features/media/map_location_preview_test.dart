import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/media/map_location_preview.dart';

void main() {
  testWidgets('map preview shows location with themed surface', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 300,
            child: MapLocationPreview(
              payload: MapPayload(
                locationTitle: 'Fixture location',
                address: 'Fixture address',
              ),
            ),
          ),
        ),
      ),
    );
    final preview = tester.widget<ClipRRect>(
      find
          .descendant(
            of: find.byType(MapLocationPreview),
            matching: find.byType(ClipRRect),
          )
          .first,
    );
    expect(preview.borderRadius, BorderRadius.circular(AppRadius.control));
    expect(find.byTooltip('Fixture location'), findsOneWidget);
    final label = tester.widget<Text>(find.text('Fixture location'));
    expect(label.style?.color, AppTheme.darkTheme.extension<AppTokens>()!.text);
    expect(find.byTooltip('Pan & zoom map'), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
