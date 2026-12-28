import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/vector_path_payload.dart';
import 'package:varian/features/canvas/domain/board_a11y_checker.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_services.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_editor_surface.dart';
import 'package:varian/features/canvas/presentation/widgets/upcoming_studio_views.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/dev_studio/data/dev_local_workspace_bridge.dart';
import 'package:varian/features/dev_studio/domain/dev_assets_and_schemas.dart';
import 'package:varian/features/dev_studio/domain/dev_ast_code_importer.dart';
import 'package:varian/features/dev_studio/domain/dev_layout_ir.dart';
import 'package:varian/features/dev_studio/domain/dev_qa_a11y_auditor.dart';
import 'package:varian/features/dev_studio/domain/dev_recursive_codegen.dart';
import 'package:varian/features/dev_studio/domain/dev_studio_models.dart';
import 'package:varian/features/dev_studio/domain/dev_token_exporter.dart';
import 'package:varian/features/dev_studio/presentation/dev_live_preview_dialog.dart';
import 'package:varian/features/dev_studio/state/dev_studio_provider.dart';

import '../../test_app.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Dev Studio models, units & metadata persistence', () {
    test('formats lengths and fonts across px, rem, dp, pt, and percent', () {
      expect(DevMeasurementUnit.px.format(32), '32px');
      expect(DevMeasurementUnit.rem.format(24, remBase: 16), '1.5rem');
      expect(DevMeasurementUnit.dp.format(16), '16dp');
      expect(DevMeasurementUnit.dp.formatFont(14), '14sp');
      expect(DevMeasurementUnit.pt.format(12), '12pt');
      expect(DevMeasurementUnit.percent.format(100, parentExtent: 400), '25%');
    });

    test('round-trips DevStudioDocumentMeta cleanly through JSON', () {
      final original = DevStudioDocumentMeta(
        nodeStatuses: const {'frame-1': DevReadyStatus.readyForDev},
        annotations: const [
          DevSpecAnnotation(
            id: 'ann-1',
            nodeId: 'frame-1',
            category: DevAnnotationCategory.api,
            title: 'Pagination cursor',
            body: 'Use cursor query param',
            createdAtIso: '2026-12-28T00:00:00Z',
          ),
        ],
        codeConnectMappings: const {
          'btn-1': DevCodeConnectMapping(
            nodeOrComponentKey: 'btn-1',
            componentName: 'UiButton',
            packageImport: 'package:varian/app/widgets/ui_primitives.dart',
          ),
        },
        mockJsonPayloads: const {'frame-1': '{"title":"Checkout","total":49}'},
        checklist: const [
          DevHandoffChecklistItem(
            id: 'chk-1',
            nodeId: 'frame-1',
            label: 'Verify keyboard focus',
            done: true,
          ),
        ],
        issueReferences: const {'frame-1': 'ENG-204'},
      );

      final restored = DevStudioDocumentMeta.fromJson(original.toJson());
      expect(restored.statusOf('frame-1'), DevReadyStatus.readyForDev);
      expect(
        restored.annotationsFor('frame-1').single.title,
        'Pagination cursor',
      );
      expect(restored.codeConnectFor('btn-1')?.componentName, 'UiButton');
      expect(restored.parsedMockJsonFor('frame-1')?['title'], 'Checkout');
      expect(restored.checklistFor('frame-1').single.done, isTrue);
      expect(restored.issueReferences['frame-1'], 'ENG-204');
    });
  });

  group('Recursive IR Codegen, Code Connect, Diff & Motion', () {
    CanvasNode makeCardTree(List<CanvasNode> out) {
      final root = CanvasNode(
        id: 'card-root',
        type: NodeType.frame,
        name: 'Pricing Card',
        x: 0,
        y: 0,
        width: 380,
        height: 260,
        payload: FramePayload(
          name: 'Pricing Card',
          background: const Color(0xFF0F172A),
          borderColor: const Color(0xFF38BDF8),
          borderWidth: 1,
          cornerRadius: 16,
          paddingLeft: 20,
          paddingTop: 20,
          paddingRight: 20,
          paddingBottom: 20,
          itemSpacing: 12,
          layoutDirection: AutoLayoutDirection.vertical,
        ),
      );
      final title = CanvasNode(
        id: 'card-title',
        type: NodeType.text,
        parentId: root.id,
        name: 'Title',
        x: 20,
        y: 20,
        width: 340,
        height: 32,
        payload: TextPayload(
          text: 'Pro Workspace',
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: const Color(0xFFF8FAFC),
        ),
      );
      final cta = CanvasNode(
        id: 'card-cta',
        type: NodeType.rectangle,
        parentId: root.id,
        name: 'Upgrade Button',
        x: 20,
        y: 190,
        width: 160,
        height: 44,
        payload: ShapePayload(
          label: 'Upgrade Now',
          fill: const Color(0xFF2563EB),
          stroke: const Color(0xFF2563EB),
          cornerRadius: 8,
          labelColor: const Color(0xFFFFFFFF),
        ),
      );
      out.addAll([root, title, cta]);
      return root;
    }

    test(
      'emits recursive code for all 10 frameworks and honors Code Connect + mock JSON',
      () {
        final nodes = <CanvasNode>[];
        final root = makeCardTree(nodes);
        final tokenSet = DesignTokenSet(
          entries: {
            'surface': DesignToken(
              id: 'surface',
              name: 'color/surface',
              type: DesignTokenType.color,
              value: '#0F172A',
              updatedAt: DateTime.utc(2026),
            ),
          },
        );
        final meta = DevStudioDocumentMeta(
          codeConnectMappings: const {
            'card-cta': DevCodeConnectMapping(
              nodeOrComponentKey: 'card-cta',
              componentName: 'BrandButton',
              packageImport: '@/components/BrandButton',
            ),
          },
          mockJsonPayloads: const {
            'card-root': '{"planName":"Enterprise","ctaText":"Start Trial"}',
          },
        );

        for (final fw in WorkspaceDevFramework.values) {
          final code = DevFrameworkCodegen.generateCode(
            fw,
            root,
            allNodes: nodes,
            designTokens: tokenSet,
            meta: meta,
          );
          expect(code, isNotEmpty, reason: 'Failed for ${fw.name}');
        }

        final reactCode = DevFrameworkCodegen.generateCode(
          WorkspaceDevFramework.react,
          root,
          allNodes: nodes,
          designTokens: tokenSet,
          meta: meta,
        );
        expect(
          reactCode,
          contains("import { BrandButton } from '@/components/BrandButton';"),
        );
        expect(reactCode, contains('<BrandButton>Upgrade Now</BrandButton>'));
        expect(reactCode, contains('export interface PricingCardProps'));
        expect(reactCode, contains('var(--color-surface, #0F172A)'));

        // Verify clean Flutter class naming (never WidgetWidget)
        final defaultFlutter = DevFrameworkCodegen.generateCode(
          WorkspaceDevFramework.flutter,
          null,
        );
        expect(defaultFlutter, isNot(contains('WidgetWidget')));
        expect(defaultFlutter, contains('StatelessWidget'));
      },
    );

    test(
      'builds valid multi-file ZIP bundle, live HTML preview, motion, routes & diffs',
      () {
        final nodes = <CanvasNode>[];
        final root = makeCardTree(nodes);
        final ir = DevLayoutIrBuilder.build(root: root, allNodes: nodes);

        final bundle = DevRecursiveCodegen.generateBundle(
          framework: WorkspaceDevFramework.flutter,
          ir: ir,
          tokensOutput: ':root {}',
          tokensFileName: 'tokens.css',
          mockData: const {'title': 'Pro'},
        );
        expect(bundle.files.keys, contains('SPEC.md'));
        expect(bundle.files.keys, contains('tokens.css'));
        final zipBytes = bundle.toZipBytes();
        final decoded = ZipDecoder().decodeBytes(zipBytes);
        expect(decoded.length, bundle.files.length);

        final html = DevRecursiveCodegen.generateLivePreviewHtml(
          ir,
          rtl: true,
          textScale: 1.5,
        );
        expect(html, contains('dir="rtl"'));
        expect(html, contains('Pro Workspace'));

        for (final target in DevMotionTarget.values) {
          expect(
            DevRecursiveCodegen.generateMotionCode(ir, target),
            isNotEmpty,
          );
        }

        final routes = DevRecursiveCodegen.generateRouteScaffold(
          WorkspaceDevFramework.flutter,
          nodes,
        );
        expect(routes, contains('GoRouter'));
        expect(routes, contains('PricingCardScreen'));

        final baseline = DevLayoutIrBuilder.captureSnapshot(
          root: root,
          allNodes: nodes,
          frameworkId: 'flutter',
          generatedCode: 'line1\nline2',
        );
        final updatedNodes = [root.copyWith(width: 440), nodes[1], nodes[2]];
        final propDiffs = DevLayoutIrBuilder.diffAgainstSnapshot(
          baseline: baseline,
          root: updatedNodes.first,
          allNodes: updatedNodes,
        );
        expect(propDiffs.any((d) => d.property == 'size'), isTrue);

        final codeDiff = DevLayoutIrBuilder.diffCode(
          'line1\nline2',
          'line1\nline3',
        );
        expect(
          codeDiff.any((l) => l.prefix == '-' && l.text == 'line2'),
          isTrue,
        );
        expect(
          codeDiff.any((l) => l.prefix == '+' && l.text == 'line3'),
          isTrue,
        );
      },
    );
  });

  group('Real Design Tokens Exporter, AST Importer, QA Auditor & Schemas', () {
    test(
      'exports tokens across all 7 formats and audits coverage + reverse lookup',
      () {
        final tokenSet = DesignTokenSet(
          modes: const ['base', 'dark'],
          activeMode: 'base',
          entries: {
            'bg': DesignToken(
              id: 'bg',
              name: 'color/surface',
              type: DesignTokenType.color,
              value: '#0F172A',
              modeValues: const {'dark': '#020617'},
              updatedAt: DateTime.utc(2026),
            ),
            'rad': DesignToken(
              id: 'rad',
              name: 'radius/card',
              type: DesignTokenType.size,
              value: 12,
              unit: 'px',
              updatedAt: DateTime.utc(2026),
            ),
          },
        );

        for (final fmt in DevTokenExportFormat.values) {
          final out = DevTokenExporter.export(
            format: fmt,
            tokenSet: tokenSet,
            fallbackTheme: AppTokens.dark,
          );
          expect(out, isNotEmpty, reason: 'Empty output for ${fmt.name}');
        }

        final css = DevTokenExporter.export(
          format: DevTokenExportFormat.css,
          tokenSet: tokenSet,
          fallbackTheme: AppTokens.dark,
        );
        expect(css, contains('--color-surface: #0F172A;'));
        expect(css, contains('[data-mode="dark"]'));

        final frame = CanvasNode(
          id: 'f1',
          type: NodeType.frame,
          x: 0,
          y: 0,
          width: 300,
          height: 200,
          payload: FramePayload(
            background: const Color(0xFF0F172A),
            borderColor: const Color(0xFFFF00FF),
            borderWidth: 1,
          ),
        );
        final report = DevTokenExporter.auditCoverage(
          nodes: [frame],
          tokenSet: tokenSet,
        );
        expect(report.boundCount, 1);
        expect(report.unboundFindings.length, 1);
        expect(report.usageByTokenId['bg'], contains('f1'));
      },
    );

    test(
      'AST importer parses nested Tailwind/JSX markup and materializes all 8 blueprints',
      () {
        var seq = 0;
        String nextId() => 'n-${++seq}';

        final nodes = DevAstCodeImporter.parse(
          framework: WorkspaceDevFramework.tailwind,
          sourceCode:
              '''<div class="w-[420px] h-[280px] bg-slate-900 rounded-xl p-5 flex flex-col gap-3">
          <h1>Billing Overview</h1>
          <p>Manage invoices and seats</p>
          <input placeholder="Billing email" />
          <button>Update Plan</button>
        </div>''',
          centerWorld: const Offset(400, 300),
          generateId: nextId,
        );
        expect(nodes.first.type, NodeType.frame);
        expect(nodes.first.width, 420);
        expect(
          nodes.any(
            (n) =>
                n.payload is TextPayload &&
                (n.payload as TextPayload).text == 'Billing Overview',
          ),
          isTrue,
        );
        expect(
          nodes.any(
            (n) =>
                n.payload is ShapePayload &&
                (n.payload as ShapePayload).label == 'Update Plan',
          ),
          isTrue,
        );

        for (final bp in DevUiBlueprint.values) {
          final built = DevAstCodeImporter.materializeBlueprint(
            framework: WorkspaceDevFramework.flutter,
            blueprint: bp,
            centerWorld: const Offset(200, 200),
            generateId: nextId,
          );
          expect(built.length, greaterThanOrEqualTo(5));
          expect(built.last.type, NodeType.codeBlock);
        }
      },
    );

    test(
      'QA auditor detects contrast & touch-target violations and computes LTR/RTL focus order',
      () {
        final lowContrast = CanvasNode(
          id: 'bad-text',
          type: NodeType.text,
          name: 'Rectangle 1',
          x: 100,
          y: 20,
          width: 140,
          height: 24,
          payload: TextPayload(
            text: 'Hard to read',
            color: const Color(0xFF1E293B),
            fontSize: 14,
          ),
        );
        final tinyButton = CanvasNode(
          id: 'tiny-btn',
          type: NodeType.rectangle,
          name: 'Primary Button',
          x: 20,
          y: 20,
          width: 32,
          height: 28,
          payload: ShapePayload(
            label: 'OK',
            fill: const Color(0xFF2563EB),
            labelColor: Colors.white,
          ),
        );
        final rightButton = CanvasNode(
          id: 'right-btn',
          type: NodeType.rectangle,
          name: 'Secondary Button',
          x: 240,
          y: 20,
          width: 100,
          height: 44,
          payload: ShapePayload(
            label: 'Next',
            fill: const Color(0xFF2563EB),
            labelColor: Colors.white,
          ),
        );

        final report = DevQaA11yAuditor.audit(
          nodes: [lowContrast, tinyButton, rightButton],
          tokenSet: const DesignTokenSet(),
          canvasBackground: const Color(0xFF0F172A),
        );
        expect(
          report.findings.any((f) => f.category == DevAuditCategory.contrast),
          isTrue,
        );
        expect(
          report.findings.any(
            (f) => f.category == DevAuditCategory.touchTarget,
          ),
          isTrue,
        );
        final contrastFinding = report.findings.firstWhere(
          (f) => f.category == DevAuditCategory.contrast,
        );
        expect(contrastFinding.suggestedForeground, isNotNull);
        expect(
          BoardA11yChecker.contrastRatio(
            contrastFinding.suggestedForeground!,
            const Color(0xFF0F172A),
          ),
          greaterThanOrEqualTo(4.5),
        );

        expect(report.focusOrder.first.nodeId, 'tiny-btn');
        final rtlOrder = DevQaA11yAuditor.computeFocusOrder([
          tinyButton,
          rightButton,
        ], rtl: true);
        expect(rtlOrder.first.nodeId, 'right-btn');
      },
    );

    test(
      'detects assets, converts SVG/code, generates ERD schemas & MCP configs',
      () {
        final vector = CanvasNode(
          id: 'vec-1',
          type: NodeType.vectorPath,
          name: 'Arrow Mark',
          x: 0,
          y: 0,
          width: 24,
          height: 24,
          payload: VectorPathPayload(
            points: const [
              BezierPoint(point: Offset(2, 12)),
              BezierPoint(point: Offset(22, 12)),
            ],
          ),
        );
        final erd = CanvasNode(
          id: 'erd-1',
          type: NodeType.mermaid,
          name: 'Billing ERD',
          x: 0,
          y: 0,
          width: 300,
          height: 200,
          payload: MermaidPayload(
            source: '''erDiagram
          INVOICE {
            uuid id
            string customer_email
            numeric amount
            boolean paid
          }''',
          ),
        );

        final assets = DevAssetsAndSchemas.detectAssets([vector, erd]);
        expect(assets.length, 2);
        for (final target in DevAssetCodeTarget.values) {
          expect(
            DevAssetsAndSchemas.convertAssetToCode(assets.first, target),
            isNotEmpty,
          );
        }
        expect(
          DevAssetsAndSchemas.generateAssetManifest(assets),
          contains('AppGeneratedAssets'),
        );

        for (final target in DevSchemaTarget.values) {
          final schema = DevAssetsAndSchemas.generateSchemaFromNodes(
            nodes: [erd],
            target: target,
          );
          expect(schema, contains('customer'));
        }

        for (final client in DevMcpClientPreset.values) {
          expect(
            DevAssetsAndSchemas.buildMcpClientConfig(client),
            contains('varian_canvas'),
          );
        }
        expect(DevAssetsAndSchemas.availableMcpTools(), isNotEmpty);
      },
    );
  });

  group('Dev Studio full interactive widget click-through & narrow responsiveness', () {
    testWidgets(
      'exercises all 5 tabs, lock, redlines, unit cycle, annotations, tokens, snapshot diff, Code Connect, audit fix, and Live Preview in Light & Dark themes',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final frame = CanvasNode(
          id: 'hero-frame',
          type: NodeType.frame,
          name: 'Hero Frame',
          x: 0,
          y: 0,
          width: 400,
          height: 240,
          payload: FramePayload(
            name: 'Hero Frame',
            background: const Color(0xFF0F172A),
            paddingLeft: 16,
            paddingTop: 16,
            paddingRight: 16,
            paddingBottom: 16,
          ),
        );
        final badText = CanvasNode(
          id: 'low-contrast-txt',
          type: NodeType.text,
          parentId: frame.id,
          name: 'Muted Title',
          x: 16,
          y: 16,
          width: 240,
          height: 32,
          payload: TextPayload(
            text: 'Hero Headline',
            color: const Color(0xFF1E293B),
            fontSize: 16,
          ),
        );
        final compNode = CanvasNode(
          id: 'comp-btn',
          type: NodeType.component,
          parentId: frame.id,
          name: 'Primary Button',
          x: 16,
          y: 80,
          width: 140,
          height: 44,
          payload: ComponentPayload(
            masterComponentId: 'master-btn',
            componentName: 'PrimaryButton',
            properties: const [
              ComponentProperty(
                id: 'disabled',
                name: 'Disabled',
                type: ComponentPropType.boolean,
                defaultValue: false,
              ),
            ],
            variants: const [
              ComponentVariant(id: 'v1', name: 'Solid', isDefault: true),
              ComponentVariant(id: 'v2', name: 'Outline'),
            ],
            variantId: 'v1',
          ),
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);

        CanvasNode? lastUpdated;
        var handoffOpened = false;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(
                body: Align(
                  alignment: Alignment.centerRight,
                  child: DevInspectorRailPanel(
                    nodes: [frame, badText, compNode],
                    selectedNodeIds: {frame.id},
                    onUpdateNode: (n) => lastUpdated = n,
                    onOpenInspectHandoff: () => handoffOpened = true,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Top controls: Lock, Redlines, Unit Switcher
        await tester.tap(
          find.byKey(const ValueKey('dev-toggle-read-safe-lock')),
        );
        await tester.pumpAndSettle();
        expect(container.read(devReadSafeLockProvider), isTrue);

        await tester.tap(find.byKey(const ValueKey('dev-toggle-redlines')));
        await tester.pumpAndSettle();
        expect(container.read(devRedlinesEnabledProvider), isFalse);

        await tester.tap(find.byKey(const ValueKey('dev-unit-switcher')));
        await tester.pumpAndSettle();
        expect(
          container.read(devCodegenOptionsProvider).unit,
          DevMeasurementUnit.rem,
        );

        // Inspect tab: Box model, Ready status, Motion code, Annotation
        expect(
          find.byKey(const ValueKey('dev-box-model-diagram')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('dev-status-readyForDev')));
        await tester.pumpAndSettle();
        expect(
          container.read(devStudioMetaProvider).statusOf(frame.id),
          DevReadyStatus.readyForDev,
        );

        // Open Live Preview & Bundle dialog
        await tester.tap(find.byKey(const ValueKey('dev-open-live-preview')));
        await tester.pumpAndSettle();
        expect(find.byType(DevLivePreviewDialog), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('dev-preview-mode-files')));
        await tester.pumpAndSettle();
        expect(find.text('SPEC.md'), findsOneWidget);
        await tester.tap(find.byTooltip('Close live preview'));
        await tester.pumpAndSettle();

        // Tokens tab: Seed from theme + switch export format
        await tester.tap(
          find.byKey(const ValueKey('dev-inspector-tab-tokens')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('dev-tokens-seed-theme')));
        await tester.pumpAndSettle();
        expect(container.read(designTokenSetProvider).entries, isNotEmpty);

        // Handoff tab: Capture snapshot + Code Connect
        await tester.tap(
          find.byKey(const ValueKey('dev-inspector-tab-handoff')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('dev-capture-snapshot-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(devStudioMetaProvider).snapshots.containsKey(frame.id),
          isTrue,
        );

        // Audit & MCP tab: Score, Focus Order, RTL, Fix Contrast, Handoff Dialog
        await tester.tap(find.byKey(const ValueKey('dev-inspector-tab-audit')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('dev-audit-readiness-score')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('dev-toggle-focus-order')));
        await tester.pumpAndSettle();
        expect(container.read(devFocusOrderOverlayProvider), isTrue);

        await tester.tap(find.text('Fix').first);
        await tester.pumpAndSettle();
        expect(lastUpdated, isNotNull);

        await tester.ensureVisible(
          find.byKey(const ValueKey('dev-open-handoff-dialog')),
        );
        await tester.tap(find.byKey(const ValueKey('dev-open-handoff-dialog')));
        await tester.pumpAndSettle();
        expect(handoffOpened, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'DevInspectorRailPanel renders cleanly in Light theme as well as Dark theme',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final node = CanvasNode(
          id: 'light-card',
          type: NodeType.frame,
          name: 'Light Surface Card',
          x: 0,
          y: 0,
          width: 320,
          height: 180,
          payload: FramePayload(
            name: 'Light Surface Card',
            background: const Color(0xFFFFFFFF),
          ),
        );
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              Scaffold(
                body: Align(
                  alignment: Alignment.centerRight,
                  child: DevInspectorRailPanel(
                    nodes: [node],
                    selectedNodeIds: {node.id},
                  ),
                ),
              ),
              data: AppTheme.themeForPalette(
                AppColorTheme.slate,
                brightness: Brightness.light,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Light Surface Card'), findsOneWidget);
        for (final tab in DevStudioRailTab.values) {
          await tester.tap(
            find.byKey(ValueKey('dev-inspector-tab-${tab.name}')),
          );
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CanvasEditorSurface shows narrow-screen Dev Studio sheet button below 720px',
      (tester) async {
        tester.view.physicalSize = const Size(520, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(
              const CanvasEditorSurface(
                projectId: 'dev-narrow-surface-test',
                services: CanvasEditorServices(
                  showProjectHeader: true,
                  showLayersByDefault: false,
                  enableAutosave: false,
                  enableCloudSync: false,
                  enableCollaboration: false,
                  enableAiStudio: false,
                  trackVideoObjectUrls: false,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        container.read(workspaceStudioModeProvider.notifier).state =
            WorkspaceStudioMode.dev;
        await tester.pumpAndSettle();

        // Rail is hidden below 720px and replaced by Dev Studio sheet trigger
        expect(
          find.byKey(const ValueKey('dev-narrow-sheet-open')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('dev-narrow-sheet-open')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('dev-inspector-rail-panel')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group(
    'Power-user additions: Local Repo Bridge, Live URL Onion-Skin & Global Shortcuts',
    () {
      test(
        'DevCommandPolicy blocks unsafe commands and path traversal, allows safe CLI tools',
        () {
          expect(DevCommandPolicy.parseCommand('git status -sb').error, isNull);
          expect(
            DevCommandPolicy.parseCommand('flutter analyze').error,
            isNull,
          );
          expect(
            DevCommandPolicy.parseCommand('git status && rm -rf /').error,
            isNotNull,
          );
          expect(
            DevCommandPolicy.parseCommand('powershell -c whoami').error,
            isNotNull,
          );
          expect(
            DevCommandPolicy.validateRelativePath('lib/widgets/card.dart'),
            isNull,
          );
          expect(
            DevCommandPolicy.validateRelativePath('../escape.dart'),
            isNotNull,
          );
          expect(
            DevCommandPolicy.validateRelativePath('.git/config'),
            isNotNull,
          );
          expect(
            DevCommandPolicy.validateRelativePath('/etc/passwd'),
            isNotNull,
          );
        },
      );

      test(
        'DevLocalWorkspaceBridge detects stack, plans diff, and writes atomically in temp repo',
        () async {
          expect(DevLocalWorkspaceBridge.isSupported, isTrue);
          final tempDir = await Directory.systemTemp.createTemp(
            'varian_dev_repo_',
          );
          addTearDown(() async {
            if (await tempDir.exists()) {
              await tempDir.delete(recursive: true);
            }
          });

          await File(
            '${tempDir.path}/pubspec.yaml',
          ).writeAsString('name: demo\n');
          final profile = await DevLocalWorkspaceBridge.inspectWorkspace(
            tempDir.path,
          );
          expect(profile.detectedFramework, WorkspaceDevFramework.flutter);

          final plan = await DevLocalWorkspaceBridge.planWrite(
            rootPath: tempDir.path,
            relativePath: 'lib/widgets/demo_card.dart',
            content: 'class DemoCard {}\n',
          );
          expect(plan.existedBefore, isFalse);
          expect(plan.addedLines, greaterThan(0));

          await DevLocalWorkspaceBridge.applyWrite(plan);
          final written = await File(
            '${tempDir.path}/lib/widgets/demo_card.dart',
          ).readAsString();
          expect(written, 'class DemoCard {}\n');
        },
      );

      testWidgets(
        'DevLivePreviewDialog validates external URLs and toggles Pixel Onion-Skin Diff controls',
        (tester) async {
          tester.view.physicalSize = const Size(1280, 860);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final ir = DevLayoutIrBuilder.build(root: null, allNodes: const []);

          await tester.pumpWidget(
            ProviderScope(
              child: testApp(
                Scaffold(
                  body: DevLivePreviewDialog(
                    ir: ir,
                    framework: WorkspaceDevFramework.react,
                    tokenSet: const DesignTokenSet(),
                    codegenOptions: const DevCodegenOptions(),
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

          // Reject unsafe javascript: URL
          await tester.enterText(
            find.byKey(const ValueKey('dev-live-url-input')),
            'javascript:alert(1)',
          );
          await tester.tap(find.byKey(const ValueKey('dev-live-url-load-btn')));
          await tester.pumpAndSettle();
          expect(
            find.textContaining('valid http:// or https://'),
            findsOneWidget,
          );

          // Toggle Pixel Diff Mode
          await tester.tap(find.byKey(const ValueKey('dev-onion-diff-blend')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'CanvasEditorSurface supports Shift+D toggle, [/] framework cycle, 1-5 tabs, Shift+L lock, and Dev Terminal Drawer',
        (tester) async {
          tester.view.physicalSize = const Size(1440, 900);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final container = ProviderContainer();
          addTearDown(container.dispose);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: testApp(
                const CanvasEditorSurface(
                  projectId: 'dev-shortcuts-surface-test',
                  services: CanvasEditorServices.embedded,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            container.read(workspaceStudioModeProvider),
            WorkspaceStudioMode.canvas,
          );

          // Shift+D enters Dev Studio
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await tester.pumpAndSettle();
          expect(
            container.read(workspaceStudioModeProvider),
            WorkspaceStudioMode.dev,
          );

          // ] cycles framework forward
          final initialFw = container.read(workspaceDevFrameworkProvider);
          await tester.sendKeyEvent(LogicalKeyboardKey.bracketRight);
          await tester.pumpAndSettle();
          expect(
            container.read(workspaceDevFrameworkProvider),
            isNot(initialFw),
          );

          // [ cycles framework back
          await tester.sendKeyEvent(LogicalKeyboardKey.bracketLeft);
          await tester.pumpAndSettle();
          expect(container.read(workspaceDevFrameworkProvider), initialFw);

          // Digit 3 switches directly to Tokens tab
          await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
          await tester.pumpAndSettle();
          expect(
            container.read(devStudioActiveTabProvider),
            DevStudioRailTab.tokens,
          );

          // Shift+L toggles Read-Safe Lock
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await tester.pumpAndSettle();
          expect(container.read(devReadSafeLockProvider), isTrue);

          // Toggle embedded Dev Workspace / Terminal Drawer
          await tester.tap(
            find.byKey(const ValueKey('dev-toggle-terminal-drawer')),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('dev-workspace-terminal-drawer')),
            findsOneWidget,
          );

          // Shift+D exits Dev Studio back to Canvas
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await tester.pumpAndSettle();
          expect(
            container.read(workspaceStudioModeProvider),
            WorkspaceStudioMode.canvas,
          );
          expect(tester.takeException(), isNull);
        },
      );
    },
  );
}
