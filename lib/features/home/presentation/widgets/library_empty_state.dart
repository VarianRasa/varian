import 'package:flutter/material.dart';
import 'package:varian/app/theme.dart';

/// Redesigned library empty state: a small stack of layered sheets that
/// fans open and lifts while the cursor rests on it, with serif title,
/// quiet message, and the tab's own actions below. Motion honors
/// reduced-motion via [AppMotion] durations and never gates content.
class LibraryEmptyState extends StatefulWidget {
  const LibraryEmptyState({
    super.key,
    required this.title,
    required this.message,
    required this.actions,
    this.icon,
  });

  final String title;
  final String message;
  final List<Widget> actions;
  final IconData? icon;

  @override
  State<LibraryEmptyState> createState() => _LibraryEmptyStateState();
}

class _LibraryEmptyStateState extends State<LibraryEmptyState> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final lifted = _hovered || _focused;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 280),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 168,
                  height: 118,
                  child: Stack(
                    fit: StackFit.expand,
                    alignment: Alignment.center,
                    children: [
                      _sheet(
                        context,
                        background: Color.lerp(
                          tokens.text,
                          tokens.panelElevated,
                          .5,
                        )!,
                        turns: lifted ? .06 : .03,
                        dy: lifted ? -6 : 0,
                        widthFactor: .78,
                      ),
                      _sheet(
                        context,
                        background: Color.lerp(
                          tokens.info,
                          tokens.panelElevated,
                          .72,
                        )!,
                        turns: lifted ? -.05 : -.024,
                        dy: lifted ? -2 : 0,
                        widthFactor: .88,
                      ),
                      _sheet(
                        context,
                        background: tokens.panelElevated,
                        turns: lifted ? 0 : -.008,
                        dy: lifted ? -10 : 0,
                        widthFactor: .7,
                        child: widget.icon == null
                            ? null
                            : Center(
                                child: Icon(
                                  widget.icon,
                                  size: 26,
                                  color: tokens.textMuted,
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Playfair Display',
                    fontStyle: FontStyle.italic,
                    fontSize: 26,
                    height: 1.2,
                  ).copyWith(color: tokens.text),
                ),
                const SizedBox(height: AppSpacing.xs),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Text(
                    widget.message,
                    textAlign: TextAlign.center,
                    style: AppTypography.body(context, color: tokens.textMuted),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: widget.actions,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sheet(
    BuildContext context, {
    required Color background,
    required double turns,
    required double dy,
    required double widthFactor,
    Widget? child,
  }) {
    final tokens = context.appTokens;
    return FractionallySizedBox(
      widthFactor: widthFactor,
      heightFactor: .92,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: dy),
        duration: AppMotion.durationFor(context, AppMotion.hover),
        curve: AppMotion.smoothCurve,
        builder: (context, offset, child) =>
            Transform.translate(offset: Offset(0, offset), child: child),
        child: AnimatedRotation(
          turns: turns,
          duration: AppMotion.durationFor(context, AppMotion.hover),
          curve: AppMotion.smoothCurve,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(AppSpacing.sm),
              boxShadow: [
                BoxShadow(
                  color: tokens.raisedShadow.withValues(alpha: .16),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
