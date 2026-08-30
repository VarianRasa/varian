import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:just_audio/just_audio.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';

class AudioPlayerScreen extends StatefulWidget {
  final String? sourcePath;
  final String? networkUrl;
  final String title;
  final String artist;

  const AudioPlayerScreen({
    super.key,
    this.sourcePath,
    this.networkUrl,
    required this.title,
    required this.artist,
  });

  @override
  State<AudioPlayerScreen> createState() => _AudioPlayerScreenState();
}

class _AudioPlayerScreenState extends State<AudioPlayerScreen> {
  final AudioPlayer _player = AudioPlayer();
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final url =
          widget.networkUrl ??
          (widget.sourcePath != null &&
                  (widget.sourcePath!.startsWith('http') ||
                      widget.sourcePath!.startsWith('blob:') ||
                      widget.sourcePath!.startsWith('data:'))
              ? widget.sourcePath
              : null);

      if (url != null) {
        await _player.setUrl(url);
      } else if (widget.sourcePath != null && !kIsWeb) {
        await _player.setFilePath(widget.sourcePath!);
      } else {
        throw Exception('Audio source is empty');
      }
      if (!mounted) return;
      await _player.setLoopMode(LoopMode.off);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return UiPageScaffold(
      title: const Text(
        'AUDIO PLAYER',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
      leading: UiIconButton(
        icon: Icons.arrow_back,
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      child: Center(
        child: _error != null
            ? Text(
                _error!,
                style: TextStyle(color: tokens.danger, fontSize: 13),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.audiotrack, size: 64, color: tokens.accent),
                  const SizedBox(height: 16),
                  Text(
                    widget.title,
                    style: TextStyle(
                      color: tokens.text,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.artist,
                    style: TextStyle(color: tokens.textMuted, fontSize: 13),
                  ),
                  const SizedBox(height: 24),
                  StreamBuilder<PlayerState>(
                    stream: _player.playerStateStream,
                    builder: (context, snapshot) {
                      final playing = snapshot.data?.playing ?? false;
                      return UiIconButton(
                        icon: playing
                            ? Icons.pause_circle_filled
                            : Icons.play_circle_filled,
                        tooltip: playing ? 'Pause audio' : 'Play audio',
                        size: FButtonSizeVariant.lg,
                        onPressed: () {
                          playing ? _player.pause() : _player.play();
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  StreamBuilder<Duration>(
                    stream: _player.positionStream,
                    builder: (context, snapshot) {
                      final position = snapshot.data ?? Duration.zero;
                      final duration = _player.duration ?? Duration.zero;
                      final durationMs = duration.inMilliseconds;
                      final normalized = durationMs <= 0
                          ? 0.0
                          : (position.inMilliseconds / durationMs).clamp(
                              0.0,
                              1.0,
                            );
                      return Column(
                        children: [
                          SizedBox(
                            width: 360,
                            child: FSlider(
                              control: FSliderControl.managedContinuous(
                                initial: FSliderValue(max: normalized),
                                onChange: (value) => _player.seek(
                                  Duration(
                                    milliseconds: (value.max * durationMs)
                                        .round(),
                                  ),
                                ),
                              ),
                              tooltipControls:
                                  const FSliderTooltipControls.disabled(),
                            ),
                          ),
                          Text(
                            '${_format(position)} / ${_format(duration)}',
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: 11,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
      ),
    );
  }

  String _format(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
