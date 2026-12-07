import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:async';
import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../../../app/widgets/ui_primitives.dart';
import '../../domain/meeting_models.dart';

class MeetingToolbar extends StatelessWidget {
  const MeetingToolbar({
    required this.state,
    this.onToggleMicrophone,
    this.onToggleCamera,
    this.onToggleScreenShare,
    this.onParticipants,
    this.onLeave,
    this.onEnd,
    this.canPublish = true,
    this.isLoading = false,
    super.key,
  });

  final MeetingState state;
  final FutureOr<void> Function()? onToggleMicrophone;
  final FutureOr<void> Function()? onToggleCamera;
  final FutureOr<void> Function()? onToggleScreenShare;
  final VoidCallback? onParticipants;
  final FutureOr<void> Function()? onLeave;
  final FutureOr<void> Function()? onEnd;
  final bool canPublish;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final active =
        state.status == MeetingStatus.connected ||
        state.status == MeetingStatus.reconnecting;
    final busy = isLoading || state.actionInFlight;
    final controlsActive = active && !busy;
    final mediaControlsActive =
        state.status == MeetingStatus.connected && !busy && canPublish;
    final canLeave = controlsActive && onLeave != null;
    final canEnd = controlsActive && state.isHost && onEnd != null;
    return AppFloatingBar(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Semantics(
        container: true,
        label: 'Meeting controls',
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            _control(
              context,
              label: state.localMicrophoneEnabled
                  ? 'Mute microphone'
                  : 'Unmute microphone',
              icon: state.localMicrophoneEnabled
                  ? LucideIcons.mic
                  : LucideIcons.micOff,
              onPressed: mediaControlsActive ? onToggleMicrophone : null,
            ),
            _control(
              context,
              label: state.localCameraEnabled
                  ? 'Turn camera off'
                  : 'Turn camera on',
              icon: state.localCameraEnabled
                  ? LucideIcons.video
                  : LucideIcons.video,
              onPressed: mediaControlsActive ? onToggleCamera : null,
            ),
            _control(
              context,
              label: state.localScreenShareEnabled
                  ? 'Stop screen sharing'
                  : 'Start screen sharing',
              icon: state.localScreenShareEnabled
                  ? LucideIcons.copy
                  : LucideIcons.copy,
              onPressed: mediaControlsActive ? onToggleScreenShare : null,
            ),
            _control(
              context,
              label: 'Show participants',
              icon: LucideIcons.users,
              onPressed: controlsActive ? onParticipants : null,
            ),
            _control(
              context,
              label: 'Leave meeting',
              icon: LucideIcons.phoneOff,
              onPressed: canLeave ? onLeave : null,
              color: Theme.of(context).colorScheme.error,
            ),
            if (state.isHost)
              _control(
                context,
                label: 'End meeting for everyone',
                icon: LucideIcons.circleStop,
                onPressed: canEnd ? onEnd : null,
                color: Theme.of(context).colorScheme.error,
              ),
            if (state.status == MeetingStatus.reconnecting)
              const UiBadge('Reconnecting', variant: UiBadgeVariant.warning),
            if (state.errorMessage != null)
              UiBadge('Connection issue', variant: UiBadgeVariant.destructive),
          ],
        ),
      ),
    );
  }

  Widget _control(
    BuildContext context, {
    required String label,
    required IconData icon,
    required FutureOr<void> Function()? onPressed,
    Color? color,
  }) => UiIconButton(
    icon: icon,
    tooltip: label,
    onPressed: onPressed == null ? null : () => onPressed(),
    color: color,
    size: UiButtonSize.lg,
  );
}
