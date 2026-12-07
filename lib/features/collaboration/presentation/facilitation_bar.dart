import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/features/collaboration/domain/facilitation_session.dart';
import 'package:varian/features/collaboration/state/facilitation_provider.dart';

class FacilitationBar extends ConsumerWidget {
  static const List<String> quickReactions = ['👍', '🎉', '🔥', '💡', '❤️'];

  final String projectId;
  final String currentUserId;
  final int defaultTimerSeconds;
  final String defaultVotingTitle;
  final Offset Function()? reactionOriginResolver;
  final ValueChanged<CanvasEmojiReaction>? onReactionTriggered;

  const FacilitationBar({
    required this.projectId,
    required this.currentUserId,
    this.defaultTimerSeconds = 300,
    this.defaultVotingTitle = 'Workshop Voting',
    this.reactionOriginResolver,
    this.onReactionTriggered,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final session = ref.watch(facilitationProvider(projectId));
    final notifier = ref.read(facilitationProvider(projectId).notifier);
    final timer = session.timer;
    final voting = session.voting;
    final privateMode = session.privateMode;

    return UiSurface(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      borderRadius: BorderRadius.circular(AppRadius.panel),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Timer section
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: timer.isRunning
                    ? tokens.accent.withValues(alpha: 0.16)
                    : tokens.panel,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(
                  color: timer.isRunning ? tokens.accent : tokens.panelBorder,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    shadcn.LucideIcons.timer,
                    size: AppIconSize.compact,
                    color: timer.isRunning ? tokens.accent : tokens.textMuted,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    timer.formattedRemaining,
                    key: const ValueKey('facilitation-timer-display'),
                    style: TextStyle(
                      color: tokens.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            UiIconButton(
              key: const ValueKey('facilitation-timer-toggle'),
              icon: timer.isRunning
                  ? shadcn.LucideIcons.pause
                  : shadcn.LucideIcons.play,
              tooltip: timer.isRunning ? 'Pause timer' : 'Start timer',
              size: UiButtonSize.xs,
              iconSize: AppIconSize.regular,
              selected: timer.isRunning,
              onPressed: () {
                if (timer.isRunning) {
                  notifier.pauseTimer();
                } else {
                  final nextSeconds = timer.remainingSeconds > 0
                      ? timer.remainingSeconds
                      : defaultTimerSeconds;
                  notifier.startTimer(nextSeconds, userId: currentUserId);
                }
              },
            ),
            UiIconButton(
              key: const ValueKey('facilitation-timer-reset'),
              icon: shadcn.LucideIcons.rotateCcw,
              tooltip: 'Reset timer',
              size: UiButtonSize.xs,
              iconSize: AppIconSize.compact,
              onPressed: notifier.resetTimer,
            ),
            _BarDivider(color: tokens.panelBorder),

            // Dot Voting section
            UiButton(
              key: const ValueKey('facilitation-voting-toggle'),
              size: UiButtonSize.xs,
              variant: voting.isActive
                  ? UiButtonVariant.primary
                  : UiButtonVariant.ghost,
              selected: voting.isActive,
              prefix: Icon(
                shadcn.LucideIcons.arrowUpToLine,
                size: AppIconSize.compact,
              ),
              onPressed: () {
                if (voting.isActive) {
                  notifier.endVoting();
                } else {
                  notifier.startVoting(title: defaultVotingTitle);
                }
              },
              child: Text(
                voting.isActive
                    ? 'Voting (${voting.votesRemainingFor(currentUserId)} left)'
                    : 'Vote',
              ),
            ),
            _BarDivider(color: tokens.panelBorder),

            // Private Mode section
            UiIconButton(
              key: const ValueKey('facilitation-private-toggle'),
              icon: privateMode.enabled
                  ? shadcn.LucideIcons.eyeOff
                  : shadcn.LucideIcons.eye,
              tooltip: privateMode.enabled
                  ? 'Disable private mode'
                  : 'Enable private mode',
              size: UiButtonSize.xs,
              iconSize: AppIconSize.regular,
              selected: privateMode.enabled,
              onPressed: () {
                notifier.setPrivateMode(
                  !privateMode.enabled,
                  userId: currentUserId,
                );
              },
            ),
            if (privateMode.enabled && !privateMode.revealed) ...[
              const SizedBox(width: AppSpacing.xs),
              UiButton(
                key: const ValueKey('facilitation-private-reveal'),
                size: UiButtonSize.xs,
                variant: UiButtonVariant.secondary,
                onPressed: notifier.revealPrivateMode,
                child: const Text('Reveal'),
              ),
            ],
            _BarDivider(color: tokens.panelBorder),

            // Quick Emoji Reactions
            for (final emoji in quickReactions)
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.xxs),
                child: Tooltip(
                  message: 'React $emoji',
                  child: UiButton(
                    key: ValueKey('facilitation-reaction-$emoji'),
                    size: UiButtonSize.xs,
                    variant: UiButtonVariant.ghost,
                    iconOnly: true,
                    semanticsLabel: 'React $emoji',
                    onPressed: () {
                      final now = DateTime.now();
                      final reaction = CanvasEmojiReaction(
                        id: 'reaction-${now.microsecondsSinceEpoch}-$emoji',
                        userId: currentUserId,
                        emoji: emoji,
                        worldPosition:
                            reactionOriginResolver?.call() ?? Offset.zero,
                        createdAt: now,
                      );
                      notifier.triggerReaction(reaction);
                      onReactionTriggered?.call(reaction);
                    },
                    child: Text(emoji, style: const TextStyle(fontSize: 14)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BarDivider extends StatelessWidget {
  final Color color;

  const _BarDivider({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: AppControlSize.extraSmall - 8,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      color: color,
    );
  }
}
