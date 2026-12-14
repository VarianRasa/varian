import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/prototype_interaction.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/domain/dev_framework_codegen.dart';
import 'package:varian/features/canvas/domain/motion_timeline_engine.dart';
import 'package:varian/features/canvas/presentation/widgets/atelier_dock_panels.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_style_panel2.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/motion_timeline_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/stacki_preview_provider.dart';
import 'package:varian/features/presentation/prototype_interaction_editor_dialog.dart';

import '../../test_app.dart';

CanvasNode _boxNode({
  required String id,
  String? name,
  bool visible = true,
  StackiStyle style = const StackiStyle(),
  List<PrototypeInteraction> interactions = const [],
}) {
  return CanvasNode(
    id: id,
    type: NodeType.frame,
    name: name ?? id,
    visible: visible,
    x: 0,
    y: 0,
    width: 320,
    height: 120,
    prototypeInteractions: interactions,
    payload: FramePayload(name: name ?? id).withStackiStyle(style),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('PrototypeTrigger.pageLoad and scrollIntoView round-trip via JSON', () {
    const onLoad = PrototypeInteraction(
      id: 'load-1',
      trigger: PrototypeTrigger.pageLoad,
      action: PrototypeAction.setState,
      stateId: 'entered',
      transition: PrototypeTransition.dissolve,
      durationMs: 450,
    );
    const onScroll = PrototypeInteraction(
      id: 'scroll-1',
      trigger: PrototypeTrigger.scrollIntoView,
      action: PrototypeAction.overlay,
      targetNodeId: 'modal-1',
      transition: PrototypeTransition.slideUp,
      durationMs: 600,
    );

    final restoredLoad = PrototypeInteraction.fromJson(onLoad.toJson());
    final restoredScroll = PrototypeInteraction.fromJson(onScroll.toJson());

    expect(restoredLoad.trigger, PrototypeTrigger.pageLoad);
    expect(restoredLoad.action, PrototypeAction.setState);
    expect(restoredLoad.stateId, 'entered');
    expect(restoredScroll.trigger, PrototypeTrigger.scrollIntoView);
    expect(restoredScroll.action, PrototypeAction.overlay);
    expect(restoredScroll.targetNodeId, 'modal-1');
  });

  test(
    'generateAtelierPageHtmlCss omits motion & runtime scripts when no interactions or tracks exist',
    () {
      final node = _boxNode(id: 'plain-card');
      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [node],
        pageTitle: 'Static Page',
      );

      expect(html, isNot(contains('atelier-ix-data')));
      expect(html, isNot(contains('data-atelier-ix-id')));
      expect(html, isNot(contains('IntersectionObserver')));
      expect(html, isNot(contains('.atelier-ix-hidden')));
      expect(html, isNot(contains('@keyframes atelier-kf-')));
    },
  );

  test(
    'generateAtelierPageHtmlCss exports NodeMotionTrack @keyframes with transform, opacity, easing, and motion class',
    () {
      final card = _boxNode(id: 'hero-card');
      final track = MotionTimelineEngine.buildPresetTrack(
        'hero-card',
        MotionPreset.fadeSlideUp,
        durationSeconds: 2.0,
      );

      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [card],
        motionTracks: {'hero-card': track},
      );

      expect(html, contains('data-atelier-ix-id="el-hero-card"'));
      expect(html, contains('atelier-motion-el-hero-card'));
      expect(html, contains('@keyframes atelier-kf-el-hero-card'));
      expect(html, contains('translate(0px, 36px) scale(1) rotate(0deg)'));
      expect(html, contains('opacity: 0;'));
      expect(html, contains('opacity: 1;'));
      expect(html, contains('cubic-bezier(0.33, 1, 0.68, 1)'));
      expect(
        html,
        contains(
          '.atelier-motion-el-hero-card {\n  animation: atelier-kf-el-hero-card',
        ),
      );
    },
  );

  test(
    'generateAtelierPageHtmlCss exports interactions, transition keyframes, RFC-8259 escaped JSON, and CSP-safe JS runtime while rejecting javascript: URLs',
    () {
      final cta = _boxNode(
        id: 'cta-btn',
        interactions: const [
          PrototypeInteraction(
            id: 'safe-link',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.openUrl,
            url: 'https://example.com/docs',
            transition: PrototypeTransition.dissolve,
            durationMs: 250,
          ),
          PrototypeInteraction(
            id: 'xss-link',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.openUrl,
            url: 'javascript:alert(1)',
          ),
          PrototypeInteraction(
            id: 'open-modal',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.overlay,
            targetNodeId: 'signup-modal',
            transition: PrototypeTransition.slideUp,
            durationMs: 320,
          ),
        ],
      );
      final revealBox = _boxNode(
        id: 'reveal-box',
        interactions: const [
          PrototypeInteraction(
            id: 'on-scroll',
            trigger: PrototypeTrigger.scrollIntoView,
            action: PrototypeAction.setState,
            stateId: 'visible</script><!--probe-->',
            transition: PrototypeTransition.slideLeft,
          ),
        ],
      );
      final banner = _boxNode(
        id: 'load-banner',
        interactions: const [
          PrototypeInteraction(
            id: 'on-load',
            trigger: PrototypeTrigger.pageLoad,
            action: PrototypeAction.setState,
            stateId: 'ready',
            transition: PrototypeTransition.smartAnimate,
          ),
          PrototypeInteraction(
            id: 'on-hover',
            trigger: PrototypeTrigger.hover,
            action: PrototypeAction.setState,
            stateId: 'hovered',
            transition: PrototypeTransition.push,
          ),
        ],
      );
      final modal = _boxNode(
        id: 'signup-modal',
        visible: false,
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            htmlId: 'modal-dialog',
            keepInHtml: true,
          ),
        ),
      );

      final revealTrack = MotionTimelineEngine.buildPresetTrack(
        'reveal-box',
        MotionPreset.bouncePop,
      );

      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [cta, revealBox, banner, modal],
        motionTracks: {'reveal-box': revealTrack},
      );

      // Participating elements & transition utility CSS
      expect(html, contains('data-atelier-ix-id="el-cta-btn"'));
      expect(html, contains('data-atelier-ix-id="el-reveal-box"'));
      expect(html, contains('data-atelier-ix-id="el-load-banner"'));
      expect(html, contains('@keyframes atelier-tx-dissolve'));
      expect(html, contains('@keyframes atelier-tx-slideLeft'));
      expect(html, contains('@keyframes atelier-tx-slideRight'));
      expect(html, contains('@keyframes atelier-tx-slideUp'));
      expect(html, contains('@keyframes atelier-tx-slideDown'));
      expect(html, contains('@keyframes atelier-tx-smartAnimate'));
      expect(html, contains('@keyframes atelier-tx-push'));
      expect(html, contains('.atelier-ix-hidden'));
      expect(html, contains('.atelier-ix-active'));
      expect(
        html,
        contains('[data-atelier-ix-id="el-reveal-box"].atelier-ix-active'),
      );

      // Unsafe javascript: URL must be excluded completely
      expect(html, isNot(contains('javascript:')));

      // RFC-8259 script breakout escaping
      expect(
        html,
        contains('<script type="application/json" id="atelier-ix-data">'),
      );
      expect(html, isNot(contains('</script><!--probe-->')));
      expect(html, contains(r'<\/script>\u003c!--probe--\u003e'));

      // Extract and parse JSON payload cleanly
      final dataMatch = RegExp(
        r'<script type="application/json" id="atelier-ix-data">\s*([\s\S]*?)\s*</script>',
      ).firstMatch(html);
      expect(dataMatch, isNotNull);
      final rawJson = dataMatch!
          .group(1)!
          .replaceAll(r'<\/', '</')
          .replaceAll(r'\u003c!--', '<!--')
          .replaceAll(r'--\u003e', '-->');
      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
      final nodesMap = decoded['nodes'] as Map<String, dynamic>;
      final ctaConfig = nodesMap['el-cta-btn'] as Map<String, dynamic>;
      final ctaIx = ctaConfig['interactions'] as List<dynamic>;
      expect(ctaIx, hasLength(2));
      expect(
        ctaIx.any(
          (item) =>
              (item as Map<String, dynamic>)['targetSelector'] ==
              '#modal-dialog',
        ),
        isTrue,
      );

      // Vanilla JS runtime safety & features
      expect(html, contains('IntersectionObserver'));
      expect(html, contains('DOMContentLoaded'));
      expect(html, contains('isSafeUrl'));
      expect(html, isNot(contains('eval(')));
      expect(html, isNot(contains('innerHTML')));
      expect(html, isNot(contains('document.write')));
    },
  );

  testWidgets(
    'AtelierInteractionsPanel and StackiStylePanel2 expose Page load and Scroll into view triggers',
    (tester) async {
      final node = _boxNode(
        id: 'hero-1',
        name: 'Hero',
        interactions: const [
          PrototypeInteraction(
            id: 'load-1',
            trigger: PrototypeTrigger.pageLoad,
            action: PrototypeAction.setState,
            stateId: 'loaded',
          ),
          PrototypeInteraction(
            id: 'scroll-1',
            trigger: PrototypeTrigger.scrollIntoView,
            action: PrototypeAction.setState,
            stateId: 'visible',
          ),
        ],
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([node]);
      container.read(selectionProvider.notifier).select('hero-1');

      await tester.pumpWidget(
        testApp(
          UncontrolledProviderScope(
            container: container,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 300,
                  child: SingleChildScrollView(
                    child: AtelierInteractionsPanel(
                      readOnly: false,
                      onEditInteractions: (_) {},
                    ),
                  ),
                ),
                Expanded(
                  child: StackiStylePanel2(
                    selectedNode: node,
                    onEditInteractions: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('pageLoad → setState'), findsOneWidget);
      expect(find.textContaining('scrollIntoView → setState'), findsOneWidget);
      expect(
        find.textContaining('page load, and scroll into view'),
        findsOneWidget,
      );

      await tester.tap(find.text('Interactions'));
      await tester.pumpAndSettle();

      expect(container.read(stackiPanelTabProvider), 2);
      expect(
        find.byKey(const ValueKey('stacki-interaction-trigger-pageLoad')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stacki-interaction-trigger-scrollIntoView')),
        findsOneWidget,
      );
      expect(find.text('Page load'), findsOneWidget);
      expect(find.text('Scroll into view'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PrototypeInteractionEditorDialog lists Page load and Scroll into view triggers',
    (tester) async {
      final node = _boxNode(id: 'n1', name: 'Banner');
      await tester.pumpWidget(
        testApp(
          PrototypeInteractionEditorDialog(
            sourceNodeId: 'n1',
            sourceNodeLabel: 'Banner',
            initialInteractions: const [
              PrototypeInteraction(
                id: 'ix-load',
                trigger: PrototypeTrigger.pageLoad,
                action: PrototypeAction.setState,
                stateId: 'entered',
              ),
            ],
            initialStateId: null,
            nodes: [node],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Page load · Set state'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AtelierCodeAttributesPanel live-exports motionTimelineProvider keyframes into HTML preview',
    (tester) async {
      final node = _boxNode(id: 'motion-box', name: 'Motion Box');
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(documentNodesProvider.notifier).setNodes([node]);
      container
          .read(motionTimelineProvider.notifier)
          .applyPreset('motion-box', MotionPreset.bouncePop);

      await tester.pumpWidget(
        testApp(
          UncontrolledProviderScope(
            container: container,
            child: AtelierCodeAttributesPanel(
              readOnly: false,
              aiEnabled: true,
              onOpenAiPanel: () {},
              onInsertCodeBlock: () {},
              onOpenStyleSettings: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('@keyframes atelier-kf-el-motion-box'),
        findsOneWidget,
      );
      expect(
        find.textContaining('data-atelier-ix-id="el-motion-box"'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'generateAtelierPageHtmlCss rejects unsafe navigate targets and protocol-relative //host URLs',
    () {
      final navProbe = _boxNode(
        id: 'nav-probe',
        interactions: const [
          PrototypeInteraction(
            id: 'nav-js',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.navigate,
            targetFrameId: 'JavaScript:alert(1)',
          ),
          PrototypeInteraction(
            id: 'nav-vbs',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.navigate,
            targetFrameId: '  vb script:msgbox(1)',
          ),
          PrototypeInteraction(
            id: 'nav-data',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.navigate,
            targetFrameId: 'data:text/html,<script>alert(1)</script>',
          ),
          PrototypeInteraction(
            id: 'nav-valid',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.navigate,
            targetFrameId: 'section-2',
          ),
          PrototypeInteraction(
            id: 'url-proto-rel',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.openUrl,
            url: '//evil.com/phish',
          ),
          PrototypeInteraction(
            id: 'url-proto-rel-ws',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.openUrl,
            url: '/ /evil.com/phish',
          ),
          PrototypeInteraction(
            id: 'url-safe-rel',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.openUrl,
            url: '/docs/getting-started',
          ),
        ],
      );
      final linkWithProtoRel = _boxNode(
        id: 'proto-link',
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'a',
            linkDestination: '//evil.com/steal',
          ),
        ),
      );
      final targetSection = _boxNode(id: 'section-2');

      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [navProbe, linkWithProtoRel, targetSection],
      );

      expect(html, isNot(contains('JavaScript:')));
      expect(html, isNot(contains('vb script:')));
      expect(html, isNot(contains('data:text/html')));
      expect(html, isNot(contains('//evil.com')));
      expect(html, isNot(contains('href="//evil.com')));
      expect(html, contains("if (s.startsWith('//')) return false;"));

      final dataMatch = RegExp(
        r'<script type="application/json" id="atelier-ix-data">\s*([\s\S]*?)\s*</script>',
      ).firstMatch(html);
      expect(dataMatch, isNotNull);
      final decoded = jsonDecode(dataMatch!.group(1)!) as Map<String, dynamic>;
      final nodesMap = decoded['nodes'] as Map<String, dynamic>;
      final ixList =
          (nodesMap['el-nav-probe'] as Map<String, dynamic>)['interactions']
              as List<dynamic>;
      expect(ixList, hasLength(2));
      expect(ixList[0]['id'], 'nav-valid');
      expect(ixList[0]['targetSelector'], '.el-section-2');
      expect(ixList[1]['id'], 'url-safe-rel');
      expect(ixList[1]['url'], '/docs/getting-started');
    },
  );

  test(
    'generateAtelierPageHtmlCss exports press and drag triggers with NodeMotionTrack rules and guards hover/press clashes',
    () {
      final pressCard = _boxNode(
        id: 'press-card',
        interactions: const [
          PrototypeInteraction(
            id: 'on-press',
            trigger: PrototypeTrigger.press,
            action: PrototypeAction.setState,
            stateId: 'pressed',
            transition: PrototypeTransition.dissolve,
          ),
          PrototypeInteraction(
            id: 'on-hover',
            trigger: PrototypeTrigger.hover,
            action: PrototypeAction.setState,
            stateId: 'hovered',
            transition: PrototypeTransition.push,
          ),
        ],
      );
      final dragCard = _boxNode(
        id: 'drag-card',
        interactions: const [
          PrototypeInteraction(
            id: 'on-drag',
            trigger: PrototypeTrigger.drag,
            action: PrototypeAction.setState,
            stateId: 'dragged',
            transition: PrototypeTransition.slideLeft,
          ),
        ],
      );

      final pressTrack = MotionTimelineEngine.buildPresetTrack(
        'press-card',
        MotionPreset.pulseScale,
      );
      final dragTrack = MotionTimelineEngine.buildPresetTrack(
        'drag-card',
        MotionPreset.driftHorizontal,
      );

      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [pressCard, dragCard],
        motionTracks: {'press-card': pressTrack, 'drag-card': dragTrack},
      );

      expect(
        html,
        contains(
          '[data-atelier-ix-id="el-press-card"]:hover,\n'
          '[data-atelier-ix-id="el-press-card"].atelier-ix-hover',
        ),
      );
      expect(
        html,
        contains(
          '[data-atelier-ix-id="el-press-card"]:active,\n'
          '[data-atelier-ix-id="el-press-card"].atelier-ix-press',
        ),
      );
      expect(
        html,
        isNot(
          contains('[data-atelier-ix-id="el-press-card"].atelier-ix-active'),
        ),
      );
      expect(
        html,
        contains('[data-atelier-ix-id="el-drag-card"].atelier-ix-active'),
      );
      expect(
        html,
        contains("ix.trigger === 'hover' || ix.trigger === 'press'"),
      );
      expect(
        html,
        contains("window.addEventListener('pointerup', handleDragEnd)"),
      );
      expect(
        html,
        contains("window.addEventListener('pointercancel', cancelDrag)"),
      );
      expect(
        html,
        contains("window.addEventListener('pointerup', clearPress)"),
      );
      expect(
        html,
        contains("window.addEventListener('pointercancel', clearPress)"),
      );
    },
  );

  test(
    'runtime JS handles dialog hidden attribute toggle, preserves overlay layout, and cleans up transition classes',
    () {
      final trigger = _boxNode(
        id: 'open-dialog-btn',
        interactions: const [
          PrototypeInteraction(
            id: 'open-dlg',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.overlay,
            targetNodeId: 'confirm-dialog',
            transition: PrototypeTransition.dissolve,
          ),
        ],
      );
      final dialogNode = _boxNode(
        id: 'confirm-dialog',
        visible: false,
        style: const StackiStyle(
          settingsAttributes: StackiSettingsAttributes(
            tag: 'dialog',
            htmlId: 'confirm-dlg',
            keepInHtml: true,
          ),
        ),
      );

      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [trigger, dialogNode],
      );

      expect(html, contains('<dialog id="confirm-dlg"'));
      expect(html, isNot(contains('hidden data-atelier-ix-id')));
      expect(html, contains('hidden>'));
      expect(
        html,
        isNot(contains('.atelier-ix-open {\n  display: block !important;')),
      );
      expect(html, contains('.atelier-ix-open {\n  opacity: 1;\n}'));
      expect(html, contains("overlay.removeAttribute('hidden');"));
      expect(html, contains("overlay.setAttribute('hidden', '');"));
      expect(html, contains('function clearTransition(target)'));
      expect(html, contains('bindAnimationEndCleanup'));
      expect(html, contains("addEventListener('animationend'"));
      expect(
        html,
        contains(
          "el.classList.remove('atelier-ix-hover');\n          clearTransition(el);",
        ),
      );
      expect(
        html,
        contains(
          "el.classList.remove('atelier-ix-press');\n          clearTransition(el);",
        ),
      );
    },
  );

  test(
    'generateAtelierPageHtmlCss emits zero motion/interaction bloat for disabled interactions or <2-keyframe tracks',
    () {
      final disabledNode = _boxNode(
        id: 'disabled-only',
        interactions: const [
          PrototypeInteraction(
            id: 'disabled-ix',
            trigger: PrototypeTrigger.tap,
            action: PrototypeAction.setState,
            stateId: 'active',
            enabled: false,
          ),
        ],
      );
      const singleKfTrack = NodeMotionTrack(
        nodeId: 'disabled-only',
        keyframes: [MotionKeyframe(timeSeconds: 0.0, dx: 12.0)],
      );

      final html = DevFrameworkCodegen.generateAtelierPageHtmlCss(
        nodes: [disabledNode],
        motionTracks: {'disabled-only': singleKfTrack},
      );

      expect(html, isNot(contains('atelier-ix-data')));
      expect(html, isNot(contains('data-atelier-ix-id')));
      expect(html, isNot(contains('atelier-motion-')));
      expect(html, isNot(contains('@keyframes atelier-kf-')));
      expect(html, isNot(contains('.atelier-ix-hidden')));
      expect(html, isNot(contains('<script')));
    },
  );
}
