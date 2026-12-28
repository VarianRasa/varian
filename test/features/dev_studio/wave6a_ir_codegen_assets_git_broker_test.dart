import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/drawing_payload.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/prototype_interaction.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/domain/models/workspace_governance.dart';
import 'package:varian/features/canvas/domain/project_scan.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/dev_studio/data/dev_git_workflow_bridge.dart';
import 'package:varian/features/dev_studio/data/dev_local_workspace_bridge.dart';
import 'package:varian/features/dev_studio/domain/dev_assets_and_schemas.dart';
import 'package:varian/features/dev_studio/domain/dev_code_connect_scanner.dart';
import 'package:varian/features/dev_studio/domain/dev_layout_ir.dart';
import 'package:varian/features/dev_studio/domain/dev_recursive_codegen.dart';
import 'package:varian/features/dev_studio/domain/dev_studio_models.dart';
import 'package:varian/features/dev_studio/state/dev_studio_provider.dart';
import 'package:varian/features/governance/domain/permission_broker.dart';
import 'package:varian/features/governance/domain/plugin_registry.dart';
import 'package:varian/features/governance/domain/plugin_runtime.dart';
import 'package:varian/features/inspect/domain/inspect_handoff.dart';

void main() {
  group('1. Atelier <-> Dev Studio IR Unification & All 10 Emitters', () {
    List<CanvasNode> buildRichAtelierTree() {
      final root = CanvasNode(
        id: 'atelier-grid',
        type: NodeType.frame,
        name: 'Pricing Grid',
        x: 0,
        y: 0,
        width: 960,
        height: 480,
        payload: FramePayload(
          name: 'Pricing Grid',
          background: const Color(0xFF0F172A),
          stackiStyle: const StackiStyle(
            display: StackiDisplay.grid,
            gridColumnTracks: ['1fr', '1fr'],
            gridGap: 24,
            marginTop: 12,
            marginBottom: 12,
            paddingTop: 20,
            paddingRight: 20,
            paddingBottom: 20,
            paddingLeft: 20,
            borderStyle: StackiBorderStyleMode.solid,
            borderWidthAll: 1,
            borderColor: Color(0xFF334155),
            borderRadius: 16,
            boxShadowCss: '0 12px 32px rgba(0, 0, 0, 0.35)',
            filterFunctions: [
              StackiFilterFunction(function: 'blur', amount: 2, unit: 'px'),
            ],
            settingsAttributes: StackiSettingsAttributes(
              tag: 'article',
              htmlId: 'pricing-hero',
              cssClass: 'pricing-shell',
              attributes: [MapEntry('data-plan', 'enterprise')],
            ),
            contextOverrides: {
              'medium': StackiStyle(
                display: StackiDisplay.grid,
                gridColumnTracks: ['1fr'],
                gridGap: 16,
              ),
              'small': StackiStyle(
                display: StackiDisplay.flex,
                flexDirection: StackiFlexDirectionMode.column,
                gridGap: 12,
                paddingTop: 12,
                paddingRight: 12,
                paddingBottom: 12,
                paddingLeft: 12,
              ),
            },
          ),
        ),
      );

      final cta = CanvasNode(
        id: 'cta-button',
        type: NodeType.component,
        parentId: root.id,
        name: 'Primary CTA',
        x: 20,
        y: 20,
        width: 180,
        height: 48,
        prototypeInteractions: const [
          PrototypeInteraction(
            id: 'int-1',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.navigate,
            targetFrameId: 'checkout-frame',
          ),
        ],
        payload: ComponentPayload(
          masterComponentId: 'master-cta',
          componentName: 'BrandCtaButton',
          variants: const [
            ComponentVariant(
              id: 'var-primary',
              name: 'Primary',
              isDefault: true,
              propertyValues: {'size': 'lg', 'tone': 'accent'},
            ),
            ComponentVariant(
              id: 'var-ghost',
              name: 'Ghost',
              propertyValues: {'size': 'md', 'tone': 'neutral'},
            ),
          ],
          variantId: 'var-ghost',
          propertyValues: const {'label': 'Start Free Trial'},
        ),
      );

      final heading = CanvasNode(
        id: 'hero-title',
        type: NodeType.text,
        parentId: root.id,
        name: 'Headline',
        x: 220,
        y: 20,
        width: 300,
        height: 40,
        payload: TextPayload(
          text: 'Ship faster together',
          fontFamily: 'Space Grotesk',
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: const Color(0xFFF8FAFC),
        ),
      );

      return [root, cta, heading];
    }

    test(
      'feeds StackiStyle, responsive tablet/mobile overrides, ComponentVariant, StackiSettingsAttributes, and PrototypeInteractions into DevIrNode',
      () {
        final nodes = buildRichAtelierTree();
        final ir = DevLayoutIrBuilder.build(root: nodes.first, allNodes: nodes);

        expect(ir.layoutMode, DevIrLayoutMode.grid);
        expect(ir.cssDisplay, 'grid');
        expect(ir.gridColumnTracks, ['1fr', '1fr']);
        expect(ir.gap, 24);
        expect(ir.margin.top, 12);
        expect(ir.padding.top, 20);
        expect(ir.boxShadowCss, contains('rgba(0, 0, 0, 0.35)'));
        expect(ir.filterCss, contains('blur(2px)'));
        expect(ir.semanticTag, 'article');
        expect(ir.htmlId, 'pricing-hero');
        expect(ir.cssClass, 'pricing-shell');
        expect(ir.htmlAttributes['data-plan'], 'enterprise');

        expect(ir.responsiveOverrides.keys, containsAll(['tablet', 'mobile']));
        expect(
          ir.responsiveOverrides['tablet']!.mediaQuery,
          '@media (max-width: 991px)',
        );
        expect(ir.responsiveOverrides['tablet']!.gridColumnTracks, ['1fr']);
        expect(
          ir.responsiveOverrides['mobile']!.mediaQuery,
          '@media (max-width: 767px)',
        );
        expect(
          ir.responsiveOverrides['mobile']!.layoutMode,
          DevIrLayoutMode.column,
        );
        expect(ir.hasAnyResponsive, isTrue);

        final ctaIr = ir.children.firstWhere((c) => c.id == 'cta-button');
        expect(ctaIr.activeVariantId, 'var-ghost');
        expect(ctaIr.activeVariantName, 'Ghost');
        expect(ctaIr.componentVariants.length, 2);
        expect(ctaIr.componentProps['tone'], 'neutral');
        expect(ctaIr.componentProps['label'], 'Start Free Trial');
        expect(ctaIr.interactions.single.targetFrameId, 'checkout-frame');
        expect(ctaIr.isInteractive, isTrue);
      },
    );

    test(
      'emits codeConnect, source-map anchors, responsive rules, and interactions across ALL 10 frameworks',
      () {
        final nodes = buildRichAtelierTree();
        final meta = DevStudioDocumentMeta(
          codeConnectMappings: const {
            'cta-button': DevCodeConnectMapping(
              nodeOrComponentKey: 'cta-button',
              componentName: 'AcmeCheckoutButton',
              packageImport: '@/ui/AcmeCheckoutButton',
              propBindings: {'size': "'lg'"},
            ),
          },
        );
        final irWithConnect = DevLayoutIrBuilder.build(
          root: nodes.first,
          allNodes: nodes,
          meta: meta,
        );
        final irWithoutConnect = DevLayoutIrBuilder.build(
          root: nodes.first,
          allNodes: nodes,
        );

        for (final fw in WorkspaceDevFramework.values) {
          final withCc = DevRecursiveCodegen.generate(fw, irWithConnect);
          expect(
            withCc,
            contains('AcmeCheckoutButton'),
            reason: '${fw.name} must honor node.codeConnect',
          );
          expect(
            withCc.contains('data-varian-id="atelier-grid"') ||
                withCc.contains('@varian-node:atelier-grid'),
            isTrue,
            reason: '${fw.name} must emit stable source-map anchor',
          );

          final withoutCc = DevRecursiveCodegen.generate(fw, irWithoutConnect);
          expect(
            withoutCc.contains('data-varian-id="cta-button"') ||
                withoutCc.contains('@varian-node:cta-button'),
            isTrue,
            reason: '${fw.name} must emit child source-map anchor',
          );
        }

        // Verify responsive & interactive specifics on web + Flutter + native
        final htmlCss = DevRecursiveCodegen.generate(
          WorkspaceDevFramework.htmlCss,
          irWithoutConnect,
        );
        expect(htmlCss, contains('display: grid;'));
        expect(htmlCss, contains('grid-template-columns: 1fr 1fr;'));
        expect(htmlCss, contains('filter: blur(2px);'));
        expect(htmlCss, contains('@media (max-width: 991px)'));
        expect(htmlCss, contains('@media (max-width: 767px)'));
        expect(htmlCss, contains('id="pricing-hero"'));
        expect(htmlCss, contains('data-plan="enterprise"'));
        expect(
          htmlCss,
          contains('data-varian-action="tap:navigate:checkout-frame"'),
        );

        final tailwind = DevRecursiveCodegen.generate(
          WorkspaceDevFramework.tailwind,
          irWithoutConnect,
        );
        expect(tailwind, contains('max-lg:grid-cols-[1fr]'));
        expect(tailwind, contains('max-md:flex-col'));

        final react = DevRecursiveCodegen.generate(
          WorkspaceDevFramework.react,
          irWithoutConnect,
        );
        expect(
          react,
          contains('onClick={() => { /* tap:navigate -> checkout-frame */ }}'),
        );
        expect(react, contains("display: 'grid'"));

        final flutter = DevRecursiveCodegen.generate(
          WorkspaceDevFramework.flutter,
          irWithoutConnect,
        );
        expect(flutter, contains('GridView.count('));
        expect(flutter, contains('LayoutBuilder('));
        expect(
          flutter,
          contains(
            'InkWell(onTap: () { /* tap:navigate -> checkout-frame */ }',
          ),
        );

        final vue = DevRecursiveCodegen.generate(
          WorkspaceDevFramework.vue,
          irWithoutConnect,
        );
        expect(vue, contains('@click="onPrimaryCTAAction"'));
        expect(vue, contains('@media (max-width: 767px)'));

        final svelte = DevRecursiveCodegen.generate(
          WorkspaceDevFramework.svelte,
          irWithoutConnect,
        );
        expect(svelte, contains('onclick={onPrimaryCTAAction}'));

        final swift = DevRecursiveCodegen.generate(
          WorkspaceDevFramework.swiftui,
          irWithoutConnect,
        );
        expect(swift, contains('LazyVGrid('));
        expect(swift, contains('.onTapGesture'));

        final compose = DevRecursiveCodegen.generate(
          WorkspaceDevFramework.compose,
          irWithoutConnect,
        );
        expect(compose, contains('.clickable'));

        final rn = DevRecursiveCodegen.generate(
          WorkspaceDevFramework.reactNative,
          irWithoutConnect,
        );
        expect(rn, contains('<Pressable onPress='));
      },
    );

    test(
      'InspectHandoffService delegates CSS, Flutter, and JSON handoff to DevLayoutIrBuilder + DevRecursiveCodegen',
      () {
        final nodes = buildRichAtelierTree();
        final doc = CanvasDocument(
          projectId: 'proj-w6',
          canvasId: 'canvas-w6',
          schemaVersion: 9,
          updatedAt: DateTime.utc(2026, 12, 28),
          nodes: nodes,
        );

        final css = InspectHandoffService.export(
          doc,
          nodeIds: const ['atelier-grid'],
          format: InspectHandoffFormat.css,
        );
        expect(css, contains('documentSchemaVersion: 9'));
        expect(css, contains('display: grid;'));
        expect(css, contains('filter: blur(2px);'));
        expect(css, contains('@media (max-width: 991px)'));
        expect(css, contains('/* @varian-node:atelier-grid */'));

        final flutter = InspectHandoffService.export(
          doc,
          nodeIds: const ['atelier-grid'],
          format: InspectHandoffFormat.flutter,
        );
        expect(flutter, contains('Stack('));
        expect(flutter, contains('GridView.count('));
        expect(flutter, contains('/* @varian-node:atelier-grid */'));

        final jsonText = InspectHandoffService.export(
          doc,
          nodeIds: const ['atelier-grid'],
          format: InspectHandoffFormat.json,
        );
        final decoded = jsonDecode(jsonText) as Map<String, dynamic>;
        expect(decoded['documentSchemaVersion'], 9);
        expect(decoded['ir'], isList);
        final rootIrJson =
            (decoded['ir'] as List).single as Map<String, dynamic>;
        expect(rootIrJson['layoutMode'], 'grid');
        expect(rootIrJson['htmlId'], 'pricing-hero');
        expect(rootIrJson['responsiveOverrides'], isA<Map>());
      },
    );
  });

  group('2. Real Asset Export (Cubic SVG, Image Data/URL, Drawing Strokes)', () {
    test(
      'emits true cubic Bezier C commands when handles are non-zero and L for straight segments',
      () {
        final curvedNode = CanvasNode(
          id: 'curve-1',
          type: NodeType.vectorPath,
          name: 'Wave Curve',
          x: 0,
          y: 0,
          width: 120,
          height: 60,
          payload: VectorPathPayload(
            isClosed: false,
            points: const [
              BezierPoint(point: Offset(0, 30), handleOut: Offset(20, -25)),
              BezierPoint(
                point: Offset(60, 30),
                handleIn: Offset(-20, 25),
                handleOut: Offset.zero,
              ),
              BezierPoint(point: Offset(120, 30)),
            ],
          ),
        );

        final svg = DevAssetsAndSchemas.vectorPathToSvg(
          curvedNode,
          curvedNode.payload as VectorPathPayload,
        );
        expect(svg, contains('M0.0,30.0'));
        expect(svg, contains('C20.0,5.0 40.0,55.0 60.0,30.0'));
        expect(svg, contains('L120.0,30.0'));
      },
    );

    test(
      'preserves real ImagePayload data URI bytes & HTTPS URLs and rejects unsafe schemes',
      () {
        final sampleBytes = Uint8List.fromList([
          137,
          80,
          78,
          71,
          13,
          10,
          26,
          10,
        ]);
        final dataUri = 'data:image/png;base64,${base64Encode(sampleBytes)}';

        final dataUriNode = CanvasNode(
          id: 'img-data',
          type: NodeType.image,
          name: 'Hero Photo',
          x: 0,
          y: 0,
          width: 320,
          height: 180,
          payload: ImagePayload(url: dataUri, cornerRadius: 12),
        );
        final httpsNode = CanvasNode(
          id: 'img-url',
          type: NodeType.image,
          name: 'Avatar',
          x: 0,
          y: 0,
          width: 64,
          height: 64,
          payload: ImagePayload(url: 'https://cdn.example.com/avatar.webp'),
        );
        final unsafeNode = CanvasNode(
          id: 'img-bad',
          type: NodeType.image,
          name: 'Unsafe',
          x: 0,
          y: 0,
          width: 64,
          height: 64,
          payload: ImagePayload(url: 'javascript:alert(1)'),
        );

        final detected = DevAssetsAndSchemas.detectAssets([
          dataUriNode,
          httpsNode,
          unsafeNode,
        ]);
        expect(detected.length, 3);

        final dataAsset = detected[0];
        expect(dataAsset.hasRealImageData, isTrue);
        expect(dataAsset.imageBytes, sampleBytes);
        expect(dataAsset.mimeType, 'image/png');
        expect(dataAsset.svgMarkup, contains('<image href="$dataUri"'));
        expect(dataAsset.svgMarkup, isNot(contains('fill="#1E293B"')));

        final urlAsset = detected[1];
        expect(urlAsset.sourceUri, 'https://cdn.example.com/avatar.webp');
        expect(
          urlAsset.svgMarkup,
          contains('<image href="https://cdn.example.com/avatar.webp"'),
        );

        final unsafeAsset = detected[2];
        expect(unsafeAsset.hasRealImageData, isFalse);
        expect(unsafeAsset.svgMarkup, isNot(contains('javascript:')));
      },
    );

    test('serializes DrawingPayload strokes into real <path> SVG elements', () {
      final strokeNode = CanvasNode(
        id: 'draw-1',
        type: NodeType.drawing,
        name: 'Signature',
        x: 0,
        y: 0,
        width: 200,
        height: 80,
        payload: DrawingPayload(
          strokeColor: const Color(0xFFF97316),
          strokeWidth: 4.0,
          isSmoothed: true,
          points: const [
            Offset(10, 40),
            Offset(50, 15),
            Offset(110, 60),
            Offset(180, 30),
          ],
        ),
      );

      final assets = DevAssetsAndSchemas.detectAssets([strokeNode]);
      expect(assets.single.kind, 'drawing');
      expect(assets.single.svgMarkup, contains('<path d="M10.0,40.0'));
      expect(assets.single.svgMarkup, contains('Q50.0,15.0'));
      expect(assets.single.svgMarkup, contains('stroke="#F97316"'));
      expect(assets.single.svgMarkup, isNot(contains('fill="#1E293B"')));
    });
  });

  group('3. Repo-Scanned Code Connect & Auto-Flip changedSinceHandoff', () {
    test(
      'scans varian.connect.json, *.figma.tsx, and React/Vue/Flutter/SwiftUI/Compose exports with drift & unused detection',
      () async {
        final fileMap = <String, String>{
          'varian.connect.json': jsonEncode({
            'mappings': [
              {
                'key': 'PrimaryButton',
                'componentName': 'PrimaryButton',
                'packageImport': '@/design-system/PrimaryButton',
                'propBindings': {'disabled': 'isDisabled', 'ghostProp': 'true'},
              },
            ],
          }),
          'src/components/Badge.figma.tsx': '''
import figma from '@figma/code-connect';
import { StatusBadge } from '@/components/StatusBadge';
figma.connect(StatusBadge, 'https://figma.com/file/abc?node-id=1', {
  props: { label: figma.string('Label') },
});
''',
          'src/components/PricingCard.tsx':
              'export function PricingCard() { return <div />; }',
          'src/components/PlanBanner.vue':
              '<script setup lang="ts">defineOptions({ name: "PlanBanner" });</script>',
          'lib/widgets/metric_tile.dart':
              'class MetricTile extends StatelessWidget {}',
          'ios/Views/SummaryCard.swift':
              'struct SummaryCard: View { var body: some View { EmptyView() } }',
          'android/ui/CheckoutBar.kt':
              'package com.acme.ui\n@Composable\nfun CheckoutBar() {}',
        };

        final scanSource = MemoryProjectScanSource.memory(
          rootPath: '/repo',
          entries: [
            for (final entry in fileMap.entries)
              ProjectScanEntry(
                path: entry.key,
                isDirectory: false,
                sizeBytes: entry.value.length,
              ),
          ],
        );

        final canvasNodes = [
          CanvasNode(
            id: 'node-btn',
            type: NodeType.component,
            name: 'PrimaryButton',
            x: 0,
            y: 0,
            width: 140,
            height: 44,
            payload: ComponentPayload(
              masterComponentId: 'master-primary-btn',
              componentName: 'PrimaryButton',
              properties: const [
                ComponentProperty(
                  id: 'disabled',
                  name: 'Disabled',
                  type: ComponentPropType.boolean,
                  defaultValue: false,
                ),
              ],
            ),
          ),
          CanvasNode(
            id: 'node-unmapped',
            type: NodeType.frame,
            name: 'Unmapped Hero',
            x: 0,
            y: 100,
            width: 300,
            height: 200,
            payload: FramePayload(name: 'Unmapped Hero'),
          ),
        ];

        final existingMetaMappings = const {
          'old-card': DevCodeConnectMapping(
            nodeOrComponentKey: 'old-card',
            componentName: 'DeletedLegacyCard',
            packageImport: '@/legacy/DeletedLegacyCard',
          ),
        };

        final result = await DevCodeConnectScanner.scanProjectSource(
          source: scanSource,
          rootPath: '/repo',
          readFile: (path) async => fileMap[path],
          canvasNodes: canvasNodes,
          existingMappings: existingMetaMappings,
        );

        final names = result.mappings.map((m) => m.componentName).toSet();
        expect(
          names,
          containsAll([
            'PrimaryButton',
            'StatusBadge',
            'PricingCard',
            'PlanBanner',
            'MetricTile',
            'SummaryCard',
            'CheckoutBar',
          ]),
        );
        expect(
          result.sourceKinds['PrimaryButton'],
          DevCodeConnectSourceKind.varianConfig,
        );
        expect(
          result.sourceKinds['StatusBadge'],
          DevCodeConnectSourceKind.figmaConnect,
        );
        expect(
          result.driftedMappings.any(
            (d) =>
                d.kind == DevCodeConnectDriftKind.missingInRepo &&
                d.key == 'old-card',
          ),
          isTrue,
        );
        expect(
          result.driftedMappings.any(
            (d) =>
                d.kind == DevCodeConnectDriftKind.missingPropBinding &&
                d.message.contains('ghostProp'),
          ),
          isTrue,
        );
        expect(
          result.unusedMappings.any((m) => m.componentName == 'CheckoutBar'),
          isTrue,
        );
        expect(result.unmappedCanvasNodeIds, contains('node-unmapped'));
      },
    );

    test(
      'DevStudioMetaNotifier.reconcileNodeSnapshots auto-flips readyForDev -> changedSinceHandoff on divergence',
      () {
        final notifier = DevStudioMetaNotifier();
        final frameA = CanvasNode(
          id: 'frame-a',
          type: NodeType.frame,
          name: 'Frame A',
          x: 0,
          y: 0,
          width: 360,
          height: 240,
          payload: FramePayload(
            name: 'Frame A',
            background: const Color(0xFF0F172A),
          ),
        );
        final frameB = CanvasNode(
          id: 'frame-b',
          type: NodeType.frame,
          name: 'Frame B',
          x: 400,
          y: 0,
          width: 360,
          height: 240,
          payload: FramePayload(name: 'Frame B'),
        );

        notifier.setStatus('frame-a', DevReadyStatus.readyForDev);
        notifier.setStatus('frame-b', DevReadyStatus.readyForDev);
        notifier.saveSnapshot(
          DevLayoutIrBuilder.captureSnapshot(
            root: frameA,
            allNodes: [frameA, frameB],
            frameworkId: 'flutter',
            generatedCode: '// a',
          ),
        );
        notifier.saveSnapshot(
          DevLayoutIrBuilder.captureSnapshot(
            root: frameB,
            allNodes: [frameA, frameB],
            frameworkId: 'flutter',
            generatedCode: '// b',
          ),
        );

        // No change yet -> nothing flips
        expect(notifier.reconcileNodeSnapshots([frameA, frameB]), isEmpty);
        expect(notifier.state.statusOf('frame-a'), DevReadyStatus.readyForDev);
        expect(notifier.state.statusOf('frame-b'), DevReadyStatus.readyForDev);

        // Mutate frameA width -> only frame-a flips to changedSinceHandoff
        final mutatedA = frameA.copyWith(width: 420);
        final flipped = notifier.reconcileNodeSnapshots([
          mutatedA,
          frameB,
        ], tokenSet: const DesignTokenSet());
        expect(flipped, ['frame-a']);
        expect(
          notifier.state.statusOf('frame-a'),
          DevReadyStatus.changedSinceHandoff,
        );
        expect(notifier.state.statusOf('frame-b'), DevReadyStatus.readyForDev);
      },
    );
  });

  group('4. DevGitWorkflowBridge (Validation, Commands, Issues, PR Markdown)', () {
    test('validates branch names strictly against injection and traversal', () {
      expect(DevGitWorkflowBridge.validateBranchName('feat/wave-6a'), isNull);
      expect(DevGitWorkflowBridge.validateBranchName('release_1.2.3'), isNull);

      expect(DevGitWorkflowBridge.validateBranchName(''), isNotNull);
      expect(DevGitWorkflowBridge.validateBranchName('-b'), isNotNull);
      expect(
        DevGitWorkflowBridge.validateBranchName('--upload-pack'),
        isNotNull,
      );
      expect(DevGitWorkflowBridge.validateBranchName('feat/a..b'), isNotNull);
      expect(DevGitWorkflowBridge.validateBranchName('feat;rm -rf'), isNotNull);
      expect(
        DevGitWorkflowBridge.validateBranchName('feat/test.lock'),
        isNotNull,
      );
      expect(DevGitWorkflowBridge.validateBranchName('a' * 81), isNotNull);
    });

    test(
      'executes allowlisted git commands for status, diffStat, createBranch, stageAndCommit and refuses unsafe inputs',
      () async {
        final recorded = <String>[];
        final bridge = DevGitWorkflowBridge(
          runCommand:
              ({
                required String workingDirectory,
                required String rawCommand,
                Duration timeout = const Duration(seconds: 30),
              }) async {
                recorded.add(rawCommand);
                if (rawCommand.startsWith('git status')) {
                  return const DevCommandRunResult(
                    commandLine: 'git status --porcelain=v1 -b',
                    exitCode: 0,
                    stdout:
                        '## feat/wave-6a...origin/feat/wave-6a\n M lib/a.dart\nA  lib/b.dart\n?? lib/c.dart\n',
                    stderr: '',
                    durationMs: 5,
                  );
                }
                return DevCommandRunResult(
                  commandLine: rawCommand,
                  exitCode: 0,
                  stdout: ' 1 file changed, 10 insertions(+)',
                  stderr: '',
                  durationMs: 5,
                );
              },
        );

        final st = await bridge.status('/repo');
        expect(st.ok, isTrue);
        expect(st.branch, 'feat/wave-6a');
        expect(st.modifiedFiles, ['lib/a.dart']);
        expect(st.addedFiles, ['lib/b.dart']);
        expect(st.untrackedFiles, ['lib/c.dart']);

        final diff = await bridge.diffStat('/repo');
        expect(diff.ok, isTrue);

        final badBranch = await bridge.createBranch('/repo', '../evil');
        expect(badBranch.ok, isFalse);
        expect(recorded.any((c) => c.contains('evil')), isFalse);

        final goodBranch = await bridge.createBranch('/repo', 'feat/handoff-1');
        expect(goodBranch.ok, isTrue);
        expect(recorded.last, 'git checkout -b feat/handoff-1');

        final badPath = await bridge.stageAndCommit(
          workingDirectory: '/repo',
          paths: const ['../secret.env'],
          message: 'chore: test',
        );
        expect(badPath.ok, isFalse);

        final commit = await bridge.stageAndCommit(
          workingDirectory: '/repo',
          paths: const ['lib/a.dart'],
          message: 'feat(dev): sync handoff',
        );
        expect(commit.ok, isTrue);
        expect(recorded, contains('git add -- lib/a.dart'));
        expect(recorded, contains('git commit -m "feat(dev): sync handoff"'));
      },
    );

    test('resolves GitHub and Linear issue URLs and builds PR markdown', () {
      expect(
        DevGitWorkflowBridge.resolveIssueUrl('varian/app#42'),
        'https://github.com/varian/app/issues/42',
      );
      expect(
        DevGitWorkflowBridge.resolveIssueUrl(
          '#99',
          defaultGitHubRepo: 'varian/app',
        ),
        'https://github.com/varian/app/issues/99',
      );
      expect(
        DevGitWorkflowBridge.resolveIssueUrl('ENG-412'),
        'https://linear.app/issue/ENG-412',
      );
      expect(
        DevGitWorkflowBridge.resolveIssueUrl(
          'ENG-412',
          linearWorkspaceSlug: 'varian',
        ),
        'https://linear.app/varian/issue/ENG-412',
      );
      expect(
        DevGitWorkflowBridge.resolveIssueUrl('javascript:alert(1)'),
        isNull,
      );

      final pr = DevGitWorkflowBridge.buildPullRequestMarkdown(
        title: 'Implement Pricing Grid',
        branchName: 'feat/pricing-grid',
        summary: 'Synced Atelier grid layout to production React component.',
        issueRefs: const ['varian/app#42', 'ENG-412'],
        changedFiles: const ['src/components/PricingGrid.tsx'],
        propertyDiffs: const [
          DevPropertyDiff(
            nodeId: 'n1',
            nodeName: 'Pricing Grid',
            property: 'gap',
            before: '16px',
            after: '24px',
            kind: 'changed',
          ),
        ],
        checklist: const [
          DevHandoffChecklistItem(
            id: 'c1',
            nodeId: 'n1',
            label: 'Keyboard focus verified',
            done: true,
          ),
          DevHandoffChecklistItem(
            id: 'c2',
            nodeId: 'n1',
            label: 'RTL layout checked',
            done: false,
          ),
        ],
      );
      expect(pr, contains('## Implement Pricing Grid'));
      expect(
        pr,
        contains('[varian/app#42](https://github.com/varian/app/issues/42)'),
      );
      expect(pr, contains('[ENG-412](https://linear.app/issue/ENG-412)'));
      expect(pr, contains('- [x] Keyboard focus verified'));
      expect(pr, contains('- [ ] RTL layout checked'));
    });
  });

  group('5. Phase 6 PermissionBroker & PluginRuntimeHost Integration', () {
    test(
      'enforces deny-by-default, scoped grants, TTL expiration, revocation, interactive approval fail-closed, and bounded audit trail',
      () async {
        var now = DateTime.utc(2026, 12, 28, 10, 0, 0);
        final broker = PermissionBroker(clock: () => now, maxAuditEntries: 5);

        // Deny-by-default across all scopes
        for (final scope in PermissionScope.values) {
          final decision = broker.checkSync('plugin.alpha', scope);
          expect(decision.isDenied, isTrue);
        }
        // Bounded audit trail caps at maxAuditEntries (5)
        expect(broker.auditTrail.length, 5);

        // Grant with resourcePrefix and TTL
        final grant = broker.grant(
          subjectId: 'plugin.alpha',
          scope: PermissionScope.workspaceWrite,
          resourcePrefix: 'src/components',
          ttl: const Duration(minutes: 5),
        );
        expect(
          broker
              .checkSync(
                'plugin.alpha',
                PermissionScope.workspaceWrite,
                resource: 'src/components/Button.tsx',
              )
              .isAllowed,
          isTrue,
        );
        // Outside prefix is denied
        expect(
          broker
              .checkSync(
                'plugin.alpha',
                PermissionScope.workspaceWrite,
                resource: 'secrets/.env',
              )
              .isDenied,
          isTrue,
        );

        // Advance past TTL -> expired -> denied
        now = now.add(const Duration(minutes: 6));
        expect(
          broker
              .checkSync(
                'plugin.alpha',
                PermissionScope.workspaceWrite,
                resource: 'src/components/Button.tsx',
              )
              .isDenied,
          isTrue,
        );

        // Non-expiring grant + revocation
        final permGrant = broker.grant(
          subjectId: 'plugin.alpha',
          scope: PermissionScope.processExec,
        );
        expect(
          broker
              .checkSync('plugin.alpha', PermissionScope.processExec)
              .isAllowed,
          isTrue,
        );
        expect(broker.revoke(permGrant.id), isTrue);
        expect(
          broker
              .checkSync('plugin.alpha', PermissionScope.processExec)
              .isDenied,
          isTrue,
        );
        expect(broker.revoke(grant.id), isTrue);

        // Interactive approval handler: approve then throwing handler fails closed
        final interactiveBroker = PermissionBroker(
          clock: () => now,
          approvalHandler: (req) {
            if (req.scope == PermissionScope.network) {
              return const PermissionApprovalOutcome.approve(
                reason: 'Approved for test host',
              );
            }
            throw StateError('Simulated UI crash');
          },
        );

        final approved = await interactiveBroker.request(
          'plugin.beta',
          PermissionScope.network,
          resource: 'api.example.com',
        );
        expect(approved.isAllowed, isTrue);

        final failedClosed = await interactiveBroker.request(
          'plugin.beta',
          PermissionScope.processExec,
        );
        expect(failedClosed.isDenied, isTrue);
        expect(failedClosed.reason, contains('failed closed'));
      },
    );

    test(
      'PluginRuntimeHost enforces PermissionBroker scopes on commands and runtime context calls',
      () async {
        final now = DateTime.utc(2026, 12, 28, 12, 0, 0);
        final registry = PluginRegistry(clock: () => now);
        registry.register(
          const PluginManifest(
            id: 'plugin.secure',
            name: 'Secure Plugin',
            version: '1.0.0',
            permissions: [
              PluginPermission.writeNodes,
              PluginPermission.network,
              PluginPermission.storage,
            ],
          ),
        );
        registry.approve(
          'plugin.secure',
          permissions: const {
            PluginPermission.writeNodes,
            PluginPermission.network,
            PluginPermission.storage,
          },
        );
        registry.enable('plugin.secure');

        final broker = PermissionBroker(clock: () => now);
        final host = PluginRuntimeHost(
          registry,
          clock: () => now,
          permissionBroker: broker,
        );

        // Without canvasWrite grant in broker -> denied even though registry approved it
        final deniedResult = await host.execute(
          'plugin.secure',
          const PluginCommand(type: PluginCommandType.createNode),
          handler: (_) => const {'ok': true},
        );
        expect(deniedResult.status, PluginExecutionStatus.denied);
        expect(deniedResult.error, contains('Permission broker denied'));

        // Grant canvasWrite -> command runs, but network inside context is still denied until granted
        final writeGrant = broker.grant(
          subjectId: 'plugin.secure',
          scope: PermissionScope.canvasWrite,
        );
        final partialResult = await host.execute(
          'plugin.secure',
          const PluginCommand(type: PluginCommandType.createNode),
          handler: (ctx) {
            final netDenied = ctx.admitNetworkRequest(host: 'api.example.com');
            final storageDenied = ctx.reserveStorage(128);
            return {'netDenied': !netDenied, 'storageDenied': !storageDenied};
          },
        );
        expect(partialResult.status, PluginExecutionStatus.completed);
        expect(partialResult.payload['netDenied'], isTrue);
        expect(partialResult.payload['storageDenied'], isTrue);

        // Grant network + workspaceWrite -> context admits them
        broker.grant(
          subjectId: 'plugin.secure',
          scope: PermissionScope.network,
          resourcePrefix: 'api.example.com',
        );
        broker.grant(
          subjectId: 'plugin.secure',
          scope: PermissionScope.workspaceWrite,
        );
        final allowedResult = await host.execute(
          'plugin.secure',
          const PluginCommand(type: PluginCommandType.createNode),
          handler: (ctx) => {
            'netAllowed': ctx.admitNetworkRequest(host: 'api.example.com'),
            'storageAllowed': ctx.reserveStorage(128),
          },
        );
        expect(allowedResult.status, PluginExecutionStatus.completed);
        expect(allowedResult.payload['netAllowed'], isTrue);
        expect(allowedResult.payload['storageAllowed'], isTrue);

        // Revoke canvasWrite -> subsequent execute is denied again
        broker.revoke(writeGrant.id);
        final afterRevoke = await host.execute(
          'plugin.secure',
          const PluginCommand(type: PluginCommandType.createNode),
          handler: (_) => const {'ok': true},
        );
        expect(afterRevoke.status, PluginExecutionStatus.denied);
        expect(broker.auditTrail, isNotEmpty);
      },
    );
  });
}
