import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:just_audio/just_audio.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';

class InlineAudioCardWidget extends StatefulWidget {
  final String? sourcePath;
  final String? networkUrl;
  final String title;
  final String artist;
  final String description;
  final String durationText;
  final ValueChanged<Offset>? onDragDelta;
  final bool looping;
  final double playbackSpeed;
  final VoidCallback? onOpenPlayer;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;

  const InlineAudioCardWidget({
    super.key,
    this.sourcePath,
    this.networkUrl,
    required this.title,
    required this.artist,
    required this.description,
    required this.durationText,
    this.onDragDelta,
    this.looping = false,
    this.playbackSpeed = 1.0,
    this.onOpenPlayer,
    this.onTap,
    this.onSecondaryTap,
  });

  @override
  State<InlineAudioCardWidget> createState() => _InlineAudioCardWidgetState();
}

class _InlineAudioCardWidgetState extends State<InlineAudioCardWidget> {
  final AudioPlayer _player = AudioPlayer();
  String? _error;
  bool _muted = false;
  final double _volume = 1;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final source = widget.networkUrl ?? widget.sourcePath;
      if (source == null || source.trim().isEmpty) {
        throw Exception('Audio source is empty');
      }
      if (widget.networkUrl == null && !kIsWeb) {
        if (!await File(source).exists()) {
          throw Exception('Audio file not found');
        }
        await _player.setFilePath(source);
      } else {
        await _player.setUrl(source);
      }
      await _player.setLoopMode(widget.looping ? LoopMode.one : LoopMode.off);
      await _player.setSpeed(widget.playbackSpeed);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  void didUpdateWidget(covariant InlineAudioCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sourcePath != widget.sourcePath ||
        oldWidget.networkUrl != widget.networkUrl) {
      _error = null;
      _player.stop();
      _init();
    }
  }

  @override
  void dispose() {
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return GestureDetector(
      onTap: widget.onTap,
      onPanUpdate: (details) => widget.onDragDelta?.call(details.delta),
      onSecondaryTapUp: (_) => widget.onSecondaryTap?.call(),
      onDoubleTap: widget.onOpenPlayer,
      child: Container(
        decoration: BoxDecoration(
          color: tokens.panel,
          border: Border.all(color: tokens.panelBorder),
          borderRadius: BorderRadius.circular(6),
        ),
        padding: const EdgeInsets.fromLTRB(10, 8, 8, 6),
        child: _error != null ? _errorView(context) : _content(context),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final tokens = context.theme.appTokens;
    return StreamBuilder<Duration>(
      stream: _player.positionStream,
      builder: (context, positionSnapshot) {
        final position = positionSnapshot.data ?? Duration.zero;
        final duration = _player.duration ?? Duration.zero;
        final ratio = duration.inMilliseconds == 0
            ? 0.0
            : (position.inMilliseconds / duration.inMilliseconds).clamp(
                0.0,
                1.0,
              );
        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxHeight < 100) {
              return Row(
                children: [
                  StreamBuilder<PlayerState>(
                    stream: _player.playerStateStream,
                    builder: (context, snapshot) {
                      final playing = snapshot.data?.playing ?? false;
                      return UiIconButton(
                        icon: playing ? Icons.pause : Icons.play_arrow,
                        tooltip: playing ? 'Pause' : 'Play',
                        size: FButtonSizeVariant.sm,
                        onPressed: () =>
                            playing ? _player.pause() : _player.play(),
                      );
                    },
                  ),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.text,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${widget.artist.isEmpty ? '' : '${widget.artist} • '}${_format(duration)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 9,
                          ),
                        ),
                        const SizedBox(height: 3),
                        FDeterminateProgress(
                          value: ratio,
                          semanticsLabel: 'Audio playback progress',
                          style: const FDeterminateProgressStyleDelta.delta(
                            constraints: BoxConstraints.tightFor(height: 3),
                          ),
                        ),
                      ],
                    ),
                  ),
                  UiIconButton(
                    icon: _muted ? Icons.volume_off : Icons.volume_up,
                    tooltip: _muted ? 'Unmute' : 'Mute',
                    size: FButtonSizeVariant.sm,
                    onPressed: _toggleMute,
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StreamBuilder<PlayerState>(
                      stream: _player.playerStateStream,
                      builder: (context, snapshot) {
                        final playing = snapshot.data?.playing ?? false;
                        return UiIconButton(
                          icon: playing ? Icons.pause : Icons.play_arrow,
                          tooltip: playing ? 'Pause' : 'Play',
                          size: FButtonSizeVariant.sm,
                          onPressed: () =>
                              playing ? _player.pause() : _player.play(),
                        );
                      },
                    ),
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.text,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    UiMenuButton<double>(
                      tooltip: 'Playback speed',
                      icon: Icons.speed,
                      items: const [
                        UiMenuAction(
                          value: 0.75,
                          icon: Icons.speed,
                          label: '0.75x',
                        ),
                        UiMenuAction(
                          value: 1.0,
                          icon: Icons.speed,
                          label: '1.0x',
                        ),
                        UiMenuAction(
                          value: 1.25,
                          icon: Icons.speed,
                          label: '1.25x',
                        ),
                        UiMenuAction(
                          value: 1.5,
                          icon: Icons.speed,
                          label: '1.5x',
                        ),
                        UiMenuAction(
                          value: 2.0,
                          icon: Icons.speed,
                          label: '2.0x',
                        ),
                      ],
                      onSelected: _player.setSpeed,
                    ),
                  ],
                ),
                Text(
                  widget.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: tokens.textMuted, fontSize: 9),
                ),
                const SizedBox(height: 3),
                FDeterminateProgress(
                  value: ratio,
                  semanticsLabel: 'Audio playback progress',
                  style: const FDeterminateProgressStyleDelta.delta(
                    constraints: BoxConstraints.tightFor(height: 3),
                  ),
                ),
                Row(
                  children: [
                    Text(
                      '${_format(position)} / ${_format(duration)}',
                      style: TextStyle(color: tokens.textMuted, fontSize: 8),
                    ),
                    const Spacer(),
                    UiIconButton(
                      icon: _muted ? Icons.volume_off : Icons.volume_up,
                      tooltip: _muted ? 'Unmute' : 'Mute',
                      size: FButtonSizeVariant.sm,
                      onPressed: _toggleMute,
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _errorView(BuildContext context) {
    final tokens = context.theme.appTokens;
    return Row(
      children: [
        Icon(Icons.error_outline, color: tokens.danger, size: 18),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Audio unavailable',
            style: TextStyle(color: tokens.danger, fontSize: 10),
          ),
        ),
        UiIconButton(
          icon: Icons.refresh,
          tooltip: 'Retry',
          size: FButtonSizeVariant.sm,
          onPressed: _init,
        ),
      ],
    );
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    _player.setVolume(_muted ? 0 : _volume);
  }

  String _format(Duration value) =>
      '${value.inMinutes.remainder(60).toString().padLeft(2, '0')}:${value.inSeconds.remainder(60).toString().padLeft(2, '0')}';
}
