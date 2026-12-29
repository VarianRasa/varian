import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';

/// Clean Varian design-system card surface wrapper for interactive canvas cards
/// (Link, Audio, Video, File, Map, Math).
///
/// Replaces legacy 3D perspective hover tilt and glossy specular sweeps with a
/// restrained flat surface, 1px hairline border, and subtle elevation matching
/// `design-system/varian/MASTER.md`.
class SkeuomorphicCardSurface extends StatefulWidget {
  final Widget child;
  final bool selected;
  final double borderRadius;
  final double maxTiltRadians;
  final bool enabled;

  const SkeuomorphicCardSurface({
    super.key,
    required this.child,
    this.selected = false,
    this.borderRadius = AppRadius.panel,
    this.maxTiltRadians = 0.0,
    this.enabled = true,
  });

  @override
  State<SkeuomorphicCardSurface> createState() =>
      _SkeuomorphicCardSurfaceState();
}

class _SkeuomorphicCardSurfaceState extends State<SkeuomorphicCardSurface> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final duration = AppMotion.durationFor(context, AppMotion.hover);
    final borderColor = widget.selected
        ? tokens.accent
        : _hovered
        ? tokens.text.withValues(alpha: isDark ? 0.24 : 0.18)
        : tokens.panelBorder;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: duration,
        curve: AppMotion.smoothCurve,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          border: Border.all(color: borderColor, width: AppBorder.thin),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: widget.selected || _hovered
                    ? (isDark ? 0.26 : 0.10)
                    : (isDark ? 0.18 : 0.06),
              ),
              blurRadius: widget.selected || _hovered ? 10 : 6,
              offset: Offset(0, widget.selected || _hovered ? 3 : 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: widget.child,
        ),
      ),
    );
  }
}
