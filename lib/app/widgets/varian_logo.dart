import 'package:flutter/material.dart';

import '../theme.dart';

class VarianBrandMark extends StatelessWidget {
  const VarianBrandMark({super.key, this.size = 24});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/image/Logo.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      semanticLabel: 'Varian logo',
    );
  }
}

class VarianLogoLockup extends StatelessWidget {
  const VarianLogoLockup({super.key, this.width = 240});

  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final markSize = (width * 0.24).clamp(28.0, 56.0);
    final titleSize = (width * 0.115).clamp(15.0, 26.0);
    final subtitleSize = (width * 0.044).clamp(9.0, 12.0);

    return Semantics(
      label: 'Varian Creative Canvas Studio',
      child: SizedBox(
        width: width,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ExcludeSemantics(child: VarianBrandMark(size: markSize)),
            SizedBox(width: (width * 0.05).clamp(8.0, 14.0)),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'VARIAN',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.primaryFamily,
                      fontSize: titleSize,
                      fontWeight: FontWeight.w700,
                      letterSpacing: AppTypography.brandWordmarkTracking,
                      height: AppTypography.brandWordmarkLineHeight,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'CREATIVE CANVAS STUDIO',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.primaryFamily,
                      fontSize: subtitleSize,
                      fontWeight: FontWeight.w500,
                      letterSpacing: AppTypography.brandDescriptorTracking,
                      height: AppTypography.brandDescriptorLineHeight,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
