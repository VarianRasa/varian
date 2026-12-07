import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/media/map_location_preview.dart';

void main() {
  testWidgets('map preview uses theme tokens and separates map attribution', (
    tester,
  ) async {
    ClipRRect? preview;
    final payload = MapPayload(
      locationTitle: 'Fixture location',
      address: 'Fixture address',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Builder(
          builder: (context) {
            preview =
                MapLocationPreview(payload: payload).build(context)
                    as ClipRRect;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(preview, isNotNull);
    expect(preview!.borderRadius, BorderRadius.circular(AppRadius.control));
    final layers = (preview!.child as Stack).children;
    final labelPositioned = layers[1] as Positioned;
    final labelBox = labelPositioned.child as DecoratedBox;
    final labelPadding = labelBox.child as Padding;
    final labelTooltip = labelPadding.child as Tooltip;
    final labelText = labelTooltip.child as Text;
    expect(
      labelPadding.padding,
      const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
    );
    expect(labelTooltip.message, 'Fixture location');
    expect(labelPositioned.bottom, AppSpacing.md);
    expect(labelBox.decoration, isA<BoxDecoration>());
    expect(labelText.style?.fontSize, AppTypography.labelSize);
    final attribution = layers[2] as Positioned;
    expect(attribution.top, AppSpacing.xs);
    expect(attribution.bottom, isNull);
    final attributionBox = attribution.child as DecoratedBox;
    final attributionPadding = attributionBox.child as Padding;
    final attributionLabel = attributionPadding.child as Text;
    expect(attributionLabel.data, '\u00A9 OpenStreetMap');
    expect(attributionLabel.style?.fontSize, AppTypography.metadataSize);
    expect(tester.takeException(), isNull);
  });
}
