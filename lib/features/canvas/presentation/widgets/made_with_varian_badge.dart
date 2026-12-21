import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme.dart';
import '../../../../app/web_host.dart';
import '../../../../app/widgets/varian_logo.dart';
import 'canvas_bezel_chrome.dart';

class MadeWithVarianBadge extends StatefulWidget {
  final bool bezelMode;

  const MadeWithVarianBadge({this.bezelMode = false, super.key});

  static const width = 112.0;
  static const height = AppControlSize.regular;
  static const bezelWidth = 84.0;
  static const bezelHeight = CanvasBezelMetrics.bottomLipHeight;

  @override
  State<MadeWithVarianBadge> createState() => _MadeWithVarianBadgeState();
}

class _MadeWithVarianBadgeState extends State<MadeWithVarianBadge> {
  Timer? _timer;
  bool _lit = false;
  bool _focused = false;

  void _hover(bool hovered) {
    _timer?.cancel();
    if (hovered) {
      _timer = Timer(const Duration(seconds: 1), () {
        setState(() => _lit = true);
      });
    } else if (_lit) {
      setState(() => _lit = false);
    }
  }

  Future<void> _openLanding() async {
    final uri = landingUrl;
    if (uri == null) {
      context.go(landingReturnPath);
    } else if (!await launchUrl(uri, webOnlyWindowName: '_blank') && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the Varian website.')),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    if (widget.bezelMode) {
      final palette = CanvasBezelPalette.of(context);
      final uiScale = CanvasBezelMetrics.scaleOf(context);
      final scaledW = (MadeWithVarianBadge.bezelWidth * uiScale)
          .clamp(64.0, 126.0)
          .toDouble();
      final scaledH = CanvasBezelMetrics.bottomLipHeightFor(uiScale);
      final scaledIcon = CanvasBezelMetrics.iconSizeFor(uiScale);
      final scaledFont = (8.0 * uiScale).clamp(6.5, 11.5).toDouble();
      return Semantics(
        link: true,
        label: 'Made with Varian',
        onTap: _openLanding,
        excludeSemantics: true,
        child: Tooltip(
          message: 'Made with Varian',
          excludeFromSemantics: true,
          child: CanvasBezelLiquidReveal(
            key: const ValueKey('canvas-bezel-reveal-bottom-right'),
            anchor: CanvasBezelEdgeAnchor.bottom,
            cornerAlignment: Alignment.bottomRight,
            silhouetteLabel: 'VARIAN',
            featureTickCount: 1,
            forceExpanded: _focused || MediaQuery.highContrastOf(context),
            child: AnimatedOpacity(
              opacity: _lit || _focused || MediaQuery.highContrastOf(context)
                  ? 1
                  : .82,
              duration: AppMotion.smooth,
              curve: AppMotion.smoothCurve,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(AppRadius.control),
                  ),
                  onTap: _openLanding,
                  onHover: _hover,
                  onFocusChange: (value) => setState(() => _focused = value),
                  child: SizedBox(
                    width: scaledW,
                    height: scaledH,
                    child: CanvasBezelConcaveCorner(
                      location: CanvasBezelCornerLocation.bottomRight,
                      fixedHeight: scaledH,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xxs + 1,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          VarianBrandMark(size: scaledIcon),
                          const SizedBox(width: AppSpacing.xxs + 1),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'MADE WITH VARIAN',
                                maxLines: 1,
                                style: TextStyle(
                                  color: palette.foreground,
                                  fontSize: scaledFont,
                                  letterSpacing:
                                      AppTypography.menuSectionTracking,
                                  height: 1.0,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final radius = BorderRadius.circular(AppRadius.control);
    return Semantics(
      link: true,
      label: 'Made with Varian',
      onTap: _openLanding,
      excludeSemantics: true,
      child: AnimatedOpacity(
        opacity: _lit || _focused || MediaQuery.highContrastOf(context)
            ? 1
            : .48,
        duration: AppMotion.smooth,
        curve: AppMotion.smoothCurve,
        child: Material(
          color: tokens.panelElevated,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: tokens.text, width: 1.5),
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: _openLanding,
            onHover: _hover,
            onFocusChange: (value) => setState(() => _focused = value),
            child: SizedBox(
              width: MadeWithVarianBadge.width,
              height: MadeWithVarianBadge.height,
              child: Row(
                children: [
                  const SizedBox.square(
                    dimension: MadeWithVarianBadge.height,
                    child: Center(
                      child: VarianBrandMark(size: AppIconSize.large),
                    ),
                  ),
                  VerticalDivider(
                    width: 1.5,
                    thickness: 1.5,
                    color: tokens.text,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'MADE WITH\nVARIAN',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: tokens.text,
                            fontSize: AppTypography.compactMetadataSize,
                            letterSpacing: AppTypography.overlineTracking,
                            height: 1.05,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
