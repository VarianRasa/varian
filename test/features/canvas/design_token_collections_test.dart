import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/presentation/widgets/design_token_manager_dialog.dart';
import 'package:varian/features/canvas/presentation/widgets/stacki_style_panel2.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';

import '../../test_app.dart';

void main() {
  group('DesignToken typed units and collections', () {
    test('cssValue formats size, percentage, and fontFamily tokens', () {
      final sizePx = DesignToken(
        id: 'space.md',
        name: 'Space MD',
        type: DesignTokenType.size,
        value: 16,
        unit: 'px',
        modeValues: const {'compact': 8},
        updatedAt: DateTime.utc(2026),
      );
      expect(sizePx.cssValue(), '16px');
      expect(sizePx.cssValue('compact'), '8px');

      final sizeWithUnitInString = DesignToken(
        id: 'space.fluid',
        name: 'Fluid',
        type: DesignTokenType.size,
        value: '2rem',
        unit: 'px',
        updatedAt: DateTime.utc(2026),
      );
      expect(sizeWithUnitInString.cssValue(), '2rem');

      final pctDefault = DesignToken(
        id: 'width.half',
        name: 'Half Width',
        type: DesignTokenType.percentage,
        value: 50,
        updatedAt: DateTime.utc(2026),
      );
      expect(pctDefault.cssValue(), '50%');

      final font = DesignToken(
        id: 'font.sans',
        name: 'Sans',
        type: DesignTokenType.fontFamily,
        value: 'Inter, system-ui, sans-serif',
        updatedAt: DateTime.utc(2026),
      );
      expect(font.cssValue(), 'Inter, system-ui, sans-serif');
    });

    test(
      'DesignToken, DesignTokenCollection, and DesignTokenSet JSON round-trip',
      () {
        final col = const DesignTokenCollection(
          id: 'spacing',
          name: 'Spacing',
          order: 1,
          modes: ['base', 'compact'],
          breakpointModes: {'medium': 'compact', 'small': 'compact'},
        );
        final token = DesignToken(
          id: 'space.lg',
          name: 'Large Space',
          type: DesignTokenType.size,
          value: 2,
          unit: 'rem',
          collectionId: 'spacing',
          modeValues: const {'compact': 1.25},
          updatedAt: DateTime.utc(2026, 12, 14),
        );
        const project = StackiProjectConfig(
          stylesheetVariables: {'--brand': '#3366FF'},
        );
        final set = DesignTokenSet(
          version: 3,
          modes: const ['base', 'compact'],
          entries: {token.id: token},
          collections: [col],
          activeMode: 'compact',
          stackiProject: project,
        );

        final restored = DesignTokenSet.fromJson(set.toJson());
        expect(restored.version, 3);
        expect(restored.activeMode, 'compact');
        expect(restored.collections, [col]);
        expect(restored.stackiProject, project);
        expect(restored['space.lg']?.type, DesignTokenType.size);
        expect(restored['space.lg']?.unit, 'rem');
        expect(restored['space.lg']?.collectionId, 'spacing');
        expect(restored['space.lg']?.cssValue('compact'), '1.25rem');

        // Backward compatibility: legacy token omits unit/collectionId.
        final legacy = DesignToken.fromJson({
          'id': 'legacy.color',
          'name': 'Legacy',
          'type': 'color',
          'value': '#000000',
        });
        expect(legacy.unit, isNull);
        expect(legacy.collectionId, 'default');
        expect(legacy.toJson().containsKey('unit'), isFalse);
        expect(legacy.toJson().containsKey('collectionId'), isFalse);
      },
    );

    test(
      'DesignTokenSet upsert/remove/withStackiProject and notifier preserve state',
      () {
        const project = StackiProjectConfig(
          stylesheetVariables: {'--surface': '#ffffff'},
          selectorKeepList: ['.hero'],
        );
        const colA = DesignTokenCollection(
          id: 'theme',
          name: 'Theme',
          order: 0,
          modes: ['base', 'dark'],
        );
        const colB = DesignTokenCollection(
          id: 'spacing',
          name: 'Spacing',
          order: 1,
          modes: ['base', 'compact'],
        );

        final notifier = DesignTokenSetNotifier();
        notifier.setSet(
          const DesignTokenSet(
            modes: ['base', 'dark', 'compact'],
            stackiProject: project,
          ),
        );
        notifier.upsertCollection(colA);
        notifier.upsertCollection(colB);
        notifier.setActiveMode('dark');
        notifier.upsert(
          DesignToken(
            id: 'space.sm',
            name: 'Small Space',
            type: DesignTokenType.size,
            value: 8,
            unit: 'px',
            collectionId: 'spacing',
            updatedAt: DateTime.utc(2026),
          ),
        );

        expect(notifier.state.stackiProject, project);
        expect(notifier.state.activeMode, 'dark');
        expect(notifier.state.collections, [colA, colB]);

        notifier.reorderCollections(['spacing', 'theme']);
        expect(notifier.state.collections.map((c) => c.id), [
          'spacing',
          'theme',
        ]);
        expect(notifier.state.collections.first.order, 0);
        expect(notifier.state.collections.last.order, 1);

        notifier.removeCollection('spacing');
        expect(notifier.state.collections.map((c) => c.id), ['theme']);
        expect(notifier.state['space.sm']?.collectionId, 'default');
        expect(notifier.state.stackiProject, project);
      },
    );

    test(
      'StackiStyle.variableModeOverrides round-trips, sanitizes, and merges',
      () {
        const style = StackiStyle(
          selectorCss: '.card',
          variableModeOverrides: {'theme': 'dark', 'spacing': 'compact'},
        );
        final json = style.toJson();
        expect(json['variableModeOverrides'], {
          'theme': 'dark',
          'spacing': 'compact',
        });
        final restored = StackiStyle.fromJson(json);
        expect(restored.variableModeOverrides, style.variableModeOverrides);
        expect(restored, style);

        // Empty overrides omit key from JSON.
        expect(
          const StackiStyle().toJson().containsKey('variableModeOverrides'),
          isFalse,
        );

        // Malicious keys/values are dropped at restore.
        final sanitized = StackiStyle.fromJson({
          'variableModeOverrides': {
            'theme': 'dark',
            'bad;key': 'dark',
            'spacing': 'compact"<>',
          },
        });
        expect(sanitized.variableModeOverrides, {'theme': 'dark'});

        // applyClassChanges propagates variableModeOverrides changes.
        const target = StackiStyle(selectorCss: '.other', marginTop: 12);
        final merged = target.applyClassChanges(StackiStyle.empty, style);
        expect(merged.variableModeOverrides, {
          'theme': 'dark',
          'spacing': 'compact',
        });
      },
    );
  });

  group('DesignTokenManagerDialog collections and typed units', () {
    testWidgets(
      'preserves stackiProject on save/delete and creates collections with size units',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 768);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const initialProject = StackiProjectConfig(
          stylesheetVariables: {'--keep-me': '#123456'},
          selectorKeepList: ['.pinned'],
        );
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container
            .read(designTokenSetProvider.notifier)
            .setSet(
              DesignTokenSet(
                version: 1,
                modes: const ['base', 'compact'],
                activeMode: 'compact',
                stackiProject: initialProject,
                entries: {
                  'existing': DesignToken(
                    id: 'existing',
                    name: 'Existing',
                    type: DesignTokenType.color,
                    value: '#000000',
                    updatedAt: DateTime.utc(2026),
                  ),
                },
              ),
            );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: testApp(const DesignTokenManagerDialog()),
          ),
        );
        await tester.pumpAndSettle();

        // Delete existing token -> stackiProject and activeMode stay intact.
        await tester.tap(find.byTooltip('Delete token Existing'));
        await tester.pumpAndSettle();
        expect(container.read(designTokenSetProvider).entries, isEmpty);
        expect(
          container.read(designTokenSetProvider).stackiProject,
          initialProject,
        );
        expect(container.read(designTokenSetProvider).activeMode, 'compact');

        // Create a collection via "+ Collection".
        await tester.tap(find.byKey(const ValueKey('token-collection-add')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('token-collection-name-input')),
          'Spacing',
        );
        await tester.enterText(
          find.byKey(const ValueKey('token-collection-modes-input')),
          'base, compact',
        );
        await tester.tap(
          find.byKey(const ValueKey('token-collection-create-confirm')),
        );
        await tester.pumpAndSettle();

        expect(
          container.read(designTokenSetProvider).collections,
          hasLength(1),
        );
        expect(
          container.read(designTokenSetProvider).collections.single.id,
          'spacing',
        );

        // Bind medium breakpoint to compact mode.
        final bpModeSelect = find.byKey(
          const ValueKey('token-collection-bp-mode-select'),
        );
        await tester.ensureVisible(bpModeSelect);
        await tester.tap(bpModeSelect);
        await tester.pumpAndSettle();
        await tester.tap(find.text('compact').last);
        await tester.pumpAndSettle();
        expect(
          container
              .read(designTokenSetProvider)
              .collections
              .single
              .breakpointModes['medium'],
          'compact',
        );

        // Create a size token with rem unit inside the new collection.
        await tester.enterText(
          find.byKey(const ValueKey('token-id')),
          'space.section',
        );
        await tester.enterText(
          find.byKey(const ValueKey('token-name')),
          'Section Gap',
        );
        final typeSelect = find.byKey(const ValueKey('token-type-select'));
        await tester.ensureVisible(typeSelect);
        await tester.tap(typeSelect);
        await tester.pumpAndSettle();
        await tester.tap(find.text('size').last);
        await tester.pumpAndSettle();

        final unitSelect = find.byKey(const ValueKey('token-unit-select'));
        await tester.ensureVisible(unitSelect);
        await tester.tap(unitSelect);
        await tester.pumpAndSettle();
        await tester.tap(find.text('rem').last);
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const ValueKey('token-value')), '3');
        final saveBtn = find.byKey(const ValueKey('save-token'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        final savedSet = container.read(designTokenSetProvider);
        expect(savedSet.stackiProject, initialProject);
        expect(savedSet.collections, hasLength(1));
        expect(savedSet.activeMode, 'compact');
        final savedToken = savedSet['space.section'];
        expect(savedToken, isNotNull);
        expect(savedToken!.type, DesignTokenType.size);
        expect(savedToken.unit, 'rem');
        expect(savedToken.collectionId, 'spacing');
        expect(savedToken.cssValue(), '3rem');
        expect(find.byTooltip('space.section / 3rem'), findsOneWidget);
      },
    );
  });

  group('StackiStylePanel2 variable mode controls', () {
    testWidgets(
      'switches active mode and applies per-selector variableModeOverrides',
      (tester) async {
        final node = CanvasNode(
          id: 'card-1',
          type: NodeType.frame,
          name: 'Card',
          x: 0,
          y: 0,
          width: 320,
          height: 200,
          payload: FramePayload(
            name: 'Card',
            stackiStyle: const StackiStyle(selectorCss: '.card'),
          ),
        );
        final container = ProviderContainer(
          overrides: [
            documentNodesProvider.overrideWith(
              (ref) => DocumentNodesNotifier(ref, initialNodes: [node]),
            ),
          ],
        );
        addTearDown(container.dispose);

        container
            .read(designTokenSetProvider.notifier)
            .setSet(
              DesignTokenSet(
                modes: const ['base', 'dark'],
                collections: const [
                  DesignTokenCollection(
                    id: 'theme',
                    name: 'Theme',
                    modes: ['base', 'dark'],
                  ),
                ],
                entries: {
                  'surface': DesignToken(
                    id: 'surface',
                    name: 'Surface',
                    type: DesignTokenType.color,
                    value: '#ffffff',
                    modeValues: const {'dark': '#111111'},
                    collectionId: 'theme',
                    updatedAt: DateTime.utc(2026),
                  ),
                },
              ),
            );

        await tester.pumpWidget(
          testApp(
            UncontrolledProviderScope(
              container: container,
              child: StackiStylePanel2(selectedNode: node),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final activeModeSelect = find.byKey(
          const ValueKey('stacki-active-variable-mode'),
        );
        await tester.ensureVisible(activeModeSelect);
        await tester.tap(activeModeSelect);
        await tester.pumpAndSettle();
        await tester.tap(find.text('dark').last);
        await tester.pumpAndSettle();
        expect(container.read(designTokenSetProvider).activeMode, 'dark');

        final overrideSelect = find.byKey(
          const ValueKey('stacki-selector-mode-override'),
        );
        await tester.ensureVisible(overrideSelect);
        await tester.tap(overrideSelect);
        await tester.pumpAndSettle();
        await tester.tap(find.text('dark').last);
        await tester.pumpAndSettle();

        final apply = find.byKey(const ValueKey('stacki2-review-apply'));
        await tester.ensureVisible(apply);
        await tester.tap(apply);
        await tester.pumpAndSettle();

        final updated = container.read(documentNodesProvider).single;
        expect(
          updated.payload.effectiveStackiStyle.variableModeOverrides,
          const {'theme': 'dark'},
        );
      },
    );
  });
}
