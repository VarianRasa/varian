// Desktop and Android QA only. Both peers use normal authenticated sessions.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/collaboration/data/supabase_collaboration_transport.dart';
import 'package:varian/features/collaboration/domain/crdt_engine.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final windows = Platform.isWindows;
  if (!Platform.isAndroid &&
      !(windows && args.contains('--varian-offline-probe'))) {
    throw StateError('Expected an isolated QA runner');
  }
  runApp(const ColoredBox(color: Color(0xff162c40)));
  final dir = windows
      ? Directory(Platform.environment['VARIAN_QA_DIR']!)
      : await getApplicationSupportDirectory();
  final log = File('${dir.path}/r1-events.txt');
  void report(String value) =>
      log.writeAsStringSync('$value\n', mode: FileMode.append, flush: true);
  try {
    final input = File('${dir.path}/r1-config.json');
    final config =
        jsonDecode(await input.readAsString()) as Map<String, dynamic>;
    await input.delete();
    final client = SupabaseClient(
      'http://127.0.0.1:54331',
      config['publishable'] as String,
    );
    try {
      await client.auth.signInWithPassword(
        email: config['email'] as String,
        password: config['password'] as String,
      );
      await exchange(client, config['project'] as String, windows, report);
    } finally {
      await client.dispose();
    }
    report('PASS');
  } catch (e, stack) {
    report('FAIL ${e.runtimeType} ${stack.toString().split('\n').first}');
    if (e is PostgrestException) report('SQL ${e.code}');
    if (e is StateError) report(e.message);
  }
}

Future<void> exchange(
  SupabaseClient client,
  String project,
  bool host,
  void Function(String) report,
) async {
  final actor = client.auth.currentUser!.id;
  final initial = CanvasDocument(
    projectId: project,
    updatedAt: DateTime.utc(2026),
    nodes: [
      CanvasNode(
        id: 'shared',
        type: NodeType.rectangle,
        x: 0,
        y: 0,
        width: 90,
        height: 60,
        payload: ShapePayload(),
      ),
    ],
  );
  CrdtDocumentSession session() =>
      CrdtDocumentSession.fromDocument(initial, actorId: actor);
  final state = session();
  // Create both replacements at the initial clock, independent of arrival order.
  final own = state.upsertNode(
    initial.nodes.single.copyWith(x: host ? 100 : 200),
  );
  final incoming = <CrdtOperation>[];
  final transport = SupabaseCollaborationTransport(
    client,
    onRemoteOperation: (op) {
      if (op.dot.actorId != actor) incoming.add(op);
    },
  );
  Future<CrdtOperation> receive() async {
    final until = DateTime.now().add(const Duration(seconds: 75));
    while (incoming.isEmpty) {
      if (DateTime.now().isAfter(until)) throw StateError('broadcast timeout');
      await Future<void>.delayed(const Duration(milliseconds: 75));
    }
    final op = incoming.removeAt(0);
    state.applyRemote(op);
    if (state.hasCausalBuffer) throw StateError('pending causal operation');
    return op;
  }

  Future<void> send(CrdtOperation op) async {
    await transport.append(op);
    await transport.broadcast(op);
  }

  try {
    await transport.join(
      projectId: project,
      userId: actor,
      userName: host ? 'QA Host' : 'QA Guest',
      userColor: Colors.blue,
    );
    report('READY');
    if (host) await send(own);
    final remote = await receive();
    if (!host) await send(own);
    if (remote.dot.counter != own.dot.counter ||
        remote.dependencies.values.isNotEmpty) {
      throw StateError('expected concurrent edits');
    }
    final x = state.document.nodes.single.x;
    report('CONFLICT x=$x');
    if (state.applyRemote(remote) != CrdtApplyStatus.duplicate) {
      throw StateError('duplicate applied');
    }
    if (host) {
      await send(
        state.upsertNode(state.document.nodes.single.copyWith(x: 300)),
      );
      await receive();
    } else {
      await receive();
      if (state.document.nodes.single.x != 300) {
        throw StateError('missing host update');
      }
      await send(
        state.upsertNode(state.document.nodes.single.copyWith(x: 400)),
      );
    }
    if (state.document.nodes.single.x != 400) {
      throw StateError('missing guest update');
    }
    final delta = await transport.fetchDelta(
      projectId: project,
      version: CrdtVersionVector(),
    );
    final restored = session();
    for (final op in delta.operations.reversed) {
      restored.applyRemote(op);
    }
    if (delta.operations.length != 4 ||
        restored.hasCausalBuffer ||
        jsonEncode(restored.document.nodes.single.toJson()) !=
            jsonEncode(state.document.nodes.single.toJson())) {
      throw StateError('durable replay diverged');
    }
    report('REPLAY 4 FINAL x=400');
  } finally {
    await transport.dispose();
  }
}
