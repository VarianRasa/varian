// Explicitly run with flutter test --no-pub tool/benchmarks/r1_sync_test.dart.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/export/export_service.dart';

void main() {
  test(
    'two local clients retain both edits after review and SVG export',
    () async {
      final result = await Process.run(
        Platform.isWindows ? 'supabase.cmd' : 'supabase',
        ['status', '-o', 'json'],
        runInShell: Platform.isWindows,
      );
      if (result.exitCode != 0) throw StateError('Local Supabase required');
      final config =
          jsonDecode(result.stdout as String) as Map<String, dynamic>;
      const url = 'http://127.0.0.1:54331';
      if (config['API_URL'] != url) throw StateError('Expected local Supabase');
      final admin = SupabaseClient(url, config['SERVICE_ROLE_KEY'] as String);
      addTearDown(admin.dispose);
      final random = Random.secure();
      String unique() =>
          base64Url.encode(List.generate(18, (_) => random.nextInt(256)));
      final project = 'r1-${unique().toLowerCase()}';
      final email = '$project@example.com';
      final password = 'R1!${unique()}';
      final account = await admin.auth.admin.createUser(
        AdminUserAttributes(
          email: email,
          password: password,
          emailConfirm: true,
        ),
      );
      final uid = account.user!.id;
      addTearDown(() async {
        await admin.auth.admin.deleteUser(uid);
      });
      await admin.from('projects').insert({'id': project, 'owner_id': uid});
      addTearDown(() async {
        await admin.from('projects').delete().eq('id', project);
      });

      Future<SupabaseSyncService> device() async {
        final client = SupabaseClient(url, config['PUBLISHABLE_KEY'] as String);
        addTearDown(client.dispose);
        await client.auth.signInWithPassword(email: email, password: password);
        final service = SupabaseSyncService(client);
        addTearDown(service.dispose);
        return service;
      }

      CanvasNode textNode(String text, double y) => CanvasNode(
        id: text,
        type: NodeType.text,
        x: 0,
        y: y,
        width: 200,
        height: 40,
        payload: TextPayload(text: text),
      );
      final a = await device();
      final b = await device();
      final initial = CanvasDocument(
        projectId: project,
        updatedAt: DateTime.now().toUtc(),
        nodes: [textNode('Original', 0)],
      );
      await a.adoptDocumentSnapshot(initial, expectedUserId: uid);
      final first = (await a.fetchDocumentSnapshot(project))!;
      final second = (await b.fetchDocumentSnapshot(project))!;
      final left = first.copyWith(
        nodes: [...first.nodes, textNode('Left', 60)],
      );
      final right = second.copyWith(
        nodes: [...second.nodes, textNode('Right', 120)],
      );
      await a.syncDocumentSnapshot(left);
      await expectLater(
        b.syncDocumentSnapshot(right),
        throwsA(isA<SnapshotConflictException>()),
      );
      final latest = (await b.fetchDocumentSnapshot(project))!;
      expect(latest.toPersistenceJson(), left.toPersistenceJson());
      // Explicit review for these two disjoint additions, not an auto-merge.
      final reviewed = latest.copyWith(
        nodes: [...latest.nodes, right.nodes.last],
      );
      await b.syncDocumentSnapshot(reviewed);
      final expected = ExportService.exportVectorSvg(reviewed);
      for (final text in ['Original', 'Left', 'Right']) {
        expect(expected, contains(text));
      }
      for (final client in [a, b, await device()]) {
        final restored = (await client.fetchDocumentSnapshot(project))!;
        expect(restored.toPersistenceJson(), reviewed.toPersistenceJson());
        expect(ExportService.exportVectorSvg(restored), expected);
      }
    },
  );
}
