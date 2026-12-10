import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/responsive.dart';
import '../../app/widgets/ui_primitives.dart';
import 'domain/storyboard_timeline.dart';

class PresentationTimelineDialog extends StatefulWidget {
  final PresentationTimeline initialTimeline;

  const PresentationTimelineDialog({super.key, required this.initialTimeline});

  @override
  State<PresentationTimelineDialog> createState() =>
      _PresentationTimelineDialogState();
}

class _PresentationTimelineDialogState
    extends State<PresentationTimelineDialog> {
  late List<StoryboardShot> _shots;

  @override
  void initState() {
    super.initState();
    _shots = [...widget.initialTimeline.shots];
  }

  @override
  Widget build(BuildContext context) {
    final maxWidth = AppResponsive.dialogWidth(context, preferred: 680);
    final maxHeight = AppResponsive.dialogHeight(context, preferred: 520);
    return UiDialog(
      semanticsLabel: 'Storyboard timeline',
      constraints: AppResponsive.dialogConstraints(
        context,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      builder: (dialogContext, style) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
        child: Padding(
          padding: AppResponsive.dialogPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppDialogHeader(
                title: 'Storyboard timeline',
                icon: shadcn.LucideIcons.chartColumn,
                closeTooltip: 'Close storyboard timeline',
                onClose: () => Navigator.of(dialogContext).pop(),
              ),
              const SizedBox(height: AppSpacing.md),
              Flexible(
                child: _shots.isEmpty
                    ? const Center(child: Text('No storyboard shots yet.'))
                    : ReorderableListView.builder(
                        itemCount: _shots.length,
                        onReorderItem: (oldIndex, newIndex) {
                          setState(() {
                            final shot = _shots.removeAt(oldIndex);
                            _shots.insert(newIndex, shot);
                          });
                        },
                        itemBuilder: (context, index) {
                          final shot = _shots[index];
                          final tokens = context.appTokens;
                          return UiSurface(
                            key: ValueKey(shot.id),
                            color: tokens.panelElevated,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: AppSpacing.xs,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  shadcn.LucideIcons.menu,
                                  size: AppIconSize.regular,
                                  color: tokens.textMuted,
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        shot.title,
                                        style: TextStyle(color: tokens.text),
                                      ),
                                      Text(
                                        '${shot.frameId} · ${shot.duration.inSeconds}s · ${shot.status.name}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: tokens.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Icon(
                                  shadcn.LucideIcons.chevronRight,
                                  size: AppIconSize.regular,
                                  color: tokens.textMuted,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Cancel'),
                  ),
                  UiButton(
                    onPressed: () => Navigator.of(dialogContext).pop(
                      PresentationTimeline(
                        shots: _shots,
                        tracks: widget.initialTimeline.tracks,
                      ),
                    ),
                    prefix: const Icon(shadcn.LucideIcons.check, size: 16),
                    child: const Text('Apply order'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
