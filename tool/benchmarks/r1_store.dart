// Offline durability probe. Use only on isolated QA devices. Restart the
// process after R1_READY to verify the previous run's committed document.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:varian/data/local/durable/durable_database_connection.dart';
import 'package:varian/data/local/durable/durable_project_store.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/ai/data/image_artifact_store.dart';
import 'package:varian/features/canvas/commands/editor_commands.dart';
import 'package:varian/features/export/export_service.dart';
import 'package:varian/features/performance/domain/creative_studio_benchmark.dart';

import 'r1_report_web.dart' if (dart.library.io) 'r1_report_io.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ColoredBox(color: Color(0xff162c40)));
  try {
    await _run();
    await report('R1_READY');
  } catch (error, stack) {
    await report('R1_FAILED $error');
    Error.throwWithStackTrace(error, stack);
  }
}

void _check(bool condition, String reason) {
  if (!condition) throw StateError(reason);
}

Future<void> _run() async {
  final store = DurableProjectStore(
    database: ProjectDurableDatabase(
      openDurableDatabaseConnection(
        name: 'varian_r1_qa',
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    ),
  );
  final images = createImageArtifactStore();
  try {
    await store.ready;
    for (final scenario in CreativeStudioBenchmark.scenarios) {
      final id = 'r1-${scenario.id}';
      final previous = await store.loadCanvasDocument(id);
      final reference = previous == null
          ? (await images.save(_png)).reference!
          : (previous.nodes[1].payload as ImagePayload).imageArtifactReference!;
      final artifact = await images.hydrate(reference);
      _check(
        artifact != null && listEquals(await images.read(artifact), _png),
        'image mismatch',
      );
      await images.dispose(artifact!);
      if (previous != null) {
        _check(
          previous.nodes.length == scenario.nodeCount &&
              previous.metadata['cycle'] == 30,
          'previous run incomplete',
        );
        await report('R1_REOPEN $id image + document OK');
      }
      final nodes = List.generate(scenario.nodeCount, (i) {
        final image = i > 0 && i <= scenario.imageCount;
        final stroke =
            i > scenario.imageCount &&
            i <= scenario.imageCount + scenario.rasterStrokeCount;
        return CanvasNode(
          id: 'n$i',
          x: i % 50 * 80.0,
          y: i ~/ 50 * 50.0,
          width: 72,
          height: 42,
          type: i == 0
              ? NodeType.text
              : image
              ? NodeType.image
              : stroke
              ? NodeType.drawing
              : NodeType.rectangle,
          payload: i == 0
              ? TextPayload(text: 'Varian R1')
              : image
              ? ImagePayload(
                  imageArtifactReference: reference,
                  mimeType: 'image/png',
                )
              : stroke
              ? DrawingPayload(points: const [Offset.zero, Offset(18, 22)])
              : ShapePayload(),
        );
      });
      final command = CreateNodeCommand(nodes.removeLast());
      final edited = command.execute(nodes);
      _check(listEquals(command.undo(edited), nodes), 'undo failed');
      final document = CanvasDocument(
        projectId: id,
        nodes: command.execute(nodes),
        updatedAt: DateTime.utc(2026),
      );
      final saves = <int>[];
      final opens = <int>[];
      var bytes = 0;
      for (var cycle = 1; cycle <= 30; cycle++) {
        final current = document.copyWith(metadata: {'cycle': cycle});
        final time = Stopwatch()..start();
        await store.saveCanvasDocument(current);
        saves.add(time.elapsedMicroseconds);
        time.reset();
        final loaded = await store.loadCanvasDocument(id);
        opens.add(time.elapsedMicroseconds);
        _check(
          loaded != null &&
              loaded.metadata['cycle'] == cycle &&
              loaded.nodes.length == scenario.nodeCount,
          'cycle $cycle',
        );
        final expected = jsonEncode(current.toPersistenceJson());
        _check(
          jsonEncode(loaded!.toPersistenceJson()) == expected,
          'round trip $cycle',
        );
        if (cycle == 30) {
          bytes = utf8.encode(expected).length;
          _check(
            ExportService.exportVectorSvg(loaded).contains('Varian R1'),
            'missing export text',
          );
        }
      }
      opens.sort();
      saves.sort();
      await report(
        'R1_STORE $id bytes=$bytes cycles=30 save_p95_us=${saves[28]} load_p95_us=${opens[28]}',
      );
    }
  } finally {
    await store.close();
  }
}
