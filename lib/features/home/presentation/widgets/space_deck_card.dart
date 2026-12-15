import 'package:flutter/material.dart';
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/responsive.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/local/local_storage_service.dart';

class SpaceDeckCard extends StatefulWidget {
  const SpaceDeckCard({
    super.key,
    required this.project,
    required this.onTap,
    required this.preview,
    required this.actions,
    required this.modified,
    this.statusLabel,
    this.failed = false,
  });

  final LocalProjectMetadata project;
  final VoidCallback onTap;
  final Widget preview;
  final Widget actions;
  final String modified;
  final String? statusLabel;
  final bool failed;

  @override
  State<SpaceDeckCard> createState() => _SpaceDeckCardState();
}

class _SpaceDeckCardState extends State<SpaceDeckCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final copy = CreativeStudioLocalizations.of(context);
    final project = widget.project;
    final seed = project.id.hashCode;
    final colors = [
      tokens.success,
      tokens.info,
      tokens.selection,
      tokens.warning,
      tokens.danger,
    ];
    final color = switch (project.status) {
      ProjectStatus.active => colors[seed % colors.length],
      ProjectStatus.archived => tokens.warning,
      ProjectStatus.trashed => tokens.danger,
    };
    final lifted = _hovered || _focused;
    final details = [
      project.name,
      widget.modified,
      if (project.isCollaborationRoom)
        copy.homeProjectCollaborationRoomLabel(
          project.collaborationRoomCode!,
          project.collaborationRole ?? 'member',
        ),
    ].join('\n');
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: Stack(
          fit: StackFit.expand,
          children: [
            UiPressable(
              onTap: widget.onTap,
              hoverColor: Colors.transparent,
              child: Semantics(
                label: copy.homeOpenDocumentSemanticsLabel(project.name),
                button: true,
                child: Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        child: AspectRatio(
                          aspectRatio: 1.32,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _sheet(
                                context,
                                background: Color.lerp(
                                  tokens.text,
                                  tokens.panelElevated,
                                  .38,
                                )!,
                                width: seed % 3 == 0 ? .65 : .77,
                                height: .94,
                                turns: seed % 3 == 0 ? .014 : -.011,
                              ),
                              _sheet(
                                context,
                                background: Color.lerp(
                                  color,
                                  tokens.panelElevated,
                                  .25,
                                )!,
                                width: .97,
                                height: .71,
                                turns: seed % 3 == 0 ? -.008 : .009,
                              ),
                              _sheet(
                                context,
                                background: tokens.panelElevated,
                                width: seed.isEven ? .91 : .72,
                                height: seed.isEven ? .79 : .92,
                                turns: lifted
                                    ? 0
                                    : seed.isEven
                                    ? -.006
                                    : .005,
                                child: widget.preview,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: AppControlSize.regular,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppControlSize.compact,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.radio_button_unchecked,
                              size: AppIconSize.small,
                              color: color,
                            ),
                            if (project.isPinned || project.isCollaborationRoom)
                              Icon(
                                project.isPinned
                                    ? Icons.push_pin_outlined
                                    : Icons.people_outline,
                                size: AppIconSize.small,
                                color: color,
                              ),
                            const SizedBox(width: AppSpacing.xs),
                            Flexible(
                              child: Tooltip(
                                message: details,
                                child: Text(
                                  project.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.bodySmall(
                                    context,
                                    color: tokens.text,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (widget.statusLabel != null)
                      Tooltip(
                        message: widget.statusLabel!,
                        child: Text(
                          widget.statusLabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodySmall(
                            context,
                            color: widget.failed
                                ? tokens.danger
                                : tokens.textMuted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              right: 0,
              child: AnimatedOpacity(
                opacity: lifted || AppResponsive.usesTouchLayout(context)
                    ? 1
                    : 0,
                duration: AppMotion.durationFor(context, AppMotion.hover),
                child: widget.actions,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheet(
    BuildContext context, {
    required Color background,
    required double width,
    required double height,
    required double turns,
    Widget? child,
  }) {
    final tokens = context.appTokens;
    return FractionallySizedBox(
      widthFactor: width,
      heightFactor: height,
      child: AnimatedRotation(
        turns: turns,
        duration: AppMotion.durationFor(context, AppMotion.hover),
        curve: AppMotion.smoothCurve,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(AppSpacing.xs),
            boxShadow: [
              BoxShadow(
                color: tokens.raisedShadow.withValues(alpha: .18),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}
