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

/// Interact-with-canvas switch (Stacki `Interact with canvas`, batch
/// 9): when on, the Stacki-mode canvas passes pointer input through
/// to node interaction (Stacki's live-preview behaviour); when off,
/// the canvas stays in inspect/pan mode. Ephemeral chrome state.
final stackiInteractModeProvider = StateProvider<bool>((ref) => false);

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
