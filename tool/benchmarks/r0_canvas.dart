// Offline frame probe. No auth, network, or access to a user's workspace.
import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter/scheduler.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/viewport.dart';
import 'package:varian/features/canvas/presentation/painters/canvas_painter.dart';
import 'package:varian/features/canvas/presentation/painters/grid_painter.dart';
import 'package:varian/features/performance/domain/creative_studio_benchmark.dart';

void main() => runApp(const MaterialApp(home: _Probe()));

class _Probe extends StatefulWidget {
  const _Probe();

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with SingleTickerProviderStateMixin {
  final samples = <int>[];
  late final Ticker ticker;
  int index = 0;
  late List<CanvasNode> nodes;
  double progress = 0;

  @override
  void initState() {
    super.initState();
    ticker = createTicker(_tick);
    SchedulerBinding.instance.addTimingsCallback(_measure);
    _start();
  }

  void _start() {
    samples.clear();
    progress = 0;
    final scenario = CreativeStudioBenchmark.scenarios[index];
    nodes = List.generate(
      scenario.nodeCount,
      (i) => CanvasNode(
        id: 'shape-$i',
        type: NodeType.rectangle,
        x: i % 25 * 80.0,
        y: i ~/ 25 * 60.0,
        width: 72,
        height: 52,
        payload: ShapePayload(
          fill: const Color(0xff2563eb),
          stroke: const Color(0xff93c5fd),
          cornerRadius: 8,
        ),
      ),
    );
    ticker.start();
  }

  void _measure(List<FrameTiming> frames) {
    if (progress > 0 && progress < 1) {
      samples.addAll(frames.map((frame) => frame.totalSpan.inMicroseconds));
    }
  }

  void _tick(Duration elapsed) {
    // Two seconds to warm up before measuring 30 seconds of pan and zoom.
    setState(
      () =>
          progress = ((elapsed.inMilliseconds - 2000) / 30000).clamp(0.0, 1.0),
    );
    if (progress < 1) return;
    ticker.stop();
    samples.sort();
    final p95 = samples.isEmpty
        ? null
        : samples[(samples.length * .95).ceil() - 1];
    debugPrint(
      'R0_CANVAS nodes=${nodes.length} frames=${samples.length} p95_us=$p95',
    );
    if (++index < CreativeStudioBenchmark.scenarios.length) {
      _start();
    } else {
      debugPrint('R0_CANVAS done');
    }
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: CanvasRenderTokens.dark.canvas,
    child: CustomPaint(
      painter: CanvasPainter(
        nodes: nodes,
        viewport: Viewport(
          x: -900 * progress,
          y: -120 * progress,
          zoom: 1 + .3 * progress,
        ),
        selectedNodeIds: const {},
        renderTokens: CanvasRenderTokens.dark,
      ),
    ),
  );

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_measure);
    ticker.dispose();
    super.dispose();
  }
}
