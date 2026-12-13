import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/stacki_style.dart';

/// Ephemeral Stacki style preview (live-rule analogue).
///
/// While a style edit is pending review in `StackiStylePanel2`, the
/// *next* style is published here so the canvas can paint/layout it
/// transiently before Apply — the same feedback Stacki's instant
/// live-rule gives, without weakening Varian's review-before-write
/// commit discipline. The entry is cleared on Apply/Cancel/selection
/// change, and the surface falls back to the committed store.
///
/// Keyed by node id; at most one node previews at a time (the panel
/// edits a single selection), so the map holds 0 or 1 entries in
/// practice. Value equality on [StackiStyle] lets the surface skip
/// rebuilds when the preview did not change.
final class StackiPreviewStyle {
  final String nodeId;
  final StackiStyle style;

  const StackiPreviewStyle({required this.nodeId, required this.style});

  @override
  bool operator ==(Object other) =>
      other is StackiPreviewStyle &&
      other.nodeId == nodeId &&
      other.style == style;

  @override
  int get hashCode => Object.hash(nodeId, style);
}

/// The pending (unreviewed) Stacki style preview, or null when no
/// edit is in flight. Written by the panel on every pending change;
/// read by the canvas surface (paint + ephemeral layout) and by
/// [NodePainter] indirectly through the surface's effective style.
final stackiPreviewStyleProvider = StateProvider<StackiPreviewStyle?>(
  (ref) => null,
);

/// Active breakpoint-context width (px) for scoped style resolution.
///
/// Mirrors Stacki's follow-canvas pin: the canvas width picks the
/// breakpoint context. Defaults to 1440 (the `large` context is
/// active) — a desktop-first default matching the panel's live
/// baseline. The canvas chrome (batch 6) will drive this from the
/// device frame width; until then it is a plain provider any host
/// can set.
final stackiContextWidthProvider = StateProvider<double>((ref) => 1440);

/// Active pseudo-state for scoped style resolution (hover/focus/
/// active). Resting by default; host gestures (canvas hover) set it.
final stackiPseudoStateProvider = StateProvider<StackiPseudoState>(
  (ref) => StackiPseudoState.none,
);

/// Atelier Canvas Settings view preference: draw subtle 1px element
/// boundary hairlines for visible nodes (on by default).
final atelierShowEdgesProvider = StateProvider<bool>((ref) => true);

/// Atelier Canvas Settings view preference: show the dashed placeholder
/// cue inside empty `main` / `section` containers (on by default).
final atelierShowEmptyElementsProvider = StateProvider<bool>((ref) => true);

/// Atelier Canvas Settings view preference: wireframe X-ray overlay over
/// every visible node (outer bounds + inner padding box).
final atelierXrayModeProvider = StateProvider<bool>((ref) => false);

/// Atelier Canvas Settings view preference: paint margin and padding
/// spacing bands for all selected nodes.
final atelierShowSpacingOverlayProvider = StateProvider<bool>((ref) => false);

/// Atelier Canvas Settings view preference: ephemeral text zoom preview
/// multiplier (`1.0`, `1.25`, `1.5`) without mutating document nodes.
final atelierTextZoomScaleProvider = StateProvider<double>((ref) => 1.0);

/// Node currently hovered on the Atelier canvas, driving live `:hover`
/// pseudo-state resolution and spacing overlays.
final atelierHoveredNodeIdProvider = StateProvider<String?>((ref) => null);

/// Node currently pressed on the Atelier canvas, driving live `:active`
/// pseudo-state resolution until pointer up or cancel.
final atelierPressedNodeIdProvider = StateProvider<String?>((ref) => null);

/// Column-guide overlay visibility (Stacki `Column guide` switch /
/// Shift+G). Ephemeral chrome state — the guide *parameters* live on
/// the frame's [FrameLayoutGuide]; this only toggles their paint in
/// Stacki mode.
final stackiGuidesVisibleProvider = StateProvider<bool>((ref) => false);

/// Navigator (Stacki left structure tree) visibility in Stacki mode.
/// Selecting a row single-selects the node, mirroring Stacki's
/// Navigator `single-selection` semantics.
final stackiNavigatorVisibleProvider = StateProvider<bool>((ref) => false);

/// Active Stacki panel tab (0 = Style, 1 = Settings), driven by the
/// bare S/D shortcuts in Stacki mode and kept in sync by the panel's
/// tab bar. The panel listens and mirrors changes into its state.
final stackiPanelTabProvider = StateProvider<int>((ref) => 0);

/// Interact-with-canvas switch (batch 9): defaults to true so
/// Atelier opens interactive and ready to build; when off, the canvas
/// stays in inspect/pan mode (surface gates creation/drag tools).
/// Ephemeral chrome state.
final stackiInteractModeProvider = StateProvider<bool>((ref) => true);

/// Hide-global-selectors filter (Stacki Base section, batch 9):
/// hides context layers that declare a global selector from the
/// panel's effective view. Ephemeral UI state.
final stackiHideGlobalSelectorsProvider = StateProvider<bool>((ref) => false);

/// Hide-inherited-styles filter (Stacki Base section, batch 9):
/// hides values inherited from non-base context layers when the
/// active context is the base. Ephemeral UI state.
final stackiHideInheritedStylesProvider = StateProvider<bool>((ref) => false);

/// Gap-linked switch (Stacki Gap rows, batch 9 completion): when
/// on, editing the unified Gap mirrors into `gridGapX`/`gridGapY`
/// (per-axis fields stay null, following the unified value); when
/// off, the per-axis rows edit independently. Ephemeral UI state —
/// the persisted truth is `gridGap`/`gridGapX`/`gridGapY` on the
/// style itself.
final stackiGapLinkedProvider = StateProvider<bool>((ref) => true);

/// Multi-frame mode (Stacki `Multi-frame`, batch 9 completion): when
/// on, every visible frame paints its device outline + width grip —
/// but only the *primary* framed node (selection chain / first
/// frame) drives the device controls, Fit, and context-width pin.
/// Ephemeral chrome state; the frames themselves are canvas nodes.
final stackiMultiFrameProvider = StateProvider<bool>((ref) => false);

/// Narrow-screen Stacki panel sheet visibility (batch 9 completion):
/// below the 720px editor-width threshold the 322px rail is
/// unmounted; the panel instead lives in the compact bottom-sheet
/// surface (same shared `_panelController` boolean as Layers /
/// Workspace / AI, so `_closeCompactPanels` and the scrim tap close
/// it). Open-state only — panel-internal state (`_pendingPlan`,
/// `_tab`, `_context`, scroll) survives rail ↔ sheet transitions
/// because the sheet host reuses ONE `StackiStylePanel2` instance
/// keyed by a stable GlobalKey + `KeepAlive` semantics (see
/// canvas_editor_surface `_buildStackiPanelSheetHost` / rail).
/// Ephemeral chrome state.
final stackiPanelSheetOpenProvider = StateProvider<bool>((ref) => false);

/// Panel section focus request (Stacki Shift+click on canvas,
/// batch 9 completion): a shift-click on a canvas node sets this to
/// the panel section to reveal (`'Position'`, `'Typography'`, ...);
/// the panel watcher scrolls that section into view and expands it.
/// Monotonic sequence so repeated clicks on the same section still
/// re-trigger. null = no pending request.
final class StackiSectionFocus {
  final String sectionKey;
  final int seq;

  const StackiSectionFocus(this.sectionKey, this.seq);

  @override
  bool operator ==(Object other) =>
      other is StackiSectionFocus &&
      other.sectionKey == sectionKey &&
      other.seq == seq;

  @override
  int get hashCode => Object.hash(sectionKey, seq);
}

final stackiSectionFocusProvider = StateProvider<StackiSectionFocus?>(
  (ref) => null,
);

/// Resolves a node's effective style at the active context: stored
/// style overlaid by matching breakpoint/pseudo overrides.
/// [contextWidth] defaults to the provider value when omitted at
/// call sites that cannot read Riverpod (painters, engine); those
/// callers pass the width explicitly.
StackiStyle effectiveAtNode(
  StackiStyle style, {
  required double contextWidth,
  StackiPseudoState pseudo = StackiPseudoState.none,
}) => style.effectiveAt(width: contextWidth, pseudo: pseudo);

/// Dock panels for the Atelier studio (merge plan, batch 2): follower
/// panels that appear above the bottom toolbar when a feature button
/// is tapped. At most one is open at a time; `null` means none. The
/// toolbar renders the open panel inside its existing
/// `CompositedTransformFollower` stack, and the surface's Escape
/// handler closes it before clearing the selection.
enum AtelierPanel {
  /// Element insert palette.
  insert('Insert element'),

  /// Project documents + frames/pages list.
  pages('Pages'),

  /// Component masters list + create/open-library.
  components('Components'),

  /// Project selector registry (keep-list pins, usage counts).
  selectors('Selectors'),

  /// Document assets + asset library.
  assets('Assets'),

  /// Prototype interactions for the current selection.
  interactions('Interactions'),

  /// AI panel / inert code-block insert / custom attributes.
  codeAttributes('Code & attributes'),

  /// Project design-system configuration (stylesheet vars, breakpoints,
  /// selector keep-list, canvas chrome toggles).
  projectSettings('Project settings'),

  /// Page audit findings (orphan selectors, unused tokens, …).
  audit('Audit'),

  /// Keyboard shortcuts + onboarding links.
  help('Help & shortcuts');

  /// User-facing panel title (own naming; no borrowed product names).
  final String label;

  const AtelierPanel(this.label);
}

/// Currently open Atelier dock panel, or null. Written by the toolbar
/// feature buttons and by panel cross-links (e.g. the Insert footer);
/// read by the toolbar follower stack. Cleared on studio switch,
/// tool activation, and compact-panel coverage.
final atelierPanelProvider = StateProvider<AtelierPanel?>((ref) => null);

/// Mediated insert request (merge plan, batch 3): the Insert palette's
/// tile tap publishes a request here; the canvas surface is the ONLY
/// consumer — it computes the viewport-centre world position, re-vetoes
/// the inspect/collaboration gates at consume time, and routes through
/// its existing empty-context dispatch. The toolbar never owns a
/// world position and never calls the surface's private dispatch.
/// The Int payload is a monotonic sequence so repeated identical
/// requests still trigger consumption.
final class AtelierInsertRequest {
  final String actionName;
  final int seq;

  const AtelierInsertRequest(this.actionName, this.seq);

  @override
  bool operator ==(Object other) =>
      other is AtelierInsertRequest &&
      other.actionName == actionName &&
      other.seq == seq;

  @override
  int get hashCode => Object.hash(actionName, seq);
}

final atelierInsertRequestProvider = StateProvider<AtelierInsertRequest?>(
  (ref) => null,
);

/// Mediated component-master spawn request (merge plan, batch 4):
/// the Components panel publishes a master id; the surface consumes
/// it with the same consume-time vetoes as insert requests, spawns an
/// instance via `ComponentInstanceFactory`, and selects it. Payload
/// is `(masterId, seq)` so repeats still trigger.
final class AtelierComponentSpawnRequest {
  final String masterId;
  final int seq;

  const AtelierComponentSpawnRequest(this.masterId, this.seq);

  @override
  bool operator ==(Object other) =>
      other is AtelierComponentSpawnRequest &&
      other.masterId == masterId &&
      other.seq == seq;

  @override
  int get hashCode => Object.hash(masterId, seq);
}

final atelierComponentSpawnRequestProvider =
    StateProvider<AtelierComponentSpawnRequest?>((ref) => null);

/// Mediated asset-insert request (merge plan, batch 5): the Assets
/// follower publishes a request here naming a catalog item (or a
/// document-asset id for the This-document tab); the surface is the
/// ONLY consumer — it re-vetoes the inspect/collaboration gates,
/// runs the existing spawn+BIND sequence (`insertAssetLibraryItem`
/// for catalog items; manifest-clone insert for document assets),
/// and selects the created node. The Int payload is a monotonic
/// sequence so repeats still trigger consumption.
final class AtelierAssetInsertRequest {
  /// Catalog item id (Library tab) or manifest entry id (document tab).
  final String itemId;

  /// True when [itemId] names a manifest entry (This-document tab).
  final bool fromDocument;

  final int seq;

  const AtelierAssetInsertRequest(this.itemId, this.fromDocument, this.seq);

  @override
  bool operator ==(Object other) =>
      other is AtelierAssetInsertRequest &&
      other.itemId == itemId &&
      other.fromDocument == fromDocument &&
      other.seq == seq;

  @override
  int get hashCode => Object.hash(itemId, fromDocument, seq);
}

final atelierAssetInsertRequestProvider =
    StateProvider<AtelierAssetInsertRequest?>((ref) => null);

/// Mediated interaction-edit request (merge plan, batch 5): the
/// Interactions follower publishes a node id; the surface is the
/// ONLY consumer — it re-vetoes the inspect/collaboration gates,
/// verifies the node is unlocked, opens the existing
/// `PrototypeInteractionEditorDialog`, and applies the result.
/// (The inspector's Prototype Configure entry now shares the same
/// gate.) Payload is `(nodeId, seq)` so repeats still trigger.
final class AtelierInteractionEditRequest {
  final String nodeId;
  final int seq;

  const AtelierInteractionEditRequest(this.nodeId, this.seq);

  @override
  bool operator ==(Object other) =>
      other is AtelierInteractionEditRequest &&
      other.nodeId == nodeId &&
      other.seq == seq;

  @override
  int get hashCode => Object.hash(nodeId, seq);
}

final atelierInteractionEditRequestProvider =
    StateProvider<AtelierInteractionEditRequest?>((ref) => null);

/// Drag payload for Atelier palette/component/asset tiles (merge plan,
/// batch 8): the Insert palette rows, Components panel rows, and
/// document Assets panel rows are drag sources onto the canvas; the
/// surface's DragTarget is the ONLY consumer — it re-vetoes the
/// inspect/collaboration gates at drop time, then inserts at the drop
/// position (the active page is assigned by `addNode`'s page scoping).
/// Tap-to-insert at the viewport centre remains the keyboard/touch
/// fallback.
final class AtelierDragPayload {
  /// `CanvasEmptyContextAction` name (insert tiles).
  final String? actionName;

  /// Component master id (component rows).
  final String? masterId;

  /// Document asset id or catalog item id (asset rows).
  final String? assetId;

  /// True when [assetId] names a document manifest entry.
  final bool fromDocument;

  const AtelierDragPayload.insert(this.actionName)
    : masterId = null,
      assetId = null,
      fromDocument = false;

  const AtelierDragPayload.master(this.masterId)
    : actionName = null,
      assetId = null,
      fromDocument = false;

  const AtelierDragPayload.asset(this.assetId, {this.fromDocument = false})
    : actionName = null,
      masterId = null;

  @override
  bool operator ==(Object other) =>
      other is AtelierDragPayload &&
      other.actionName == actionName &&
      other.masterId == masterId &&
      other.assetId == assetId &&
      other.fromDocument == fromDocument;

  @override
  int get hashCode => Object.hash(actionName, masterId, assetId, fromDocument);
}
