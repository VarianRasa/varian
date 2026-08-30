import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/drawing_paper_payload.dart';
import 'package:varian/features/drawing_paper/state/drawing_paper_provider.dart';

class TimelapsePlaybackDialog extends ConsumerStatefulWidget {
  final DrawingPaperPayload initialPayload;

  const TimelapsePlaybackDialog({super.key, required this.initialPayload});

  @override
  ConsumerState<TimelapsePlaybackDialog> createState() =>
      _TimelapsePlaybackDialogState();
}

class _TimelapsePlaybackDialogState
    extends ConsumerState<TimelapsePlaybackDialog> {
  int _currentFrame = 0;
  bool _isPlaying = false;

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(
      drawingStudioProviderFamily(widget.initialPayload).notifier,
    );
    final recorder = notifier.timelapseRecorder;
    final totalFrames = recorder.frameCount;
    final tokens = context.theme.appTokens;
    final maxWidth = (MediaQuery.sizeOf(context).width - 32).clamp(
      280.0,
      560.0,
    );

    return FDialog(
      semanticsLabel: 'Drawing time-lapse playback',
      constraints: BoxConstraints(minWidth: 280, maxWidth: maxWidth),
      builder: (context, style) => SizedBox(
        width: 500,
        height: 380,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(
                    Icons.play_circle_outline,
                    color: tokens.accent,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Drawing Time-lapse Playback',
                      style: style.titleTextStyle,
                    ),
                  ),
                  UiIconButton(
                    icon: Icons.close,
                    tooltip: 'Close time-lapse playback',
                    size: FButtonSizeVariant.sm,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              Divider(color: tokens.panelBorder),
              Expanded(
                child: UiSurface(
                  padding: EdgeInsets.zero,
                  color: tokens.canvas,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  child: Center(
                    child: totalFrames > 0
                        ? Text(
                            'Frame: $_currentFrame / $totalFrames\nAction: ${recorder.frames[_currentFrame.clamp(0, totalFrames - 1)].action}',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: tokens.info, fontSize: 12),
                          )
                        : Text(
                            'No timelapse steps recorded yet.',
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: 12,
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  UiIconButton(
                    icon: _isPlaying ? Icons.pause : Icons.play_arrow,
                    tooltip: _isPlaying ? 'Pause playback' : 'Play playback',
                    variant: FButtonVariant.ghost,
                    onPressed: totalFrames > 0
                        ? () async {
                            setState(() => _isPlaying = !_isPlaying);
                            if (_isPlaying) {
                              for (
                                int i = _currentFrame;
                                i < totalFrames;
                                i++
                              ) {
                                if (!mounted || !_isPlaying) break;
                                setState(() => _currentFrame = i);
                                await Future<void>.delayed(
                                  const Duration(milliseconds: 120),
                                );
                              }
                              if (mounted) setState(() => _isPlaying = false);
                            }
                          }
                        : null,
                  ),
                  Expanded(
                    child: FSlider(
                      control: FSliderControl.managedContinuous(
                        initial: FSliderValue(
                          max: totalFrames > 1
                              ? (_currentFrame / (totalFrames - 1)).clamp(
                                  0.0,
                                  1.0,
                                )
                              : 0.0,
                        ),
                        onChange: totalFrames > 0
                            ? (value) => setState(
                                () => _currentFrame =
                                    (value.max * (totalFrames - 1)).round(),
                              )
                            : null,
                      ),
                      tooltipControls: const FSliderTooltipControls.disabled(),
                    ),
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
