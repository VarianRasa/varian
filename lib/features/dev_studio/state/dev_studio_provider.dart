import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/node.dart';
import '../data/dev_local_workspace_bridge.dart';
import '../domain/dev_assets_and_schemas.dart';
import '../domain/dev_layout_ir.dart';
import '../domain/dev_recursive_codegen.dart';
import '../domain/dev_studio_models.dart';
import '../domain/dev_token_exporter.dart';

/// Active right-rail tab inside Dev Studio.
enum DevStudioRailTab {
  inspect('Inspect'),
  build('Build'),
  tokens('Tokens'),
  handoff('Handoff'),
  audit('Audit');

  final String label;

  const DevStudioRailTab(this.label);
}

/// Resizable width of the Dev Studio right inspector rail (280..560 px).
final devStudioRailWidthProvider = StateProvider<double>((ref) => 336.0);

/// Active tab inside the Dev Studio right rail.
final devStudioActiveTabProvider = StateProvider<DevStudioRailTab>(
  (ref) => DevStudioRailTab.inspect,
);

/// Read-safe lock toggle inside Dev Studio. When true, accidental drag/move
/// mutations on the canvas are prevented while inspection stays interactive.
final devReadSafeLockProvider = StateProvider<bool>((ref) => false);

/// Whether Figma-style redline distance guides paint in Dev Studio mode.
final devRedlinesEnabledProvider = StateProvider<bool>((ref) => true);

/// Whether CSS Box Model (padding/content) overlay paints on selected nodes.
final devBoxModelOverlayProvider = StateProvider<bool>((ref) => true);

/// Whether numbered Focus/Tab Order badges paint on interactive nodes.
final devFocusOrderOverlayProvider = StateProvider<bool>((ref) => false);

/// Whether frame Dev Ready status pills paint above top-level frames.
final devStatusBadgesOverlayProvider = StateProvider<bool>((ref) => true);

/// Whether RTL preview simulation is toggled in Dev Studio.
final devRtlPreviewProvider = StateProvider<bool>((ref) => false);

/// Text scaling simulation factor (1.0, 1.25, 1.5, 2.0) in Dev Studio.
final devTextScalePreviewProvider = StateProvider<double>((ref) => 1.0);

/// Filter toggle in Handoff tab to show only Ready-for-Dev frames.
final devReadyOnlyFilterProvider = StateProvider<bool>((ref) => false);

/// Active codegen customization options (tokens, comments, Code Connect, units).
final devCodegenOptionsProvider = StateProvider<DevCodegenOptions>(
  (ref) => const DevCodegenOptions(),
);

/// Active token export format inside the Tokens tab.
final devTokenExportFormatProvider = StateProvider<DevTokenExportFormat>(
  (ref) => DevTokenExportFormat.css,
);

/// Active motion codegen library inside the Inspect tab.
final devMotionTargetProvider = StateProvider<DevMotionTarget>(
  (ref) => DevMotionTarget.css,
);

/// Active asset export code target inside the Handoff tab.
final devAssetCodeTargetProvider = StateProvider<DevAssetCodeTarget>(
  (ref) => DevAssetCodeTarget.svg,
);

/// Active diagram/table schema target inside the Build tab.
final devSchemaTargetProvider = StateProvider<DevSchemaTarget>(
  (ref) => DevSchemaTarget.sqlSupabase,
);

/// Active MCP client preset inside the Audit & MCP tab.
final devMcpClientPresetProvider = StateProvider<DevMcpClientPreset>(
  (ref) => DevMcpClientPreset.cursor,
);

/// Whether the embedded bottom Dev Workspace & Terminal drawer is open.
final devTerminalDrawerOpenProvider = StateProvider<bool>((ref) => false);

/// Linked local repository profile detected on Desktop.
final devLocalWorkspaceProfileProvider =
    StateProvider<DevLocalWorkspaceProfile?>((ref) => null);

/// Document-scoped Dev Studio metadata (statuses, annotations, Code Connect,
/// snapshots, mock payloads, checklists) synchronized with `CanvasDocument.metadata['devStudio']`.
final devStudioMetaProvider =
    StateNotifierProvider<DevStudioMetaNotifier, DevStudioDocumentMeta>(
      (ref) => DevStudioMetaNotifier(),
    );

class DevStudioMetaNotifier extends StateNotifier<DevStudioDocumentMeta> {
  DevStudioMetaNotifier() : super(DevStudioDocumentMeta.empty);

  void loadFromDocumentMetadata(Map<String, dynamic> documentMetadata) {
    state = DevStudioDocumentMeta.fromJson(documentMetadata['devStudio']);
  }

  void reset() => state = DevStudioDocumentMeta.empty;

  void setStatus(String nodeId, DevReadyStatus status) {
    final next = Map<String, DevReadyStatus>.from(state.nodeStatuses);
    if (status == DevReadyStatus.none) {
      next.remove(nodeId);
    } else {
      next[nodeId] = status;
    }
    state = state.copyWith(nodeStatuses: Map.unmodifiable(next));
  }

  void addAnnotation(DevSpecAnnotation annotation) {
    state = state.copyWith(
      annotations: List.unmodifiable([...state.annotations, annotation]),
    );
  }

  void toggleAnnotationResolved(String annotationId) {
    state = state.copyWith(
      annotations: List.unmodifiable([
        for (final item in state.annotations)
          item.id == annotationId
              ? item.copyWith(resolved: !item.resolved)
              : item,
      ]),
    );
  }

  void removeAnnotation(String annotationId) {
    state = state.copyWith(
      annotations: List.unmodifiable([
        for (final item in state.annotations)
          if (item.id != annotationId) item,
      ]),
    );
  }

  void upsertCodeConnect(DevCodeConnectMapping mapping) {
    final next = Map<String, DevCodeConnectMapping>.from(
      state.codeConnectMappings,
    );
    next[mapping.nodeOrComponentKey] = mapping;
    state = state.copyWith(codeConnectMappings: Map.unmodifiable(next));
  }

  void removeCodeConnect(String key) {
    if (!state.codeConnectMappings.containsKey(key)) return;
    final next = Map<String, DevCodeConnectMapping>.from(
      state.codeConnectMappings,
    )..remove(key);
    state = state.copyWith(codeConnectMappings: Map.unmodifiable(next));
  }

  void saveSnapshot(DevFrameSnapshot snapshot) {
    final next = Map<String, DevFrameSnapshot>.from(state.snapshots);
    next[snapshot.frameId] = snapshot;
    state = state.copyWith(snapshots: Map.unmodifiable(next));
  }

  void setMockPayload(String nodeId, String jsonText) {
    final next = Map<String, String>.from(state.mockJsonPayloads);
    if (jsonText.trim().isEmpty) {
      next.remove(nodeId);
    } else {
      next[nodeId] = jsonText;
    }
    state = state.copyWith(mockJsonPayloads: Map.unmodifiable(next));
  }

  void addChecklistItem(DevHandoffChecklistItem item) {
    state = state.copyWith(
      checklist: List.unmodifiable([...state.checklist, item]),
    );
  }

  void toggleChecklistItem(String itemId) {
    state = state.copyWith(
      checklist: List.unmodifiable([
        for (final item in state.checklist)
          item.id == itemId ? item.copyWith(done: !item.done) : item,
      ]),
    );
  }

  void removeChecklistItem(String itemId) {
    state = state.copyWith(
      checklist: List.unmodifiable([
        for (final item in state.checklist)
          if (item.id != itemId) item,
      ]),
    );
  }

  void setIssueReference(String nodeId, String issueRef) {
    final next = Map<String, String>.from(state.issueReferences);
    final cleaned = issueRef.trim();
    if (cleaned.isEmpty) {
      next.remove(nodeId);
    } else {
      next[nodeId] = cleaned;
    }
    state = state.copyWith(issueReferences: Map.unmodifiable(next));
  }

  /// Compares every [DevReadyStatus.readyForDev] node against its stored
  /// [DevFrameSnapshot] via [DevLayoutIrBuilder.diffAgainstSnapshot] and
  /// automatically flips diverged nodes to [DevReadyStatus.changedSinceHandoff].
  ///
  /// Returns the list of node IDs whose status was flipped.
  List<String> reconcileNodeSnapshots(
    List<CanvasNode> currentNodes, {
    DesignTokenSet? tokenSet,
  }) {
    if (state.nodeStatuses.isEmpty || state.snapshots.isEmpty) {
      return const [];
    }
    final nodesById = {for (final node in currentNodes) node.id: node};
    final nextStatuses = Map<String, DevReadyStatus>.from(state.nodeStatuses);
    final flipped = <String>[];

    for (final entry in state.nodeStatuses.entries) {
      if (entry.value != DevReadyStatus.readyForDev) continue;
      final nodeId = entry.key;
      final baseline = state.snapshots[nodeId];
      if (baseline == null) continue;

      final currentRoot = nodesById[nodeId];
      if (currentRoot == null) {
        nextStatuses[nodeId] = DevReadyStatus.changedSinceHandoff;
        flipped.add(nodeId);
        continue;
      }

      final diffs = DevLayoutIrBuilder.diffAgainstSnapshot(
        baseline: baseline,
        root: currentRoot,
        allNodes: currentNodes,
      );
      if (diffs.isNotEmpty) {
        nextStatuses[nodeId] = DevReadyStatus.changedSinceHandoff;
        flipped.add(nodeId);
        continue;
      }

      if (tokenSet != null) {
        final ir = DevLayoutIrBuilder.build(
          root: currentRoot,
          allNodes: currentNodes,
          designTokens: tokenSet,
          meta: state,
        );
        if (ir.backgroundTokenName != null && ir.backgroundColor != null) {
          final currentHex = DevLayoutIrBuilder.hexColor(ir.backgroundColor!);
          final baselineEntry = baseline.nodes
              .where((n) => n.id == nodeId)
              .firstOrNull;
          if (baselineEntry != null &&
              baselineEntry.fillHex.isNotEmpty &&
              baselineEntry.fillHex != currentHex) {
            nextStatuses[nodeId] = DevReadyStatus.changedSinceHandoff;
            flipped.add(nodeId);
          }
        }
      }
    }

    if (flipped.isNotEmpty) {
      state = state.copyWith(nodeStatuses: Map.unmodifiable(nextStatuses));
    }
    return List.unmodifiable(flipped);
  }
}
