import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/canvas/domain/project_scan.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/dev_studio/data/dev_local_workspace_bridge.dart';
import 'package:varian/features/dev_studio/domain/dev_ast_code_importer.dart';
import 'package:varian/features/dev_studio/domain/dev_bitmap_pixel_diff.dart';
import 'package:varian/features/dev_studio/domain/dev_layout_ir.dart';
import 'package:varian/features/dev_studio/domain/dev_studio_models.dart';
import 'package:varian/features/dev_studio/presentation/dev_live_preview_dialog.dart';
import 'package:varian/features/dev_studio/presentation/dev_workspace_terminal_drawer.dart';
import 'package:varian/features/dev_studio/state/dev_studio_provider.dart';
import 'package:varian/features/mutation_review/domain/mutation_plan.dart';
import 'package:varian/features/terminal/data/terminal_session.dart';
import 'package:varian/features/terminal/data/terminal_session_io.dart'
    show IoTerminalSession;
import 'package:varian/features/terminal/data/terminal_spawn.dart';

import '../../test_app.dart';

Uint8List _solidPng(int width, int height, int r, int g, int b, [int a = 255]) {
  final image = img.Image(width: width, height: height, numChannels: 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      image.setPixelRgba(x, y, r, g, b, a);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

Uint8List _recoloredQuadrantPng(int size) {
  final image = img.Image(width: size, height: size, numChannels: 4);
  final half = size ~/ 2;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      if (x < half && y < half) {
        image.setPixelRgba(x, y, 240, 40, 40, 255);
      } else {
        image.setPixelRgba(x, y, 15, 23, 42, 255);
      }
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DevLocalWorkspaceBridge.undoJournal.clear();
  });

  group('DevBitmapPixelDiff & DevLivePreviewDialog bitmap pixel diff', () {
    test('identical PNGs produce 100% match and a valid heatmap PNG', () {
      final design = _solidPng(16, 16, 15, 23, 42);
      final live = _solidPng(16, 16, 15, 23, 42);

      final result = DevBitmapPixelDiff.comparePngBytes(design, live);

      expect(result.matchPercent, 100.0);
      expect(result.diffPixelCount, 0);
      expect(result.totalPixels, 256);
      expect(result.width, 16);
      expect(result.height, 16);
      expect(result.heatmapPng, isNotEmpty);

      final decodedHeatmap = img.decodePng(result.heatmapPng);
      expect(decodedHeatmap, isNotNull);
      expect(decodedHeatmap!.width, 16);
      expect(decodedHeatmap.height, 16);
    });

    test(
      'recolored quadrant produces exact < 100% match and magenta/red heatmap pixels',
      () {
        final design = _solidPng(20, 20, 15, 23, 42);
        final live = _recoloredQuadrantPng(20);

        final result = DevBitmapPixelDiff.comparePngBytes(
          design,
          live,
          channelThreshold: 12,
        );

        expect(result.totalPixels, 400);
        expect(result.diffPixelCount, 100);
        expect(result.matchPercent, closeTo(75.0, 0.001));
        expect(result.heatmapPng, isNotEmpty);

        final heatmap = img.decodePng(result.heatmapPng)!;
        // Top-left pixel was mismatched -> highlighted bright red/magenta.
        final diffPx = heatmap.getPixel(0, 0);
        expect(diffPx.r.toInt(), 255);
        expect(diffPx.b.toInt(), greaterThan(100));
        // Bottom-right pixel matched -> dimmed grayscale (r == g == b).
        final matchPx = heatmap.getPixel(19, 19);
        expect(matchPx.r.toInt(), matchPx.g.toInt());
        expect(matchPx.g.toInt(), matchPx.b.toInt());
      },
    );

    test('channelThreshold and offsetX/offsetY alignment behave accurately', () {
      final a = _solidPng(10, 10, 100, 100, 100);
      final slightlyDifferent = _solidPng(10, 10, 105, 100, 100);

      expect(
        DevBitmapPixelDiff.comparePngBytes(
          a,
          slightlyDifferent,
          channelThreshold: 12,
        ).matchPercent,
        100.0,
      );
      expect(
        DevBitmapPixelDiff.comparePngBytes(
          a,
          slightlyDifferent,
          channelThreshold: 2,
        ).matchPercent,
        0.0,
      );

      // Shifted 2px right causes 2 columns (20 pixels out of 100) to miss bounds.
      final shifted = DevBitmapPixelDiff.comparePngBytes(
        a,
        a,
        offsetX: 2,
        offsetY: 0,
      );
      expect(shifted.diffPixelCount, 20);
      expect(shifted.matchPercent, closeTo(80.0, 0.001));

      expect(
        () => DevBitmapPixelDiff.comparePngBytes(Uint8List(0), a),
        throwsFormatException,
      );
    });

    testWidgets(
      'DevLivePreviewDialog supports Y-offset nudges, Compute Pixel Diff %, match badge, and heatmap toggle',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final ir = DevLayoutIrBuilder.build(root: null, allNodes: const []);
        final livePng = _solidPng(64, 64, 240, 30, 80);

        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              Scaffold(
                body: DevLivePreviewDialog(
                  ir: ir,
                  framework: WorkspaceDevFramework.react,
                  tokenSet: const DesignTokenSet(),
                  codegenOptions: const DevCodegenOptions(),
                  onCaptureLiveScreenshot: () async => livePng,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('dev-preview-mode-liveUrl')),
        );
        await tester.pumpAndSettle();

        // Nudge Y up and down and verify offset readout + reset.
        await tester.tap(find.byKey(const ValueKey('dev-onion-nudge-down')));
        await tester.pumpAndSettle();
        expect(find.text('(0, 4)px'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('dev-onion-nudge-up')));
        await tester.tap(find.byKey(const ValueKey('dev-onion-nudge-up')));
        await tester.pumpAndSettle();
        expect(find.text('(0, -4)px'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('dev-onion-reset')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('dev-onion-offset-label')),
          findsNothing,
        );

        // Compute real bitmap pixel diff against the injected live PNG.
        await tester.runAsync(() async {
          await tester.tap(
            find.byKey(const ValueKey('dev-compute-pixel-diff-btn')),
          );
          await Future<void>.delayed(const Duration(milliseconds: 120));
        });
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('dev-pixel-diff-badge')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('dev-pixel-diff-heatmap-image')),
          findsOneWidget,
        );

        // Toggle heatmap off and back on.
        await tester.tap(find.byKey(const ValueKey('dev-toggle-heatmap-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('dev-pixel-diff-heatmap-image')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('IoTerminalSession desktop streaming & security', () {
    test('createTerminalSession returns IoTerminalSession on IO platforms', () {
      final session = createTerminalSession();
      expect(session, isA<IoTerminalSession>());
      addTearDown(session.dispose);
    });

    test('streams real stdout chunks and completes with exit code 0', () async {
      final session = IoTerminalSession();
      addTearDown(session.dispose);

      final chunks = <String>[];
      final sub = session.output.listen(chunks.add);
      addTearDown(sub.cancel);

      final sizes = <TerminalSize>[];
      final sizeSub = session.sizeChanges.listen(sizes.add);
      addTearDown(sizeSub.cancel);

      await session.spawnCommand(
        executable: 'dart',
        arguments: const ['--version'],
        workingDirectory: Directory.current.path,
        environment: const {
          'TEMP': '/tmp',
          'HOST_SECRET_SHOULD_DROP': 'top-secret',
          'PATH': '/attacker/bin',
        },
        size: const TerminalSize(cols: 100, rows: 30),
      );

      final code = await session.exitCode!.timeout(const Duration(seconds: 15));
      expect(code, 0);
      expect(session.isAlive, isFalse);
      expect(session.lastExitCode, 0);
      expect(chunks.join(), isNotEmpty);
      expect(sizes, contains(const TerminalSize(cols: 100, rows: 30)));
      expect(
        session.lastEnvironmentReport?.rejectedNames,
        containsAll(['HOST_SECRET_SHOULD_DROP', 'PATH']),
      );
      expect(
        session.lastEnvironmentReport?.environment.contains(
          'HOST_SECRET_SHOULD_DROP',
        ),
        isFalse,
      );
    });

    test(
      'enforces includeParentEnvironment: false and allowlist via startTerminalProcess',
      () async {
        bool? seenIncludeParent;
        Map<String, String>? seenEnv;
        final session = IoTerminalSession();
        addTearDown(session.dispose);

        await expectLater(
          withTerminalProcessStarterForTest<void>(
            (
              executable,
              arguments,
              environment,
              includeParentEnvironment,
              workingDirectory,
            ) async {
              seenIncludeParent = includeParentEnvironment;
              seenEnv = environment;
              throw const ProcessException('probe', [], 'stopped-by-test');
            },
            () => session.spawnCommand(
              executable: 'dart',
              arguments: const ['--version'],
              workingDirectory: Directory.current.path,
              environment: const {
                'API_SECRET_TOKEN': 'must-not-pass',
                'PATH': '/evil/bin',
                'TEMP': '/safe/tmp',
              },
              includeSafeHostBaseline: false,
            ),
          ),
          throwsA(
            isA<TerminalException>().having(
              (e) => e.failure,
              'failure',
              TerminalFailureKind.spawnFailed,
            ),
          ),
        );

        expect(seenIncludeParent, isFalse);
        expect(seenEnv, isNotNull);
        expect(seenEnv!['TEMP'], '/safe/tmp');
        expect(seenEnv!.containsKey('API_SECRET_TOKEN'), isFalse);
        expect(seenEnv!['PATH'], isNot('/evil/bin'));
      },
    );

    test(
      'supports resize while alive, kill() of running child, and idempotent close/dispose',
      () async {
        final session = IoTerminalSession();
        addTearDown(session.dispose);

        await expectLater(
          session.write('before-spawn'),
          throwsA(
            isA<TerminalException>().having(
              (e) => e.failure,
              'failure',
              TerminalFailureKind.notSpawned,
            ),
          ),
        );

        final ready = Completer<void>();
        final echoed = Completer<void>();
        final sub = session.output.listen((chunk) {
          if (chunk.contains('READY_STREAM') && !ready.isCompleted) {
            ready.complete();
          }
          if (chunk.contains('PING_FROM_STDIN') && !echoed.isCompleted) {
            echoed.complete();
          }
        });
        addTearDown(sub.cancel);

        final sizes = <TerminalSize>[];
        final sizeSub = session.sizeChanges.listen(sizes.add);
        addTearDown(sizeSub.cancel);

        if (Platform.isWindows) {
          await session.spawnCommand(
            executable: 'cmd.exe',
            arguments: const ['/Q', '/K', 'echo READY_STREAM'],
            workingDirectory: Directory.current.path,
          );
        } else {
          await session.spawnCommand(
            executable: '/bin/sh',
            arguments: const [],
            workingDirectory: Directory.current.path,
          );
          await session.write('echo READY_STREAM\n');
        }
        await ready.future.timeout(const Duration(seconds: 15));
        expect(session.isAlive, isTrue);

        await session.write(
          Platform.isWindows
              ? 'echo PING_FROM_STDIN\r\n'
              : 'echo PING_FROM_STDIN\n',
        );
        await echoed.future.timeout(const Duration(seconds: 10));

        await session.resize(const TerminalSize(cols: 140, rows: 42));
        await Future<void>.delayed(Duration.zero);
        expect(sizes.last, const TerminalSize(cols: 140, rows: 42));

        await session.kill();
        expect(session.isAlive, isFalse);
        await session.exitCode!.timeout(const Duration(seconds: 10));

        // Repeated kill/close/dispose are idempotent and never throw.
        await session.kill();
        await session.close();
        await session.dispose();
      },
    );
  });

  group('DevAstCodeImporter two-way AST reconciliation', () {
    List<CanvasNode> sampleCanvas() => [
      CanvasNode(
        id: 'frame-hero',
        type: NodeType.frame,
        name: 'Hero Card',
        x: 100,
        y: 80,
        width: 360,
        height: 220,
        payload: FramePayload(
          name: 'Hero Card',
          background: const Color(0xFF0F172A),
          borderColor: const Color(0xFF334155),
          borderWidth: 1,
          cornerRadius: 12,
        ),
      ),
      CanvasNode(
        id: 'text-title',
        type: NodeType.text,
        parentId: 'frame-hero',
        name: 'Title',
        x: 120,
        y: 100,
        width: 320,
        height: 32,
        payload: TextPayload(
          text: 'Old Heading',
          fontSize: 20,
          color: const Color(0xFFF8FAFC),
        ),
      ),
      CanvasNode(
        id: 'btn-cta',
        type: NodeType.rectangle,
        parentId: 'frame-hero',
        name: 'CTA',
        x: 120,
        y: 160,
        width: 150,
        height: 40,
        payload: ShapePayload(
          label: 'Get Started',
          fill: const Color(0xFF2563EB),
          stroke: const Color(0xFF2563EB),
          cornerRadius: 8,
          labelColor: const Color(0xFFFFFFFF),
        ),
      ),
    ];

    test(
      'matches data-varian-id elements incrementally without duplicating frames and collects unmatched newNodes',
      () {
        final existing = sampleCanvas();
        const editedJsx = '''
export function HeroCard() {
  return (
    <div data-varian-id="frame-hero" className="w-[440px] h-[280px] bg-[#111827] border-[#38BDF8] rounded-[20px]">
      <h1 data-varian-id="text-title" className="text-[#34D399] text-2xl">Updated Heading</h1>
      <button data-varian-id="btn-cta" className="w-[180px] h-[44px] bg-[#10B981] border-[#059669]">Launch Now</button>
      <p>Newly added subtitle</p>
    </div>
  );
}
''';

        final plan = DevAstCodeImporter.reconcileWithExistingNodes(
          code: editedJsx,
          framework: WorkspaceDevFramework.react,
          existingNodes: existing,
          generateId: () => 'new-node-1',
        );

        final result = plan.syncResult;
        expect(plan.basisGuard, isA<CanvasFingerprintBasis>());
        expect(DevAstCodeImporter.isSyncPlanFresh(plan, existing), isTrue);
        expect(
          result.matchedNodeIds,
          containsAll(['frame-hero', 'text-title', 'btn-cta']),
        );
        expect(result.updatedNodes, hasLength(3));
        expect(result.newNodes, hasLength(1));

        // Verify no duplicate frames were spawned.
        final frames = result.reconciledNodes
            .where((n) => n.type == NodeType.frame)
            .toList();
        expect(frames, hasLength(1));
        expect(frames.single.id, 'frame-hero');
        expect(frames.single.width, 440);
        expect(frames.single.height, 280);
        expect(
          (frames.single.payload as FramePayload).background,
          const Color(0xFF111827),
        );
        expect(
          (frames.single.payload as FramePayload).borderColor,
          const Color(0xFF38BDF8),
        );

        final updatedTitle = result.updatedNodes.firstWhere(
          (n) => n.id == 'text-title',
        );
        expect((updatedTitle.payload as TextPayload).text, 'Updated Heading');
        expect(
          (updatedTitle.payload as TextPayload).color,
          const Color(0xFF34D399),
        );

        final updatedBtn = result.updatedNodes.firstWhere(
          (n) => n.id == 'btn-cta',
        );
        expect(updatedBtn.width, 180);
        expect((updatedBtn.payload as ShapePayload).label, 'Launch Now');
        expect(
          (updatedBtn.payload as ShapePayload).fill,
          const Color(0xFF10B981),
        );

        // Unmatched paragraph becomes a new child node under frame-hero.
        expect(result.newNodes.single.parentId, 'frame-hero');
        expect(
          (result.newNodes.single.payload as TextPayload).text,
          'Newly added subtitle',
        );

        // Stale basis detection triggers if an existing node mutates afterward.
        final mutated = [
          existing[0].copyWith(width: 999),
          existing[1],
          existing[2],
        ];
        expect(DevAstCodeImporter.isSyncPlanFresh(plan, mutated), isFalse);
      },
    );

    test(
      'matches /* @varian-node:<id> */ and // @varian-node:<id> comment anchors in Flutter code without duplicating frames',
      () {
        final existing = sampleCanvas();
        const editedDart = '''
/* @varian-node:frame-hero */
Container(
  width: 500,
  height: 300,
  decoration: BoxDecoration(
    color: Color(0xFF1E1B4B),
    border: Border.all(color: Color(0xFFF43F5E), width: 2),
    borderRadius: BorderRadius.circular(18),
  ),
  child: Column(
    children: [
      // @varian-node:text-title
      Text(
        'Flutter Synced Title',
        style: TextStyle(fontSize: 26, color: Color(0xFF38BDF8)),
      ),
      /* @varian-node:btn-cta */
      ElevatedButton('Deploy Build', width: 200, height: 48, fill: Color(0xFF10B981)),
    ],
  ),
)
''';

        final plan = DevAstCodeImporter.reconcileWithExistingNodes(
          code: editedDart,
          framework: WorkspaceDevFramework.flutter,
          existingNodes: existing,
        );
        final result = plan.syncResult;

        expect(
          result.matchedNodeIds,
          containsAll(['frame-hero', 'text-title', 'btn-cta']),
        );
        expect(result.newNodes, isEmpty);
        expect(result.updatedNodes, hasLength(3));
        expect(
          result.reconciledNodes.where((n) => n.type == NodeType.frame),
          hasLength(1),
        );

        final frame = result.updatedNodes.firstWhere(
          (n) => n.id == 'frame-hero',
        );
        expect(frame.width, 500);
        expect(frame.height, 300);
        expect(
          (frame.payload as FramePayload).background,
          const Color(0xFF1E1B4B),
        );
        expect(
          (frame.payload as FramePayload).borderColor,
          const Color(0xFFF43F5E),
        );

        final title = result.updatedNodes.firstWhere(
          (n) => n.id == 'text-title',
        );
        expect((title.payload as TextPayload).text, 'Flutter Synced Title');
        expect((title.payload as TextPayload).fontSize, 26);

        final btn = result.updatedNodes.firstWhere((n) => n.id == 'btn-cta');
        expect((btn.payload as ShapePayload).label, 'Deploy Build');
        expect((btn.payload as ShapePayload).fill, const Color(0xFF10B981));
      },
    );
  });

  group('DevLocalWorkspaceBridge MutationPlan basis guard & undo journal', () {
    test(
      'aborts stale-basis writes when target file changes on disk and restores/deletes via undoLastWrite',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'varian_mutation_write_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final journal = DevWriteUndoJournal();
        final newFilePath = 'lib/widgets/generated_card.dart';

        // 1. Plan & apply creation of a new file.
        final createPlan = await DevLocalWorkspaceBridge.planWrite(
          rootPath: tempDir.path,
          relativePath: newFilePath,
          content: 'class GeneratedCard { final int v = 1; }\n',
        );
        final createMutation = DevLocalWorkspaceBridge.buildWriteMutationPlan(
          createPlan,
        );
        final createResult = await DevLocalWorkspaceBridge.applyMutationPlan(
          createMutation,
          rootPath: tempDir.path,
          journal: journal,
        );
        expect(createResult, isA<MutationApplyApplied>());
        final diskFile = File('${tempDir.path}/$newFilePath');
        expect(await diskFile.readAsString(), contains('v = 1'));
        expect(journal.length, 1);

        // 2. Plan an update, then simulate an external modification before apply.
        final staleWritePlan = await DevLocalWorkspaceBridge.planWrite(
          rootPath: tempDir.path,
          relativePath: newFilePath,
          content: 'class GeneratedCard { final int v = 2; }\n',
        );
        final staleMutation = DevLocalWorkspaceBridge.buildWriteMutationPlan(
          staleWritePlan,
        );

        // External edit changes disk contents after planning!
        await diskFile.writeAsString(
          'class GeneratedCard { final int v = 999; }\n',
        );

        final staleResult = await DevLocalWorkspaceBridge.applyMutationPlan(
          staleMutation,
          rootPath: tempDir.path,
          journal: journal,
        );
        expect(staleResult, isA<MutationApplyRejected>());
        expect(staleResult.reason, MutationPlanRejectionReason.staleBasis);
        // External edit must remain untouched!
        expect(await diskFile.readAsString(), contains('v = 999'));

        // 3. Re-plan against current disk state, apply update, then undo back to v = 999.
        final freshUpdatePlan = await DevLocalWorkspaceBridge.planWrite(
          rootPath: tempDir.path,
          relativePath: newFilePath,
          content: 'class GeneratedCard { final int v = 3; }\n',
        );
        final freshResult = await DevLocalWorkspaceBridge.applyMutationPlan(
          DevLocalWorkspaceBridge.buildWriteMutationPlan(freshUpdatePlan),
          rootPath: tempDir.path,
          journal: journal,
        );
        expect(freshResult, isA<MutationApplyApplied>());
        expect(await diskFile.readAsString(), contains('v = 3'));
        expect(journal.length, 2);

        final undoneEdit = await DevLocalWorkspaceBridge.undoLastWrite(
          journal: journal,
        );
        expect(undoneEdit, isNotNull);
        expect(undoneEdit!.existedBefore, isTrue);
        expect(await diskFile.readAsString(), contains('v = 999'));

        // 4. Undo the initial creation -> deletes the newly created file.
        final undoneCreate = await DevLocalWorkspaceBridge.undoLastWrite(
          journal: journal,
        );
        expect(undoneCreate, isNotNull);
        expect(undoneCreate!.existedBefore, isFalse);
        expect(await diskFile.exists(), isFalse);
        expect(journal.isEmpty, isTrue);
      },
    );
  });

  group('DevWorkspaceTerminalDrawer ProjectScan & live streaming terminal', () {
    testWidgets(
      'streams live terminal output, sends stdin, kills session, and browses/filters ProjectScan files',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final fakeSession = _StreamingFakeTerminalSession();
        addTearDown(fakeSession.dispose);

        final scanSource = MemoryProjectScanSource.memory(
          rootPath: '/repo/demo',
          entries: const [
            ProjectScanEntry(path: 'lib', isDirectory: true, sizeBytes: 0),
            ProjectScanEntry(
              path: 'lib/main.dart',
              isDirectory: false,
              sizeBytes: 1280,
            ),
            ProjectScanEntry(
              path: 'lib/widgets/hero_card.dart',
              isDirectory: false,
              sizeBytes: 2048,
            ),
            ProjectScanEntry(
              path: 'pubspec.yaml',
              isDirectory: false,
              sizeBytes: 512,
            ),
          ],
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);
        container
            .read(devLocalWorkspaceProfileProvider.notifier)
            .state = const DevLocalWorkspaceProfile(
          rootPath: '/repo/demo',
          detectedFramework: WorkspaceDevFramework.flutter,
          detectedSignals: ['pubspec.yaml (Flutter/Dart)'],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: DevWorkspaceTerminalDrawer(
                    framework: WorkspaceDevFramework.flutter,
                    generatedCode: 'class HeroCard {}',
                    onClose: () {},
                    terminalSessionFactory: () => fakeSession,
                    projectScanSource: scanSource,
                    isWorkspaceSupportedOverride: true,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Live streaming terminal: Run -> emit chunk -> send stdin -> kill.
        await tester.tap(find.byKey(const ValueKey('dev-terminal-run-btn')));
        await tester.pump();
        expect(fakeSession.isAlive, isTrue);

        fakeSession.emit('streaming chunk 1\n');
        await tester.pump();
        expect(find.textContaining('streaming chunk 1'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('dev-terminal-stdin-input')),
          'yes',
        );
        await tester.tap(
          find.byKey(const ValueKey('dev-terminal-stdin-send-btn')),
        );
        await tester.pump();
        expect(fakeSession.writtenInputs, contains('yes\n'));

        await tester.tap(find.byKey(const ValueKey('dev-terminal-kill-btn')));
        await tester.pumpAndSettle();
        expect(fakeSession.killed, isTrue);
        expect(find.textContaining('[Process terminated]'), findsOneWidget);

        // 2. Project Files (ProjectScan) tab: tree, stats, filter, and file selection.
        await tester.tap(find.byKey(const ValueKey('dev-drawer-tab-files')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('dev-project-scan-tree')),
          findsOneWidget,
        );
        expect(find.textContaining('3 files · 1 dirs'), findsOneWidget);
        expect(find.text('hero_card.dart'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('dev-project-scan-search')),
          'pubspec',
        );
        await tester.pumpAndSettle();
        expect(find.text('pubspec.yaml'), findsOneWidget);
        expect(find.text('hero_card.dart'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'displays honest unsupported notice on Web mode for both Terminal and Project Files',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            child: testApp(
              Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: DevWorkspaceTerminalDrawer(
                    framework: WorkspaceDevFramework.react,
                    generatedCode: '<div />',
                    onClose: () {},
                    isWorkspaceSupportedOverride: false,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('dev-drawer-web-unsupported')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('dev-drawer-tab-files')));
        await tester.pumpAndSettle();
        expect(find.textContaining('ProjectScan'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

class _StreamingFakeTerminalSession implements TerminalSession {
  final StreamController<String> _output = StreamController<String>.broadcast();
  final StreamController<TerminalSize> _sizes =
      StreamController<TerminalSize>.broadcast();
  bool _alive = false;
  bool killed = false;
  final List<String> writtenInputs = [];

  @override
  Stream<String> get output => _output.stream;

  @override
  Stream<TerminalSize> get sizeChanges => _sizes.stream;

  @override
  bool get isAlive => _alive;

  void emit(String text) {
    if (!_output.isClosed) _output.add(text);
  }

  @override
  Future<void> spawn(TerminalSpawnRequest request) async {
    _alive = true;
    _sizes.add(request.size);
  }

  @override
  Future<void> write(String data) async {
    if (!_alive) {
      throw const TerminalException(TerminalFailureKind.notSpawned);
    }
    writtenInputs.add(data);
    emit('stdin:$data');
  }

  @override
  Future<void> resize(TerminalSize size) async {
    if (!_alive) {
      throw const TerminalException(TerminalFailureKind.notSpawned);
    }
    _sizes.add(size);
  }

  @override
  Future<void> kill() async {
    killed = true;
    _alive = false;
  }

  @override
  Future<void> dispose() async {
    _alive = false;
    if (!_output.isClosed) await _output.close();
    if (!_sizes.isClosed) await _sizes.close();
  }
}
