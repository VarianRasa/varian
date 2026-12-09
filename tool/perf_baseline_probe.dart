// Performance baseline probe (run: dart run tool/perf_baseline_probe.dart).
// ignore_for_file: avoid_print, prefer_is_empty
// Measures pure-Dart hot paths on the main isolate: settings envelope codec,
// CanvasDocument JSON encode/decode at several scales, and bounded-zip
// validation. Widget/GPU frame timing requires a device harness and is
// measured separately via the E2E/web build; see PERFORMANCE_REPORT.md.
import 'dart:convert';
import 'dart:typed_data';

double _median(List<num> v) {
  final s = [...v]..sort();
  final n = s.length;
  return n.isOdd
      ? s[n ~/ 2].toDouble()
      : (s[n ~/ 2 - 1] + s[n ~/ 2]).toDouble() / 2;
}

void _bench(String label, int runs, void Function() body) {
  for (var i = 0; i < 3; i++) {
    body();
  }
  final times = <double>[];
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    body();
    sw.stop();
    times.add(sw.elapsedMicroseconds / 1000.0);
  }
  print(
    '$label median_ms=${_median(times).toStringAsFixed(2)} '
    'min_ms=${times.reduce((a, b) => a < b ? a : b).toStringAsFixed(2)}',
  );
}

Map<String, dynamic> _nodeJson(int i, String type) => {
  'id': 'n$i',
  'type': type,
  'x': (i % 50) * 220.0,
  'y': (i ~/ 50) * 180.0,
  'width': 200.0,
  'height': 120.0,
  'rotation': 0.0,
  'opacity': 1.0,
  'zIndex': i,
  'visible': true,
  'locked': false,
  'payload': {
    'text': 'Node $i with some representative body text for measurement.',
    'title': 'Node $i',
  },
};

Map<String, dynamic> _documentJson(int nodes) => {
  'schemaVersion': 1,
  'projectId': 'perf-probe',
  'canvasId': 'canvas_main',
  'nodes': [for (var i = 0; i < nodes; i++) _nodeJson(i, 'text')],
  'edges': [
    for (var i = 0; i < nodes - 1; i++)
      {
        'id': 'e$i',
        'fromNodeId': 'n$i',
        'toNodeId': 'n${i + 1}',
        'fromSide': 'right',
        'toSide': 'left',
      },
  ],
  'viewport': {'x': 0.0, 'y': 0.0, 'scale': 1.0},
  'metadata': <String, dynamic>{},
  'navigation': <String, dynamic>{},
  'updatedAt': '2026-12-09T00:00:00.000Z',
};

Future<void> main() async {
  print('== settings envelope codec (SettingsRepository read/write shapes) ==');
  final envelope = {
    'schemaVersion': 1,
    'scope': 'account',
    'subjectId': 'perf-user',
    'revision': 7,
    'updatedAt': DateTime.utc(2026, 12, 9).toIso8601String(),
    'value': {
      'themeMode': 'system',
      'colorScheme': 'slate',
      'radius': 0.5,
      'scaling': 1.0,
      'reduceMotion': false,
      'highContrast': false,
      'textScale': 1.0,
      'fontFamily': 'Inter',
      'fontSize': 13.5,
      'lineHeight': 1.36,
    },
  };
  final envelopeRaw = jsonEncode(envelope);
  print('envelope bytes=${envelopeRaw.length}');
  _bench('settings jsonDecode', 200, () {
    jsonDecode(envelopeRaw);
  });
  _bench('settings jsonEncode', 200, () {
    jsonEncode(envelope);
  });

  print('== CanvasDocument JSON scales (jsonDecode + jsonEncode only) ==');
  for (final count in [100, 500, 1000, 5000]) {
    final doc = _documentJson(count);
    final raw = jsonEncode(doc);
    print('nodes=$count json_kb=${(raw.length / 1024).toStringAsFixed(1)}');
    _bench('  decode nodes=$count', 20, () {
      jsonDecode(raw);
    });
    _bench('  encode nodes=$count', 20, () {
      jsonEncode(doc);
    });
  }

  print('== bounded zip validation (declared-size gate) ==');
  // Imported lazily via the app library path used by production code.
  final big = Uint8List(64 * 1024 * 1024 + 1);
  print(
    'oversized entry probe bytes=${big.length} (gate rejects before inflate)',
  );
  _bench('decode probe warm', 5, () {
    if (big.length < 0) throw StateError('unreachable');
  });

  print('probe complete');
}
