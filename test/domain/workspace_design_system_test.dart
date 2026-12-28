import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/component_payload.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/document.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/workspace_design_system.dart';
import 'package:varian/features/canvas/state/workspace_studio_provider.dart';
import 'package:varian/features/components/domain/component_library.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 28, 8, 0, 0);

  group('WorkspaceBrandKit', () {
    test('starter brand kits match all WorkspaceDeckTheme entries', () {
      final starters = WorkspaceBrandKit.builtInStarterKits();
      expect(starters, hasLength(WorkspaceDeckTheme.values.length));

      for (final theme in WorkspaceDeckTheme.values) {
        final kit = WorkspaceBrandKit.starterById(theme.name);
        expect(kit, isNotNull, reason: 'Missing starter for ${theme.name}');
        expect(kit!.isBuiltInStarter, isTrue);
        expect(kit.name, theme.label);
        expect(kit.paletteArgb['background'], theme.backgroundArgb);
        expect(kit.paletteArgb['surface'], theme.surfaceArgb);
        expect(kit.paletteArgb['accent'], theme.accentArgb);
        expect(kit.paletteArgb['ink'], theme.inkArgb);
        expect(kit.paletteArgb['mutedInk'], theme.mutedInkArgb);

        final tokens = kit.toDesignTokens();
        final colorTokens = tokens
            .where((token) => token.type == DesignTokenType.color)
            .toList();
        expect(colorTokens, hasLength(5));
        expect(
          colorTokens.every(
            (token) =>
                token.collectionId == WorkspaceBrandKit.brandCollectionId,
          ),
          isTrue,
        );
        expect(
          tokens.any(
            (token) =>
                token.id == 'brand.font.display' &&
                token.type == DesignTokenType.fontFamily,
          ),
          isTrue,
        );
      }
    });

    test(
      'DurableAssetReference accepts private paths and rejects transient URLs',
      () {
        final valid = DurableAssetReference.tryParse(
          path: 'design-systems/550e8400-e29b-41d4-a716-446655440000/logo.svg',
          mimeType: 'image/svg+xml',
        );
        expect(valid, isNotNull);
        expect(DurableAssetReference.fromJson(valid!.toJson()), equals(valid));

        for (final unsafe in [
          'https://storage.example.test/object?token=signed',
          'https://cdn.example.test/logo.png',
          'data:image/png;base64,AAAA',
          'blob:https://app.example.test/123',
          'design-systems/550e8400-e29b-41d4-a716-446655440000/../secret.png',
          '/absolute/path/logo.png',
        ]) {
          expect(
            DurableAssetReference.tryParse(path: unsafe),
            isNull,
            reason: 'Should reject $unsafe',
          );
        }
      },
    );

    test('round-trips WorkspaceBrandKit JSON with logo refs', () {
      final kit = WorkspaceBrandKit(
        id: 'kit-acme',
        name: 'Acme Brand',
        paletteArgb: const {'background': 0xFF101828, 'accent': 0xFF7F56D9},
        displayFont: 'Plus Jakarta Sans',
        bodyFont: 'Inter',
        monoFont: 'Fira Code',
        logoAssetRefs: const {
          'mark': DurableAssetReference(
            path:
                'design-systems/550e8400-e29b-41d4-a716-446655440000/logos/mark.png',
            mimeType: 'image/png',
          ),
        },
        updatedAt: t0,
      );

      final roundTripped = WorkspaceBrandKit.fromJson(kit.toJson());
      expect(roundTripped, equals(kit));
    });
  });

  group('DesignSystemPullPlanner.planTokenPull', () {
    test(
      'preserves local overrides unless resetLocalOverrides is true and enforces subscription order',
      () {
        final currentTokens = DesignTokenSet(
          version: 1,
          modes: const ['base'],
          entries: {
            'color.primary': DesignToken(
              id: 'color.primary',
              name: 'color.primary',
              type: DesignTokenType.color,
              value: '#111111',
              updatedAt: t0,
            ),
            'color.surface': DesignToken(
              id: 'color.surface',
              name: 'color.surface',
              type: DesignTokenType.color,
              value: '#222222',
              updatedAt: t0,
            ),
            'local.only': DesignToken(
              id: 'local.only',
              name: 'local.only',
              type: DesignTokenType.size,
              value: 16,
              unit: 'px',
              updatedAt: t0,
            ),
          },
        );

        final primaryLibrary = WorkspaceDesignSystem(
          id: 'ds-primary',
          ownerId: 'user-1',
          name: 'Core System',
          version: 2,
          tokens: DesignTokenSet(
            modes: const ['base', 'dark'],
            collections: const [
              DesignTokenCollection(
                id: 'semantic',
                name: 'Semantic',
                modes: ['base', 'dark'],
              ),
            ],
            entries: {
              'color.primary': DesignToken(
                id: 'color.primary',
                name: 'color.primary',
                type: DesignTokenType.color,
                value: '#FF0000',
                collectionId: 'semantic',
                updatedAt: t0,
              ),
              'color.surface': DesignToken(
                id: 'color.surface',
                name: 'color.surface',
                type: DesignTokenType.color,
                value: '#F8FAFC',
                collectionId: 'semantic',
                updatedAt: t0,
              ),
              'shared.accent.a': DesignToken(
                id: 'shared.accent.a',
                name: 'Accent',
                type: DesignTokenType.color,
                value: '#38BDF8',
                updatedAt: t0,
              ),
            },
          ),
          updatedAt: t0,
        );

        final secondaryLibrary = WorkspaceDesignSystem(
          id: 'ds-secondary',
          ownerId: 'user-1',
          name: 'Campaign Overrides',
          version: 3,
          tokens: DesignTokenSet(
            entries: {
              // Same ID as primaryLibrary -> primaryLibrary (earlier in list) wins.
              'color.surface': DesignToken(
                id: 'color.surface',
                name: 'color.surface',
                type: DesignTokenType.color,
                value: '#000000',
                updatedAt: t0,
              ),
              // Different ID, same name as primaryLibrary -> primaryLibrary wins.
              'shared.accent.b': DesignToken(
                id: 'shared.accent.b',
                name: 'accent',
                type: DesignTokenType.color,
                value: '#00FF00',
                updatedAt: t0,
              ),
              // Unique token from secondary library -> included.
              'campaign.banner': DesignToken(
                id: 'campaign.banner',
                name: 'campaign.banner',
                type: DesignTokenType.color,
                value: '#F97316',
                updatedAt: t0,
              ),
            },
          ),
          updatedAt: t0,
        );

        final preserved = DesignSystemPullPlanner.planTokenPull(
          currentTokens: currentTokens,
          subscribedSystems: [primaryLibrary, secondaryLibrary],
          locallyOverriddenTokenIds: const {'color.primary'},
          resetLocalOverrides: false,
        );

        expect(preserved.preservedOverrideTokenIds, equals({'color.primary'}));
        expect(preserved.resetOverrideTokenIds, isEmpty);
        expect(preserved.mergedTokens['color.primary']?.value, '#111111');
        expect(preserved.mergedTokens['color.surface']?.value, '#F8FAFC');
        expect(preserved.mergedTokens['shared.accent.a']?.value, '#38BDF8');
        expect(preserved.mergedTokens['shared.accent.b'], isNull);
        expect(preserved.mergedTokens['campaign.banner']?.value, '#F97316');
        expect(preserved.mergedTokens['local.only']?.value, 16);
        expect(preserved.mergedTokens.modes, containsAll(['base', 'dark']));
        expect(
          preserved.mergedTokens.collections.any((c) => c.id == 'semantic'),
          isTrue,
        );

        // With resetLocalOverrides == true, color.primary resets to library value.
        final reset = DesignSystemPullPlanner.planTokenPull(
          currentTokens: currentTokens,
          subscribedSystems: [primaryLibrary, secondaryLibrary],
          locallyOverriddenTokenIds: const {'color.primary'},
          resetLocalOverrides: true,
        );

        expect(reset.preservedOverrideTokenIds, isEmpty);
        expect(reset.resetOverrideTokenIds, equals({'color.primary'}));
        expect(reset.mergedTokens['color.primary']?.value, '#FF0000');
      },
    );
  });

  group('DesignSystemPullPlanner.buildCachedMasterAndInstance', () {
    test('attaches ComponentLibrarySourceRef and round-trips through JSON', () {
      final masterNode = CanvasNode(
        id: 'source-master-1',
        type: NodeType.component,
        x: 0,
        y: 0,
        width: 220,
        height: 64,
        name: 'Primary Button',
        payload: ComponentPayload(
          masterComponentId: 'btn-primary',
          componentName: 'Primary Button',
          description: 'Shared CTA button',
          isMaster: true,
          properties: const [
            ComponentProperty(
              id: 'label',
              name: 'Label',
              type: ComponentPropType.text,
              defaultValue: 'Continue',
            ),
          ],
          propertyValues: const {'label': 'Continue'},
          templateChildren: [
            CanvasNode(
              id: 'btn-text',
              type: NodeType.text,
              x: 16,
              y: 20,
              width: 120,
              height: 24,
              payload: TextPayload(text: 'Continue'),
            ),
          ],
        ),
      );

      final system = WorkspaceDesignSystem(
        id: '550e8400-e29b-41d4-a716-446655440000',
        ownerId: 'user-1',
        name: 'Design System v4',
        version: 4,
        components: ComponentLibrary.discover([masterNode]),
        componentMasterSubtrees: {
          'btn-primary': [masterNode],
        },
        updatedAt: t0,
      );

      var counter = 0;
      final insertion = DesignSystemPullPlanner.buildCachedMasterAndInstance(
        system: system,
        componentId: 'btn-primary',
        position: const Offset(120, 240),
        idFactory: () => 'gen-${counter++}',
      );

      final expectedRef = const ComponentLibrarySourceRef(
        designSystemId: '550e8400-e29b-41d4-a716-446655440000',
        componentId: 'btn-primary',
        syncedVersion: 4,
      );

      final masterPayload = insertion.cachedMaster.payload as ComponentPayload;
      final instancePayload = insertion.instance.payload as ComponentPayload;

      expect(insertion.sourceRef, equals(expectedRef));
      expect(masterPayload.isMaster, isTrue);
      expect(masterPayload.librarySourceRef, equals(expectedRef));
      expect(instancePayload.isMaster, isFalse);
      expect(instancePayload.librarySourceRef, equals(expectedRef));
      expect(insertion.instance.x, 120);
      expect(insertion.instance.y, 240);

      // JSON + persistence round-trip preserves librarySourceRef.
      final decodedMaster = CanvasNode.fromJson(
        insertion.cachedMaster.toPersistenceJson(),
      );
      final decodedInstance = CanvasNode.fromJson(
        insertion.instance.toPersistenceJson(),
      );
      expect(
        (decodedMaster.payload as ComponentPayload).librarySourceRef,
        equals(expectedRef),
      );
      expect(
        (decodedInstance.payload as ComponentPayload).librarySourceRef,
        equals(expectedRef),
      );

      // Legacy ComponentPayload JSON without librarySourceRef still parses.
      final legacyJson = Map<String, dynamic>.from(instancePayload.toJson())
        ..remove('librarySourceRef');
      final legacyPayload = ComponentPayload.fromJson(legacyJson);
      expect(legacyPayload.librarySourceRef, isNull);
    });
  });

  group('WorkspaceDesignSystem & DesignSystemSubscription persistence', () {
    test(
      'subscription metadata survives CanvasDocument durable persistence',
      () {
        final sub = DesignSystemSubscription(
          designSystemId: '550e8400-e29b-41d4-a716-446655440000',
          name: 'Core DS',
          syncedVersion: 3,
          syncedAt: t0,
        );

        final doc = CanvasDocument(
          projectId: 'proj-1',
          updatedAt: t0,
          metadata: {
            DesignSystemSubscription.metadataKey:
                DesignSystemSubscription.toMetadataEntry([sub]),
          },
        );

        final persisted = CanvasDocument.fromJson(doc.toPersistenceJson());
        final restored = DesignSystemSubscription.listFromDocumentMetadata(
          persisted.metadata,
        );
        expect(restored, equals([sub]));
      },
    );

    test('round-trips WorkspaceDesignSystem from Supabase row format', () {
      final system = WorkspaceDesignSystem(
        id: '550e8400-e29b-41d4-a716-446655440000',
        ownerId: 'user-owner',
        sourceProjectId: 'proj-source',
        name: 'Acme UI',
        version: 2,
        brandKits: [
          WorkspaceBrandKit.fromDeckTheme(WorkspaceDeckTheme.emerald),
        ],
        activeBrandKitId: 'starter.emerald',
        updatedAt: t0,
      );

      final row = <String, dynamic>{
        'id': system.id,
        'owner_id': system.ownerId,
        'source_project_id': system.sourceProjectId,
        'name': system.name,
        'version': system.version,
        'payload_json': system.toPayloadJson(),
        'updated_at': system.updatedAt.toIso8601String(),
      };

      final decoded = WorkspaceDesignSystem.fromSupabaseRow(row);
      expect(decoded.id, system.id);
      expect(decoded.ownerId, system.ownerId);
      expect(decoded.sourceProjectId, system.sourceProjectId);
      expect(decoded.name, system.name);
      expect(decoded.version, 2);
      expect(decoded.activeBrandKit?.id, 'starter.emerald');
      expect(decoded.effectiveTokens()['brand.color.accent']?.value, '#34D399');
    });
  });
}
