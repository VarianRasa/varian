import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/localization/app_localizations.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/design_tokens.dart';
import 'package:varian/domain/models/node.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/domain/models/prototype_interaction.dart';
import 'package:varian/domain/models/stacki_style.dart';
import 'package:varian/features/canvas/data/canvas_style_mutation_adapter.dart';
import 'package:varian/features/canvas/domain/font_catalog.dart';
import 'package:varian/features/canvas/domain/stacki_effect_editors.dart';
import 'package:varian/features/canvas/state/design_token_provider.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/stacki_preview_provider.dart';
import 'package:varian/features/mutation_review/domain/mutation_plan.dart';
import 'stacki_style_sections.dart';

// Only exact class chains participate. IDs, complex selectors and pseudo
// expressions cannot safely be treated as a shared element class.
final _classSelector = RegExp(r'^(?:\.[a-zA-Z_][a-zA-Z0-9_-]*)+$');

String? _activeClass(StackiStyle style) {
  final name = style.selectorCss?.trim();
  if (!style.selectorActive || name == null || !_classSelector.hasMatch(name)) {
    return null;
  }
  return name;
}

/// Reads a style layer's selector chips (batch 9): the active
/// selector first, then the raw selector text as one chip when set.
/// Empty for unstyled nodes, so the Base section renders clean.
List<String> stackiSelectorChips(StackiStyle style) {
  final chips = <String>[];
  final selector = style.selectorCss?.trim();
  if (style.selectorActive && (selector?.isNotEmpty ?? false)) {
    chips.add(selector!);
  }
  return chips;
}

/// Whether any context layer declares its own (non-base) selector —
/// the count behind Stacki's `Hide global selectors (n)` chip.
int stackiGlobalSelectorCount(StackiStyle style) {
  var count = 0;
  for (final layer in style.contextOverrides.values) {
    if (stackiSelectorChips(layer).isNotEmpty) count++;
  }
  return count;
}

/// Whether any context layer carries styles at all — the count
/// behind Stacki's `Hide inherited styles (n)` chip.
int stackiInheritedLayerCount(StackiStyle style) =>
    style.contextOverrides.length;

/// Style panel for the Stacki studio mode, rebuilt to the live-seen
/// Stacki right-panel spec (study §5.12.3 / §5.13 / §5.15).
///
/// Tabs: Style (CSS sections) and Settings (source attributes).
///
/// **Product decision (batch 9 completion) — Settings =
/// source-attributes model, NOT component props.** Stacki's
/// Settings tab also surfaces *component props* for component
/// instances (study §5.14). Varian's Settings tab deliberately
/// keeps only the source-attributes model (`StackiSettingsAttributes`:
/// Tag/class/style expressions, Attributes list, Comment) because
/// Varian has no component-instance/prop-schema in its node model
/// today — inventing a props editor without the backing schema
/// would write dead state. When/if component instances land, props
/// belong in a new Settings section beside Attributes, not inside
/// `StackiSettingsAttributes`. Recorded here so the deferral is a
/// decision, not an omission.
///
/// **Narrow-screen sheet (batch 9 completion).** Below 720px editor
/// width this panel is mounted in the compact bottom-sheet surface
/// instead of the 322px rail. The host guarantees a SINGLE instance
/// (stable `GlobalKey` + KeepAlive) across rail/sheet mounts, so
/// `_pendingPlan`, `_tab`, `_context`, `_followCanvas` and the
/// scroll position survive the transition — a remounted fresh
/// panel would silently drop an unapplied review plan. Do not
/// mount a second `StackiStylePanel2` for the sheet.
/// Every style edit builds a review-before-write [MutationPlan] through
/// [CanvasStyleMutationPlanner] — Stacki itself writes instantly, but
/// Varian deliberately keeps the plan→review→apply discipline (study §7
/// item 2). The pending diff shows inline; Apply executes one undoable
/// command. Nothing writes until Apply.
class StackiStylePanel2 extends ConsumerStatefulWidget {
  final CanvasNode? selectedNode;
  final bool readOnly;

  /// Optional preview sink: when provided, every pending (unapplied)
  /// style is published here so the host canvas can paint it
  /// transiently (live-rule analogue). Null keeps the panel
  /// self-contained (tests, embedded use) — the preview provider is
  /// then left untouched.
  final void Function(String nodeId, StackiStyle? next)? onPreviewStyle;

  /// Settings-tab Visible/Hidden toggle (batch 10): flips the
  /// selected node's layer visibility through the surface-owned
  /// door (the panel never writes nodes directly). Receives the
  /// TARGET visibility. Null disables the control (embedded/tests).
  final ValueChanged<bool>? onToggleNodeVisible;

  /// Interactions-tab editor callback: opens the prototype
  /// interaction editor dialog for the selected node.
  final VoidCallback? onEditInteractions;
  final ValueChanged<PrototypeTrigger>? onEditInteractionTrigger;
  final ValueChanged<PrototypeInteraction>? onQuickAddInteraction;
  final void Function(String interactionId, bool enabled)?
  onToggleInteractionEnabled;
  final ValueChanged<String>? onRemoveInteraction;
  final VoidCallback? onEditLink;

  /// Settings-tab Page settings callback: opens the active page's
  /// settings dialog.
  final VoidCallback? onOpenPageSettings;

  /// Style-tab Variables callback: opens the design token manager.
  final VoidCallback? onOpenVariables;

  const StackiStylePanel2({
    super.key,
    required this.selectedNode,
    this.readOnly = false,
    this.onPreviewStyle,
    this.onToggleNodeVisible,
    this.onEditInteractions,
    this.onEditInteractionTrigger,
    this.onQuickAddInteraction,
    this.onToggleInteractionEnabled,
    this.onRemoveInteraction,
    this.onEditLink,
    this.onOpenPageSettings,
    this.onOpenVariables,
  });

  @override
  ConsumerState<StackiStylePanel2> createState() => _StackiStylePanel2State();
}

class _StackiStylePanel2State extends ConsumerState<StackiStylePanel2> {
  MutationPlan<MutationPlanNodeBinding>? _pendingPlan;
  MutationPlanRejectionReason? _rejection;

  /// Bumped when a pending plan resolves so text fields rebuild from the
  /// node's committed value instead of keeping discarded edit text.
  int _reviewEpoch = 0;
  int _tab = 0; // 0 = Style, 1 = Settings, 2 = Interactions

  /// Mirrors external tab changes (bare S/D shortcuts in Stacki mode,
  /// batch 6) into [_tab]; the tab bar writes back to the provider.
  bool _syncingTab = false;

  /// Scroll controller for the Style tab body (batch 9 completion):
  /// Shift+click section focus scrolls the matching section into
  /// view. Owned here so rail ↔ sheet remounts keep position only
  /// via the sheet state below; recreated never (dispose in state).
  final ScrollController _scrollController = ScrollController();

  /// Section anchor keys for Shift+click focus (batch 9
  /// completion), keyed by the surface's section-key strings.
  final Map<String, GlobalKey> _sectionKeys = {
    'Base': GlobalKey(debugLabel: 'stacki-section-base'),
    'CSS Code': GlobalKey(debugLabel: 'stacki-section-css'),
    'Flex/Grid Child': GlobalKey(debugLabel: 'stacki-section-child'),
    'Layout': GlobalKey(debugLabel: 'stacki-section-layout'),
    'Size': GlobalKey(debugLabel: 'stacki-section-size'),
    'Position': GlobalKey(debugLabel: 'stacki-section-position'),
    'Typography': GlobalKey(debugLabel: 'stacki-section-typography'),
    'Backgrounds': GlobalKey(debugLabel: 'stacki-section-backgrounds'),
    'Borders': GlobalKey(debugLabel: 'stacki-section-borders'),
    'Effects': GlobalKey(debugLabel: 'stacki-section-effects'),
    'Other': GlobalKey(debugLabel: 'stacki-section-other'),
  };

  /// Last consumed Shift+click focus sequence (monotonic guard).
  int _lastSectionFocusSeq = 0;

  /// Active style context (breakpoint × pseudo). Base by default;
  /// reset on selection change (Stacki remounts per selection).
  StackiStyleContext _context = StackiStyleContext.base;

  // Follow the active device until the user explicitly pins a context.
  bool _followCanvas = true;

  bool get _editable =>
      !widget.readOnly && !(widget.selectedNode?.locked ?? false);

  @override
  void initState() {
    super.initState();
    _tab = ref.read(stackiPanelTabProvider).clamp(0, 2);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant StackiStylePanel2 oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedNode?.id != widget.selectedNode?.id) {
      _pendingPlan = null;
      _rejection = null;
      _reviewEpoch++;
      _context = StackiStyleContext.base;
      _followCanvas = true;
      // Clear the previous node's preview. Deferred: didUpdateWidget
      // runs before build, and writing a watched provider mid-build
      // would trip Riverpod's build-phase guard.
      final previousId = oldWidget.selectedNode?.id;
      if (previousId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _publishPreview(previousId, null);
        });
      }
    }
  }

  StackiStyleUpdate? _styleUpdater(CanvasNode node) {
    if (!_editable) return null;
    return (next) => _requestStyleChange(node.id, next);
  }

  /// Combined updater for typography bridges: applies the store change
  /// and the native payload change in one plan closure.
  StackiCombinedUpdate? _combinedUpdater(CanvasNode node) {
    if (!_editable) return null;
    return (next, native) => _requestCombinedChange(
      node.id,
      next,
      (current) => native(current.withStackiStyle(next)),
    );
  }

  /// Publishes (or clears, when [style] is null) the ephemeral
  /// live-preview for [nodeId]. No-op unless the host wired a sink.
  void _publishPreview(String nodeId, StackiStyle? style) {
    final sink = widget.onPreviewStyle;
    if (sink == null) return;
    sink(nodeId, style);
    ref.read(stackiPreviewStyleProvider.notifier).state = style == null
        ? null
        : StackiPreviewStyle(nodeId: nodeId, style: style);
  }

  void _requestStyleChange(String nodeId, StackiStyle next) {
    final nodes = ref.read(documentNodesProvider);
    final source = nodes.where((n) => n.id == nodeId).firstOrNull;
    final committed = source?.payload.effectiveStackiStyle;
    if (source != null &&
        committed != null &&
        !source.locked &&
        !widget.readOnly &&
        _pendingPlan != null &&
        next == committed) {
      _publishPreview(nodeId, null);
      setState(() {
        _pendingPlan = null;
        _rejection = null;
      });
      return;
    }
    _requestCombinedChange(
      nodeId,
      next,
      (current) => current.withStackiStyle(next),
    );
  }

  /// Builds one review plan that applies [apply] to the live payload.
  /// Typography bridges combine a native payload edit with the CSS
  /// store edit in the same closure, so one Apply writes both.
  ///
  /// Also publishes the resulting *next* style as the ephemeral
  /// preview (live-rule analogue): the canvas paints it transiently
  /// while the plan is pending. Preview is publish-on-plan only —
  /// rejected plans clear it, and Apply/Cancel/selection-change do.
  void _requestCombinedChange(
    String nodeId,
    StackiStyle after,
    NodePayload Function(NodePayload current) apply,
  ) {
    final nodes = ref.read(documentNodesProvider);
    final changes = [
      CanvasNodePayloadChange(nodeId: nodeId, applyPayload: apply),
    ];
    final source = nodes.where((n) => n.id == nodeId).firstOrNull;
    final before = source?.payload.effectiveStackiStyle;
    final name = before == null ? null : _activeClass(before);
    if (source != null &&
        before != null &&
        name != null &&
        !source.locked &&
        !widget.readOnly &&
        _activeClass(after) == name) {
      for (final peer in nodes) {
        if (peer.id == nodeId) continue;
        final style = peer.payload.effectiveStackiStyle;
        if (_activeClass(style) != name) continue;
        final merged = style.applyClassChanges(before, after);
        if (merged == style) continue;
        changes.add(
          CanvasNodePayloadChange(
            nodeId: peer.id,
            applyPayload: (payload) => payload.withStackiStyle(merged),
          ),
        );
      }
    }
    final result = CanvasStyleMutationPlanner.buildPlan(
      currentNodes: nodes,
      readOnly: widget.readOnly,
      label: changes.length > 1
          ? '$name on ${changes.length} elements'
          : 'Style change',
      changes: changes,
    );
    switch (result) {
      case MutationPlanReady<MutationPlanNodeBinding> ready:
        _publishPreview(nodeId, _previewStyleOf(ready.plan, nodeId));
      case MutationPlanRejected<MutationPlanNodeBinding>():
        _publishPreview(nodeId, null);
    }
    setState(() {
      switch (result) {
        case MutationPlanReady<MutationPlanNodeBinding> ready:
          _pendingPlan = ready.plan;
          _rejection = null;
        case MutationPlanRejected<MutationPlanNodeBinding> rejected:
          _pendingPlan = null;
          _rejection = rejected.reason;
          _reviewEpoch++;
      }
    });
  }

  /// Extracts the *next* committed style for [nodeId] from a ready
  /// plan's typed after-payload, so the preview paints exactly what
  /// Apply would write. Null when the plan does not touch the node.
  StackiStyle? _previewStyleOf(
    MutationPlan<MutationPlanNodeBinding> plan,
    String nodeId,
  ) {
    for (final binding in plan.bindings) {
      if (binding.nodeId == nodeId) {
        return binding.afterPayload.effectiveStackiStyle;
      }
    }
    return null;
  }

  void _applyPendingPlan() {
    final plan = _pendingPlan;
    if (plan == null) return;
    final nodeId = widget.selectedNode?.id;
    final applier = CanvasStyleMutationApplier(
      readNodes: () => ref.read(documentNodesProvider),
      executeCommand: ref.read(documentNodesProvider.notifier).executeCommand,
      isReadOnly: () => widget.readOnly,
    );
    final result = applier.apply(plan);
    if (nodeId != null) _publishPreview(nodeId, null);
    setState(() {
      _reviewEpoch++;
      switch (result) {
        case MutationApplyApplied<
          MutationPlanNodeBinding,
          CanvasStyleMutationCommand
        >():
          _pendingPlan = null;
          _rejection = null;
        case MutationApplyRejected<
          MutationPlanNodeBinding,
          CanvasStyleMutationCommand
        >(
          :final reason,
        ):
          _rejection = reason;
      }
    });
  }

  void _dismissPendingPlan() {
    final nodeId = widget.selectedNode?.id;
    if (nodeId != null) _publishPreview(nodeId, null);
    setState(() {
      _pendingPlan = null;
      _rejection = null;
      _reviewEpoch++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final node = widget.selectedNode;

    // External tab sync (S/D shortcuts): provider is the source of
    // truth; mirror into local state without writing back. Watched
    // before the empty-state branch so the empty panel also rebuilds
    // on tab changes (and never without a ProviderScope above us —
    // the empty state itself is provider-free).
    final providerTab = ref.watch(stackiPanelTabProvider).clamp(0, 2);
    if (!_syncingTab && providerTab != _tab) {
      _syncingTab = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncingTab = false;
        if (mounted) setState(() => _tab = providerTab);
      });
    }

    // Shift+click section focus (batch 9 completion): when the
    // canvas asks for a section, switch to the Style tab and
    // scroll that section into view (post-frame, after layout).
    final sectionFocus = ref.watch(stackiSectionFocusProvider);
    if (sectionFocus != null &&
        sectionFocus.seq != _lastSectionFocusSeq &&
        _tab == 0 &&
        node != null) {
      final seq = sectionFocus.seq;
      final key = _sectionKeys[sectionFocus.sectionKey];
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || seq != ref.read(stackiSectionFocusProvider)?.seq) {
          return;
        }
        _lastSectionFocusSeq = seq;
        final ctx = key?.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            alignment: 0.08,
          );
        }
      });
    }

    if (node == null) {
      return UiSurface(
        padding: const EdgeInsets.all(AppSpacing.xl),
        bordered: false,
        child: Center(
          child: UiEmptyState(
            icon: LucideIcons.mousePointerClick,
            title: 'NO ELEMENT SELECTED',
            message: CreativeStudioLocalizations.of(
              context,
            ).stackiSelectNodeHint,
          ),
        ),
      );
    }

    final pendingPlan = _pendingPlan;
    final style =
        (pendingPlan != null ? _previewStyleOf(pendingPlan, node.id) : null) ??
        node.payload.effectiveStackiStyle;
    final update = _styleUpdater(node);
    final combined = _combinedUpdater(node);
    final activeTab = _tab.clamp(0, 2);

    Widget? baseConnectFor(String fieldKey) {
      if (update == null) return null;
      return StackiConnectButton(
        fieldKey: fieldKey,
        current: style,
        onUpdate: update,
      );
    }

    final body = switch (activeTab) {
      0 => KeyedSubtree(
        key: ValueKey('stacki-style-tab-$_reviewEpoch'),
        child: _buildStyleTab(node, style, update, combined),
      ),
      1 => KeyedSubtree(
        key: ValueKey('stacki-settings-tab-$_reviewEpoch'),
        child: _buildSettingsTab(node, style, update, baseConnectFor),
      ),
      _ => KeyedSubtree(
        key: ValueKey('stacki-interactions-tab-$_reviewEpoch'),
        child: _buildInteractionsTab(node),
      ),
    };

    return Container(
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(tokens.panelRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _InspectorHeader(node: node, style: style),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: UiTabs(
              key: const ValueKey('stacki-panel-tabs'),
              index: activeTab,
              onChanged: (i) {
                final clamped = i.clamp(0, 2);
                setState(() => _tab = clamped);
                ref.read(stackiPanelTabProvider.notifier).state = clamped;
              },
              tabs: const [
                UiTabEntry(
                  label: Text(
                    'Style',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  child: SizedBox.shrink(),
                ),
                UiTabEntry(
                  label: Text(
                    'Settings',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  child: SizedBox.shrink(),
                ),
                UiTabEntry(
                  label: Text(
                    'Interactions',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  child: SizedBox.shrink(),
                ),
              ],
            ),
          ),
          Container(height: AppBorder.thin, color: tokens.panelBorder),
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: body,
            ),
          ),
          if (pendingPlan != null) ...[
            Container(height: AppBorder.thin, color: tokens.panelBorder),
            Container(
              color: tokens.panel,
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: _ReviewSection(
                plan: pendingPlan,
                rejection: _rejection,
                onApply: _rejection == null ? _applyPendingPlan : null,
                onCancel: _dismissPendingPlan,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStyleTab(
    CanvasNode node,
    StackiStyle style,
    StackiStyleUpdate? update,
    StackiCombinedUpdate? combined,
  ) {
    // Context routing (breakpoint × pseudo, batch 2): when a non-base
    // context is active, every section edit is written as a *partial*
    // override for that context instead of mutating the base fields.
    // The diff is computed against the base style, so switching back
    // to Base shows committed values and switching to a breakpoint
    // shows its effective layer (base + override).
    final context = _followCanvas
        ? _context.copyWith(
            breakpoint: StackiBreakpointContext.forWidth(
              ref.watch(stackiContextWidthProvider),
            ),
          )
        : _context;
    final isBase = context.isBase;
    final baseStyle = style;
    final scopedStyle = isBase
        ? style
        : style.effectiveAt(
            width: _contextWidthFor(context.breakpoint),
            pseudo: context.pseudo,
          );

    StackiStyleUpdate? scopedUpdate;
    if (update != null) {
      scopedUpdate = (next) {
        if (isBase) {
          update(next);
          return;
        }
        // Keep inherited values live when changing an unrelated field.
        final inherited = baseStyle
            .withContextOverride(context, null)
            .effectiveAt(
              width: _contextWidthFor(context.breakpoint),
              pseudo: context.pseudo,
            );
        final partial = next.differencesFrom(inherited);
        update(
          baseStyle.withContextOverride(
            context,
            partial == StackiStyle.empty ? null : partial,
          ),
        );
      };
    }

    void upd(StackiStyle Function(StackiStyle) change) {
      if (scopedUpdate == null) return;
      scopedUpdate(change(scopedStyle));
    }

    // Provenance + reset helpers (batch 3): dot state per field at the
    // active context; reset writes the type default through the same
    // plan path.
    StackiFieldProvenance prov(String fieldKey) => baseStyle.provenanceOf(
      fieldKey,
      width: _contextWidthFor(context.breakpoint),
      pseudo: context.pseudo,
    );

    VoidCallback? resetFor(String fieldKey) {
      if (scopedUpdate == null) return null;
      return () => upd((s) => s.resetField(fieldKey));
    }

    // Connect trailing (batch 4): binds a design token at the active
    // context; the bound value resolves at paint/layout time.
    Widget? connectFor(String fieldKey) {
      if (scopedUpdate == null) return null;
      return StackiConnectButton(
        fieldKey: fieldKey,
        current: scopedStyle,
        onUpdate: scopedUpdate,
      );
    }

    // Typography's combined updater bridges native payload fields;
    // in a scoped context the bridge would leak into the base, so
    // scoped edits fall back to the plain scoped store update.
    final effCombined = isBase ? combined : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ContextBar(
          context: context,
          followCanvas: _followCanvas,
          onContextChanged: (bp, pseudo) => setState(() {
            if (bp != context.breakpoint) _followCanvas = false;
            _context = StackiStyleContext(breakpoint: bp, pseudo: pseudo);
          }),
          onFollowChanged: (v) => setState(() {
            _context = context;
            _followCanvas = v;
          }),
          hasOverride:
              !isBase && style.contextOverrides.containsKey(context.key),
          onClearContext: scopedUpdate == null
              ? null
              : () =>
                    update?.call(baseStyle.withContextOverride(context, null)),
        ),
        const _SectionDivider(),
        KeyedSubtree(
          key: _sectionKeys['Base'],
          child: _BaseSection(
            node: node,
            // Class membership belongs to the element at every width.
            style: baseStyle,
            upd: (change) => update?.call(change(baseStyle)),
            editable: update != null,
            hasPendingChanges: _pendingPlan != null,
            onOpenVariables: widget.onOpenVariables,
          ),
        ),
        const _SectionDivider(),
        KeyedSubtree(
          key: _sectionKeys['Layout'],
          child: _LayoutSection(
            style: scopedStyle,
            upd: upd,
            update: scopedUpdate,
            node: node,
          ),
        ),
        const _SectionDivider(),
        StackiSpacingDiagram(style: scopedStyle, onUpdate: scopedUpdate),
        const _SectionDivider(),
        KeyedSubtree(
          key: _sectionKeys['Size'],
          child: _SizeSection(
            style: scopedStyle,
            upd: upd,
            update: scopedUpdate,
            provenanceOf: prov,
            resetFor: resetFor,
            connectFor: connectFor,
          ),
        ),
        const _SectionDivider(),
        KeyedSubtree(
          key: _sectionKeys['Position'],
          child: _PositionSection(
            style: scopedStyle,
            upd: upd,
            update: scopedUpdate,
            provenanceOf: prov,
            resetFor: resetFor,
            connectFor: connectFor,
          ),
        ),
        const _SectionDivider(),
        KeyedSubtree(
          key: _sectionKeys['Typography'],
          child: _TypographySection(
            node: node,
            style: scopedStyle,
            upd: upd,
            update: scopedUpdate,
            combined: effCombined,
            provenanceOf: prov,
            resetFor: resetFor,
            connectFor: connectFor,
          ),
        ),
        const _SectionDivider(),
        KeyedSubtree(
          key: _sectionKeys['Backgrounds'],
          child: _BackgroundsSection(
            style: scopedStyle,
            upd: upd,
            update: scopedUpdate,
          ),
        ),
        const _SectionDivider(),
        KeyedSubtree(
          key: _sectionKeys['Borders'],
          child: _BordersSection(
            style: scopedStyle,
            upd: upd,
            update: scopedUpdate,
            provenanceOf: prov,
            resetFor: resetFor,
            connectFor: connectFor,
          ),
        ),
        const _SectionDivider(),
        KeyedSubtree(
          key: _sectionKeys['Effects'],
          child: _EffectsSection(
            style: scopedStyle,
            upd: upd,
            update: scopedUpdate,
          ),
        ),
        const _SectionDivider(),
        KeyedSubtree(
          key: _sectionKeys['Flex/Grid Child'],
          child: _FlexGridChildSection(
            style: scopedStyle,
            upd: upd,
            update: scopedUpdate,
            initiallyExpanded: true,
          ),
        ),
        const _SectionDivider(),
        KeyedSubtree(
          key: _sectionKeys['CSS Code'],
          child: _CssCodeSection(
            style: scopedStyle,
            upd: upd,
            update: scopedUpdate,
          ),
        ),
        const _SectionDivider(),
        KeyedSubtree(
          key: _sectionKeys['Other'],
          child: _OtherPropertiesSection(
            style: scopedStyle,
            upd: upd,
            update: scopedUpdate,
          ),
        ),
      ],
    );
  }

  /// Representative width used to resolve the active context layer
  /// for display (the breakpoint's own boundary). Base uses a width outside all media queries.
  double _contextWidthFor(StackiBreakpointContext bp) {
    final min = bp.minWidthPx;
    if (min != null) return min;
    final max = bp.maxWidthPx;
    if (max != null) return max;
    return StackiBreakpointContext.desktopWidth;
  }

  Widget _buildSettingsTab(
    CanvasNode node,
    StackiStyle style,
    StackiStyleUpdate? update,
    Widget? Function(String fieldKey) connectFor,
  ) {
    final attrs = style.settingsAttributes;
    void su(StackiSettingsAttributes next) {
      if (update == null) return;
      update(style.copyWith(settingsAttributes: next));
    }

    // Site-builder Settings parity (merge plan, batch 10): ID,
    // Tag dropdown with per-tag descriptions, Visible/Hidden,
    // per-tag settings text, Advanced export flags. All writes go
    // through the same plan->Apply updater as the existing rows;
    // visibility writes go through the node's layer eye state via
    // [onToggleNodeVisible] (surface-owned, supplied by the host).
    final tagOptions = [
      ..._semanticTagOptions,
      if (!_semanticTagNames.contains(attrs.tag) && attrs.tag.isNotEmpty)
        attrs.tag,
    ];
    final tagDescription = _semanticTagDescriptions[attrs.tag.toLowerCase()];
    // Batch 11 (hands-on study, webflow-pages-deep-study.md §2.2): the
    // studied builder's Body Settings tab shows ONLY "Custom
    // attributes" — Body is the page container, not a re-tagable
    // element, so ID/Tag/Visibility/per-tag/Advanced rows are hidden
    // for a body-tagged node. Every other node keeps the full set.
    final isBodyTag = attrs.tag.toLowerCase() == 'body';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(LucideIcons.globe, size: AppIconSize.compact),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                attrs.tag.isEmpty
                    ? node.type.name
                    : '${_capitalizeTag(attrs.tag)}${attrs.htmlId.isEmpty ? '' : ' #${attrs.htmlId}'}',
                style: TextStyle(
                  color: context.appTokens.text,
                  fontSize: AppTypography.labelSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        StackiSectionShell(
          heading: 'Settings',
          children: [
            if ((attrs.tag == 'a' || node.payload is LinkPayload) &&
                widget.onEditLink != null)
              UiButton(
                onPressed: widget.onEditLink,
                variant: UiButtonVariant.outline,
                child: const Text('Link settings'),
              ),
            if (!isBodyTag) ...[
              _AttrTextRow(
                key: const ValueKey('stacki-settings-id'),
                label: 'ID',
                value: attrs.htmlId,
                isExpression: false,
                trailing: connectFor('settingsAttributes.htmlId'),
                onChanged: update == null
                    ? null
                    : (v) => su(attrs.copyWith(htmlId: v)),
                onToggleExpression: null,
                hint: 'For in-page linking',
              ),
              _SettingsTagRow(
                value: attrs.tag,
                options: tagOptions,
                isExpression: attrs.tagIsExpression,
                onChanged: update == null
                    ? null
                    : (v) => su(attrs.copyWith(tag: v)),
                onToggleExpression: update == null
                    ? null
                    : (v) => su(attrs.copyWith(tagIsExpression: v)),
              ),
              if (tagDescription != null && !attrs.tagIsExpression)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xxs),
                  child: Text(
                    tagDescription,
                    style: TextStyle(
                      color: context.appTokens.textMuted,
                      fontSize: AppTypography.metadataSize,
                      height: 1.35,
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Visibility',
                      style: TextStyle(
                        color: context.appTokens.textMuted,
                        fontSize: AppTypography.labelSize,
                      ),
                    ),
                  ),
                  _SettingsVisibilityToggle(
                    visible: node.visible,
                    enabled: _editable && widget.onToggleNodeVisible != null,
                    onChanged: (v) => widget.onToggleNodeVisible?.call(v),
                  ),
                ],
              ),
              if (attrs.tag.toLowerCase() == 'header' ||
                  attrs.tag.toLowerCase() == 'footer')
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tagSettingsHeader(attrs),
                      const SizedBox(height: AppSpacing.xs),
                      _AttrTextRow(
                        key: ValueKey(
                          'stacki-settings-${attrs.tag.toLowerCase()}-text',
                        ),
                        label: 'Text',
                        // Single source of truth: the stored data-text
                        // attribute (same value the field writes). The
                        // node name is NOT seeded here — showing one
                        // value while storing another would mislead.
                        value: _tagTextValue(attrs),
                        isExpression: false,
                        onChanged: update == null
                            ? null
                            : (v) => su(
                                attrs.copyWith(
                                  attributes: _withTagTextAttribute(attrs, v),
                                ),
                              ),
                        onToggleExpression: null,
                      ),
                    ],
                  ),
                ),
              _ElementSpecificSettings(
                node: node,
                attrs: attrs,
                onUpdate: update == null ? null : su,
              ),
              _AttrTextRow(
                key: const ValueKey('stacki-settings-class'),
                label: 'class',
                value: attrs.cssClass,
                isExpression: attrs.classIsExpression,
                onChanged: update == null
                    ? null
                    : (v) => su(attrs.copyWith(cssClass: v)),
                onToggleExpression: update == null
                    ? null
                    : (v) => su(attrs.copyWith(classIsExpression: v)),
              ),
              _AttrTextRow(
                key: const ValueKey('stacki-settings-style'),
                label: 'style',
                value: attrs.inlineStyle,
                isExpression: attrs.styleIsExpression,
                onChanged: update == null
                    ? null
                    : (v) => su(attrs.copyWith(inlineStyle: v)),
                onToggleExpression: update == null
                    ? null
                    : (v) => su(attrs.copyWith(styleIsExpression: v)),
              ),
            ],
            // Batch 11: Attributes + Comment stay visible for Body too
            // (Webflow's Body Settings = Custom attributes only, plus
            // our existing Comment row).
            if (!isBodyTag) const _SectionDivider(),
            _AttributesList(
              attrs: attrs,
              onChanged: update == null ? null : su,
            ),
            _CommentRow(attrs: attrs, onChanged: update == null ? null : su),
            if (!isBodyTag) ...[
              const _SectionDivider(),
              Text(
                'ADVANCED',
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                  fontWeight: FontWeight.w600,
                  letterSpacing: AppTypography.menuSectionTracking,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              _SettingsAdvancedRow(
                keyId: 'stacki-settings-keep-in-html',
                label: _tagSettingsLabel(attrs, 'Keep in HTML when hidden'),
                value: attrs.keepInHtml,
                onChanged: update == null
                    ? null
                    : (v) => su(attrs.copyWith(keepInHtml: v)),
              ),
              _SettingsAdvancedRow(
                keyId: 'stacki-settings-allow-edit',
                label: 'Allow users to edit this element in editor mode',
                value: attrs.allowEditInEditor,
                onChanged: update == null
                    ? null
                    : (v) => su(attrs.copyWith(allowEditInEditor: v)),
              ),
              _SettingsAdvancedRow(
                keyId: 'stacki-settings-exclude-search',
                label: _tagSettingsLabel(
                  attrs,
                  'Exclude from site search results',
                ),
                value: attrs.excludeFromSearch,
                onChanged: update == null
                    ? null
                    : (v) => su(attrs.copyWith(excludeFromSearch: v)),
              ),
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.xxs,
                  runSpacing: AppSpacing.xxs,
                  children: [
                    Text(
                      'To exclude the whole page, go to its',
                      style: TextStyle(
                        color: context.appTokens.textMuted,
                        fontSize: AppTypography.metadataSize,
                      ),
                    ),
                    UiButton(
                      key: const ValueKey('stacki-settings-open-page-settings'),
                      variant: UiButtonVariant.ghost,
                      size: UiButtonSize.xs,
                      onPressed: _editable ? widget.onOpenPageSettings : null,
                      child: const Text('Page settings'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildInteractionsTab(CanvasNode node) {
    final tokens = context.appTokens;
    final canEdit = _editable && widget.onEditInteractions != null;
    final interactions = node.prototypeInteractions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: tokens.accentSoft,
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              alignment: Alignment.center,
              child: Icon(
                LucideIcons.zap,
                size: AppIconSize.compact,
                color: tokens.accent,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Add interactive triggers',
                    style: TextStyle(
                      color: tokens.text,
                      fontSize: AppTypography.labelSize,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    'Configure tap, hover, press, and drag behaviors on this element.',
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: AppTypography.metadataSize,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (interactions.isNotEmpty) ...[
          const _SectionDivider(),
          StackiSectionShell(
            heading: 'Configured (${interactions.length})',
            children: [
              for (var i = 0; i < interactions.length; i++)
                _ConfiguredInteractionRow(
                  interaction: interactions[i],
                  onTap: _editable
                      ? () {
                          if (widget.onEditInteractionTrigger != null) {
                            widget.onEditInteractionTrigger!(
                              interactions[i].trigger,
                            );
                          } else {
                            widget.onEditInteractions?.call();
                          }
                        }
                      : null,
                  onToggleEnabled:
                      _editable && widget.onToggleInteractionEnabled != null
                      ? () => widget.onToggleInteractionEnabled!(
                          interactions[i].id,
                          !interactions[i].enabled,
                        )
                      : null,
                  onRemove: _editable && widget.onRemoveInteraction != null
                      ? () => widget.onRemoveInteraction!(interactions[i].id)
                      : null,
                ),
            ],
          ),
        ],
        const _SectionDivider(),
        StackiSectionShell(
          heading: 'Trigger on…',
          children: [
            for (final trigger in PrototypeTrigger.values)
              _TriggerPresetRow(
                trigger: trigger,
                count: interactions
                    .where((item) => item.trigger == trigger)
                    .length,
                onTap: _editable
                    ? () {
                        if (widget.onEditInteractionTrigger != null) {
                          widget.onEditInteractionTrigger!(trigger);
                        } else {
                          widget.onEditInteractions?.call();
                        }
                      }
                    : null,
              ),
          ],
        ),
        if (widget.onQuickAddInteraction != null) ...[
          const _SectionDivider(),
          StackiSectionShell(
            heading: 'Quick motion presets',
            children: [
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final entry in <(String, IconData, PrototypeInteraction)>[
                    (
                      'Fade In on Load',
                      LucideIcons.sunrise,
                      PrototypeInteraction(
                        id: 'preset-fade-load-${DateTime.now().microsecondsSinceEpoch}',
                        trigger: PrototypeTrigger.pageLoad,
                        action: PrototypeAction.setState,
                        stateId: 'visible',
                        transition: PrototypeTransition.dissolve,
                        durationMs: 360,
                      ),
                    ),
                    (
                      'Reveal on Scroll',
                      LucideIcons.eye,
                      PrototypeInteraction(
                        id: 'preset-reveal-scroll-${DateTime.now().microsecondsSinceEpoch}',
                        trigger: PrototypeTrigger.scrollIntoView,
                        action: PrototypeAction.setState,
                        stateId: 'revealed',
                        transition: PrototypeTransition.smartAnimate,
                        durationMs: 420,
                      ),
                    ),
                    (
                      'Hover Lift',
                      LucideIcons.moveUpRight,
                      PrototypeInteraction(
                        id: 'preset-hover-lift-${DateTime.now().microsecondsSinceEpoch}',
                        trigger: PrototypeTrigger.hover,
                        action: PrototypeAction.setState,
                        stateId: 'elevated',
                        transition: PrototypeTransition.smartAnimate,
                        durationMs: 220,
                      ),
                    ),
                  ])
                    UiButton(
                      key: ValueKey(
                        'stacki-motion-preset-${entry.$3.trigger.name}',
                      ),
                      variant: UiButtonVariant.outline,
                      size: UiButtonSize.sm,
                      prefix: Icon(entry.$2, size: AppIconSize.compact),
                      onPressed: _editable
                          ? () => widget.onQuickAddInteraction!(entry.$3)
                          : null,
                      child: Text(entry.$1),
                    ),
                ],
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        UiButton(
          key: const ValueKey('stacki-interactions-edit'),
          variant: UiButtonVariant.secondary,
          onPressed: canEdit ? widget.onEditInteractions : null,
          prefix: const Icon(
            LucideIcons.slidersHorizontal,
            size: AppIconSize.compact,
          ),
          child: const Text('Edit interactions'),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Supports tap, hover, press, drag, page load, and scroll-into-view '
          'triggers; exported to web CSS & JS motion.',
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: AppTypography.metadataSize,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

/// Semantic tag options for the Settings Tag dropdown (batch 10,
/// screenshot-confirmed list order from the studied builder):
/// Div, Header, Footer, Nav, Main, Section, Article, Aside,
/// Address, Figure — plus the empty (unset) choice.
const List<String> _semanticTagOptions = [
  '',
  'div',
  'header',
  'footer',
  'nav',
  'main',
  'section',
  'article',
  'aside',
  'address',
  'figure',
];

const Set<String> _semanticTagNames = {
  '',
  'div',
  'header',
  'footer',
  'nav',
  'main',
  'section',
  'article',
  'aside',
  'address',
  'figure',
};

/// Per-tag descriptions shown under the dropdown (batch 10, texts
/// reconciled in batch 11): verbatim from the studied site-builder's
/// Tag-menu hover footer (docs/research/webflow-pages-deep-study.md §5,
/// captured live per item). Header's text was already identical.
const Map<String, String> _semanticTagDescriptions = {
  'div': 'The default, non-semantic tag',
  'header': 'Specifies a header for a document or section',
  'footer': 'Defines a footer for a document or section',
  'nav':
      'Defines a set of navigation links, such as those in your main site nav',
  'main': 'Specifies the main content of a document',
  'section': 'Defines a section of a document',
  'article': 'Defines an article',
  'aside': 'Defines content aside from the page content, such as a sidebar',
  'address':
      'Defines contact information for a person or people, or for an organization',
  'figure':
      'Specifies self-contained content, like illustrations, diagrams, photos, code listings, etc.',
};

String _capitalizeTag(String tag) =>
    tag.isEmpty ? tag : '${tag[0].toUpperCase()}${tag.substring(1)}';

/// Per-tag settings header label (batch 10): "Header settings" /
/// "Footer settings" sections in the studied Settings tab.
String _tagSettingsHeading(String tag) =>
    '${_capitalizeTag(tag.toLowerCase())} settings';

String _tagAttrValue(StackiSettingsAttributes attrs, String key) {
  final lower = key.trim().toLowerCase();
  for (final entry in attrs.attributes) {
    if (entry.key.trim().toLowerCase() == lower) return entry.value;
  }
  return '';
}

bool _tagHasBoolAttr(StackiSettingsAttributes attrs, String key) {
  final lower = key.trim().toLowerCase();
  for (final entry in attrs.attributes) {
    if (entry.key.trim().toLowerCase() == lower) {
      final v = entry.value.trim().toLowerCase();
      return v.isEmpty || v == 'true' || v == '1' || v == lower;
    }
  }
  return false;
}

List<MapEntry<String, String>> _withTagAttribute(
  StackiSettingsAttributes attrs,
  String key,
  String value,
) {
  final lower = key.trim().toLowerCase();
  final kept = attrs.attributes
      .where((e) => e.key.trim().toLowerCase() != lower)
      .toList();
  final cleaned = value.trim();
  if (cleaned.isEmpty) return kept;
  return [...kept, MapEntry(key.trim(), cleaned)];
}

/// Reads the per-tag Text value (batch 10) back from the stored
/// `data-text` attribute — the same source the field writes, so
/// the shown value always equals the stored value.
String _tagTextValue(StackiSettingsAttributes attrs) =>
    _tagAttrValue(attrs, 'data-text');

/// Stores the per-tag Text value (batch 10) as a `data-text`
/// attribute so it round-trips through the sanitized attributes
/// list instead of inventing a parallel field. Empty removes it.
List<MapEntry<String, String>> _withTagTextAttribute(
  StackiSettingsAttributes attrs,
  String value,
) => _withTagAttribute(attrs, 'data-text', value);

/// Element-specific Settings controls for Web primitives (`form`, `input`,
/// `textarea`, `select`, `img`, `tabs`, `dropdown`, `modal`) stored safely
/// in [StackiSettingsAttributes.attributes] through the plan -> Apply path.
class _ElementSpecificSettings extends StatelessWidget {
  final CanvasNode node;
  final StackiSettingsAttributes attrs;
  final ValueChanged<StackiSettingsAttributes>? onUpdate;

  const _ElementSpecificSettings({
    required this.node,
    required this.attrs,
    required this.onUpdate,
  });

  void _setAttr(String key, String value) {
    final update = onUpdate;
    if (update == null) return;
    update(attrs.copyWith(attributes: _withTagAttribute(attrs, key, value)));
  }

  void _setBoolAttr(String key, bool enabled) {
    _setAttr(key, enabled ? 'true' : '');
  }

  @override
  Widget build(BuildContext context) {
    final tag = attrs.tag.trim().toLowerCase();
    final widgetKind = _tagAttrValue(
      attrs,
      'data-atelier-widget',
    ).toLowerCase();
    final isImage = tag == 'img' || node.payload is ImagePayload;
    final editable = onUpdate != null;
    final tokens = context.appTokens;

    Widget sectionHeading(String title) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.xs),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: tokens.textMuted,
          fontSize: AppTypography.metadataSize,
          fontWeight: FontWeight.w600,
          letterSpacing: AppTypography.menuSectionTracking,
        ),
      ),
    );

    Widget boolRow({
      required Key rowKey,
      required String label,
      required bool value,
      required ValueChanged<bool> onChanged,
    }) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            UiSwitch(
              key: rowKey,
              value: value,
              enabled: editable,
              semanticsLabel: label,
              onChange: editable ? onChanged : null,
            ),
          ],
        ),
      );
    }

    if (tag == 'form') {
      final method = _tagAttrValue(attrs, 'method').toLowerCase() == 'get'
          ? 'get'
          : 'post';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionHeading('Form settings'),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-form-name'),
            label: 'Form name',
            value: _tagAttrValue(attrs, 'name'),
            isExpression: false,
            hint: 'contact-form',
            onChanged: editable ? (v) => _setAttr('name', v) : null,
            onToggleExpression: null,
          ),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-form-action'),
            label: 'Action URL',
            value: _tagAttrValue(attrs, 'data-action').isNotEmpty
                ? _tagAttrValue(attrs, 'data-action')
                : _tagAttrValue(attrs, 'action'),
            isExpression: false,
            hint: '/api/submit',
            onChanged: editable
                ? (v) => _setAttr(
                    'data-action',
                    StackiSettingsAttributes.safeLinkDestination(v) ?? '',
                  )
                : null,
            onToggleExpression: null,
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: StackiFieldRow(
              label: 'Method',
              child: UiSelect<String>(
                key: const ValueKey('stacki-settings-form-method'),
                value: method,
                enabled: editable,
                items: const {'POST': 'post', 'GET': 'get'},
                onChanged: (v) {
                  if (v != null) _setAttr('method', v);
                },
              ),
            ),
          ),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-form-success'),
            label: 'Success message',
            value: _tagAttrValue(attrs, 'data-success-message'),
            isExpression: false,
            hint: 'Thank you! Submission received.',
            onChanged: editable
                ? (v) => _setAttr('data-success-message', v)
                : null,
            onToggleExpression: null,
          ),
        ],
      );
    }

    if (tag == 'input') {
      const inputTypes = <String, String>{
        'Text': 'text',
        'Email': 'email',
        'Password': 'password',
        'Number': 'number',
        'Phone': 'tel',
        'URL': 'url',
        'Search': 'search',
        'Date': 'date',
        'Checkbox': 'checkbox',
        'Radio': 'radio',
      };
      final rawType = _tagAttrValue(attrs, 'type').toLowerCase();
      final currentType = inputTypes.values.contains(rawType)
          ? rawType
          : 'text';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionHeading('Input settings'),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-input-name'),
            label: 'Name',
            value: _tagAttrValue(attrs, 'name'),
            isExpression: false,
            hint: 'email',
            onChanged: editable ? (v) => _setAttr('name', v) : null,
            onToggleExpression: null,
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: StackiFieldRow(
              label: 'Input type',
              child: UiSelect<String>(
                key: const ValueKey('stacki-settings-input-type'),
                value: currentType,
                enabled: editable,
                items: inputTypes,
                onChanged: (v) {
                  if (v != null) _setAttr('type', v);
                },
              ),
            ),
          ),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-input-placeholder'),
            label: 'Placeholder',
            value: _tagAttrValue(attrs, 'placeholder'),
            isExpression: false,
            hint: 'Enter text...',
            onChanged: editable ? (v) => _setAttr('placeholder', v) : null,
            onToggleExpression: null,
          ),
          boolRow(
            rowKey: const ValueKey('stacki-settings-input-required'),
            label: 'Required field',
            value: _tagHasBoolAttr(attrs, 'required'),
            onChanged: (v) => _setBoolAttr('required', v),
          ),
        ],
      );
    }

    if (tag == 'textarea') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionHeading('Textarea settings'),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-textarea-name'),
            label: 'Name',
            value: _tagAttrValue(attrs, 'name'),
            isExpression: false,
            hint: 'message',
            onChanged: editable ? (v) => _setAttr('name', v) : null,
            onToggleExpression: null,
          ),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-textarea-placeholder'),
            label: 'Placeholder',
            value: _tagAttrValue(attrs, 'placeholder'),
            isExpression: false,
            hint: 'Write a message...',
            onChanged: editable ? (v) => _setAttr('placeholder', v) : null,
            onToggleExpression: null,
          ),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-textarea-rows'),
            label: 'Rows',
            value: _tagAttrValue(attrs, 'rows'),
            isExpression: false,
            hint: '4',
            onChanged: editable
                ? (v) {
                    final n = int.tryParse(v.trim());
                    _setAttr('rows', n == null ? '' : '${n.clamp(1, 32)}');
                  }
                : null,
            onToggleExpression: null,
          ),
          boolRow(
            rowKey: const ValueKey('stacki-settings-textarea-required'),
            label: 'Required field',
            value: _tagHasBoolAttr(attrs, 'required'),
            onChanged: (v) => _setBoolAttr('required', v),
          ),
        ],
      );
    }

    if (tag == 'select') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionHeading('Select settings'),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-select-name'),
            label: 'Name',
            value: _tagAttrValue(attrs, 'name'),
            isExpression: false,
            hint: 'plan',
            onChanged: editable ? (v) => _setAttr('name', v) : null,
            onToggleExpression: null,
          ),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-select-options'),
            label: 'Options',
            value: _tagAttrValue(attrs, 'data-options'),
            isExpression: false,
            hint: 'Starter, Pro, Enterprise',
            onChanged: editable ? (v) => _setAttr('data-options', v) : null,
            onToggleExpression: null,
          ),
          boolRow(
            rowKey: const ValueKey('stacki-settings-select-required'),
            label: 'Required field',
            value: _tagHasBoolAttr(attrs, 'required'),
            onChanged: (v) => _setBoolAttr('required', v),
          ),
        ],
      );
    }

    if (isImage) {
      final loadingRaw = _tagAttrValue(attrs, 'loading').toLowerCase();
      final loadingVal = loadingRaw == 'lazy' || loadingRaw == 'eager'
          ? loadingRaw
          : '';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionHeading('Image settings'),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-img-alt'),
            label: 'Alt text',
            value: _tagAttrValue(attrs, 'alt'),
            isExpression: false,
            hint: 'Describe image for accessibility',
            onChanged: editable ? (v) => _setAttr('alt', v) : null,
            onToggleExpression: null,
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: StackiFieldRow(
              label: 'Loading',
              child: UiSelect<String>(
                key: const ValueKey('stacki-settings-img-loading'),
                value: loadingVal,
                enabled: editable,
                items: const {'Auto': '', 'Lazy': 'lazy', 'Eager': 'eager'},
                onChanged: (v) {
                  if (v != null) _setAttr('loading', v);
                },
              ),
            ),
          ),
        ],
      );
    }

    if (widgetKind == 'tabs') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionHeading('Tabs settings'),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-tabs-labels'),
            label: 'Tab labels',
            value: _tagAttrValue(attrs, 'data-tab-labels'),
            isExpression: false,
            hint: 'Tab 1, Tab 2, Tab 3',
            onChanged: editable ? (v) => _setAttr('data-tab-labels', v) : null,
            onToggleExpression: null,
          ),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-tabs-default'),
            label: 'Active index',
            value: _tagAttrValue(attrs, 'data-default-tab'),
            isExpression: false,
            hint: '0',
            onChanged: editable
                ? (v) {
                    final n = int.tryParse(v.trim());
                    _setAttr(
                      'data-default-tab',
                      n == null ? '' : '${n.clamp(0, 20)}',
                    );
                  }
                : null,
            onToggleExpression: null,
          ),
        ],
      );
    }

    if (widgetKind == 'dropdown') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionHeading('Dropdown settings'),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-dropdown-label'),
            label: 'Trigger label',
            value: _tagAttrValue(attrs, 'data-toggle-label'),
            isExpression: false,
            hint: 'Dropdown',
            onChanged: editable
                ? (v) => _setAttr('data-toggle-label', v)
                : null,
            onToggleExpression: null,
          ),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-dropdown-items'),
            label: 'Menu items',
            value: _tagAttrValue(attrs, 'data-menu-items'),
            isExpression: false,
            hint: 'Action 1, Action 2, Action 3',
            onChanged: editable ? (v) => _setAttr('data-menu-items', v) : null,
            onToggleExpression: null,
          ),
        ],
      );
    }

    if (widgetKind == 'modal' || tag == 'dialog') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionHeading('Modal settings'),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-modal-title'),
            label: 'Modal title',
            value: _tagAttrValue(attrs, 'data-modal-title'),
            isExpression: false,
            hint: 'Modal title',
            onChanged: editable ? (v) => _setAttr('data-modal-title', v) : null,
            onToggleExpression: null,
          ),
          boolRow(
            rowKey: const ValueKey('stacki-settings-modal-open'),
            label: 'Open by default',
            value: _tagHasBoolAttr(attrs, 'open'),
            onChanged: (v) => _setBoolAttr('open', v),
          ),
        ],
      );
    }

    if (tag == 'a' || node.payload is LinkPayload) {
      final linkPayload = node.payload is LinkPayload
          ? node.payload as LinkPayload
          : null;
      final currentHref = attrs.linkDestination.isNotEmpty
          ? attrs.linkDestination
          : (linkPayload?.url ?? '');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionHeading('Link settings'),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-link-href'),
            label: 'URL',
            value: currentHref,
            isExpression: false,
            hint: 'https://example.com or #section',
            onChanged: editable
                ? (v) => onUpdate!(attrs.copyWith(linkDestination: v))
                : null,
            onToggleExpression: null,
          ),
          boolRow(
            rowKey: const ValueKey('stacki-settings-link-newtab'),
            label: 'Open in new tab',
            value: attrs.linkOpenInNewTab,
            onChanged: (v) =>
                onUpdate?.call(attrs.copyWith(linkOpenInNewTab: v)),
          ),
        ],
      );
    }

    if (tag == 'video' || node.payload is VideoPayload) {
      final videoPayload = node.payload is VideoPayload
          ? node.payload as VideoPayload
          : null;
      final currentSrc = _tagAttrValue(attrs, 'data-src').isNotEmpty
          ? _tagAttrValue(attrs, 'data-src')
          : (_tagAttrValue(attrs, 'src').isNotEmpty
                ? _tagAttrValue(attrs, 'src')
                : (videoPayload?.videoUrl ?? ''));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionHeading('Video settings'),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-video-src'),
            label: 'Source URL',
            value: currentSrc,
            isExpression: false,
            hint: 'https://cdn.example.com/demo.mp4',
            onChanged: editable
                ? (v) => _setAttr(
                    'data-src',
                    StackiSettingsAttributes.safeLinkDestination(v) ?? '',
                  )
                : null,
            onToggleExpression: null,
          ),
          boolRow(
            rowKey: const ValueKey('stacki-settings-video-controls'),
            label: 'Show controls',
            value: _tagHasBoolAttr(attrs, 'controls'),
            onChanged: (v) => _setBoolAttr('controls', v),
          ),
          boolRow(
            rowKey: const ValueKey('stacki-settings-video-autoplay'),
            label: 'Autoplay',
            value: _tagHasBoolAttr(attrs, 'autoplay'),
            onChanged: (v) => _setBoolAttr('autoplay', v),
          ),
          boolRow(
            rowKey: const ValueKey('stacki-settings-video-loop'),
            label: 'Loop playback',
            value: _tagHasBoolAttr(attrs, 'loop'),
            onChanged: (v) => _setBoolAttr('loop', v),
          ),
          boolRow(
            rowKey: const ValueKey('stacki-settings-video-muted'),
            label: 'Muted',
            value: _tagHasBoolAttr(attrs, 'muted'),
            onChanged: (v) => _setBoolAttr('muted', v),
          ),
        ],
      );
    }

    if (tag == 'audio' || node.payload is AudioPayload) {
      final audioPayload = node.payload is AudioPayload
          ? node.payload as AudioPayload
          : null;
      final currentSrc = _tagAttrValue(attrs, 'data-src').isNotEmpty
          ? _tagAttrValue(attrs, 'data-src')
          : (_tagAttrValue(attrs, 'src').isNotEmpty
                ? _tagAttrValue(attrs, 'src')
                : (audioPayload?.audioUrl ?? ''));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionHeading('Audio settings'),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-audio-src'),
            label: 'Source URL',
            value: currentSrc,
            isExpression: false,
            hint: 'https://cdn.example.com/audio.mp3',
            onChanged: editable
                ? (v) => _setAttr(
                    'data-src',
                    StackiSettingsAttributes.safeLinkDestination(v) ?? '',
                  )
                : null,
            onToggleExpression: null,
          ),
          boolRow(
            rowKey: const ValueKey('stacki-settings-audio-controls'),
            label: 'Show controls',
            value: _tagHasBoolAttr(attrs, 'controls'),
            onChanged: (v) => _setBoolAttr('controls', v),
          ),
          boolRow(
            rowKey: const ValueKey('stacki-settings-audio-loop'),
            label: 'Loop audio',
            value: _tagHasBoolAttr(attrs, 'loop'),
            onChanged: (v) => _setBoolAttr('loop', v),
          ),
        ],
      );
    }

    if (tag == 'iframe' ||
        node.payload is MapPayload ||
        node.payload is EmbedPayload) {
      final mapPayload = node.payload is MapPayload
          ? node.payload as MapPayload
          : null;
      if (mapPayload != null) {
        final location = _tagAttrValue(attrs, 'data-location').isNotEmpty
            ? _tagAttrValue(attrs, 'data-location')
            : mapPayload.locationTitle;
        final address = _tagAttrValue(attrs, 'data-address').isNotEmpty
            ? _tagAttrValue(attrs, 'data-address')
            : mapPayload.address;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            sectionHeading('Map settings'),
            _AttrTextRow(
              key: const ValueKey('stacki-settings-map-location'),
              label: 'Location',
              value: location,
              isExpression: false,
              hint: 'Design Headquarters',
              onChanged: editable ? (v) => _setAttr('data-location', v) : null,
              onToggleExpression: null,
            ),
            _AttrTextRow(
              key: const ValueKey('stacki-settings-map-address'),
              label: 'Address',
              value: address,
              isExpression: false,
              hint: 'Jakarta, Indonesia',
              onChanged: editable ? (v) => _setAttr('data-address', v) : null,
              onToggleExpression: null,
            ),
          ],
        );
      }
      final embedPayload = node.payload is EmbedPayload
          ? node.payload as EmbedPayload
          : null;
      final currentSrc = _tagAttrValue(attrs, 'data-embed-src').isNotEmpty
          ? _tagAttrValue(attrs, 'data-embed-src')
          : (_tagAttrValue(attrs, 'src').isNotEmpty
                ? _tagAttrValue(attrs, 'src')
                : (embedPayload?.url ?? ''));
      final currentTitle = _tagAttrValue(attrs, 'title').isNotEmpty
          ? _tagAttrValue(attrs, 'title')
          : (embedPayload?.title ?? '');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionHeading('Embed settings'),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-embed-src'),
            label: 'Source URL',
            value: currentSrc,
            isExpression: false,
            hint: 'https://www.youtube.com/embed/...',
            onChanged: editable
                ? (v) => _setAttr(
                    'data-embed-src',
                    StackiSettingsAttributes.safeLinkDestination(v) ?? '',
                  )
                : null,
            onToggleExpression: null,
          ),
          _AttrTextRow(
            key: const ValueKey('stacki-settings-embed-title'),
            label: 'Title',
            value: currentTitle,
            isExpression: false,
            hint: 'Product walkthrough video',
            onChanged: editable ? (v) => _setAttr('title', v) : null,
            onToggleExpression: null,
          ),
        ],
      );
    }

    return const SizedBox.shrink();
  }
}

class _SettingsVisibilityToggle extends StatelessWidget {
  final bool visible;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _SettingsVisibilityToggle({
    required this.visible,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 132, maxWidth: 168),
      child: Container(
        key: const ValueKey('stacki-settings-visibility'),
        padding: const EdgeInsets.all(AppSpacing.xxs),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: Row(
          children: [
            Expanded(
              child: _VisibilitySegment(
                key: const ValueKey('stacki-settings-vis-visible'),
                label: 'Visible',
                selected: visible,
                enabled: enabled,
                onTap: enabled && !visible ? () => onChanged(true) : null,
              ),
            ),
            const SizedBox(width: AppSpacing.xxs),
            Expanded(
              child: _VisibilitySegment(
                key: const ValueKey('stacki-settings-vis-hidden'),
                label: 'Hidden',
                selected: !visible,
                enabled: enabled,
                onTap: enabled && visible ? () => onChanged(false) : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VisibilitySegment extends StatelessWidget {
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  const _VisibilitySegment({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          mouseCursor: enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          hoverColor: tokens.accent.withValues(alpha: 0.08),
          splashColor: tokens.accent.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(AppRadius.control - 2),
          child: Ink(
            decoration: BoxDecoration(
              color: selected
                  ? tokens.accent.withValues(alpha: 0.14)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.control - 2),
              border: selected
                  ? Border.all(
                      color: tokens.accent.withValues(alpha: 0.7),
                      width: AppBorder.thin,
                    )
                  : null,
            ),
            child: Container(
              constraints: const BoxConstraints(
                minHeight: AppControlSize.extraSmall,
              ),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: !enabled
                      ? tokens.textMuted.withValues(alpha: 0.55)
                      : selected
                      ? tokens.accent
                      : tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConfiguredInteractionRow extends StatelessWidget {
  final PrototypeInteraction interaction;
  final VoidCallback? onTap;
  final VoidCallback? onToggleEnabled;
  final VoidCallback? onRemove;

  const _ConfiguredInteractionRow({
    required this.interaction,
    required this.onTap,
    this.onToggleEnabled,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final triggerLabel = _prototypeTriggerLabel(interaction.trigger);
    final actionLabel = _prototypeActionLabel(interaction.action);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: Row(
          children: [
            Icon(
              _prototypeTriggerIcon(interaction.trigger),
              size: AppIconSize.compact,
              color: interaction.enabled ? tokens.accent : tokens.textMuted,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$triggerLabel → $actionLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.text,
                      fontSize: AppTypography.labelSize,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    interaction.enabled ? 'Enabled' : 'Disabled',
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontSize: AppTypography.metadataSize,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            UiBadge(
              interaction.isValid ? 'Valid' : 'Incomplete',
              variant: interaction.isValid
                  ? UiBadgeVariant.success
                  : UiBadgeVariant.warning,
            ),
            if (onToggleEnabled != null) ...[
              const SizedBox(width: AppSpacing.xxs),
              IconButton(
                key: ValueKey('stacki-interaction-toggle-${interaction.id}'),
                tooltip: interaction.enabled ? 'Disable' : 'Enable',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                iconSize: AppIconSize.compact,
                icon: Icon(
                  interaction.enabled ? LucideIcons.eye : LucideIcons.eyeOff,
                  color: tokens.textMuted,
                ),
                onPressed: onToggleEnabled,
              ),
            ],
            if (onRemove != null)
              IconButton(
                key: ValueKey('stacki-interaction-remove-${interaction.id}'),
                tooltip: 'Remove interaction',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                iconSize: AppIconSize.compact,
                icon: Icon(LucideIcons.trash2, color: tokens.textMuted),
                onPressed: onRemove,
              ),
          ],
        ),
      ),
    );
  }
}

class _TriggerPresetRow extends StatelessWidget {
  final PrototypeTrigger trigger;
  final int count;
  final VoidCallback? onTap;

  const _TriggerPresetRow({
    required this.trigger,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return InkWell(
      key: ValueKey('stacki-interaction-trigger-${trigger.name}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppControlSize.minimumHitTarget,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(
              color: tokens.panelBorder,
              width: AppBorder.thin,
            ),
          ),
          child: Row(
            children: [
              Icon(
                _prototypeTriggerIcon(trigger),
                size: AppIconSize.compact,
                color: count > 0 ? tokens.accent : tokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  _prototypeTriggerLabel(trigger),
                  style: TextStyle(
                    color: onTap == null
                        ? tokens.textMuted.withValues(alpha: 0.55)
                        : tokens.text,
                    fontSize: AppTypography.labelSize,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (count > 0) ...[
                UiBadge('$count', variant: UiBadgeVariant.secondary),
                const SizedBox(width: AppSpacing.xs),
              ],
              Icon(
                LucideIcons.chevronRight,
                size: AppIconSize.compact,
                color: tokens.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _prototypeTriggerLabel(PrototypeTrigger trigger) => switch (trigger) {
  PrototypeTrigger.tap => 'Tap / Click',
  PrototypeTrigger.hover => 'Hover',
  PrototypeTrigger.press => 'Press',
  PrototypeTrigger.drag => 'Drag',
  PrototypeTrigger.pageLoad => 'Page load',
  PrototypeTrigger.scrollIntoView => 'Scroll into view',
};

IconData _prototypeTriggerIcon(PrototypeTrigger trigger) => switch (trigger) {
  PrototypeTrigger.tap => LucideIcons.mousePointer,
  PrototypeTrigger.hover => LucideIcons.pointer,
  PrototypeTrigger.press => LucideIcons.hand,
  PrototypeTrigger.drag => LucideIcons.moveHorizontal,
  PrototypeTrigger.pageLoad => LucideIcons.globe,
  PrototypeTrigger.scrollIntoView => LucideIcons.eye,
};

String _prototypeActionLabel(PrototypeAction action) => switch (action) {
  PrototypeAction.navigate => 'Navigate',
  PrototypeAction.overlay => 'Open overlay',
  PrototypeAction.setState => 'Set state',
  PrototypeAction.openUrl => 'Open URL',
  PrototypeAction.back => 'Back',
  PrototypeAction.playMotionState => 'Play motion state',
};

/// Tag row for the Settings tab (batch 10): dropdown over the
/// semantic tag list (custom typed tags still listed) with the
/// per-tag description shown inside the menu and below the row,
/// plus the fx-expression toggle the free-text row used to carry.
/// Expression mode disables the dropdown (the tag is computed, not chosen).
class _SettingsTagRow extends StatefulWidget {
  final String value;
  final List<String> options;
  final bool isExpression;
  final ValueChanged<String>? onChanged;
  final ValueChanged<bool>? onToggleExpression;

  const _SettingsTagRow({
    required this.value,
    required this.options,
    required this.isExpression,
    required this.onChanged,
    required this.onToggleExpression,
  });

  @override
  State<_SettingsTagRow> createState() => _SettingsTagRowState();
}

class _SettingsTagRowState extends State<_SettingsTagRow> {
  final MenuController _menuController = MenuController();
  late final TextEditingController _exprController;
  final FocusNode _exprFocus = FocusNode();
  bool _editingExpr = false;

  @override
  void initState() {
    super.initState();
    _exprController = TextEditingController(text: widget.value);
    _exprFocus.addListener(_handleExprFocus);
  }

  @override
  void didUpdateWidget(covariant _SettingsTagRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editingExpr && _exprController.text != widget.value) {
      _exprController.text = widget.value;
    }
  }

  @override
  void dispose() {
    _exprFocus.removeListener(_handleExprFocus);
    _exprFocus.dispose();
    _exprController.dispose();
    super.dispose();
  }

  void _handleExprFocus() {
    final has = _exprFocus.hasFocus;
    if (_editingExpr == has) return;
    setState(() => _editingExpr = has);
    if (!has && widget.isExpression && widget.onChanged != null) {
      widget.onChanged!(_exprController.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final enabled = widget.onChanged != null && !widget.isExpression;
    final currentValue = widget.isExpression ? '' : widget.value;
    final selectedLabel = currentValue.isEmpty
        ? '(unset)'
        : _capitalizeTag(currentValue);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final menuMaxHeight = screenHeight > 400 ? 360.0 : screenHeight * 0.7;

    return Row(
      children: [
        Expanded(
          child: Text(
            widget.isExpression ? 'Tag (expression)' : 'Tag',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.labelSize,
            ),
          ),
        ),
        if (widget.onToggleExpression != null)
          UiIconButton(
            key: const ValueKey('stacki-attr-fx-Tag'),
            tooltip: 'Write an expression',
            icon: LucideIcons.squareFunction,
            selected: widget.isExpression,
            onPressed: () => widget.onToggleExpression!(!widget.isExpression),
          ),
        if (widget.isExpression)
          Expanded(
            child: UiTextField(
              key: const ValueKey('stacki-settings-tag-expr'),
              controller: _exprController,
              focusNode: _exprFocus,
              label: null,
              showVisibleLabel: false,
              hint: 'e.g. article',
              enabled: widget.onChanged != null,
              onSubmitted: widget.onChanged == null
                  ? null
                  : (v) => widget.onChanged!(v.trim()),
            ),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 112, maxWidth: 148),
            child: MenuAnchor(
              controller: _menuController,
              style: MenuStyle(
                backgroundColor: WidgetStatePropertyAll(tokens.panelElevated),
                surfaceTintColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                minimumSize: const WidgetStatePropertyAll(Size(240, 0)),
                maximumSize: WidgetStatePropertyAll(Size(280, menuMaxHeight)),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(tokens.panelRadius),
                    side: BorderSide(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
                  ),
                ),
              ),
              menuChildren: [
                for (final option in widget.options)
                  MenuItemButton(
                    leadingIcon: SizedBox(
                      width: AppControlSize.extraSmall,
                      child: option == currentValue
                          ? Icon(
                              LucideIcons.check,
                              size: AppIconSize.regular,
                              color: tokens.accent,
                            )
                          : null,
                    ),
                    onPressed: enabled ? () => widget.onChanged!(option) : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          option.isEmpty ? '(unset)' : _capitalizeTag(option),
                          style: TextStyle(
                            color: tokens.text,
                            fontSize: AppTypography.labelSize,
                            fontWeight: option == currentValue
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                        if (_semanticTagDescriptions[option.toLowerCase()]
                            case final desc?)
                          Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.xxs),
                            child: Text(
                              desc,
                              softWrap: true,
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: AppTypography.metadataSize,
                                height: 1.25,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
              builder: (context, controller, _) => Semantics(
                button: true,
                label: 'Tag',
                value: selectedLabel,
                expanded: controller.isOpen,
                enabled: enabled,
                child: InkWell(
                  key: const ValueKey('stacki-settings-tag'),
                  onTap: enabled
                      ? () {
                          if (controller.isOpen) {
                            controller.close();
                          } else {
                            controller.open();
                          }
                        }
                      : null,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  child: Container(
                    constraints: const BoxConstraints(
                      minHeight: AppControlSize.input,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: enabled ? tokens.panelElevated : tokens.panel,
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(
                        color: controller.isOpen
                            ? tokens.selection
                            : tokens.panelBorder,
                        width: controller.isOpen
                            ? AppBorder.focus
                            : AppBorder.thin,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            selectedLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: enabled
                                  ? tokens.text
                                  : tokens.textMuted.withValues(
                                      alpha: AppOpacity.disabled,
                                    ),
                              fontSize: AppTypography.labelSize,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Icon(
                          controller.isOpen
                              ? LucideIcons.chevronUp
                              : LucideIcons.chevronDown,
                          size: AppIconSize.regular,
                          color: tokens.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Per-tag settings section header (batch 10): uppercase section
/// label used by the header/footer settings blocks.
Widget _tagSettingsHeader(StackiSettingsAttributes attrs) {
  return Builder(
    builder: (context) {
      final tokens = context.appTokens;
      return Text(
        _tagSettingsHeading(attrs.tag).toUpperCase(),
        style: TextStyle(
          color: tokens.textMuted,
          fontSize: AppTypography.metadataSize,
          fontWeight: FontWeight.w600,
          letterSpacing: AppTypography.menuSectionTracking,
        ),
      );
    },
  );
}

/// Advanced labels interpolate the element's tag name the way the
/// studied Settings tab does ("Exclude Header's content from site
/// search results"); untagged elements keep the generic label.
String _tagSettingsLabel(StackiSettingsAttributes attrs, String generic) {
  final tag = attrs.tag.trim();
  if (tag.isEmpty) return generic;
  if (generic.startsWith('Keep in HTML')) {
    return 'Keep in HTML when hidden';
  }
  if (generic.startsWith('Exclude from')) {
    return "Exclude ${_capitalizeTag(tag)}'s content from site search results";
  }
  return generic;
}

/// Advanced export-flag checkbox row (batch 10): label + checkbox
/// bound to [StackiSettingsAttributes] booleans via the host's
/// Settings mutation updater. Disabled under readOnly (onChanged
/// null), 44px hit target.
class _SettingsAdvancedRow extends StatelessWidget {
  final String keyId;
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const _SettingsAdvancedRow({
    required this.keyId,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Semantics(
      toggled: value,
      enabled: onChanged != null,
      label: label,
      child: InkWell(
        key: ValueKey(keyId),
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppControlSize.minimumHitTarget,
          ),
          child: Row(
            children: [
              Icon(
                value ? LucideIcons.squareCheckBig : LucideIcons.square,
                size: AppIconSize.compact,
                color: onChanged == null
                    ? tokens.textMuted.withValues(alpha: 0.4)
                    : value
                    ? tokens.accent
                    : tokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: onChanged == null
                        ? tokens.textMuted.withValues(alpha: 0.55)
                        : tokens.text,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact inspector header (shadcn precision): element icon,
/// display name, and semantic tag/type badge above the tab bar.
class _InspectorHeader extends ConsumerWidget {
  final CanvasNode node;
  final StackiStyle style;

  const _InspectorHeader({required this.node, required this.style});

  static IconData _iconForNode(CanvasNode node, String tag) {
    if (tag == 'body') return LucideIcons.layoutTemplate;
    if (tag == 'header') return LucideIcons.panelTop;
    if (tag == 'footer') return LucideIcons.panelBottom;
    if (tag == 'nav') return LucideIcons.navigation;
    if (tag == 'main' || tag == 'section') return LucideIcons.layoutGrid;
    return switch (node.type) {
      NodeType.frame => LucideIcons.frame,
      NodeType.text => LucideIcons.type,
      NodeType.image => LucideIcons.image,
      NodeType.linkCard => LucideIcons.link,
      NodeType.codeBlock => LucideIcons.code,
      NodeType.component => LucideIcons.component,
      NodeType.videoCard => LucideIcons.video,
      NodeType.audioCard => LucideIcons.audioLines,
      NodeType.mapCard => LucideIcons.mapPin,
      NodeType.embed => LucideIcons.globe,
      _ => LucideIcons.square,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final tag = style.settingsAttributes.tag.trim().toLowerCase();
    final rawName = node.name?.trim();
    final title = (rawName != null && rawName.isNotEmpty)
        ? rawName
        : (tag.isNotEmpty ? _capitalizeTag(tag) : node.type.name);
    final badgeLabel = tag.isNotEmpty ? '<$tag>' : node.type.name;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tokens.panel,
              borderRadius: BorderRadius.circular(AppRadius.control - 2),
              border: Border.all(
                color: tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Icon(
              _iconForNode(node, tag),
              size: AppIconSize.small,
              color: tokens.accent,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tokens.text,
                fontSize: AppTypography.bodySmallSize,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          UiBadge(badgeLabel, variant: UiBadgeVariant.outline),
        ],
      ),
    );
  }
}

/// Hairline separator between major inspector groups (DESIGN.md: 1px
/// divider + generous vertical breathing room above the next heading).
class _SectionDivider extends StatelessWidget {
  const _SectionDivider();

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Container(height: AppBorder.thin, color: tokens.panelBorder),
    );
  }
}

/// Base selector block (study §5.12.3): .class switch, Add-a-selector,
/// Context bar (Stacki RE 1.4.30: context select + follow-canvas pin
/// + pseudo-state selector). Edits under a non-base context write
/// partial overrides; the bar shows the active query and offers a
/// clear for the current context layer.
class _ContextBar extends ConsumerWidget {
  final StackiStyleContext context;
  final bool followCanvas;
  final void Function(StackiBreakpointContext, StackiPseudoState)
  onContextChanged;
  final ValueChanged<bool> onFollowChanged;
  final bool hasOverride;
  final VoidCallback? onClearContext;

  const _ContextBar({
    required this.context,
    required this.followCanvas,
    required this.onContextChanged,
    required this.onFollowChanged,
    required this.hasOverride,
    required this.onClearContext,
  });

  /// Project-configured breakpoint label/query (batch 9
  /// completion): label override wins for display; bounds override
  /// replaces the built-in queryHint when set. Keys stay enum
  /// names — serialization never changes.
  String _breakpointLabel(WidgetRef ref, StackiBreakpointContext bp) =>
      ref
          .read(designTokenSetProvider)
          .stackiProject
          .breakpointLabelOf(bp.name) ??
      bp.label;

  String _breakpointItemLabel(WidgetRef ref, StackiBreakpointContext bp) {
    final cfg = ref.read(designTokenSetProvider).stackiProject;
    String? hint;
    for (final e in cfg.breakpointOverrides) {
      if (e.key != bp.name) continue;
      if (e.minWidthPx != null) hint = '>= ${e.minWidthPx!.toInt()}px';
      if (e.maxWidthPx != null) hint = '<= ${e.maxWidthPx!.toInt()}px';
    }
    return '${_breakpointLabel(ref, bp)} ${hint ?? bp.queryHint}';
  }

  @override
  Widget build(BuildContext buildContext, WidgetRef ref) {
    final tokens = buildContext.appTokens;
    final effective = context;
    return Container(
      key: const ValueKey('stacki-context-bar'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(tokens.panelRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Context',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                    fontWeight: FontWeight.bold,
                    letterSpacing: AppTypography.inspectorSectionLabelTracking,
                  ),
                ),
              ),
              UiSwitch(
                key: const ValueKey('stacki-context-follow'),
                value: followCanvas,
                semanticsLabel: 'Follow canvas width',
                onChange: onFollowChanged,
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'Follow',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: UiSelect<StackiBreakpointContext>(
                  key: const ValueKey('stacki-context-breakpoint'),
                  label: null,
                  value: effective.breakpoint,
                  items: {
                    for (final bp in StackiBreakpointContext.values)
                      _breakpointItemLabel(ref, bp): bp,
                  },
                  onChanged: (bp) {
                    if (bp == null) return;
                    onContextChanged(bp, effective.pseudo);
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: UiSelect<StackiPseudoState>(
                  key: const ValueKey('stacki-context-pseudo'),
                  label: null,
                  value: effective.pseudo,
                  items: {
                    for (final ps in StackiPseudoState.values) ps.label: ps,
                  },
                  onChanged: (ps) {
                    if (ps == null) return;
                    onContextChanged(effective.breakpoint, ps);
                  },
                ),
              ),
            ],
          ),
          if (!effective.isBase) ...[
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: UiBadge(
                    hasOverride
                        ? 'Editing ${_breakpointLabel(ref, effective.breakpoint)}${effective.pseudo.suffix}'
                        : 'Scope: ${_breakpointLabel(ref, effective.breakpoint)}${effective.pseudo.suffix}',
                    variant: hasOverride
                        ? UiBadgeVariant.secondary
                        : UiBadgeVariant.outline,
                  ),
                ),
                if (hasOverride && onClearContext != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  UiButton(
                    key: const ValueKey('stacki-context-clear'),
                    variant: UiButtonVariant.ghost,
                    size: UiButtonSize.xs,
                    onPressed: onClearContext,
                    child: const Text('Clear'),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// hide-global/hide-inherited checkboxes, style-source menubutton,
/// plus the node's identity rows kept from the original panel.
class _BaseSection extends ConsumerWidget {
  final CanvasNode node;
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;

  final bool editable;

  /// Pending-review flag (batch 9 completion): when the panel holds
  /// an unapplied plan, the selector row shows a dirty dot; with no
  /// plan it shows the saved state. Driven by the panel's
  /// `_pendingPlan != null`, not by the document store.
  final bool hasPendingChanges;

  /// Opens the project Variables / design token manager.
  final VoidCallback? onOpenVariables;

  const _BaseSection({
    required this.node,
    required this.style,
    required this.upd,
    required this.editable,
    this.hasPendingChanges = false,
    this.onOpenVariables,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.appTokens;
    final name = node.name?.trim();
    final effective = style;
    final hideGlobals = ref.watch(stackiHideGlobalSelectorsProvider);
    final hideInherited = ref.watch(stackiHideInheritedStylesProvider);
    final globalCount = stackiGlobalSelectorCount(effective);
    final inheritedCount = stackiInheritedLayerCount(effective);
    // Pinned selectors stay visible even under hide-globals (batch 9
    // completion): the pin is the escape hatch from the filter.
    // Project keep-list (batch 9 completion) is the project-level
    // twin: selectors the project always keeps visible survive
    // hide-globals regardless of per-node pin state.
    final tokenSet = ref.watch(designTokenSetProvider);
    final projectConfig = tokenSet.stackiProject;
    final tokenCount = tokenSet.entries.length;
    final allModes = <String>{
      ...tokenSet.modes,
      for (final collection in tokenSet.collections) ...collection.modes,
    }.toList(growable: false);
    final modeCount = allModes.length;
    final activeClass = _activeClass(style);
    final classes = <String, StackiStyle>{};
    var sharedCount = 1;
    for (final item in ref.watch(documentNodesProvider)) {
      if (item.id == node.id) continue;
      final candidate = item.payload.stackiStyle;
      if (candidate == null) continue;
      final className = _activeClass(candidate);
      if (className == null) continue;
      if (className == activeClass) sharedCount++;
      classes.putIfAbsent(className, () => candidate);
    }
    final selectorKept = projectConfig.keepsSelector(style.selectorCss);
    final chips = hideGlobals && !style.selectorPinned && !selectorKept
        ? const <String>[]
        : stackiSelectorChips(style);
    final showInheritedRow = !hideInherited || inheritedCount == 0;
    return StackiSectionShell(
      heading: 'Base',
      children: [
        StackiFieldRow(
          label: 'Type',
          child: Text(
            node.type.name,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: tokens.text,
              fontSize: AppTypography.labelSize,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        StackiFieldRow(
          label: 'Name',
          child: Text(
            name == null || name.isEmpty ? '—' : name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: tokens.text,
              fontSize: AppTypography.labelSize,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Row(
          children: [
            // Save-status dot (batch 9 completion): warning while a
            // review plan is pending, success when saved/clean.
            Tooltip(
              message: hasPendingChanges
                  ? 'Unsaved changes — review pending'
                  : 'Saved',
              child: Container(
                key: const ValueKey('stacki-selector-save-status'),
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hasPendingChanges ? tokens.warning : tokens.success,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                'Selector',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            // Project keep-list toggle (batch 9 completion): adds/
            // removes this selector from the project keep-list so
            // it stays visible under hide-globals on every node.
            Tooltip(
              message: selectorKept
                  ? 'Remove from project keep-list'
                  : 'Keep in project',
              child: InkWell(
                key: const ValueKey('stacki-selector-keep'),
                onTap: style.selectorCss == null
                    ? null
                    : () {
                        final notifier = ref.read(
                          designTokenSetProvider.notifier,
                        );
                        if (selectorKept) {
                          notifier.unkeepSelector(style.selectorCss!);
                        } else {
                          notifier.keepSelector(style.selectorCss!);
                        }
                      },
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: Container(
                  width: AppControlSize.minimumHitTarget,
                  height: AppControlSize.minimumHitTarget,
                  alignment: Alignment.center,
                  child: Icon(
                    selectorKept
                        ? LucideIcons.bookmarkCheck
                        : LucideIcons.bookmark,
                    size: AppIconSize.compact,
                    color: selectorKept ? tokens.accent : tokens.textMuted,
                  ),
                ),
              ),
            ),
            // Pin toggle (batch 9 completion): keeps the selector chip
            // visible even when hide-global-selectors is on.
            Tooltip(
              message: style.selectorPinned ? 'Unpin selector' : 'Pin selector',
              child: InkWell(
                key: const ValueKey('stacki-selector-pin'),
                onTap: () =>
                    upd((s) => s.copyWith(selectorPinned: !s.selectorPinned)),
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: Container(
                  width: AppControlSize.minimumHitTarget,
                  height: AppControlSize.minimumHitTarget,
                  alignment: Alignment.center,
                  child: Icon(
                    style.selectorPinned ? LucideIcons.pin : LucideIcons.pinOff,
                    size: AppIconSize.compact,
                    color: style.selectorPinned
                        ? tokens.accent
                        : tokens.textMuted,
                  ),
                ),
              ),
            ),
            UiSwitch(
              key: const ValueKey('stacki-selector-toggle'),
              value: style.selectorActive,
              semanticsLabel: 'Selector active',
              onChange: (v) => upd((s) => s.copyWith(selectorActive: v)),
            ),
          ],
        ),
        if (sharedCount > 1)
          Text(
            'Style edits apply to $sharedCount elements on this page.',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.metadataSize,
            ),
          ),
        if (classes.isNotEmpty)
          UiSelect<String>(
            key: const ValueKey('stacki-reuse-class'),
            hint: 'Reuse class',
            enabled: editable,
            items: {for (final key in classes.keys.toList()..sort()) key: key},
            value: classes.containsKey(activeClass) ? activeClass : null,
            onChanged: (name) {
              final source = classes[name];
              if (source == null || name == activeClass) return;
              upd(
                (current) => current
                    .applyClassChanges(StackiStyle.empty, source)
                    .copyWith(selectorCss: name, selectorActive: true),
              );
            },
          ),
        StackiCssTextRow(
          label: 'Add a selector',
          value: style.selectorCss,
          hint: '.card:hover',
          fieldKey: 'stacki-selector-field',
          onChanged: (v) => upd((s) {
            final source = classes[v?.trim()];
            final next = source == null || v?.trim() == activeClass
                ? s
                : s.applyClassChanges(StackiStyle.empty, source);
            return next.copyWith(selectorCss: v, selectorActive: v != null);
          }),
        ),
        StackiCssTextRow(
          label: 'Style source',
          value: style.styleSourceCss,
          hint: '<style is:global>',
          fieldKey: 'stacki-style-source',
          onChanged: (v) => upd((s) => s.copyWith(styleSourceCss: v)),
        ),
        // Embed row (batch 9 completion): snippet persisted with the
        // selector (e.g. a <link> to a shared stylesheet).
        StackiCssTextRow(
          label: 'Embed',
          value: style.embedCss,
          hint: '<link rel="stylesheet" ...>',
          fieldKey: 'stacki-selector-embed',
          onChanged: (v) => upd((s) => s.copyWith(embedCss: v)),
        ),
        // Selector chips (batch 9): the active selector renders as a
        // removable shadcn-style pill; hiding globals collapses the row.
        if (chips.isNotEmpty)
          Wrap(
            key: const ValueKey('stacki-selector-chips'),
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final chip in chips)
                Container(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.sm,
                    AppSpacing.xxs,
                    AppSpacing.xs,
                    AppSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.accentSoft,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: tokens.accent.withValues(alpha: 0.4),
                      width: AppBorder.thin,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        chip,
                        style: TextStyle(
                          color: tokens.text,
                          fontSize: AppTypography.labelSize,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Semantics(
                        button: true,
                        label: 'Remove selector $chip',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          onTap: () => upd(
                            (s) => s.copyWith(
                              selectorCss: null,
                              selectorActive: false,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              LucideIcons.x,
                              size: AppIconSize.small,
                              color: tokens.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        _VariableModesStrip(
          tokenSet: tokenSet,
          tokenCount: tokenCount,
          modeCount: modeCount,
          allModes: allModes,
          style: style,
          editable: editable,
          upd: upd,
          onOpenVariables: onOpenVariables,
        ),
        _HideFilterRow(
          key: const ValueKey('stacki-hide-global-selectors'),
          label: 'Hide global selectors ($globalCount)',
          value: hideGlobals,
          onChanged: (v) =>
              ref.read(stackiHideGlobalSelectorsProvider.notifier).state = v,
        ),
        if (showInheritedRow)
          _HideFilterRow(
            key: const ValueKey('stacki-hide-inherited-styles'),
            label: 'Hide inherited styles ($inheritedCount)',
            value: hideInherited,
            onChanged: (v) =>
                ref.read(stackiHideInheritedStylesProvider.notifier).state = v,
          ),
      ],
    );
  }
}

/// Variable modes strip in [_BaseSection]: shows token/mode count,
/// opens the variable manager, and exposes active mode + per-selector
/// collection mode overrides when modes or collections are configured.
class _VariableModesStrip extends ConsumerStatefulWidget {
  final DesignTokenSet tokenSet;
  final int tokenCount;
  final int modeCount;
  final List<String> allModes;
  final StackiStyle style;
  final bool editable;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final VoidCallback? onOpenVariables;

  const _VariableModesStrip({
    required this.tokenSet,
    required this.tokenCount,
    required this.modeCount,
    required this.allModes,
    required this.style,
    required this.editable,
    required this.upd,
    required this.onOpenVariables,
  });

  @override
  ConsumerState<_VariableModesStrip> createState() =>
      _VariableModesStripState();
}

class _VariableModesStripState extends ConsumerState<_VariableModesStrip> {
  String? _selectedCollectionId;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final tokenSet = widget.tokenSet;
    final sortedCollections = [...tokenSet.collections]
      ..sort((a, b) => a.order.compareTo(b.order));
    final targetCollection = sortedCollections.isEmpty
        ? null
        : (sortedCollections
                  .where((c) => c.id == _selectedCollectionId)
                  .firstOrNull ??
              sortedCollections.first);
    final showActiveMode =
        widget.allModes.length > 1 ||
        tokenSet.collections.any((c) => c.modes.length > 1);
    final activeModeValue = widget.allModes.contains(tokenSet.activeMode)
        ? tokenSet.activeMode
        : widget.allModes.firstOrNull;
    final collectionItems = <String, String>{};
    for (final c in sortedCollections) {
      final label = collectionItems.containsKey(c.name)
          ? '${c.name} (${c.id})'
          : c.name;
      collectionItems[label] = c.id;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.database,
                size: AppIconSize.compact,
                color: tokens.textMuted,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  '${widget.tokenCount} ${widget.tokenCount == 1 ? 'variable' : 'variables'} · ${widget.modeCount} ${widget.modeCount == 1 ? 'mode' : 'modes'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.metadataSize,
                  ),
                ),
              ),
              UiButton(
                key: const ValueKey('stacki-variable-modes-open'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.xs,
                onPressed: widget.onOpenVariables,
                prefix: const Icon(LucideIcons.plus, size: AppIconSize.small),
                child: const Text('Variables'),
              ),
            ],
          ),
          if (showActiveMode && widget.allModes.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            UiSelect<String>(
              key: const ValueKey('stacki-active-variable-mode'),
              label: 'Active mode',
              items: {for (final m in widget.allModes) m: m},
              value: activeModeValue,
              enabled: widget.editable,
              onChanged: (mode) {
                if (mode == null) return;
                ref.read(designTokenSetProvider.notifier).setActiveMode(mode);
              },
            ),
          ],
          if (widget.editable && targetCollection != null) ...[
            if (sortedCollections.length > 1) ...[
              const SizedBox(height: AppSpacing.xs),
              UiSelect<String>(
                key: const ValueKey('stacki-selector-override-collection'),
                label: 'Collection override',
                items: collectionItems,
                value: targetCollection.id,
                onChanged: (id) {
                  if (id != null) setState(() => _selectedCollectionId = id);
                },
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            UiSelect<String>(
              key: const ValueKey('stacki-selector-mode-override'),
              label: sortedCollections.length == 1
                  ? '${targetCollection.name} mode'
                  : 'Selector mode',
              items: {
                'Inherit (${tokenSet.activeMode})': '',
                for (final m in targetCollection.modes) m: m,
              },
              value:
                  targetCollection.modes.contains(
                    widget.style.variableModeOverrides[targetCollection.id],
                  )
                  ? widget.style.variableModeOverrides[targetCollection.id]
                  : '',
              onChanged: (mode) {
                widget.upd((s) {
                  final next = Map<String, String>.from(
                    s.variableModeOverrides,
                  );
                  if (mode == null || mode.isEmpty) {
                    next.remove(targetCollection.id);
                  } else {
                    next[targetCollection.id] = mode;
                  }
                  return s.copyWith(
                    variableModeOverrides: Map<String, String>.unmodifiable(
                      next,
                    ),
                  );
                });
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// One hide-filter toggle row for the Base section (batch 9).
class _HideFilterRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _HideFilterRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.labelSize,
            ),
          ),
        ),
        UiSwitch(value: value, semanticsLabel: label, onChange: onChanged),
      ],
    );
  }
}

/// CSS Code disclosure: read-only rendered declarations (study §5.13:
/// the editor crashed on a malformed embed; here it is a safe preview
/// with a "No matching CSS rules." empty pill, per §5.14 photo).
/// Editable CSS Code (Stacki: CodeMirror editor; batch 5). The text is
/// seeded from [StackiStyle.toCssText] and Apply parses it through
/// [StackiStyle.applyCssText]: known declarations map to typed fields,
/// unknown properties are preserved as custom properties and named in
/// the section, malformed fragments refuse with their reason. Parse
/// failures surface inline — nothing is silently dropped. The editor
/// only rebuilds from the committed style while unfocused, so typing
/// is never clobbered; after Apply the section switches back to the
/// canonical (re-serialized) text, matching Stacki's live-rule writes.
class _CssCodeSection extends StatefulWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;

  const _CssCodeSection({
    required this.style,
    required this.upd,
    required this.update,
  });

  @override
  State<_CssCodeSection> createState() => _CssCodeSectionState();
}

class _CssCodeSectionState extends State<_CssCodeSection> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _editing = false;
  String? _status;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.style.toCssText());
    _focusNode.addListener(_handleFocus);
  }

  @override
  void didUpdateWidget(covariant _CssCodeSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && _controller.text != widget.style.toCssText()) {
      _controller.text = widget.style.toCssText();
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocus);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocus() {
    final has = _focusNode.hasFocus;
    if (_editing != has) setState(() => _editing = has);
  }

  void _apply() {
    final result = widget.style.applyCssText(_controller.text);
    if (result.errors.isNotEmpty) {
      setState(() {
        _statusIsError = true;
        _status = result.errors.join('\n');
      });
      return;
    }
    final unknown = result.unknownProperties.toSet().join(', ');
    setState(() {
      _statusIsError = false;
      _status = unknown.isEmpty
          ? 'Applied.'
          : 'Applied. Unknown properties kept as custom: $unknown';
    });
    widget.upd((_) => result.style);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final editable = widget.update != null;
    final empty = widget.style.toCssText().isEmpty;
    return StackiDisclosure(
      title: 'CSS Code',
      child: Container(
        key: const ValueKey('stacki-css-code'),
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: tokens.panel,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (empty && !_editing)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(
                  'No matching CSS rules.',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
              ),
            UiTextField(
              key: const ValueKey('stacki-css-code-field'),
              controller: _controller,
              focusNode: _focusNode,
              label: null,
              showVisibleLabel: false,
              hint: 'display: block;\nwidth: 200px;',
              enabled: editable,
              minLines: 4,
              maxLines: 10,
              textStyle: TextStyle(
                color: tokens.text,
                fontSize: AppTypography.metadataSize,
                fontFamily: 'monospace',
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (editable) ...[
              const SizedBox(height: AppSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: UiButton(
                  key: const ValueKey('stacki-css-apply'),
                  variant: UiButtonVariant.outline,
                  size: UiButtonSize.sm,
                  onPressed: _apply,
                  child: const Text('Apply CSS'),
                ),
              ),
            ],
            if (_status != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                _status!,
                style: TextStyle(
                  color: _statusIsError ? tokens.danger : tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Flex/Grid Child (study §5.13 live): sizing segmented, customize
/// switch, column/row start/end, align/justify self, order.
class _FlexGridChildSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;
  final bool initiallyExpanded;

  const _FlexGridChildSection({
    required this.style,
    required this.upd,
    required this.update,
    this.initiallyExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiDisclosure(
      title: 'Flex/Grid Child',
      initiallyExpanded: initiallyExpanded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StackiPictogramRow<StackiFlexSizingMode>(
            label: 'Sizing',
            value: style.flexChildSizing,
            icons: const {
              StackiFlexSizingMode.shrinkIfNeeded: LucideIcons.chevronsDown,
              StackiFlexSizingMode.growIfPossible: LucideIcons.chevronsUp,
              StackiFlexSizingMode.dontShrinkOrGrow: LucideIcons.ban,
            },
            labels: const {
              StackiFlexSizingMode.shrinkIfNeeded: 'Shrink if needed',
              StackiFlexSizingMode.growIfPossible: 'Grow if possible',
              StackiFlexSizingMode.dontShrinkOrGrow: "Don't shrink or grow",
            },
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(flexChildSizing: v))
                : null,
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Customize grow and shrink behavior',
                  style: TextStyle(
                    color: context.appTokens.textMuted,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
              ),
              UiSwitch(
                key: const ValueKey('stacki-flex-customize'),
                value: style.flexChildCustomize,
                semanticsLabel: 'Customize grow and shrink behavior',
                enabled: editable,
                onChange: editable
                    ? (v) => upd((s) => s.copyWith(flexChildCustomize: v))
                    : null,
              ),
            ],
          ),
          StackiCssTextRow(
            label: 'Column start',
            value: style.columnStart,
            hint: 'auto',
            fieldKey: 'stacki-column-start',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(columnStart: v))
                : null,
          ),
          StackiCssTextRow(
            label: 'Column end',
            value: style.columnEnd,
            hint: 'span 1',
            fieldKey: 'stacki-column-end',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(columnEnd: v))
                : null,
          ),
          StackiCssTextRow(
            label: 'Row start',
            value: style.rowStart,
            hint: 'auto',
            fieldKey: 'stacki-row-start',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(rowStart: v))
                : null,
          ),
          StackiCssTextRow(
            label: 'Row end',
            value: style.rowEnd,
            hint: 'span 1',
            fieldKey: 'stacki-row-end',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(rowEnd: v))
                : null,
          ),
          StackiPictogramRow<StackiAlignSelfMode>(
            label: 'Align self',
            value: style.alignSelf,
            icons: const {
              StackiAlignSelfMode.auto: LucideIcons.alignLeft,
              StackiAlignSelfMode.start: LucideIcons.arrowUpToLine,
              StackiAlignSelfMode.center: LucideIcons.alignCenterVertical,
              StackiAlignSelfMode.end: LucideIcons.arrowDownToLine,
              StackiAlignSelfMode.stretch: LucideIcons.maximize2,
              StackiAlignSelfMode.baseline: LucideIcons.alignJustify,
            },
            labels: const {
              StackiAlignSelfMode.auto: 'Auto',
              StackiAlignSelfMode.start: 'Start',
              StackiAlignSelfMode.center: 'Center',
              StackiAlignSelfMode.end: 'End',
              StackiAlignSelfMode.stretch: 'Stretch',
              StackiAlignSelfMode.baseline: 'Baseline',
            },
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(alignSelf: v))
                : null,
          ),
          StackiPictogramRow<StackiJustifySelfMode>(
            label: 'Justify self',
            value: style.justifySelf,
            icons: const {
              StackiJustifySelfMode.auto: LucideIcons.alignLeft,
              StackiJustifySelfMode.start: LucideIcons.alignLeft,
              StackiJustifySelfMode.center: LucideIcons.alignCenter,
              StackiJustifySelfMode.end: LucideIcons.alignRight,
              StackiJustifySelfMode.stretch: LucideIcons.maximize2,
              StackiJustifySelfMode.baseline: LucideIcons.alignJustify,
            },
            labels: const {
              StackiJustifySelfMode.auto: 'Auto',
              StackiJustifySelfMode.start: 'Start',
              StackiJustifySelfMode.center: 'Center',
              StackiJustifySelfMode.end: 'End',
              StackiJustifySelfMode.stretch: 'Stretch',
              StackiJustifySelfMode.baseline: 'Baseline',
            },
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(justifySelf: v))
                : null,
          ),
          StackiPictogramRow<StackiOrderMode>(
            label: 'Order',
            value: style.order,
            icons: const {
              StackiOrderMode.defaultOrder: LucideIcons.listOrdered,
              StackiOrderMode.first: LucideIcons.chevronFirst,
              StackiOrderMode.last: LucideIcons.chevronLast,
            },
            labels: const {
              StackiOrderMode.defaultOrder: 'Default order',
              StackiOrderMode.first: 'First',
              StackiOrderMode.last: 'Last',
            },
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(order: v))
                : null,
          ),
        ],
      ),
    );
  }
}

/// Layout: Display radios + More display options + Flex/Grid/Inline
/// settings disclosures (study §5.12.3, §5.13, §5.15).
class _LayoutSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;
  final CanvasNode node;

  const _LayoutSection({
    required this.style,
    required this.upd,
    required this.update,
    required this.node,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    final isFlex =
        style.display == StackiDisplay.flex ||
        style.display == StackiDisplay.inlineFlex;
    final isGrid =
        style.display == StackiDisplay.grid ||
        style.display == StackiDisplay.inlineGrid;
    return StackiSectionShell(
      heading: 'Layout',
      children: [
        // Display pictograms (batch 9): block/flex/grid/none glyphs.
        StackiPictogramRow<StackiDisplay>(
          key: const ValueKey('stacki-display-main'),
          label: 'Display',
          value: style.display,
          icons: const {
            StackiDisplay.block: LucideIcons.square,
            StackiDisplay.flex: LucideIcons.columns2,
            StackiDisplay.grid: LucideIcons.layoutGrid,
            StackiDisplay.none: LucideIcons.eyeOff,
          },
          labels: const {
            StackiDisplay.block: 'Block',
            StackiDisplay.flex: 'Flex',
            StackiDisplay.grid: 'Grid',
            StackiDisplay.none: 'None',
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(display: v))
              : null,
        ),
        StackiSegmentedRow<StackiDisplay>(
          label: 'More display options',
          value: style.display,
          options: const {
            'Inline-block': StackiDisplay.inlineBlock,
            'Inline-flex': StackiDisplay.inlineFlex,
            'Inline-grid': StackiDisplay.inlineGrid,
            'Inline': StackiDisplay.inline,
            'None': StackiDisplay.none,
            'Contents': StackiDisplay.contents,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(display: v))
              : null,
        ),
        StackiDisclosure(
          title: 'Flex settings',
          child: isFlex
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StackiPictogramRow<StackiFlexDirectionMode>(
                      label: 'Direction',
                      value: style.flexDirection,
                      icons: const {
                        StackiFlexDirectionMode.row: LucideIcons.arrowRight,
                        StackiFlexDirectionMode.rowReverse:
                            LucideIcons.arrowLeft,
                        StackiFlexDirectionMode.column: LucideIcons.arrowDown,
                        StackiFlexDirectionMode.columnReverse:
                            LucideIcons.arrowUp,
                      },
                      labels: const {
                        StackiFlexDirectionMode.row: 'Row',
                        StackiFlexDirectionMode.rowReverse: 'Row reverse',
                        StackiFlexDirectionMode.column: 'Column',
                        StackiFlexDirectionMode.columnReverse: 'Column reverse',
                      },
                      onChanged: editable
                          ? (v) => upd((s) => s.copyWith(flexDirection: v))
                          : null,
                    ),
                    StackiPictogramRow<StackiFlexAlignItemsMode>(
                      label: 'Align items',
                      value: style.flexAlignItems,
                      icons: const {
                        StackiFlexAlignItemsMode.auto: LucideIcons.alignLeft,
                        StackiFlexAlignItemsMode.start:
                            LucideIcons.arrowUpToLine,
                        StackiFlexAlignItemsMode.center:
                            LucideIcons.alignCenterVertical,
                        StackiFlexAlignItemsMode.end:
                            LucideIcons.arrowDownToLine,
                        StackiFlexAlignItemsMode.stretch: LucideIcons.maximize2,
                        StackiFlexAlignItemsMode.baseline:
                            LucideIcons.alignJustify,
                      },
                      labels: const {
                        StackiFlexAlignItemsMode.auto: 'Normal',
                        StackiFlexAlignItemsMode.start: 'Start',
                        StackiFlexAlignItemsMode.center: 'Center',
                        StackiFlexAlignItemsMode.end: 'End',
                        StackiFlexAlignItemsMode.stretch: 'Stretch',
                        StackiFlexAlignItemsMode.baseline: 'Baseline',
                      },
                      onChanged: editable
                          ? (v) => upd((s) => s.copyWith(flexAlignItems: v))
                          : null,
                    ),
                    StackiPictogramRow<StackiFlexJustifyContentMode>(
                      label: 'Justify content',
                      value: style.flexJustifyContent,
                      icons: const {
                        StackiFlexJustifyContentMode.start:
                            LucideIcons.alignLeft,
                        StackiFlexJustifyContentMode.center:
                            LucideIcons.alignCenter,
                        StackiFlexJustifyContentMode.end:
                            LucideIcons.alignRight,
                        StackiFlexJustifyContentMode.stretch:
                            LucideIcons.maximize2,
                        StackiFlexJustifyContentMode.spaceBetween:
                            LucideIcons.alignHorizontalSpaceBetween,
                        StackiFlexJustifyContentMode.spaceAround:
                            LucideIcons.alignHorizontalSpaceAround,
                        StackiFlexJustifyContentMode.spaceEvenly:
                            LucideIcons.alignHorizontalDistributeCenter,
                      },
                      labels: const {
                        StackiFlexJustifyContentMode.start: 'Start',
                        StackiFlexJustifyContentMode.center: 'Center',
                        StackiFlexJustifyContentMode.end: 'End',
                        StackiFlexJustifyContentMode.stretch: 'Stretch',
                        StackiFlexJustifyContentMode.spaceBetween:
                            'Space between',
                        StackiFlexJustifyContentMode.spaceAround:
                            'Space around',
                        StackiFlexJustifyContentMode.spaceEvenly:
                            'Space evenly',
                      },
                      onChanged: editable
                          ? (v) => upd((s) => s.copyWith(flexJustifyContent: v))
                          : null,
                    ),
                  ],
                )
              : Text(
                  'Flex container settings appear in Flex display mode.',
                  style: TextStyle(
                    color: context.appTokens.textMuted,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
        ),
        StackiDisclosure(
          title: 'Grid settings',
          child: isGrid
              ? _GridSettingsBody(style: style, upd: upd, editable: editable)
              : Text(
                  'Grid settings appear in Grid display mode.',
                  style: TextStyle(
                    color: context.appTokens.textMuted,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
        ),
        StackiDisclosure(
          title: 'Inline settings',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StackiPictogramRow<StackiAlignSelfMode>(
                label: 'Align Y',
                value: style.inlineAlignY,
                icons: const {
                  StackiAlignSelfMode.auto: LucideIcons.alignLeft,
                  StackiAlignSelfMode.start: LucideIcons.arrowUpToLine,
                  StackiAlignSelfMode.center: LucideIcons.alignCenterVertical,
                  StackiAlignSelfMode.end: LucideIcons.arrowDownToLine,
                  StackiAlignSelfMode.stretch: LucideIcons.maximize2,
                  StackiAlignSelfMode.baseline: LucideIcons.alignJustify,
                },
                labels: const {
                  StackiAlignSelfMode.auto: 'Auto',
                  StackiAlignSelfMode.start: 'Start',
                  StackiAlignSelfMode.center: 'Center',
                  StackiAlignSelfMode.end: 'End',
                  StackiAlignSelfMode.stretch: 'Stretch',
                  StackiAlignSelfMode.baseline: 'Baseline',
                },
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(inlineAlignY: v))
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Grid settings body (study §5.15 live: columns/rows counts with
/// steppers, Configure grid sheet, direction, dense, 3×3 align
/// pictograms, Align X/Y, justify/align-content, Gap). Count mode
/// shows steppers; Custom shows per-track CSS fields; Subgrid shows
/// the `subgrid` token. Areas paint a rows×cols grid of named cells.
class _GridSettingsBody extends ConsumerWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final bool editable;

  const _GridSettingsBody({
    required this.style,
    required this.upd,
    required this.editable,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StackiSegmentedRow<StackiGridTrackMode>(
          label: 'Columns mode',
          value: style.gridColumnsMode,
          options: const {
            'Count': StackiGridTrackMode.count,
            'Custom': StackiGridTrackMode.custom,
            'Subgrid': StackiGridTrackMode.subgrid,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(gridColumnsMode: v))
              : null,
        ),
        if (style.gridColumnsMode == StackiGridTrackMode.count)
          StackiNumberRow(
            label: 'Grid columns',
            value: (style.gridColumns ?? 0).toDouble(),
            fieldKey: 'stacki-grid-columns',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(gridColumns: v.toInt()))
                : null,
          )
        else if (style.gridColumnsMode == StackiGridTrackMode.custom)
          _TrackListEditor(
            label: 'Column tracks',
            tracks: style.gridColumnTracks,
            editable: editable,
            onChanged: (tracks) =>
                upd((s) => s.copyWith(gridColumnTracks: tracks)),
          )
        else
          Text(
            'Columns use parent subgrid.',
            style: TextStyle(
              color: context.appTokens.textMuted,
              fontSize: AppTypography.labelSize,
            ),
          ),
        StackiSegmentedRow<StackiGridTrackMode>(
          label: 'Rows mode',
          value: style.gridRowsMode,
          options: const {
            'Count': StackiGridTrackMode.count,
            'Custom': StackiGridTrackMode.custom,
            'Subgrid': StackiGridTrackMode.subgrid,
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(gridRowsMode: v))
              : null,
        ),
        if (style.gridRowsMode == StackiGridTrackMode.count)
          StackiNumberRow(
            label: 'Grid rows',
            value: (style.gridRows ?? 0).toDouble(),
            fieldKey: 'stacki-grid-rows',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(gridRows: v.toInt()))
                : null,
          )
        else if (style.gridRowsMode == StackiGridTrackMode.custom)
          _TrackListEditor(
            label: 'Row tracks',
            tracks: style.gridRowTracks,
            editable: editable,
            onChanged: (tracks) =>
                upd((s) => s.copyWith(gridRowTracks: tracks)),
          )
        else
          Text(
            'Rows use parent subgrid.',
            style: TextStyle(
              color: context.appTokens.textMuted,
              fontSize: AppTypography.labelSize,
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: UiButton(
            key: const ValueKey('stacki-configure-grid'),
            variant: UiButtonVariant.outline,
            size: UiButtonSize.sm,
            prefix: const Icon(LucideIcons.settings2, size: 14),
            onPressed: editable ? () => _openConfigureGrid(context) : null,
            child: const Text('Configure grid'),
          ),
        ),
        StackiPictogramRow<StackiGridDirectionMode>(
          label: 'Direction',
          value: style.gridDirection,
          icons: const {
            StackiGridDirectionMode.horizontal: LucideIcons.arrowRight,
            StackiGridDirectionMode.vertical: LucideIcons.arrowDown,
          },
          labels: const {
            StackiGridDirectionMode.horizontal: 'Horizontal',
            StackiGridDirectionMode.vertical: 'Vertical',
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(gridDirection: v))
              : null,
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Dense — backfill earlier gaps in the grid',
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            UiSwitch(
              key: const ValueKey('stacki-grid-dense'),
              value: style.gridDense,
              semanticsLabel: 'Dense',
              enabled: editable,
              onChange: editable
                  ? (v) => upd((s) => s.copyWith(gridDense: v))
                  : null,
            ),
          ],
        ),
        StackiPictogramRow<StackiJustifyContentMode>(
          label: 'Align X',
          value: style.gridJustifyContent,
          icons: const {
            StackiJustifyContentMode.start: LucideIcons.alignLeft,
            StackiJustifyContentMode.center: LucideIcons.alignCenter,
            StackiJustifyContentMode.end: LucideIcons.alignRight,
            StackiJustifyContentMode.stretch: LucideIcons.maximize2,
            StackiJustifyContentMode.spaceBetween:
                LucideIcons.alignHorizontalSpaceBetween,
            StackiJustifyContentMode.spaceAround:
                LucideIcons.alignHorizontalSpaceAround,
            StackiJustifyContentMode.spaceEvenly:
                LucideIcons.alignHorizontalDistributeCenter,
          },
          labels: const {
            StackiJustifyContentMode.start: 'Start',
            StackiJustifyContentMode.center: 'Center',
            StackiJustifyContentMode.end: 'End',
            StackiJustifyContentMode.stretch: 'Stretch',
            StackiJustifyContentMode.spaceBetween: 'Space between',
            StackiJustifyContentMode.spaceAround: 'Space around',
            StackiJustifyContentMode.spaceEvenly: 'Space evenly',
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(gridJustifyContent: v))
              : null,
        ),
        StackiPictogramRow<StackiAlignContentMode>(
          label: 'Align Y',
          value: style.gridAlignContent,
          icons: const {
            StackiAlignContentMode.start: LucideIcons.arrowUpToLine,
            StackiAlignContentMode.center: LucideIcons.alignCenterVertical,
            StackiAlignContentMode.end: LucideIcons.arrowDownToLine,
            StackiAlignContentMode.stretch: LucideIcons.maximize2,
            StackiAlignContentMode.spaceBetween:
                LucideIcons.alignVerticalSpaceBetween,
            StackiAlignContentMode.spaceAround:
                LucideIcons.alignVerticalSpaceAround,
            StackiAlignContentMode.spaceEvenly:
                LucideIcons.alignVerticalDistributeCenter,
          },
          labels: const {
            StackiAlignContentMode.start: 'Start',
            StackiAlignContentMode.center: 'Center',
            StackiAlignContentMode.end: 'End',
            StackiAlignContentMode.stretch: 'Stretch',
            StackiAlignContentMode.spaceBetween: 'Space between',
            StackiAlignContentMode.spaceAround: 'Space around',
            StackiAlignContentMode.spaceEvenly: 'Space evenly',
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(gridAlignContent: v))
              : null,
        ),
        _gapRows(context, ref),
      ],
    );
  }

  /// Gap rows (batch 9 completion): a unified Gap row plus per-axis
  /// Column/Row gap rows. Linked (default, `stackiGapLinkedProvider`):
  /// only the unified row shows — per-axis fields stay null and follow
  /// it. Unlinked: the unified row clears both axes to null and the
  /// per-axis rows edit `gridGapX`/`gridGapY` independently (the
  /// unified value shows as the fallback hint in each axis row).
  Widget _gapRows(BuildContext context, WidgetRef ref) {
    final linked = ref.watch(stackiGapLinkedProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: StackiNumberRow(
                label: 'Gap',
                value: style.gridGap ?? style.gridGapX ?? style.gridGapY ?? 0,
                fieldKey: 'stacki-grid-gap',
                onChanged: editable
                    ? (v) => upd(
                        (s) => s.copyWith(
                          gridGap: v,
                          gridGapX: null,
                          gridGapY: null,
                        ),
                      )
                    : null,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Tooltip(
              message: linked ? 'Unlink gaps' : 'Link gaps',
              child: InkWell(
                key: const ValueKey('stacki-gap-link'),
                onTap: editable
                    ? () => ref.read(stackiGapLinkedProvider.notifier).state =
                          !linked
                    : null,
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: Container(
                  width: AppControlSize.minimumHitTarget,
                  height: AppControlSize.minimumHitTarget,
                  alignment: Alignment.center,
                  child: Icon(
                    linked ? LucideIcons.link : LucideIcons.unlink,
                    size: AppIconSize.regular,
                    color: linked
                        ? context.appTokens.accent
                        : context.appTokens.textMuted,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (!linked) ...[
          const SizedBox(height: AppSpacing.xs),
          StackiNumberRow(
            label: 'Column gap',
            value: style.gridGapX ?? style.gridGap ?? 0,
            fieldKey: 'stacki-grid-gap-x',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(gridGapX: v))
                : null,
          ),
          const SizedBox(height: AppSpacing.xs),
          StackiNumberRow(
            label: 'Row gap',
            value: style.gridGapY ?? style.gridGap ?? 0,
            fieldKey: 'stacki-grid-gap-y',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(gridGapY: v))
                : null,
          ),
        ],
      ],
    );
  }

  Future<void> _openConfigureGrid(BuildContext context) async {
    // Count mode + Areas list is live-seen (§5.15). Custom/Subgrid
    // editors and area painting were not entered live in the study;
    // Varian implements them following CSS Grid semantics.
    await showUiDialog<void>(
      context: context,
      builder: (dialogContext) {
        return UiDialog(
          semanticsLabel: 'Grid settings',
          builder: (context, dialogStyle) => Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Grid settings',
                          style: dialogStyle.titleTextStyle,
                        ),
                      ),
                      UiIconButton(
                        tooltip: 'Close',
                        icon: LucideIcons.x,
                        onPressed: () => Navigator.of(dialogContext).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _TrackListEditor(
                    label: 'Column tracks',
                    tracks: style.gridColumnTracks,
                    editable: editable,
                    onChanged: (tracks) =>
                        upd((s) => s.copyWith(gridColumnTracks: tracks)),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _TrackListEditor(
                    label: 'Row tracks',
                    tracks: style.gridRowTracks,
                    editable: editable,
                    onChanged: (tracks) =>
                        upd((s) => s.copyWith(gridRowTracks: tracks)),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _GridAreasEditor(style: style, upd: upd, editable: editable),
                  const SizedBox(height: AppSpacing.md),
                  Align(
                    alignment: Alignment.centerRight,
                    child: UiButton(
                      variant: UiButtonVariant.primary,
                      size: UiButtonSize.sm,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('Close'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Editable CSS track list (Custom mode): one text field per track
/// (`1fr`, `120px`, `auto`, …) with add/remove.
class _TrackListEditor extends StatelessWidget {
  final String label;
  final List<String> tracks;
  final bool editable;
  final ValueChanged<List<String>> onChanged;

  const _TrackListEditor({
    required this.label,
    required this.tracks,
    required this.editable,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (editable)
              UiIconButton(
                tooltip: 'Add track',
                icon: LucideIcons.plus,
                onPressed: () => onChanged([...tracks, '1fr']),
              ),
          ],
        ),
        if (tracks.isEmpty)
          Text(
            'No tracks — template uses auto sizing.',
            style: TextStyle(
              color: context.appTokens.textMuted,
              fontSize: AppTypography.labelSize,
            ),
          ),
        for (var i = 0; i < tracks.length; i++)
          Row(
            key: ValueKey('stacki-track-$label-$i'),
            children: [
              Expanded(
                child: StackiCssTextRow(
                  label: 'Track ${i + 1}',
                  value: tracks[i],
                  hint: '1fr',
                  fieldKey: 'stacki-track-field-$label-$i',
                  onChanged: editable
                      ? (v) => onChanged([
                          for (var j = 0; j < tracks.length; j++)
                            j == i ? (v ?? '') : tracks[j],
                        ])
                      : null,
                ),
              ),
              if (editable)
                UiIconButton(
                  tooltip: 'Remove track',
                  icon: LucideIcons.trash2,
                  onPressed: () => onChanged([
                    for (var j = 0; j < tracks.length; j++)
                      if (j != i) tracks[j],
                  ]),
                ),
            ],
          ),
      ],
    );
  }
}

/// Grid areas painting editor: a rows×cols grid of cells; tapping a
/// cell cycles its area name through palette + `'.'`. Named cells
/// render `grid-template-areas` via [StackiStyle.gridTemplateAreasCss].
class _GridAreasEditor extends StatefulWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final bool editable;

  const _GridAreasEditor({
    required this.style,
    required this.upd,
    required this.editable,
  });

  @override
  State<_GridAreasEditor> createState() => _GridAreasEditorState();
}

class _GridAreasEditorState extends State<_GridAreasEditor> {
  String _paintName = 'header';

  int get _cols {
    final c = widget.style.gridColumns ?? widget.style.gridColumnTracks.length;
    return c > 0 ? c : 3;
  }

  int get _rows {
    final r = widget.style.gridRows ?? widget.style.gridRowTracks.length;
    return r > 0 ? r : 2;
  }

  List<StackiGridAreaCell> get _cells {
    final need = _cols * _rows;
    final existing = widget.style.gridAreaCells;
    if (existing.length == need) return existing;
    return [
      ...existing,
      for (var i = existing.length; i < need; i++) StackiGridAreaCell.empty,
    ];
  }

  void _cycleCell(int index) {
    if (!widget.editable) return;
    final cells = [..._cells];
    final current = cells[index].name;
    final palette = <String>{
      _paintName,
      'header',
      'main',
      'sidebar',
      'footer',
      '.',
    };
    final ordered = palette.toList(growable: false);
    final at = ordered.indexOf(current);
    final next = ordered[(at + 1) % ordered.length];
    cells[index] = StackiGridAreaCell(name: next);
    widget.upd((s) => s.copyWith(gridAreaCells: cells));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final cells = _cells;
    final named = cells.where((c) => !c.isEmpty).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Areas ($named)',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (widget.editable)
              UiButton(
                key: const ValueKey('stacki-add-area'),
                variant: UiButtonVariant.outline,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 14),
                onPressed: () => setState(() {
                  // Add-area appends a named cell at the first empty slot.
                  final next = [...cells];
                  final at = next.indexWhere((c) => c.isEmpty);
                  if (at >= 0) {
                    next[at] = StackiGridAreaCell(name: _paintName);
                    widget.upd((s) => s.copyWith(gridAreaCells: next));
                  }
                }),
                child: const Text('Add an area'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        if (widget.editable)
          StackiCssTextRow(
            label: 'Paint name',
            value: _paintName,
            hint: 'header',
            fieldKey: 'stacki-area-paint-name',
            onChanged: (v) {
              if (v != null && v.trim().isNotEmpty) {
                setState(() => _paintName = v.trim());
              }
            },
          ),
        const SizedBox(height: AppSpacing.xs),
        if (named == 0)
          Text(
            'No Areas',
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: AppTypography.labelSize,
            ),
          ),
        for (var r = 0; r < _rows; r++)
          Row(
            children: [
              for (var c = 0; c < _cols; c++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xxs),
                    child: UiButton(
                      key: ValueKey('stacki-area-cell-$r-$c'),
                      variant: cells[r * _cols + c].isEmpty
                          ? UiButtonVariant.outline
                          : UiButtonVariant.primary,
                      size: UiButtonSize.xs,
                      onPressed: widget.editable
                          ? () => _cycleCell(r * _cols + c)
                          : null,
                      child: Text(
                        cells[r * _cols + c].isEmpty
                            ? '·'
                            : cells[r * _cols + c].name,
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Size: Width/Height/Min/Max auto-or-value, overflow segmented,
/// ratio presets, box-sizing, object fit/position (study §5.12.3).
class _SizeSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;
  final StackiFieldProvenance Function(String fieldKey)? provenanceOf;
  final VoidCallback? Function(String fieldKey)? resetFor;
  final Widget? Function(String fieldKey)? connectFor;

  const _SizeSection({
    required this.style,
    required this.upd,
    required this.update,
    this.provenanceOf,
    this.resetFor,
    this.connectFor,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiSectionShell(
      heading: 'Size',
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _CompactSizeCell(
                label: 'Width',
                value: style.widthCss,
                hint: 'auto',
                fieldKey: 'stacki-width',
                provenance: provenanceOf?.call('widthCss'),
                onReset: resetFor?.call('widthCss'),
                trailing: connectFor?.call('widthCss'),
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(widthCss: v))
                    : null,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _CompactSizeCell(
                label: 'Height',
                value: style.heightCss,
                hint: 'auto',
                fieldKey: 'stacki-height',
                provenance: provenanceOf?.call('heightCss'),
                onReset: resetFor?.call('heightCss'),
                trailing: connectFor?.call('heightCss'),
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(heightCss: v))
                    : null,
              ),
            ),
          ],
        ),
        // Overflow eye pictograms (batch 9; per-axis rows batch 9
        // completion): the unified row drives `overflow`; the X/Y
        // rows drive `overflow-x/y` independently (null follows the
        // unified value). The pictogram widget has no clear affordance,
        // so per-axis values are cleared via the reset-X provenance
        // control.
        StackiPictogramRow<StackiOverflow>(
          key: const ValueKey('stacki-overflow'),
          label: 'Overflow',
          value: style.overflow,
          icons: const {
            StackiOverflow.visible: LucideIcons.eye,
            StackiOverflow.hidden: LucideIcons.eyeOff,
            StackiOverflow.clip: LucideIcons.scissors,
            StackiOverflow.scroll: LucideIcons.arrowUpDown,
            StackiOverflow.auto: LucideIcons.maximize2,
          },
          labels: const {
            StackiOverflow.visible: 'Visible',
            StackiOverflow.hidden: 'Hidden',
            StackiOverflow.clip: 'Clip',
            StackiOverflow.scroll: 'Scroll',
            StackiOverflow.auto: 'Auto',
          },
          provenance: provenanceOf?.call('overflow'),
          onReset: resetFor?.call('overflow'),
          trailing: connectFor?.call('overflow'),
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(overflow: v))
              : null,
        ),
        StackiPictogramRow<StackiObjectFit>(
          label: 'Object fit',
          value: style.objectFit,
          icons: const {
            StackiObjectFit.fill: LucideIcons.maximize2,
            StackiObjectFit.contain: LucideIcons.scan,
            StackiObjectFit.cover: LucideIcons.crop,
            StackiObjectFit.none: LucideIcons.ban,
            StackiObjectFit.scaleDown: LucideIcons.zoomOut,
          },
          labels: const {
            StackiObjectFit.fill: 'Fill',
            StackiObjectFit.contain: 'Contain',
            StackiObjectFit.cover: 'Cover',
            StackiObjectFit.none: 'None',
            StackiObjectFit.scaleDown: 'Scale Down',
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(objectFit: v))
              : null,
        ),
        // Object-position focus presets (batch 9 completion): the
        // 3x3 grid writes the keyword form of `objectPositionCss`;
        // the free-text row below remains the custom hatch (and wins
        // visually when a non-preset value is stored).
        StackiFieldRow(
          label: 'Object focus',
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: context.appTokens.panel,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: context.appTokens.panelBorder),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final row in const [
                    [
                      ('top-left', 'left top', LucideIcons.arrowUpLeft),
                      ('top', 'center top', LucideIcons.arrowUp),
                      ('top-right', 'right top', LucideIcons.arrowUpRight),
                    ],
                    [
                      ('left', 'left center', LucideIcons.arrowLeft),
                      ('center', 'center', LucideIcons.crosshair),
                      ('right', 'right center', LucideIcons.arrowRight),
                    ],
                    [
                      ('bottom-left', 'left bottom', LucideIcons.arrowDownLeft),
                      ('bottom', 'center bottom', LucideIcons.arrowDown),
                      (
                        'bottom-right',
                        'right bottom',
                        LucideIcons.arrowDownRight,
                      ),
                    ],
                  ])
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (name, css, icon) in row)
                          Padding(
                            padding: const EdgeInsets.all(1),
                            child: _ObjectFocusButton(
                              key: ValueKey('stacki-object-focus-$name'),
                              icon: icon,
                              tooltip: name,
                              selected: style.objectPositionCss == css,
                              enabled: editable,
                              onTap: () => upd(
                                (s) => s.copyWith(objectPositionCss: css),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        StackiCssTextRow(
          label: 'Object position',
          value: style.objectPositionCss,
          hint: '50% 50%',
          fieldKey: 'stacki-object-position',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(objectPositionCss: v))
              : null,
        ),
        StackiDisclosure(
          title: 'More size options',
          initiallyExpanded: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _CompactSizeCell(
                      label: 'Min W',
                      value: style.minWidthCss,
                      hint: '0px',
                      fieldKey: 'stacki-min-width',
                      provenance: provenanceOf?.call('minWidthCss'),
                      onReset: resetFor?.call('minWidthCss'),
                      trailing: connectFor?.call('minWidthCss'),
                      onChanged: editable
                          ? (v) => upd((s) => s.copyWith(minWidthCss: v))
                          : null,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _CompactSizeCell(
                      label: 'Min H',
                      value: style.minHeightCss,
                      hint: '0px',
                      fieldKey: 'stacki-min-height',
                      provenance: provenanceOf?.call('minHeightCss'),
                      onReset: resetFor?.call('minHeightCss'),
                      trailing: connectFor?.call('minHeightCss'),
                      onChanged: editable
                          ? (v) => upd((s) => s.copyWith(minHeightCss: v))
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _CompactSizeCell(
                      label: 'Max W',
                      value: style.maxWidthCss,
                      hint: 'None',
                      fieldKey: 'stacki-max-width',
                      provenance: provenanceOf?.call('maxWidthCss'),
                      onReset: resetFor?.call('maxWidthCss'),
                      trailing: connectFor?.call('maxWidthCss'),
                      onChanged: editable
                          ? (v) => upd((s) => s.copyWith(maxWidthCss: v))
                          : null,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _CompactSizeCell(
                      label: 'Max H',
                      value: style.maxHeightCss,
                      hint: 'None',
                      fieldKey: 'stacki-max-height',
                      provenance: provenanceOf?.call('maxHeightCss'),
                      onReset: resetFor?.call('maxHeightCss'),
                      trailing: connectFor?.call('maxHeightCss'),
                      onChanged: editable
                          ? (v) => upd((s) => s.copyWith(maxHeightCss: v))
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiPictogramRow<StackiOverflow>(
                key: const ValueKey('stacki-overflow-x'),
                label: 'Overflow X',
                value: style.overflowX ?? style.overflow,
                icons: const {
                  StackiOverflow.visible: LucideIcons.eye,
                  StackiOverflow.hidden: LucideIcons.eyeOff,
                  StackiOverflow.clip: LucideIcons.scissors,
                  StackiOverflow.scroll: LucideIcons.arrowUpDown,
                  StackiOverflow.auto: LucideIcons.maximize2,
                },
                labels: const {
                  StackiOverflow.visible: 'Visible',
                  StackiOverflow.hidden: 'Hidden',
                  StackiOverflow.clip: 'Clip',
                  StackiOverflow.scroll: 'Scroll',
                  StackiOverflow.auto: 'Auto',
                },
                provenance: provenanceOf?.call('overflowX'),
                onReset: resetFor?.call('overflowX'),
                trailing: connectFor?.call('overflowX'),
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(overflowX: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiPictogramRow<StackiOverflow>(
                key: const ValueKey('stacki-overflow-y'),
                label: 'Overflow Y',
                value: style.overflowY ?? style.overflow,
                icons: const {
                  StackiOverflow.visible: LucideIcons.eye,
                  StackiOverflow.hidden: LucideIcons.eyeOff,
                  StackiOverflow.clip: LucideIcons.scissors,
                  StackiOverflow.scroll: LucideIcons.arrowUpDown,
                  StackiOverflow.auto: LucideIcons.maximize2,
                },
                labels: const {
                  StackiOverflow.visible: 'Visible',
                  StackiOverflow.hidden: 'Hidden',
                  StackiOverflow.clip: 'Clip',
                  StackiOverflow.scroll: 'Scroll',
                  StackiOverflow.auto: 'Auto',
                },
                provenance: provenanceOf?.call('overflowY'),
                onReset: resetFor?.call('overflowY'),
                trailing: connectFor?.call('overflowY'),
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(overflowY: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiFieldRow(
                label: 'Ratio',
                child: UiSelect<String>(
                  key: const ValueKey('stacki-ratio'),
                  label: null,
                  value: style.aspectRatioCss ?? 'auto',
                  items: const {
                    'Auto': 'auto',
                    'Anamorphic (2.39:1)': '2.39',
                    'Univisium/Netflix (2:1)': '2',
                    'Widescreen (16:9)': '16/9',
                    'Landscape (3:2)': '3/2',
                    'Portrait (2:3)': '2/3',
                    'Square (1:1)': '1',
                  },
                  enabled: editable,
                  onChanged: (v) {
                    if (!editable || v == null) return;
                    upd((s) => s.copyWith(aspectRatioCss: v));
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiCssTextRow(
                label: 'Ratio custom…',
                value: style.aspectRatioCss,
                hint: 'e.g. 4/3',
                fieldKey: 'stacki-ratio-custom',
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(aspectRatioCss: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiPictogramRow<StackiBoxSizing>(
                label: 'Box sizing',
                value: style.boxSizing,
                icons: const {
                  StackiBoxSizing.borderBox: LucideIcons.square,
                  StackiBoxSizing.contentBox: LucideIcons.scan,
                },
                labels: const {
                  StackiBoxSizing.borderBox: 'Border box',
                  StackiBoxSizing.contentBox: 'Content box',
                },
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(boxSizing: v))
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CompactSizeCell extends StatefulWidget {
  final String label;
  final String? value;
  final String hint;
  final String fieldKey;
  final StackiFieldProvenance? provenance;
  final VoidCallback? onReset;
  final Widget? trailing;
  final ValueChanged<String?>? onChanged;

  const _CompactSizeCell({
    required this.label,
    required this.value,
    required this.hint,
    required this.fieldKey,
    this.provenance,
    this.onReset,
    this.trailing,
    required this.onChanged,
  });

  @override
  State<_CompactSizeCell> createState() => _CompactSizeCellState();
}

class _CompactSizeCellState extends State<_CompactSizeCell> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _editing = false;
  String? _lastCommitted;

  @override
  void initState() {
    super.initState();
    _lastCommitted = widget.value;
    _controller = TextEditingController(text: widget.value ?? '');
    _focusNode.addListener(_handleFocus);
  }

  @override
  void didUpdateWidget(covariant _CompactSizeCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.value != widget.value) {
      _lastCommitted = widget.value;
      _controller.text = widget.value ?? '';
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocus);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocus() {
    final has = _focusNode.hasFocus;
    if (_editing == has) return;
    setState(() => _editing = has);
    if (!has) _commit(_controller.text);
  }

  void _commit(String raw) {
    final trimmed = raw.trim();
    final next = trimmed.isEmpty ? null : trimmed;
    if (next == _lastCommitted) return;
    _lastCommitted = next;
    widget.onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final prov = widget.provenance;
    final dotColor = switch (prov?.source) {
      StackiProvenance.own => tokens.accent,
      StackiProvenance.inherited => tokens.warning,
      StackiProvenance.bound => tokens.success,
      StackiProvenance.unset || null => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (dotColor != null) ...[
              if (prov!.contributors.isNotEmpty)
                InkWell(
                  key: ValueKey('stacki-provenance-${prov.fieldKey}'),
                  onTap: () => showStackiProvenancePopover(context, prov),
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dotColor,
                      ),
                    ),
                  ),
                )
              else
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dotColor,
                  ),
                ),
              const SizedBox(width: AppSpacing.xxs),
            ],
            Expanded(
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.metadataSize,
                  letterSpacing: AppTypography.labelTracking,
                ),
              ),
            ),
            if (widget.onReset != null && prov != null && prov.isSet)
              InkWell(
                key: ValueKey('stacki-reset-${prov.fieldKey}'),
                onTap: widget.onReset,
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    LucideIcons.x,
                    size: AppIconSize.small,
                    color: tokens.textMuted,
                  ),
                ),
              ),
            if (widget.trailing != null) widget.trailing!,
          ],
        ),
        const SizedBox(height: 2),
        UiTextField(
          key: ValueKey(widget.fieldKey),
          controller: _controller,
          focusNode: _focusNode,
          label: null,
          showVisibleLabel: false,
          hint: widget.hint,
          enabled: widget.onChanged != null,
          textAlign: TextAlign.end,
          onSubmitted: widget.onChanged != null ? _commit : null,
        ),
      ],
    );
  }
}

/// One object-position focus glyph (batch 9 completion). Mirrors
/// `_PictogramButton` visuals (accent fill + ring when selected) but
/// carries a CSS string value instead of an enum.
class _ObjectFocusButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _ObjectFocusButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          width: AppControlSize.extraSmall,
          height: AppControlSize.extraSmall,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? tokens.panelElevated : null,
            borderRadius: BorderRadius.circular(AppRadius.control - 2),
            border: selected
                ? Border.all(
                    color: tokens.accent.withValues(alpha: 0.65),
                    width: AppBorder.thin,
                  )
                : null,
          ),
          child: Icon(
            icon,
            size: AppIconSize.small,
            color: selected ? tokens.text : tokens.textMuted,
          ),
        ),
      ),
    );
  }
}

/// Position: mode select, pin-to pictograms, inset Auto fields,
/// z-index Auto, float/clear (study §5.12.3, §5.15 Position options).
class _PositionSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;
  final StackiFieldProvenance Function(String fieldKey)? provenanceOf;
  final VoidCallback? Function(String fieldKey)? resetFor;
  final Widget? Function(String fieldKey)? connectFor;

  const _PositionSection({
    required this.style,
    required this.upd,
    required this.update,
    this.provenanceOf,
    this.resetFor,
    this.connectFor,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiSectionShell(
      heading: 'Position',
      children: [
        StackiPictogramRow<StackiPositionMode>(
          label: 'Position',
          miniKey: 'stacki-position',
          value: style.position,
          provenance: provenanceOf?.call('position'),
          onReset: resetFor?.call('position'),
          trailing: connectFor?.call('position'),
          icons: const {
            StackiPositionMode.staticMode: LucideIcons.pause,
            StackiPositionMode.relative: LucideIcons.move,
            StackiPositionMode.absolute: LucideIcons.crosshair,
            StackiPositionMode.fixed: LucideIcons.pin,
            StackiPositionMode.sticky: LucideIcons.stickyNote,
          },
          labels: const {
            StackiPositionMode.staticMode: 'Static',
            StackiPositionMode.relative: 'Relative',
            StackiPositionMode.absolute: 'Absolute',
            StackiPositionMode.fixed: 'Fixed',
            StackiPositionMode.sticky: 'Sticky',
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(position: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Custom position…',
          value: style.positionCustomCss,
          hint: 'e.g. sticky',
          fieldKey: 'stacki-position-custom',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(positionCustomCss: v))
              : null,
        ),
        // Pin-to pictograms (batch 9): 3x3 anchor grid + fill, the
        // glyph positions mirror the anchors they select.
        StackiPictogramRow<StackiPinToMode>(
          key: const ValueKey('stacki-pin-to'),
          label: 'Pin to',
          value: style.pinTo,
          icons: const {
            StackiPinToMode.topLeft: LucideIcons.arrowUpLeft,
            StackiPinToMode.topRight: LucideIcons.arrowUpRight,
            StackiPinToMode.bottomLeft: LucideIcons.arrowDownLeft,
            StackiPinToMode.bottomRight: LucideIcons.arrowDownRight,
            StackiPinToMode.leftEdge: LucideIcons.arrowLeft,
            StackiPinToMode.rightEdge: LucideIcons.arrowRight,
            StackiPinToMode.bottomEdge: LucideIcons.arrowDown,
            StackiPinToMode.topEdge: LucideIcons.arrowUp,
            StackiPinToMode.fill: LucideIcons.fullscreen,
          },
          labels: const {
            StackiPinToMode.topLeft: 'Top left',
            StackiPinToMode.topRight: 'Top right',
            StackiPinToMode.bottomLeft: 'Bottom left',
            StackiPinToMode.bottomRight: 'Bottom right',
            StackiPinToMode.leftEdge: 'Left edge',
            StackiPinToMode.rightEdge: 'Right edge',
            StackiPinToMode.bottomEdge: 'Bottom edge',
            StackiPinToMode.topEdge: 'Top edge',
            StackiPinToMode.fill: 'Fill',
          },
          provenance: provenanceOf?.call('pinTo'),
          onReset: resetFor?.call('pinTo'),
          trailing: connectFor?.call('pinTo'),
          onChanged: editable ? (v) => upd((s) => s.copyWith(pinTo: v)) : null,
        ),
        StackiCssTextRow(
          label: 'Top',
          value: style.insetTopCss,
          hint: 'Auto',
          fieldKey: 'stacki-inset-top',
          provenance: provenanceOf?.call('insetTopCss'),
          onReset: resetFor?.call('insetTopCss'),
          trailing: connectFor?.call('insetTopCss'),
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(insetTopCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Right',
          value: style.insetRightCss,
          hint: 'Auto',
          fieldKey: 'stacki-inset-right',
          provenance: provenanceOf?.call('insetRightCss'),
          onReset: resetFor?.call('insetRightCss'),
          trailing: connectFor?.call('insetRightCss'),
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(insetRightCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Bottom',
          value: style.insetBottomCss,
          hint: 'Auto',
          fieldKey: 'stacki-inset-bottom',
          provenance: provenanceOf?.call('insetBottomCss'),
          onReset: resetFor?.call('insetBottomCss'),
          trailing: connectFor?.call('insetBottomCss'),
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(insetBottomCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Left',
          value: style.insetLeftCss,
          hint: 'Auto',
          fieldKey: 'stacki-inset-left',
          provenance: provenanceOf?.call('insetLeftCss'),
          onReset: resetFor?.call('insetLeftCss'),
          trailing: connectFor?.call('insetLeftCss'),
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(insetLeftCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'z-index',
          value: style.zIndexCss,
          hint: 'Auto',
          fieldKey: 'stacki-z-index',
          provenance: provenanceOf?.call('zIndexCss'),
          onReset: resetFor?.call('zIndexCss'),
          trailing: connectFor?.call('zIndexCss'),
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(zIndexCss: v))
              : null,
        ),
        StackiDisclosure(
          title: 'Float and clear',
          initiallyExpanded: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StackiCssTextRow(
                label: 'Float',
                value: style.floatCss,
                hint: 'None',
                fieldKey: 'stacki-float',
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(floatCss: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiCssTextRow(
                label: 'Clear',
                value: style.clearCss,
                hint: 'None',
                fieldKey: 'stacki-clear',
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(clearCss: v))
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Typography: payload-native fields for Text/Sticky/Shape stay wired
/// through the original review path; the full CSS store fields render
/// alongside for every node (study §5.12.3).
class _TypographySection extends ConsumerWidget {
  final CanvasNode node;
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;
  final StackiCombinedUpdate? combined;
  final StackiFieldProvenance Function(String fieldKey)? provenanceOf;
  final VoidCallback? Function(String fieldKey)? resetFor;
  final Widget? Function(String fieldKey)? connectFor;

  const _TypographySection({
    required this.node,
    required this.style,
    required this.upd,
    required this.update,
    required this.combined,
    this.provenanceOf,
    this.resetFor,
    this.connectFor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editable = update != null;
    // Native bridge values: payload fields win when set; the CSS store
    // stays the fallback so the panel keeps showing 16 / 1.5 defaults.
    final (
      nativeFamily,
      nativeWeight,
      nativeSize,
      nativeHeight,
      nativeColor,
    ) = switch (node.payload) {
      TextPayload t => (
        t.fontFamily,
        t.fontWeight,
        t.fontSize,
        t.lineHeight,
        t.color,
      ),
      StickyNotePayload s => (
        s.fontFamily,
        null,
        s.fontSize,
        null,
        s.textColor,
      ),
      ShapePayload sh => (
        sh.labelFontFamily,
        null,
        sh.labelFontSize,
        null,
        sh.labelColor,
      ),
      _ => (null, null, null, null, null),
    };
    final effectiveWeight = style.fontWeight ?? nativeWeight?.value;
    final effectiveSize = style.fontSizeCss ?? nativeSize;
    final effectiveHeight = style.lineHeightCss ?? nativeHeight;
    void cupd(
      StackiStyle Function(StackiStyle) change,
      NodePayload Function(NodePayload) native,
    ) {
      if (combined == null) return;
      combined!(change(style), native);
    }

    // Shared font catalog (batch 9): the picker lists every bundled
    // family plus any resolved-but-not-bundled value, so the current
    // value is always selectable; the free-text row below stays the
    // "Add a font" hatch for arbitrary CSS stacks.
    final customFonts = ref.watch(
      designTokenSetProvider.select((s) => s.stackiProject.customFonts),
    );
    final currentFamily = style.fontFamilyCss ?? nativeFamily;
    final familyOptions = fontCatalogWithCustom([
      ...customFonts.map((f) => f.family),
      ?currentFamily,
    ]);
    final familyItems = <String, String>{};
    for (final entry in familyOptions) {
      var label = entry.label;
      if (familyItems.containsKey(label)) {
        label = '${entry.label} (${entry.category})';
        var suffix = 2;
        while (familyItems.containsKey(label)) {
          label = '${entry.label} ($suffix)';
          suffix++;
        }
      }
      familyItems[label] = entry.family;
    }
    return StackiSectionShell(
      heading: 'Typography',
      children: [
        StackiFieldRow(
          label: 'Font family',
          provenance: provenanceOf?.call('fontFamilyCss'),
          onReset: resetFor?.call('fontFamilyCss'),
          trailing: connectFor?.call('fontFamilyCss'),
          child: UiSelect<String>(
            key: const ValueKey('stacki-font-picker'),
            items: familyItems,
            value:
                currentFamily != null &&
                    familyItems.values.contains(currentFamily)
                ? currentFamily
                : 'Inter',
            enabled: editable,
            onChanged: (v) {
              if (!editable || v == null) return;
              cupd(
                (s) => s.copyWith(fontFamilyCss: v),
                (current) => switch (current) {
                  TextPayload t => t.copyWith(fontFamily: v),
                  StickyNotePayload sc => sc.copyWith(fontFamily: v),
                  ShapePayload sh => sh.copyWith(labelFontFamily: v),
                  _ => current,
                },
              );
            },
          ),
        ),
        StackiCssTextRow(
          label: 'Font family (custom)',
          value: style.fontFamilyCss ?? nativeFamily,
          hint: 'Default',
          fieldKey: 'stacki-font-family',
          onChanged: editable
              ? (v) => cupd(
                  (s) => s.copyWith(fontFamilyCss: v),
                  (current) => switch (current) {
                    TextPayload t => t.copyWith(fontFamily: v),
                    StickyNotePayload sc => sc.copyWith(fontFamily: v ?? ''),
                    ShapePayload sh => sh.copyWith(labelFontFamily: v ?? ''),
                    _ => current,
                  },
                )
              : null,
        ),
        _FontWeightRow(
          value: effectiveWeight,
          customCss: style.fontWeightCustomCss,
          onChanged: editable
              ? (v) => cupd(
                  (s) => s.copyWith(fontWeight: v, fontWeightCustomCss: null),
                  (current) => switch (current) {
                    TextPayload t =>
                      v == null
                          ? t
                          : t.copyWith(
                              fontWeight: FontWeight.values.firstWhere(
                                (w) => w.value == v,
                                orElse: () => FontWeight.normal,
                              ),
                            ),
                    _ => current,
                  },
                )
              : null,
          onCustomChanged: editable
              ? (v) => cupd(
                  (s) => s.copyWith(fontWeightCustomCss: v),
                  (current) => current,
                )
              : null,
        ),
        StackiNumberRow(
          label: 'Size',
          value: effectiveSize ?? 16,
          fieldKey: 'stacki-font-size',
          provenance: provenanceOf?.call('fontSizeCss'),
          onReset: resetFor?.call('fontSizeCss'),
          trailing: connectFor?.call('fontSizeCss'),
          onChanged: editable
              ? (v) => cupd(
                  (s) => s.copyWith(fontSizeCss: v),
                  (current) => switch (current) {
                    TextPayload t => t.copyWith(fontSize: v),
                    StickyNotePayload sc => sc.copyWith(fontSize: v),
                    ShapePayload sh => sh.copyWith(labelFontSize: v),
                    _ => current,
                  },
                )
              : null,
        ),
        StackiNumberRow(
          label: 'Height',
          value: effectiveHeight ?? 1.5,
          fieldKey: 'stacki-line-height',
          provenance: provenanceOf?.call('lineHeightCss'),
          onReset: resetFor?.call('lineHeightCss'),
          trailing: connectFor?.call('lineHeightCss'),
          onChanged: editable
              ? (v) => cupd(
                  (s) => s.copyWith(lineHeightCss: v),
                  (current) => switch (current) {
                    TextPayload t => t.copyWith(lineHeight: v),
                    _ => current,
                  },
                )
              : null,
        ),
        StackiColorRow(
          label: 'Color',
          color: style.textColor ?? nativeColor,
          emptyText: 'currentColor',
          provenance: provenanceOf?.call('textColor'),
          onReset: resetFor?.call('textColor'),
          trailing: connectFor?.call('textColor'),
          onChanged: editable
              ? (v) => cupd(
                  (s) => s.copyWith(textColor: v),
                  (current) => switch (current) {
                    TextPayload t => v == null ? t : t.copyWith(color: v),
                    StickyNotePayload sc =>
                      v == null ? sc : sc.copyWith(textColor: v),
                    ShapePayload sh =>
                      v == null ? sh : sh.copyWith(labelColor: v),
                    _ => current,
                  },
                )
              : null,
        ),
        StackiPictogramRow<StackiTextAlignMode>(
          label: 'Align',
          miniKey: 'stacki-text-align',
          value: style.textAlign,
          provenance: provenanceOf?.call('textAlign'),
          onReset: resetFor?.call('textAlign'),
          trailing: connectFor?.call('textAlign'),
          icons: const {
            StackiTextAlignMode.left: LucideIcons.alignLeft,
            StackiTextAlignMode.center: LucideIcons.alignCenter,
            StackiTextAlignMode.right: LucideIcons.alignRight,
            StackiTextAlignMode.justify: LucideIcons.alignJustify,
          },
          labels: const {
            StackiTextAlignMode.left: 'Left',
            StackiTextAlignMode.center: 'Center',
            StackiTextAlignMode.right: 'Right',
            StackiTextAlignMode.justify: 'Justify',
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(textAlign: v))
              : null,
        ),
        // Decor popover (batch 9 completion): CSS text-decoration
        // composes lines (underline + line-through can coexist);
        // the pictogram row alone cannot express that, so Decor
        // opens a multi-select popover writing the combined
        // keyword list. Single-line state still reads back through
        // the enum (`lineThrough`/`underlined`/`overlined`).
        StackiPictogramRow<StackiTextDecorationMode>(
          label: 'Decor',
          miniKey: 'stacki-text-decoration',
          value: style.textDecoration,
          provenance: provenanceOf?.call('textDecoration'),
          onReset: resetFor?.call('textDecoration'),
          trailing: PopupMenuButton<StackiTextDecorationLine>(
            key: const ValueKey('stacki-decoration-menu'),
            tooltip: 'Text decoration lines',
            enabled: editable,
            onSelected: (line) => upd(
              (s) => s.copyWith(
                textDecorationLines: _toggleDecorationLine(
                  s.textDecorationLines,
                  line,
                ),
              ),
            ),
            itemBuilder: (menuContext) => [
              for (final line in StackiTextDecorationLine.values)
                CheckedPopupMenuItem<StackiTextDecorationLine>(
                  value: line,
                  checked: style.textDecorationLines.contains(line),
                  child: Text(switch (line) {
                    StackiTextDecorationLine.underline => 'Underline',
                    StackiTextDecorationLine.lineThrough => 'Line-through',
                    StackiTextDecorationLine.overline => 'Overline',
                  }),
                ),
            ],
            child: SizedBox(
              width: AppControlSize.extraSmall,
              height: AppControlSize.extraSmall,
              child: Icon(
                LucideIcons.ellipsis,
                size: AppIconSize.small,
                color: context.appTokens.textMuted,
              ),
            ),
          ),
          icons: const {
            StackiTextDecorationMode.none: LucideIcons.ban,
            StackiTextDecorationMode.strikethrough: LucideIcons.strikethrough,
            StackiTextDecorationMode.underline: LucideIcons.underline,
            StackiTextDecorationMode.overline: LucideIcons.minus,
          },
          labels: const {
            StackiTextDecorationMode.none: 'None',
            StackiTextDecorationMode.strikethrough: 'Strikethrough',
            StackiTextDecorationMode.underline: 'Underline',
            StackiTextDecorationMode.overline: 'Overline',
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(textDecoration: v))
              : null,
        ),
        StackiDisclosure(
          title: 'More type options',
          initiallyExpanded: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StackiNumberRow(
                label: 'Letter spacing',
                value: style.letterSpacingCss ?? 0,
                fieldKey: 'stacki-letter-spacing',
                provenance: provenanceOf?.call('letterSpacingCss'),
                onReset: resetFor?.call('letterSpacingCss'),
                trailing: connectFor?.call('letterSpacingCss'),
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(letterSpacingCss: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiNumberRow(
                label: 'Text indent',
                value: style.textIndentCss ?? 0,
                fieldKey: 'stacki-text-indent',
                provenance: provenanceOf?.call('textIndentCss'),
                onReset: resetFor?.call('textIndentCss'),
                trailing: connectFor?.call('textIndentCss'),
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(textIndentCss: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              _ColumnsEditor(
                value: style.columnsCss,
                editable: editable,
                provenance: provenanceOf?.call('columnsCss'),
                onReset: resetFor?.call('columnsCss'),
                trailing: connectFor?.call('columnsCss'),
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(columnsCss: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiPictogramRow<StackiFontStyleMode>(
                label: 'Font style',
                value: style.fontStyle,
                provenance: provenanceOf?.call('fontStyle'),
                onReset: resetFor?.call('fontStyle'),
                trailing: connectFor?.call('fontStyle'),
                icons: const {
                  StackiFontStyleMode.regular: LucideIcons.type,
                  StackiFontStyleMode.italic: LucideIcons.italic,
                },
                labels: const {
                  StackiFontStyleMode.regular: 'Regular',
                  StackiFontStyleMode.italic: 'Italic',
                },
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(fontStyle: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiPictogramRow<StackiTextTransformMode>(
                label: 'Text transform',
                value: style.textTransform,
                provenance: provenanceOf?.call('textTransform'),
                onReset: resetFor?.call('textTransform'),
                trailing: connectFor?.call('textTransform'),
                icons: const {
                  StackiTextTransformMode.none: LucideIcons.ban,
                  StackiTextTransformMode.uppercase: LucideIcons.caseUpper,
                  StackiTextTransformMode.capitalize: LucideIcons.caseSensitive,
                  StackiTextTransformMode.lowercase: LucideIcons.caseLower,
                },
                labels: const {
                  StackiTextTransformMode.none: 'None',
                  StackiTextTransformMode.uppercase: 'ALL CAPS',
                  StackiTextTransformMode.capitalize: 'Capitalize Every Word',
                  StackiTextTransformMode.lowercase: 'lowercase',
                },
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(textTransform: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiPictogramRow<StackiTextDirectionMode>(
                label: 'Text direction',
                value: style.textDirection,
                provenance: provenanceOf?.call('textDirection'),
                onReset: resetFor?.call('textDirection'),
                trailing: connectFor?.call('textDirection'),
                icons: const {
                  StackiTextDirectionMode.ltr: LucideIcons.arrowRight,
                  StackiTextDirectionMode.rtl: LucideIcons.arrowLeft,
                },
                labels: const {
                  StackiTextDirectionMode.ltr: 'Left to right',
                  StackiTextDirectionMode.rtl: 'Right to left',
                },
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(textDirection: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiCssTextRow(
                label: 'Word breaking',
                value: style.wordBreakingCss,
                hint: 'normal',
                fieldKey: 'stacki-word-breaking',
                provenance: provenanceOf?.call('wordBreakingCss'),
                onReset: resetFor?.call('wordBreakingCss'),
                trailing: connectFor?.call('wordBreakingCss'),
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(wordBreakingCss: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiCssTextRow(
                label: 'Line breaking',
                value: style.lineBreakingCss,
                hint: 'auto',
                fieldKey: 'stacki-line-breaking',
                provenance: provenanceOf?.call('lineBreakingCss'),
                onReset: resetFor?.call('lineBreakingCss'),
                trailing: connectFor?.call('lineBreakingCss'),
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(lineBreakingCss: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiCssTextRow(
                label: 'Text wrap',
                value: style.textWrapCss,
                hint: 'wrap',
                fieldKey: 'stacki-text-wrap',
                provenance: provenanceOf?.call('textWrapCss'),
                onReset: resetFor?.call('textWrapCss'),
                trailing: connectFor?.call('textWrapCss'),
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(textWrapCss: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiPictogramRow<StackiTruncateMode>(
                label: 'Truncate',
                value: style.truncate,
                provenance: provenanceOf?.call('truncate'),
                onReset: resetFor?.call('truncate'),
                trailing: connectFor?.call('truncate'),
                icons: const {
                  StackiTruncateMode.clip: LucideIcons.scissors,
                  StackiTruncateMode.ellipsis: LucideIcons.ellipsis,
                },
                labels: const {
                  StackiTruncateMode.clip: 'Clip',
                  StackiTruncateMode.ellipsis: 'Ellipsis',
                },
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(truncate: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiNumberRow(
                label: 'Stroke width',
                value: style.textStrokeWidth,
                fieldKey: 'stacki-stroke-width',
                provenance: provenanceOf?.call('textStrokeWidth'),
                onReset: resetFor?.call('textStrokeWidth'),
                trailing: connectFor?.call('textStrokeWidth'),
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(textStrokeWidth: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiColorRow(
                label: 'Stroke color',
                color: style.textStrokeColor,
                emptyText: 'black',
                provenance: provenanceOf?.call('textStrokeColor'),
                onReset: resetFor?.call('textStrokeColor'),
                trailing: connectFor?.call('textStrokeColor'),
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(textStrokeColor: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              _ShadowEditor(
                label: 'Text shadow',
                css: style.textShadowCss,
                isText: true,
                editable: editable,
                onChanged: (v) => upd((s) => s.copyWith(textShadowCss: v)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Toggles one decoration line in the combined set (batch 9
/// completion): removing the last line clears the single-value
/// mode back to `none`.
List<StackiTextDecorationLine> _toggleDecorationLine(
  List<StackiTextDecorationLine> lines,
  StackiTextDecorationLine line,
) {
  final next = [...lines];
  if (next.contains(line)) {
    next.remove(line);
  } else {
    next.add(line);
  }
  return next;
}

/// Structured Columns editor (batch 9 completion).
///
/// CSS `columns` shorthand composes `column-count` + `column-width`
/// (plus an optional `column-gap`/`column-rule` in the full
/// shorthand). The raw value stays editable as free text below the
/// structured count/width fields: picking a count or width writes
/// the composed shorthand, while the free-text row keeps accepting
/// arbitrary shorthand (`3 240px`, `auto`, `200px`...). Parsed
/// count/width seed the fields from the current shorthand.
class _ColumnsEditor extends StatefulWidget {
  final String? value;
  final bool editable;
  final StackiFieldProvenance? provenance;
  final VoidCallback? onReset;
  final Widget? trailing;
  final ValueChanged<String?>? onChanged;

  const _ColumnsEditor({
    required this.value,
    required this.editable,
    required this.onChanged,
    this.provenance,
    this.onReset,
    this.trailing,
  });

  @override
  State<_ColumnsEditor> createState() => _ColumnsEditorState();
}

class _ColumnsEditorState extends State<_ColumnsEditor> {
  final TextEditingController _widthController = TextEditingController();

  @override
  void didUpdateWidget(covariant _ColumnsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value &&
        _widthController.text != _parsedWidth(widget.value)) {
      // Keep the structured field in sync when the shorthand is
      // edited elsewhere (free text, reset, apply).
      _widthController.text = _parsedWidth(widget.value);
    }
  }

  @override
  void dispose() {
    _widthController.dispose();
    super.dispose();
  }

  /// First length token (`240px`) of the shorthand, or ''.
  static String _parsedWidth(String? css) {
    if (css == null) return '';
    final m = RegExp(r'\d+(?:\.\d+)?(?:px|em|rem|%)').firstMatch(css);
    return m?.group(0) ?? '';
  }

  /// Integer column-count token of the shorthand, or null (auto).
  static int? _parsedCount(String? css) {
    if (css == null) return null;
    for (final tok in css.trim().split(RegExp(r'\s+'))) {
      final n = int.tryParse(tok);
      if (n != null && n >= 1 && n <= 12) return n;
    }
    return null;
  }

  void _commit({int? count, String? width}) {
    final onChanged = widget.onChanged;
    if (onChanged == null) return;
    final parts = <String>[
      if ((count ?? _parsedCount(widget.value)) != null)
        '${count ?? _parsedCount(widget.value)}',
      if ((width ?? _parsedWidth(widget.value)).isNotEmpty)
        width ?? _parsedWidth(widget.value),
    ];
    onChanged(parts.isEmpty ? null : parts.join(' '));
  }

  @override
  Widget build(BuildContext context) {
    final count = _parsedCount(widget.value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StackiFieldRow(
          label: 'Columns',
          provenance: widget.provenance,
          onReset: widget.onReset,
          trailing: widget.trailing,
          child: Column(
            key: const ValueKey('stacki-columns-structured'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              UiSelect<int?>(
                key: const ValueKey('stacki-columns-count'),
                label: null,
                value: count,
                hint: 'Auto',
                items: const {
                  'Auto': null,
                  '1 col': 1,
                  '2 cols': 2,
                  '3 cols': 3,
                  '4 cols': 4,
                  '5 cols': 5,
                  '6 cols': 6,
                },
                enabled: widget.editable && widget.onChanged != null,
                onChanged: (v) => _commit(count: v),
              ),
              const SizedBox(height: AppSpacing.xs),
              UiTextField(
                key: const ValueKey('stacki-columns-width'),
                controller: _widthController,
                label: null,
                showVisibleLabel: false,
                hint: 'Col width (e.g. 240px)',
                enabled: widget.editable && widget.onChanged != null,
                onSubmitted: (v) => _commit(width: v.trim()),
              ),
            ],
          ),
        ),
        StackiCssTextRow(
          label: 'Columns (raw)',
          value: widget.value,
          hint: 'Auto',
          fieldKey: 'stacki-columns-raw',
          onChanged: widget.onChanged,
        ),
      ],
    );
  }
}

/// Font weight menu (study §5.15 live stops list) plus `Custom…`
/// free entry stored as [StackiStyle.fontWeightCustomCss].
class _FontWeightRow extends StatelessWidget {
  final int? value;
  final String? customCss;
  final ValueChanged<int?>? onChanged;
  final ValueChanged<String?>? onCustomChanged;

  const _FontWeightRow({
    required this.value,
    this.customCss,
    required this.onChanged,
    this.onCustomChanged,
  });

  static const _stops = {
    '100 - Thin': 100,
    '200 - Extra Light': 200,
    '300 - Light': 300,
    '400 - Normal': 400,
    '500 - Medium': 500,
    '600 - Semi Bold': 600,
    '700 - Bold': 700,
    '800 - Extra Bold': 800,
    '900 - Black': 900,
  };

  @override
  Widget build(BuildContext context) {
    final isCustom = customCss != null && customCss!.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StackiFieldRow(
          label: 'Weight',
          child: UiSelect<int>(
            key: const ValueKey('stacki-font-weight'),
            label: null,
            value: isCustom ? null : value,
            hint: isCustom ? customCss : 'Default',
            items: _stops,
            enabled: onChanged != null,
            onChanged: (next) => onChanged?.call(next),
          ),
        ),
        if (onCustomChanged != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          StackiCssTextRow(
            label: 'Custom weight…',
            value: customCss,
            hint: 'e.g. 650 or bolder',
            fieldKey: 'stacki-font-weight-custom',
            onChanged: onCustomChanged,
          ),
        ],
      ],
    );
  }
}

/// Backgrounds: layer list + Add layer + color + clip (study §5.13).
/// Backgrounds (batch 5): draggable order is represented by the layer
/// list order (first = topmost, matching CSS `background-image`
/// stacking); every layer is editable per kind — Color (serialized
/// `background-color` swatch), Image (URL), Linear/Radial gradients
/// (raw CSS text, the same channel the painter parses). The Add row
/// offers all four kinds (Stacki's type menu) instead of always Image.
/// `background-clip` is a segmented choice (border-box / padding-box /
/// content-box / text / none) with the raw value still visible.
class _BackgroundsSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;

  const _BackgroundsSection({
    required this.style,
    required this.upd,
    required this.update,
  });

  static const _clipOptions = <String, String>{
    'Border-box': 'border-box',
    'Padding-box': 'padding-box',
    'Content-box': 'content-box',
    'Text': 'text',
    'None': 'none',
  };

  String? get _clipValue {
    final raw = style.backgroundClipCss?.trim().toLowerCase();
    return _clipOptions.containsValue(raw) ? raw : null;
  }

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiSectionShell(
      heading: 'Backgrounds',
      children: [
        for (var i = 0; i < style.backgroundLayers.length; i++)
          DragTarget<int>(
            key: ValueKey('stacki-bg-layer-$i-drop'),
            onWillAcceptWithDetails:
                !editable ||
                    style.backgroundLayers.length < 2 ||
                    // A layer never accepts its own drag.
                    false
                ? null
                : (_) => true,
            onAcceptWithDetails: !editable || style.backgroundLayers.length < 2
                ? null
                : (details) {
                    final from = details.data;
                    if (from == i ||
                        from < 0 ||
                        from >= style.backgroundLayers.length) {
                      return;
                    }
                    upd((s) {
                      final layers = [...s.backgroundLayers];
                      if (from < 0 || from >= layers.length || from == i) {
                        return s;
                      }
                      final moved = layers.removeAt(from);
                      layers.insert(i, moved);
                      return s.copyWith(backgroundLayers: layers);
                    });
                  },
            builder: (context, candidate, _) => Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: candidate.isNotEmpty
                    ? Border.all(
                        color: context.appTokens.accent,
                        width: AppBorder.thin,
                      )
                    : null,
              ),
              child: _BackgroundLayerEditor(
                key: ValueKey('stacki-bg-layer-$i'),
                layer: style.backgroundLayers[i],
                index: i,
                editable: editable,
                onChanged: (next) => upd(
                  (s) => s.copyWith(
                    backgroundLayers: [
                      for (var j = 0; j < s.backgroundLayers.length; j++)
                        j == i ? next : s.backgroundLayers[j],
                    ],
                  ),
                ),
                onRemove: () => upd(
                  (s) => s.copyWith(
                    backgroundLayers: [
                      for (var j = 0; j < s.backgroundLayers.length; j++)
                        if (j != i) s.backgroundLayers[j],
                    ],
                  ),
                ),
                // Reorder (batch 9): list order is stacking order (first
                // on top); swap with the neighbor in the same plan path.
                canMoveUp: i > 0,
                canMoveDown: i < style.backgroundLayers.length - 1,
                onMoveUp: i == 0
                    ? null
                    : () => upd(
                        (s) => s.copyWith(
                          backgroundLayers: [
                            for (var j = 0; j < s.backgroundLayers.length; j++)
                              j == i - 1
                                  ? s.backgroundLayers[i]
                                  : j == i
                                  ? s.backgroundLayers[i - 1]
                                  : s.backgroundLayers[j],
                          ],
                        ),
                      ),
                onMoveDown: i >= style.backgroundLayers.length - 1
                    ? null
                    : () => upd(
                        (s) => s.copyWith(
                          backgroundLayers: [
                            for (var j = 0; j < s.backgroundLayers.length; j++)
                              j == i + 1
                                  ? s.backgroundLayers[i]
                                  : j == i
                                  ? s.backgroundLayers[i + 1]
                                  : s.backgroundLayers[j],
                          ],
                        ),
                      ),
              ),
            ),
          ),
        if (editable)
          Align(
            alignment: Alignment.centerLeft,
            child: UiButton(
              key: const ValueKey('stacki-add-bg-layer'),
              variant: UiButtonVariant.outline,
              size: UiButtonSize.sm,
              prefix: const Icon(LucideIcons.plus, size: 14),
              onPressed: () => upd(
                (s) => s.copyWith(
                  backgroundLayers: [
                    ...s.backgroundLayers,
                    const StackiBackgroundLayer(kind: 'image'),
                  ],
                ),
              ),
              child: const Text('Add image layer'),
            ),
          ),
        if (editable)
          Wrap(
            spacing: AppSpacing.xxs,
            runSpacing: AppSpacing.xxs,
            children: [
              for (final kind in const [
                'color',
                'gradient-linear',
                'gradient-radial',
              ])
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xxs),
                  child: UiButton(
                    key: ValueKey('stacki-add-bg-$kind'),
                    variant: UiButtonVariant.ghost,
                    size: UiButtonSize.sm,
                    onPressed: () => upd(
                      (s) => s.copyWith(
                        backgroundLayers: [
                          ...s.backgroundLayers,
                          StackiBackgroundLayer(kind: kind),
                        ],
                      ),
                    ),
                    child: Text(_kindLabel(kind)),
                  ),
                ),
            ],
          ),
        StackiColorRow(
          label: 'Background color',
          color: style.backgroundColor,
          emptyText: 'transparent',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(backgroundColor: v))
              : null,
        ),
        StackiFieldRow(
          label: 'Background clip',
          child: UiSelect<String>(
            key: const ValueKey('stacki-bg-clip'),
            items: _clipOptions,
            value: _clipValue,
            enabled: editable,
            onChanged: (v) {
              if (v != null) upd((s) => s.copyWith(backgroundClipCss: v));
            },
          ),
        ),
        if (style.backgroundClipCss != null && _clipValue == null)
          Text(
            'Custom: ${style.backgroundClipCss}',
            style: TextStyle(
              color: context.appTokens.textMuted,
              fontSize: AppTypography.metadataSize,
            ),
          ),
      ],
    );
  }

  static String _kindLabel(String kind) => switch (kind) {
    'color' => 'Color',
    'image' => 'Image',
    'gradient-linear' => 'Linear gradient',
    'gradient-radial' => 'Radial gradient',
    'gradient' => 'Gradient',
    _ => kind,
  };
}

/// One background layer editor: kind label + remove, then the per-kind
/// value editor — Image URL field; Color/Linear/Radial raw CSS text
/// (the painter's `background-image` channel). Commits on
/// submit/focus-loss like the other CSS text rows.
class _BackgroundLayerEditor extends StatefulWidget {
  final StackiBackgroundLayer layer;
  final int index;
  final bool editable;
  final ValueChanged<StackiBackgroundLayer>? onChanged;
  final VoidCallback? onRemove;

  /// Reorder affordances (batch 9): move up = toward the top of the
  /// stack (earlier in the list = painted on top, CSS order).
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final bool canMoveUp;
  final bool canMoveDown;

  const _BackgroundLayerEditor({
    super.key,
    required this.layer,
    required this.index,
    required this.editable,
    required this.onChanged,
    required this.onRemove,
    this.onMoveUp,
    this.onMoveDown,
    this.canMoveUp = false,
    this.canMoveDown = false,
  });

  @override
  State<_BackgroundLayerEditor> createState() => _BackgroundLayerEditorState();
}

class _BackgroundLayerEditorState extends State<_BackgroundLayerEditor> {
  late final TextEditingController _url;
  late final TextEditingController _css;
  final FocusNode _urlFocus = FocusNode();
  final FocusNode _cssFocus = FocusNode();
  bool _urlEditing = false;
  bool _cssEditing = false;

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(text: widget.layer.imageUrl ?? '');
    _css = TextEditingController(text: widget.layer.cssText);
    _urlFocus.addListener(_handleFocus);
    _cssFocus.addListener(_handleFocus);
  }

  @override
  void didUpdateWidget(covariant _BackgroundLayerEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_urlEditing && _url.text != (widget.layer.imageUrl ?? '')) {
      _url.text = widget.layer.imageUrl ?? '';
    }
    if (!_cssEditing && _css.text != widget.layer.cssText) {
      _css.text = widget.layer.cssText;
    }
  }

  @override
  void dispose() {
    _urlFocus.removeListener(_handleFocus);
    _cssFocus.removeListener(_handleFocus);
    _urlFocus.dispose();
    _cssFocus.dispose();
    _url.dispose();
    _css.dispose();
    super.dispose();
  }

  void _handleFocus() {
    if (_urlEditing != _urlFocus.hasFocus) {
      setState(() => _urlEditing = _urlFocus.hasFocus);
      if (!_urlFocus.hasFocus) _commitUrl(_url.text);
    }
    if (_cssEditing != _cssFocus.hasFocus) {
      setState(() => _cssEditing = _cssFocus.hasFocus);
      if (!_cssFocus.hasFocus) _commitCss(_css.text);
    }
  }

  void _commitUrl(String raw) {
    final trimmed = raw.trim();
    final next = trimmed.isEmpty ? null : trimmed;
    if (next == widget.layer.imageUrl) return;
    widget.onChanged?.call(
      StackiBackgroundLayer(
        kind: widget.layer.kind,
        cssText: widget.layer.cssText,
        imageUrl: next,
      ),
    );
  }

  void _commitCss(String raw) {
    if (raw == widget.layer.cssText) return;
    widget.onChanged?.call(
      StackiBackgroundLayer(
        kind: widget.layer.kind,
        cssText: raw,
        imageUrl: widget.layer.imageUrl,
      ),
    );
  }

  String get _label => switch (widget.layer.kind) {
    'color' => 'Color',
    'image' => 'Image',
    'gradient-linear' => 'Linear gradient',
    'gradient-radial' => 'Radial gradient',
    'gradient' => 'Gradient',
    _ => widget.layer.kind,
  };

  String get _cssHint => switch (widget.layer.kind) {
    'color' => 'e.g. red, #3366ff',
    'gradient-linear' => 'linear-gradient(180deg, #fff, #000)',
    'gradient-radial' => 'radial-gradient(circle, #fff, #000)',
    'gradient' => 'linear-gradient(180deg, #fff, #000)',
    _ => 'CSS value',
  };

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final isImage = widget.layer.kind == 'image';
    final hidden = !widget.layer.visible;
    return Opacity(
      // Hidden layers render dimmed but stay editable (batch 9).
      opacity: hidden ? 0.55 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (widget.editable)
                Draggable<int>(
                  data: widget.index,
                  feedback: Material(
                    color: Colors.transparent,
                    child: SizedBox(
                      width: 160,
                      child: Text(
                        'Layer ${widget.index + 1} · $_label',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.text,
                          fontSize: AppTypography.labelSize,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  childWhenDragging: const SizedBox(width: 20, height: 20),
                  child: Tooltip(
                    message: 'Drag to reorder',
                    child: Container(
                      key: ValueKey(
                        'stacki-bg-layer-${widget.index}-drag-handle',
                      ),
                      width: AppControlSize.minimumHitTarget,
                      height: AppControlSize.minimumHitTarget,
                      alignment: Alignment.center,
                      child: Icon(
                        LucideIcons.gripVertical,
                        size: AppIconSize.regular,
                        color: tokens.textMuted,
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Text(
                  'Layer ${widget.index + 1} · $_label',
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: AppTypography.labelSize,
                  ),
                ),
              ),
              if (widget.editable) ...[
                UiIconButton(
                  key: ValueKey(
                    'stacki-bg-layer-${widget.index}-toggle-visible',
                  ),
                  tooltip: hidden ? 'Show layer' : 'Hide layer',
                  icon: hidden ? LucideIcons.eyeOff : LucideIcons.eye,
                  onPressed: () => widget.onChanged?.call(
                    widget.layer.copyWith(visible: hidden),
                  ),
                ),
                if (widget.canMoveUp && widget.onMoveUp != null)
                  UiIconButton(
                    key: ValueKey('stacki-bg-layer-${widget.index}-move-up'),
                    tooltip: 'Move layer up',
                    icon: LucideIcons.chevronUp,
                    onPressed: widget.onMoveUp,
                  ),
                if (widget.canMoveDown && widget.onMoveDown != null)
                  UiIconButton(
                    key: ValueKey('stacki-bg-layer-${widget.index}-move-down'),
                    tooltip: 'Move layer down',
                    icon: LucideIcons.chevronDown,
                    onPressed: widget.onMoveDown,
                  ),
              ],
              if (widget.editable && widget.onRemove != null)
                UiIconButton(
                  tooltip: 'Remove layer',
                  icon: LucideIcons.trash2,
                  onPressed: widget.onRemove,
                ),
            ],
          ),
          if (isImage)
            UiTextField(
              key: ValueKey('stacki-bg-layer-${widget.index}-url'),
              controller: _url,
              focusNode: _urlFocus,
              label: null,
              showVisibleLabel: false,
              hint: 'https://…',
              enabled: widget.editable,
              onSubmitted: widget.editable ? _commitUrl : null,
            )
          else
            UiTextField(
              key: ValueKey('stacki-bg-layer-${widget.index}-css'),
              controller: _css,
              focusNode: _cssFocus,
              label: null,
              showVisibleLabel: false,
              hint: _cssHint,
              enabled: widget.editable,
              minLines: 1,
              maxLines: 3,
              onSubmitted: widget.editable ? _commitCss : null,
            ),
        ],
      ),
    );
  }
}

/// Borders: radius summary + corners, side switch, style/width/color
/// (study §5.12.3).
class _BordersSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;
  final StackiFieldProvenance Function(String fieldKey)? provenanceOf;
  final VoidCallback? Function(String fieldKey)? resetFor;
  final Widget? Function(String fieldKey)? connectFor;

  const _BordersSection({
    required this.style,
    required this.upd,
    required this.update,
    this.provenanceOf,
    this.resetFor,
    this.connectFor,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiSectionShell(
      heading: 'Borders',
      children: [
        StackiNumberRow(
          label: 'Radius',
          value: style.borderRadius,
          fieldKey: 'stacki-border-radius',
          provenance: provenanceOf?.call('borderRadius'),
          onReset: resetFor?.call('borderRadius'),
          trailing: connectFor?.call('borderRadius'),
          onChanged: editable
              ? (v) => upd(
                  (s) => s.copyWith(
                    borderRadius: v,
                    borderRadiusTopLeft: v,
                    borderRadiusTopRight: v,
                    borderRadiusBottomRight: v,
                    borderRadiusBottomLeft: v,
                  ),
                )
              : null,
        ),
        StackiFieldRow(
          label: 'Radius slider',
          child: UiSlider(
            key: const ValueKey('stacki-border-radius-slider'),
            value: style.borderRadius.clamp(0, 64).toDouble(),
            min: 0,
            max: 64,
            divisions: 64,
            semanticsLabel: 'Border radius ${style.borderRadius.round()}px',
            onChanged: editable
                ? (v) {
                    final r = v.roundToDouble().clamp(0.0, 64.0);
                    upd(
                      (s) => s.copyWith(
                        borderRadius: r,
                        borderRadiusTopLeft: r,
                        borderRadiusTopRight: r,
                        borderRadiusBottomRight: r,
                        borderRadiusBottomLeft: r,
                      ),
                    );
                  }
                : null,
          ),
        ),
        StackiDisclosure(
          title: 'Per-corner radius',
          initiallyExpanded: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StackiNumberRow(
                label: 'Top-left radius',
                value: style.borderRadiusTopLeft ?? style.borderRadius,
                fieldKey: 'stacki-radius-tl',
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(borderRadiusTopLeft: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiNumberRow(
                label: 'Top-right radius',
                value: style.borderRadiusTopRight ?? style.borderRadius,
                fieldKey: 'stacki-radius-tr',
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(borderRadiusTopRight: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiNumberRow(
                label: 'Bottom-left radius',
                value: style.borderRadiusBottomLeft ?? style.borderRadius,
                fieldKey: 'stacki-radius-bl',
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(borderRadiusBottomLeft: v))
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              StackiNumberRow(
                label: 'Bottom-right radius',
                value: style.borderRadiusBottomRight ?? style.borderRadius,
                fieldKey: 'stacki-radius-br',
                onChanged: editable
                    ? (v) => upd((s) => s.copyWith(borderRadiusBottomRight: v))
                    : null,
              ),
            ],
          ),
        ),
        StackiFieldRow(
          label: 'Sides',
          child: _BorderSideMiniDiagram(
            value: style.borderSide,
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(borderSide: v))
                : null,
          ),
        ),
        StackiPictogramRow<StackiBorderStyleMode>(
          label: 'Border style',
          value: style.borderStyle,
          icons: const {
            StackiBorderStyleMode.none: LucideIcons.ban,
            StackiBorderStyleMode.solid: LucideIcons.minus,
            StackiBorderStyleMode.dashed: LucideIcons.ellipsis,
            StackiBorderStyleMode.dotted: LucideIcons.circle,
          },
          labels: const {
            StackiBorderStyleMode.none: 'None',
            StackiBorderStyleMode.solid: 'Solid',
            StackiBorderStyleMode.dashed: 'Dashed',
            StackiBorderStyleMode.dotted: 'Dotted',
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(borderStyle: v))
              : null,
        ),
        StackiNumberRow(
          label: 'Border width',
          value: style.borderWidthAll,
          fieldKey: 'stacki-border-width',
          provenance: provenanceOf?.call('borderWidthAll'),
          onReset: resetFor?.call('borderWidthAll'),
          trailing: connectFor?.call('borderWidthAll'),
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(borderWidthAll: v))
              : null,
        ),
        StackiColorRow(
          label: 'Border color',
          color: style.borderColor,
          emptyText: 'black',
          provenance: provenanceOf?.call('borderColor'),
          onReset: resetFor?.call('borderColor'),
          trailing: connectFor?.call('borderColor'),
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(borderColor: v))
              : null,
        ),
      ],
    );
  }
}

class _BorderSideMiniDiagram extends StatelessWidget {
  final StackiBorderSideMode value;
  final ValueChanged<StackiBorderSideMode>? onChanged;

  const _BorderSideMiniDiagram({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final enabled = onChanged != null;
    final allSelected = value == StackiBorderSideMode.all;
    Widget region({
      required Key regionKey,
      required StackiBorderSideMode mode,
      required String tooltip,
      required IconData icon,
      required bool active,
    }) {
      return Tooltip(
        message: tooltip,
        child: InkWell(
          key: regionKey,
          onTap: enabled ? () => onChanged!(mode) : null,
          borderRadius: BorderRadius.circular(AppRadius.control - 2),
          child: Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? tokens.accentSoft : tokens.panel,
              borderRadius: BorderRadius.circular(AppRadius.control - 2),
              border: Border.all(
                color: active
                    ? tokens.accent
                    : allSelected
                    ? tokens.accent.withValues(alpha: 0.45)
                    : tokens.panelBorder,
                width: AppBorder.thin,
              ),
            ),
            child: Icon(
              icon,
              size: AppIconSize.small,
              color: active ? tokens.accent : tokens.textMuted,
            ),
          ),
        ),
      );
    }

    return Container(
      key: const ValueKey('stacki-border-side-diagram'),
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: tokens.panel,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: tokens.panelBorder, width: AppBorder.thin),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          region(
            regionKey: const ValueKey('stacki-border-side-top'),
            mode: StackiBorderSideMode.top,
            tooltip: 'Top border',
            icon: LucideIcons.arrowUp,
            active: value == StackiBorderSideMode.top,
          ),
          const SizedBox(height: AppSpacing.xxs),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              region(
                regionKey: const ValueKey('stacki-border-side-left'),
                mode: StackiBorderSideMode.left,
                tooltip: 'Left border',
                icon: LucideIcons.arrowLeft,
                active: value == StackiBorderSideMode.left,
              ),
              const SizedBox(width: AppSpacing.xxs),
              region(
                regionKey: const ValueKey('stacki-border-side-all'),
                mode: StackiBorderSideMode.all,
                tooltip: 'All borders',
                icon: LucideIcons.square,
                active: value == StackiBorderSideMode.all,
              ),
              const SizedBox(width: AppSpacing.xxs),
              region(
                regionKey: const ValueKey('stacki-border-side-right'),
                mode: StackiBorderSideMode.right,
                tooltip: 'Right border',
                icon: LucideIcons.arrowRight,
                active: value == StackiBorderSideMode.right,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          region(
            regionKey: const ValueKey('stacki-border-side-bottom'),
            mode: StackiBorderSideMode.bottom,
            tooltip: 'Bottom border',
            icon: LucideIcons.arrowDown,
            active: value == StackiBorderSideMode.bottom,
          ),
        ],
      ),
    );
  }
}

/// Canonical blend value for the picker: known modes pass through,
/// anything else (custom/legacy text) collapses to `normal` for
/// display — the stored value is only overwritten on an explicit
/// pick.
String _canonicalBlend(String? raw) => switch (raw?.trim().toLowerCase()) {
  'multiply' ||
  'screen' ||
  'overlay' ||
  'darken' ||
  'lighten' ||
  'color-dodge' ||
  'color-burn' ||
  'hard-light' ||
  'soft-light' ||
  'difference' ||
  'exclusion' ||
  'hue' ||
  'saturation' ||
  'color' ||
  'luminosity' => raw!.trim().toLowerCase(),
  _ => 'normal',
};

/// Effects: blending, opacity, outline, box-shadow, transform,
/// transition, filters, clip, cursor, pointer-events (study §5.12.3).
class _EffectsSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;

  const _EffectsSection({
    required this.style,
    required this.upd,
    required this.update,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiSectionShell(
      heading: 'Effects',
      children: [
        // Blend picker (batch 9): segmented over the standard CSS
        // blend modes instead of a free-text field (free values from
        // documents still show in the tooltip when unsupported).
        StackiFieldRow(
          label: 'Blending',
          child: UiSelect<String>(
            key: const ValueKey('stacki-blend'),
            label: null,
            value: _canonicalBlend(style.blendModeCss),
            items: const {
              'Normal': 'normal',
              'Multiply': 'multiply',
              'Screen': 'screen',
              'Overlay': 'overlay',
              'Darken': 'darken',
              'Lighten': 'lighten',
              'Color dodge': 'color-dodge',
              'Color burn': 'color-burn',
              'Hard light': 'hard-light',
              'Soft light': 'soft-light',
              'Difference': 'difference',
              'Exclusion': 'exclusion',
              'Hue': 'hue',
              'Saturation': 'saturation',
              'Color': 'color',
              'Luminosity': 'luminosity',
            },
            enabled: editable,
            onChanged: (v) {
              if (v != null) upd((s) => s.copyWith(blendModeCss: v));
            },
          ),
        ),
        // Opacity slider + inline numeric field: slider commits on
        // change-end; the numeric box commits on Enter or blur.
        StackiFieldRow(
          label: 'Opacity',
          child: Row(
            children: [
              Expanded(
                child: UiSlider(
                  key: const ValueKey('stacki-opacity-slider'),
                  value: style.opacity.clamp(0, 1).toDouble(),
                  min: 0,
                  max: 1,
                  semanticsLabel:
                      'Opacity ${(style.opacity.clamp(0, 1) * 100).round()}%',
                  onChanged: editable ? (_) {} : null,
                  onChangeEnd: editable
                      ? (v) => upd(
                          (s) => s.copyWith(opacity: v.clamp(0, 1).toDouble()),
                        )
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              SizedBox(
                width: 68,
                child: StackiNumberRow(
                  label: 'Opacity',
                  inlineFieldOnly: true,
                  value: style.opacity,
                  fieldKey: 'stacki-opacity',
                  onChanged: editable
                      ? (v) => upd(
                          (s) => s.copyWith(opacity: v.clamp(0, 1).toDouble()),
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
        StackiPictogramRow<StackiOutlineStyleMode>(
          label: 'Outline',
          value: style.outlineStyle,
          icons: const {
            StackiOutlineStyleMode.none: LucideIcons.ban,
            StackiOutlineStyleMode.solid: LucideIcons.minus,
            StackiOutlineStyleMode.dashed: LucideIcons.ellipsis,
            StackiOutlineStyleMode.dotted: LucideIcons.circle,
          },
          labels: const {
            StackiOutlineStyleMode.none: 'No outline',
            StackiOutlineStyleMode.solid: 'Solid',
            StackiOutlineStyleMode.dashed: 'Dashed',
            StackiOutlineStyleMode.dotted: 'Dotted',
          },
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(outlineStyle: v))
              : null,
        ),
        if (style.outlineStyle != StackiOutlineStyleMode.none) ...[
          StackiNumberRow(
            label: 'Outline width',
            value: style.outlineWidth,
            fieldKey: 'stacki-outline-width',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(outlineWidth: v))
                : null,
          ),
          StackiNumberRow(
            label: 'Outline offset',
            value: style.outlineOffset,
            fieldKey: 'stacki-outline-offset',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(outlineOffset: v))
                : null,
          ),
          StackiColorRow(
            label: 'Outline color',
            color: style.outlineColor,
            emptyText: 'currentColor',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(outlineColor: v))
                : null,
          ),
        ],
        _ShadowEditor(
          label: 'Box shadow',
          css: style.boxShadowCss,
          isText: false,
          editable: editable,
          onChanged: (v) => upd((s) => s.copyWith(boxShadowCss: v)),
        ),
        _TransformEditor(
          css: style.transformCss,
          editable: editable,
          onChanged: (v) => upd((s) => s.copyWith(transformCss: v)),
        ),
        _TransitionEditor(
          css: style.transitionCss,
          editable: editable,
          onChanged: (v) => upd((s) => s.copyWith(transitionCss: v)),
        ),
        _FilterFunctionsEditor(
          label: 'Filter',
          functions: style.filterFunctions,
          editable: editable,
          onChanged: (fns) => upd((s) => s.copyWith(filterFunctions: fns)),
        ),
        _FilterFunctionsEditor(
          label: 'Backdrop filter',
          functions: style.backdropFilterFunctions,
          editable: editable,
          onChanged: (fns) =>
              upd((s) => s.copyWith(backdropFilterFunctions: fns)),
        ),
        _ClipRow(
          value: style.clipCss,
          style: style,
          upd: upd,
          editable: editable,
          onChanged: (v) => upd((s) => s.copyWith(clipCss: v)),
        ),
        StackiFieldRow(
          label: 'Cursor',
          child: UiSelect<String>(
            key: const ValueKey('stacki-cursor-select'),
            label: null,
            value: style.cursorCss ?? 'auto',
            items: const {
              'Auto': 'auto',
              'Default': 'default',
              'Pointer': 'pointer',
              'Text': 'text',
              'Grab': 'grab',
              'Grabbing': 'grabbing',
              'Crosshair': 'crosshair',
              'Move': 'move',
              'Not allowed': 'not-allowed',
              'Wait': 'wait',
              'Zoom in': 'zoom-in',
              'Zoom out': 'zoom-out',
            },
            enabled: editable,
            onChanged: (v) {
              if (v != null) upd((s) => s.copyWith(cursorCss: v));
            },
          ),
        ),
        StackiCssTextRow(
          label: 'Cursor custom…',
          value: style.cursorCss,
          hint: 'auto',
          fieldKey: 'stacki-cursor',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(cursorCss: v))
              : null,
        ),
        StackiCssTextRow(
          label: 'Pointer events',
          value: style.pointerEventsCss,
          hint: 'Clickable',
          fieldKey: 'stacki-pointer-events',
          onChanged: editable
              ? (v) => upd((s) => s.copyWith(pointerEventsCss: v))
              : null,
        ),
      ],
    );
  }
}

/// Structured shadow editor (box/text). Parses the stored CSS with
/// [parseShadowCss], exposes per-layer offset/blur/spread/color
/// fields, and rebuilds via [buildShadowCss]. Stacki's live inline
/// shadow editor was never entered (§5.13/§5.15); fields follow CSS.
class _ShadowEditor extends StatelessWidget {
  final String label;
  final String? css;
  final bool isText;
  final bool editable;
  final ValueChanged<String?> onChanged;

  const _ShadowEditor({
    required this.label,
    required this.css,
    required this.isText,
    required this.editable,
    required this.onChanged,
  });

  void _emit(List<StackiShadowLayer> layers) {
    if (layers.isEmpty) {
      onChanged(null);
    } else {
      onChanged(buildShadowCss(layers, isText: isText));
    }
  }

  @override
  Widget build(BuildContext context) {
    final layers = parseShadowCss(css, isText: isText);
    final keyBase = isText ? 'text-shadow' : 'box-shadow';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (editable)
              UiButton(
                key: ValueKey('stacki-add-$keyBase'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 14),
                onPressed: () => _emit([
                  ...layers,
                  const StackiShadowLayer(
                    offsetX: 0,
                    offsetY: 2,
                    blur: 5,
                    spread: 0,
                  ),
                ]),
                child: Text(isText ? 'Add text shadow' : 'Add a box shadow'),
              ),
          ],
        ),
        for (var i = 0; i < layers.length; i++) ...[
          const SizedBox(height: AppSpacing.xxs),
          Row(
            key: ValueKey('stacki-$keyBase-layer-$i'),
            children: [
              Expanded(
                child: StackiNumberRow(
                  label: 'Offset X',
                  value: layers[i].offsetX,
                  fieldKey: 'stacki-$keyBase-x-$i',
                  onChanged: editable
                      ? (v) => _emit([
                          for (var j = 0; j < layers.length; j++)
                            j == i ? layers[j].copyWith(offsetX: v) : layers[j],
                        ])
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: StackiNumberRow(
                  label: 'Offset Y',
                  value: layers[i].offsetY,
                  fieldKey: 'stacki-$keyBase-y-$i',
                  onChanged: editable
                      ? (v) => _emit([
                          for (var j = 0; j < layers.length; j++)
                            j == i ? layers[j].copyWith(offsetY: v) : layers[j],
                        ])
                      : null,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: StackiNumberRow(
                  label: 'Blur',
                  value: layers[i].blur,
                  fieldKey: 'stacki-$keyBase-blur-$i',
                  onChanged: editable
                      ? (v) => _emit([
                          for (var j = 0; j < layers.length; j++)
                            j == i
                                ? layers[j].copyWith(blur: v < 0 ? 0 : v)
                                : layers[j],
                        ])
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              if (!isText)
                Expanded(
                  child: StackiNumberRow(
                    label: 'Spread',
                    value: layers[i].spread,
                    fieldKey: 'stacki-$keyBase-spread-$i',
                    onChanged: editable
                        ? (v) => _emit([
                            for (var j = 0; j < layers.length; j++)
                              j == i
                                  ? layers[j].copyWith(spread: v)
                                  : layers[j],
                          ])
                        : null,
                  ),
                )
              else
                const Spacer(),
              const SizedBox(width: AppSpacing.xxs),
              if (editable)
                UiIconButton(
                  key: ValueKey('stacki-$keyBase-remove-$i'),
                  tooltip: 'Remove layer',
                  icon: LucideIcons.trash2,
                  onPressed: () => _emit([
                    for (var j = 0; j < layers.length; j++)
                      if (j != i) layers[j],
                  ]),
                ),
            ],
          ),
          if (!isText)
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Inset',
                    style: TextStyle(
                      color: context.appTokens.textMuted,
                      fontSize: AppTypography.labelSize,
                    ),
                  ),
                ),
                Switch(
                  key: ValueKey('stacki-$keyBase-inset-$i'),
                  value: layers[i].inset,
                  onChanged: editable
                      ? (v) => _emit([
                          for (var j = 0; j < layers.length; j++)
                            j == i ? layers[j].copyWith(inset: v) : layers[j],
                        ])
                      : null,
                ),
              ],
            ),
          StackiCssTextRow(
            label: 'Color',
            value: layers[i].colorCss,
            hint: 'rgba(0, 0, 0, 0.2)',
            fieldKey: 'stacki-$keyBase-color-$i',
            onChanged: editable
                ? (v) => _emit([
                    for (var j = 0; j < layers.length; j++)
                      j == i
                          ? layers[j].copyWith(colorCss: v ?? '')
                          : layers[j],
                  ])
                : null,
          ),
        ],
      ],
    );
  }
}

/// Structured transform editor. Parses the stored CSS with
/// [parseTransformCss]; functions outside the field grammar stay in
/// the preserved extra text field. Stacki's live transform editor
/// was never entered (§5.13/§5.15); fields follow CSS.
class _TransformEditor extends StatelessWidget {
  final String? css;
  final bool editable;
  final ValueChanged<String?> onChanged;

  const _TransformEditor({
    required this.css,
    required this.editable,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final value = parseTransformCss(css);
    void emit(StackiTransformValue next) {
      final built = next.toCss();
      onChanged(built.isEmpty ? null : built);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Transform',
                style: TextStyle(fontSize: AppTypography.labelSize),
              ),
            ),
            if (editable && css == null)
              UiButton(
                key: const ValueKey('stacki-add-transform'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 14),
                onPressed: () => onChanged('translate3d(0rem, 0rem, 0rem)'),
                child: const Text('Add a transform'),
              ),
          ],
        ),
        if (css != null) ...[
          StackiCssTextRow(
            label: 'Translate X',
            value: value.translateXCss,
            hint: '0px',
            fieldKey: 'stacki-transform-tx',
            onChanged: editable
                ? (v) => emit(value.copyWith(translateXCss: v ?? '0px'))
                : null,
          ),
          StackiCssTextRow(
            label: 'Translate Y',
            value: value.translateYCss,
            hint: '0px',
            fieldKey: 'stacki-transform-ty',
            onChanged: editable
                ? (v) => emit(value.copyWith(translateYCss: v ?? '0px'))
                : null,
          ),
          Row(
            children: [
              Expanded(
                child: StackiNumberRow(
                  label: 'Scale X',
                  value: value.scaleX,
                  fieldKey: 'stacki-transform-sx',
                  onChanged: editable
                      ? (v) => emit(value.copyWith(scaleX: v))
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: StackiNumberRow(
                  label: 'Scale Y',
                  value: value.scaleY,
                  fieldKey: 'stacki-transform-sy',
                  onChanged: editable
                      ? (v) => emit(value.copyWith(scaleY: v))
                      : null,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: StackiNumberRow(
                  label: 'Rotate °',
                  value: value.rotateDeg,
                  fieldKey: 'stacki-transform-rotate',
                  onChanged: editable
                      ? (v) => emit(value.copyWith(rotateDeg: v))
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: StackiNumberRow(
                  label: 'Skew X °',
                  value: value.skewXDeg,
                  fieldKey: 'stacki-transform-skewx',
                  onChanged: editable
                      ? (v) => emit(value.copyWith(skewXDeg: v))
                      : null,
                ),
              ),
            ],
          ),
          StackiNumberRow(
            label: 'Skew Y °',
            value: value.skewYDeg,
            fieldKey: 'stacki-transform-skewy',
            onChanged: editable
                ? (v) => emit(value.copyWith(skewYDeg: v))
                : null,
          ),
          if (value.extraCss.isNotEmpty)
            StackiCssTextRow(
              label: 'Extra',
              value: value.extraCss,
              hint: '',
              fieldKey: 'stacki-transform-extra',
              onChanged: editable
                  ? (v) => emit(value.copyWith(extraCss: v ?? ''))
                  : null,
            ),
        ],
      ],
    );
  }
}

/// Structured transition editor (property/duration/timing/delay).
/// Stacki's live transition editor was never entered (§5.13/§5.15).
class _TransitionEditor extends StatelessWidget {
  final String? css;
  final bool editable;
  final ValueChanged<String?> onChanged;

  const _TransitionEditor({
    required this.css,
    required this.editable,
    required this.onChanged,
  });

  static const _timings = <String, String>{
    'ease': 'ease',
    'linear': 'linear',
    'ease-in': 'ease-in',
    'ease-out': 'ease-out',
    'ease-in-out': 'ease-in-out',
  };

  @override
  Widget build(BuildContext context) {
    final value = parseTransitionCss(css);
    void emit(StackiTransitionValue next) => onChanged(next.toCss());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Transition',
                style: TextStyle(fontSize: AppTypography.labelSize),
              ),
            ),
            if (editable && css == null)
              UiButton(
                key: const ValueKey('stacki-add-transition'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 14),
                onPressed: () => onChanged('opacity 200ms ease'),
                child: const Text('Add transition'),
              ),
          ],
        ),
        if (css != null) ...[
          StackiCssTextRow(
            label: 'Property',
            value: value.property,
            hint: 'opacity',
            fieldKey: 'stacki-transition-property',
            onChanged: editable
                ? (v) => emit(value.copyWith(property: v ?? 'opacity'))
                : null,
          ),
          StackiNumberRow(
            label: 'Duration ms',
            value: value.durationMs,
            fieldKey: 'stacki-transition-duration',
            onChanged: editable
                ? (v) => emit(value.copyWith(durationMs: v < 0 ? 0 : v))
                : null,
          ),
          StackiFieldRow(
            label: 'Timing',
            child: UiSelect<String>(
              key: const ValueKey('stacki-transition-timing'),
              label: null,
              value: _timings.containsKey(value.timingCss)
                  ? value.timingCss
                  : 'ease',
              items: _timings,
              enabled: editable,
              onChanged: (next) {
                if (next != null) emit(value.copyWith(timingCss: next));
              },
            ),
          ),
          // Easing preview (batch 9 completion): a 3-bar glyph whose
          // heights encode the chosen timing curve, so users can tell
          // ease/linear/-in/-out/-in-out apart without a live demo.
          StackiFieldRow(
            label: 'Preview',
            child: _EasingPreview(
              key: const ValueKey('stacki-transition-preview'),
              timingCss: value.timingCss,
            ),
          ),
          StackiNumberRow(
            label: 'Delay ms',
            value: value.delayMs,
            fieldKey: 'stacki-transition-delay',
            onChanged: editable
                ? (v) => emit(value.copyWith(delayMs: v))
                : null,
          ),
        ],
      ],
    );
  }
}

/// Easing preview glyph (batch 9 completion): three bars whose
/// heights (at t = 0 / 0.5 / 1) encode the chosen timing curve.
/// Custom `cubic-bezier(...)` values draw as a flat mid bar; the
/// tooltip still names the exact CSS value.
class _EasingPreview extends StatelessWidget {
  final String timingCss;

  const _EasingPreview({super.key, required this.timingCss});

  // (t0, t05, t1) heights per keyword timing; cubic-bezier falls back
  // to the ease shape so custom curves still read as "eased".
  static const _shapes = <String, (double, double, double)>{
    'linear': (0.25, 0.5, 1.0),
    'ease': (0.15, 0.8, 1.0),
    'ease-in': (0.05, 0.35, 1.0),
    'ease-out': (0.35, 0.85, 1.0),
    'ease-in-out': (0.1, 0.5, 1.0),
  };

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final shape = _shapes[timingCss.trim().toLowerCase()] ?? _shapes['ease']!;
    final bars = [shape.$1, shape.$2, shape.$3];
    return Tooltip(
      message: 'Timing: $timingCss',
      child: SizedBox(
        height: 28,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final h in bars)
              Container(
                width: 10,
                height: (h * 24).clamp(2.0, 24.0),
                decoration: BoxDecoration(
                  color: tokens.accent.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Filter function editor (study §5.13/§5.15: `Add a filter` rows).
/// Each row picks a CSS filter function + amount (+ unit where the
/// function needs one). Renders via [StackiFilterFunction.toCss].
class _FilterFunctionsEditor extends StatelessWidget {
  final String label;
  final List<StackiFilterFunction> functions;
  final bool editable;
  final ValueChanged<List<StackiFilterFunction>> onChanged;

  const _FilterFunctionsEditor({
    required this.label,
    required this.functions,
    required this.editable,
    required this.onChanged,
  });

  static const _catalog = <String, String>{
    'blur': 'px',
    'brightness': '',
    'contrast': '',
    'grayscale': '',
    'hue-rotate': 'deg',
    'invert': '',
    'opacity': '',
    'saturate': '',
    'sepia': '',
    'drop-shadow': 'px',
  };

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (editable)
              UiButton(
                key: ValueKey('stacki-add-filter-$label'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.sm,
                prefix: const Icon(LucideIcons.plus, size: 14),
                onPressed: () =>
                    onChanged([...functions, const StackiFilterFunction()]),
                child: const Text('Add a filter'),
              ),
          ],
        ),
        for (var i = 0; i < functions.length; i++)
          Row(
            key: ValueKey('stacki-filter-row-$label-$i'),
            children: [
              Expanded(
                flex: 3,
                child: UiSelect<String>(
                  key: ValueKey('stacki-filter-fn-$label-$i'),
                  label: null,
                  value: _catalog.containsKey(functions[i].function)
                      ? functions[i].function
                      : 'blur',
                  items: _catalog,
                  enabled: editable,
                  onChanged: (next) {
                    if (next == null) return;
                    onChanged([
                      for (var j = 0; j < functions.length; j++)
                        j == i
                            ? functions[j].copyWith(
                                function: next,
                                unit: _catalog[next] ?? '',
                              )
                            : functions[j],
                    ]);
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                flex: 2,
                child: StackiNumberRow(
                  label: 'Amount',
                  value: functions[i].amount,
                  fieldKey: 'stacki-filter-amount-$label-$i',
                  onChanged: editable
                      ? (v) => onChanged([
                          for (var j = 0; j < functions.length; j++)
                            j == i
                                ? functions[j].copyWith(amount: v)
                                : functions[j],
                        ])
                      : null,
                ),
              ),
              if (editable)
                UiIconButton(
                  tooltip: 'Remove filter',
                  icon: LucideIcons.trash2,
                  onPressed: () => onChanged([
                    for (var j = 0; j < functions.length; j++)
                      if (j != i) functions[j],
                  ]),
                ),
            ],
          ),
      ],
    );
  }
}

/// Clip path editor (study §5.15 bottom sheet: shape list). Varian
/// exposes per-mode parameter tools: polygon vertex list, inset
/// sliders, circle radius, ellipse radii, shape CSS text, custom CSS.
/// Stacki's live per-mode handles were not entered; params follow CSS.
class _ClipRow extends StatelessWidget {
  final String? value;
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final bool editable;
  final ValueChanged<String?> onChanged;

  const _ClipRow({
    required this.value,
    required this.style,
    required this.upd,
    required this.editable,
    required this.onChanged,
  });

  static const _modeLabel = {
    'None': StackiClipMode.none,
    'Polygon': StackiClipMode.polygon,
    'Inset': StackiClipMode.inset,
    'Circle': StackiClipMode.circle,
    'Ellipse': StackiClipMode.ellipse,
    'Shape': StackiClipMode.shape,
    'Custom': StackiClipMode.custom,
  };

  @override
  Widget build(BuildContext context) {
    final mode = style.clipMode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StackiFieldRow(
          label: 'Clip',
          child: UiSelect<StackiClipMode>(
            key: const ValueKey('stacki-clip-select'),
            label: null,
            value: mode,
            items: _modeLabel,
            enabled: editable,
            onChanged: (next) {
              if (next == null) return;
              upd(
                (s) => s.copyWith(
                  clipMode: next,
                  clipCss: next == StackiClipMode.none ? null : s.clipCss,
                ),
              );
            },
          ),
        ),
        if (mode == StackiClipMode.polygon) ...[
          const SizedBox(height: AppSpacing.xs),
          _ClipPolygonEditor(style: style, upd: upd, editable: editable),
        ],
        if (mode == StackiClipMode.inset) ...[
          const SizedBox(height: AppSpacing.xs),
          StackiNumberRow(
            label: 'Inset top %',
            value: style.clipInsetTop,
            fieldKey: 'stacki-clip-inset-top',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipInsetTop: v))
                : null,
          ),
          StackiNumberRow(
            label: 'Inset right %',
            value: style.clipInsetRight,
            fieldKey: 'stacki-clip-inset-right',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipInsetRight: v))
                : null,
          ),
          StackiNumberRow(
            label: 'Inset bottom %',
            value: style.clipInsetBottom,
            fieldKey: 'stacki-clip-inset-bottom',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipInsetBottom: v))
                : null,
          ),
          StackiNumberRow(
            label: 'Inset left %',
            value: style.clipInsetLeft,
            fieldKey: 'stacki-clip-inset-left',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipInsetLeft: v))
                : null,
          ),
        ],
        if (mode == StackiClipMode.circle)
          StackiNumberRow(
            label: 'Radius %',
            value: style.clipRadius,
            fieldKey: 'stacki-clip-radius',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipRadius: v))
                : null,
          ),
        if (mode == StackiClipMode.ellipse) ...[
          StackiNumberRow(
            label: 'Radius X %',
            value: style.clipEllipseRx,
            fieldKey: 'stacki-clip-ellipse-rx',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipEllipseRx: v))
                : null,
          ),
          StackiNumberRow(
            label: 'Radius Y %',
            value: style.clipEllipseRy,
            fieldKey: 'stacki-clip-ellipse-ry',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipEllipseRy: v))
                : null,
          ),
        ],
        if (mode == StackiClipMode.shape)
          StackiCssTextRow(
            label: 'Shape path',
            value: style.clipShapeCss,
            hint: 'from rect, margin-box',
            fieldKey: 'stacki-clip-shape',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipShapeCss: v))
                : null,
          ),
        if (mode == StackiClipMode.custom)
          StackiCssTextRow(
            label: 'Custom clip-path',
            value: style.clipCustomCss,
            hint: 'polygon(50% 0%, 100% 50%, …)',
            fieldKey: 'stacki-clip-custom',
            onChanged: editable
                ? (v) => upd((s) => s.copyWith(clipCustomCss: v))
                : null,
          ),
        if (mode != StackiClipMode.none) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            style.computedClipCss ?? '',
            style: TextStyle(
              color: context.appTokens.textMuted,
              fontSize: AppTypography.metadataSize,
              fontFamily: 'Consolas',
            ),
          ),
        ],
      ],
    );
  }
}

/// Polygon vertex editor: paired X/Y percent fields per vertex with
/// add/remove. Points default to the full-rect when empty.
class _ClipPolygonEditor extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final bool editable;

  const _ClipPolygonEditor({
    required this.style,
    required this.upd,
    required this.editable,
  });

  List<double> get _points => style.clipPolygonPoints.isEmpty
      ? const [0, 0, 100, 0, 100, 100, 0, 100]
      : style.clipPolygonPoints;

  @override
  Widget build(BuildContext context) {
    final points = _points;
    final vertexCount = points.length ~/ 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Vertices ($vertexCount)',
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (editable)
              UiIconButton(
                key: const ValueKey('stacki-clip-add-vertex'),
                tooltip: 'Add vertex',
                icon: LucideIcons.plus,
                onPressed: () => upd(
                  (s) => s.copyWith(clipPolygonPoints: [..._points, 50, 50]),
                ),
              ),
          ],
        ),
        for (var i = 0; i < vertexCount; i++)
          Row(
            key: ValueKey('stacki-clip-vertex-$i'),
            children: [
              Expanded(
                child: StackiNumberRow(
                  label: 'X$i',
                  value: points[i * 2],
                  fieldKey: 'stacki-clip-vertex-x-$i',
                  onChanged: editable
                      ? (v) => upd(
                          (s) => s.copyWith(
                            clipPolygonPoints: [
                              for (var j = 0; j < _points.length; j++)
                                j == i * 2 ? v : _points[j],
                            ],
                          ),
                        )
                      : null,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: StackiNumberRow(
                  label: 'Y$i',
                  value: points[i * 2 + 1],
                  fieldKey: 'stacki-clip-vertex-y-$i',
                  onChanged: editable
                      ? (v) => upd(
                          (s) => s.copyWith(
                            clipPolygonPoints: [
                              for (var j = 0; j < _points.length; j++)
                                j == i * 2 + 1 ? v : _points[j],
                            ],
                          ),
                        )
                      : null,
                ),
              ),
              if (editable && vertexCount > 3)
                UiIconButton(
                  tooltip: 'Remove vertex',
                  icon: LucideIcons.trash2,
                  onPressed: () => upd(
                    (s) => s.copyWith(
                      clipPolygonPoints: [
                        for (var j = 0; j < _points.length; j++)
                          if (j != i * 2 && j != i * 2 + 1) _points[j],
                      ],
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Other properties: raw CSS escape hatch with Add property editor
/// (study §5.13: 1,037-property combobox; here a name+value pair with
/// common-property suggestions, cancel restores).
class _OtherPropertiesSection extends StatelessWidget {
  final StackiStyle style;
  final void Function(StackiStyle Function(StackiStyle)) upd;
  final StackiStyleUpdate? update;

  const _OtherPropertiesSection({
    required this.style,
    required this.upd,
    required this.update,
  });

  @override
  Widget build(BuildContext context) {
    final editable = update != null;
    return StackiSectionShell(
      heading: 'Other properties',
      children: [
        for (var i = 0; i < style.customProperties.length; i++)
          Row(
            key: ValueKey('stacki-custom-prop-$i'),
            children: [
              Expanded(
                child: Text(
                  '${style.customProperties[i].name}: ${style.customProperties[i].value}',
                  style: TextStyle(
                    color: context.appTokens.text,
                    fontSize: AppTypography.labelSize,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (editable)
                UiIconButton(
                  tooltip: 'Remove property',
                  icon: LucideIcons.trash2,
                  onPressed: () => upd(
                    (s) => s.copyWith(
                      customProperties: [
                        for (var j = 0; j < s.customProperties.length; j++)
                          if (j != i) s.customProperties[j],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        if (editable) _AddPropertyRow(upd: upd),
      ],
    );
  }
}

class _AddPropertyRow extends StatefulWidget {
  final void Function(StackiStyle Function(StackiStyle)) upd;

  const _AddPropertyRow({required this.upd});

  @override
  State<_AddPropertyRow> createState() => _AddPropertyRowState();
}

class _AddPropertyRowState extends State<_AddPropertyRow> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _value = TextEditingController();
  bool _open = false;

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    super.dispose();
  }

  /// Full common-property catalog (batch 8): Stacki's Add-property
  /// combobox carries the whole CSS property list; Varian keeps the
  /// layout/typography/effects properties the store understands plus
  /// the escape-hatch staples, searchable by typing (the name field
  /// filters chips live).
  static const _suggestions = [
    // Layout
    'display',
    'position',
    'flex-direction',
    'flex-wrap',
    'justify-content',
    'align-items',
    'align-self',
    'justify-self',
    'order',
    'gap',
    'grid-template-columns',
    'grid-template-rows',
    'grid-template-areas',
    'grid-auto-flow',
    'float',
    'clear',
    // Sizing / spacing
    'width',
    'height',
    'min-width',
    'min-height',
    'max-width',
    'max-height',
    'aspect-ratio',
    'box-sizing',
    'margin',
    'padding',
    'inset',
    'top',
    'right',
    'bottom',
    'left',
    'z-index',
    // Typography
    'font-family',
    'font-size',
    'font-weight',
    'font-style',
    'line-height',
    'letter-spacing',
    'word-break',
    'white-space',
    'overflow-wrap',
    'text-align',
    'text-transform',
    'text-decoration',
    'text-indent',
    'text-shadow',
    'columns',
    // Backgrounds / borders
    'background-color',
    'background-image',
    'background-size',
    'background-position',
    'background-repeat',
    'background-clip',
    'border-radius',
    'border-width',
    'border-color',
    'border-style',
    'outline-width',
    'outline-color',
    'outline-offset',
    // Effects / motion
    'opacity',
    'visibility',
    'overflow',
    'overflow-x',
    'overflow-y',
    'transform',
    'transition',
    'filter',
    'backdrop-filter',
    'mix-blend-mode',
    'clip-path',
    'box-shadow',
    'cursor',
    'pointer-events',
    'object-fit',
    'object-position',
    // Escape-hatch staples
    'accent-color',
    'appearance',
    'container-type',
    'font-feature-settings',
    'scroll-margin-top',
    'touch-action',
    'user-select',
    'will-change',
  ];

  @override
  Widget build(BuildContext context) {
    if (!_open) {
      return Align(
        alignment: Alignment.centerLeft,
        child: UiButton(
          key: const ValueKey('stacki-add-property'),
          variant: UiButtonVariant.outline,
          size: UiButtonSize.sm,
          prefix: const Icon(LucideIcons.plus, size: 14),
          onPressed: () => setState(() => _open = true),
          child: const Text('Add property'),
        ),
      );
    }
    // Live filter: typing in the name field narrows the suggestion
    // chips (Stacki's combobox behaviour, batch 8).
    final query = _name.text.trim().toLowerCase();
    final visibleSuggestions = query.isEmpty
        ? _suggestions.take(12)
        : _suggestions
              .where((s) => s.contains(query))
              .take(24)
              .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiTextField(
          key: const ValueKey('stacki-new-property-name'),
          controller: _name,
          label: 'New property name',
          hint: _suggestions.first,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppSpacing.xs),
        UiTextField(
          key: const ValueKey('stacki-new-property-value'),
          controller: _value,
          label: 'New value',
          hint: 'value',
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xxs,
          children: [
            for (final s in visibleSuggestions)
              UiButton(
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.xs,
                onPressed: () {
                  _name.text = s;
                  setState(() {});
                },
                child: Text(s),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            UiButton(
              key: const ValueKey('stacki-cancel-property'),
              variant: UiButtonVariant.ghost,
              size: UiButtonSize.sm,
              onPressed: () {
                _name.clear();
                _value.clear();
                setState(() => _open = false);
              },
              child: const Text('Cancel adding property'),
            ),
            const SizedBox(width: AppSpacing.sm),
            UiButton(
              key: const ValueKey('stacki-confirm-property'),
              variant: UiButtonVariant.primary,
              size: UiButtonSize.sm,
              onPressed: () {
                final name = _name.text.trim();
                if (name.isEmpty) return;
                widget.upd(
                  (s) => s.copyWith(
                    customProperties: [
                      ...s.customProperties,
                      StackiCustomProperty(name: name, value: _value.text),
                    ],
                  ),
                );
                _name.clear();
                _value.clear();
                setState(() => _open = false);
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Settings-tab attribute text row with fx (expression) toggle and
/// insert-data affordance (study §5.15 live tree).
///
/// Stateful so the [TextEditingController] survives rebuilds: the
/// controller is seeded from [value] once (initState + didUpdateWidget
/// when the external value changes) instead of being recreated inside
/// build, which would drop the cursor/selection on every rebuild.
class _AttrTextRow extends StatefulWidget {
  final String label;
  final String value;
  final bool isExpression;
  final ValueChanged<String>? onChanged;
  final ValueChanged<bool>? onToggleExpression;
  final Widget? trailing;

  /// Optional placeholder shown in the field (batch 10: the ID
  /// field's "For in-page linking" hint from the studied panel).
  final String? hint;

  const _AttrTextRow({
    super.key,
    required this.label,
    required this.value,
    required this.isExpression,
    required this.onChanged,
    required this.onToggleExpression,
    this.trailing,
    this.hint,
  });

  @override
  State<_AttrTextRow> createState() => _AttrTextRowState();
}

class _AttrTextRowState extends State<_AttrTextRow> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _editing = false;
  late String _lastCommitted;

  @override
  void initState() {
    super.initState();
    _lastCommitted = widget.value;
    _controller = TextEditingController(text: widget.value);
    _focusNode.addListener(_handleFocus);
  }

  @override
  void didUpdateWidget(_AttrTextRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && _controller.text != widget.value) {
      _lastCommitted = widget.value;
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocus);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocus() {
    final has = _focusNode.hasFocus;
    if (_editing == has) return;
    setState(() => _editing = has);
    if (!has) _commit(_controller.text);
  }

  void _commit(String raw) {
    if (widget.onChanged == null || raw == _lastCommitted) return;
    _lastCommitted = raw;
    widget.onChanged!(raw);
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    final isExpression = widget.isExpression;
    final onChanged = widget.onChanged;
    final onToggleExpression = widget.onToggleExpression;
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                isExpression ? '$label (expression)' : label,
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (onToggleExpression != null)
              UiIconButton(
                key: ValueKey('stacki-attr-fx-$label'),
                tooltip: 'Write an expression',
                icon: LucideIcons.squareFunction,
                selected: isExpression,
                onPressed: () => onToggleExpression(!isExpression),
              ),
            if (onChanged != null)
              _InsertDataButton(
                label: label,
                onInsert: (text) => _commit(text),
              ),
            if (widget.trailing != null) widget.trailing!,
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        UiTextField(
          key: ValueKey('stacki-attr-field-$label'),
          controller: _controller,
          focusNode: _focusNode,
          label: null,
          hint: widget.hint,
          showVisibleLabel: false,
          enabled: onChanged != null,
          onSubmitted: onChanged != null ? _commit : null,
          onChanged: onChanged != null ? _commit : null,
        ),
      ],
    );
  }
}

/// Insert-data button: opens the design-token picker and inserts the
/// chosen variable reference text (or explains how to add variables
/// when the token set is currently empty).
class _InsertDataButton extends ConsumerWidget {
  final String label;
  final ValueChanged<String> onInsert;

  const _InsertDataButton({required this.label, required this.onInsert});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokenSet = ref.watch(designTokenSetProvider);
    return UiIconButton(
      key: ValueKey('stacki-attr-insert-$label'),
      tooltip: 'Insert data',
      icon: LucideIcons.database,
      onPressed: () => _pick(context, tokenSet),
    );
  }

  Future<void> _pick(BuildContext context, DesignTokenSet tokenSet) async {
    final entries = tokenSet.entries.values.toList(growable: false);
    final picked = await showUiDialog<DesignToken>(
      context: context,
      builder: (dialogContext) => UiDialog(
        semanticsLabel: 'Insert data',
        builder: (context, dialogStyle) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Insert data', style: dialogStyle.titleTextStyle),
              const SizedBox(height: AppSpacing.md),
              if (entries.isEmpty)
                Text(
                  'No variables defined yet. Create variables from Style -> Variables to bind them here.',
                  style: TextStyle(
                    color: context.appTokens.textMuted,
                    fontSize: AppTypography.labelSize,
                  ),
                )
              else
                for (final token in entries)
                  UiButton(
                    variant: UiButtonVariant.ghost,
                    size: UiButtonSize.sm,
                    onPressed: () => Navigator.of(dialogContext).pop(token),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(token.name),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) onInsert('\${${picked.name}}');
  }
}

/// Attributes disclosure with `+` add button (study §5.14/§5.15).
/// Attributes list (batch 8): inline-editable key/value rows with a
/// duplicate-key guard — renaming a key onto an existing one is
/// refused inline (the row flashes a muted hint and the value is not
/// committed), so the store can never hold two entries for one key.
class _AttributesList extends StatefulWidget {
  final StackiSettingsAttributes attrs;
  final ValueChanged<StackiSettingsAttributes>? onChanged;

  const _AttributesList({required this.attrs, required this.onChanged});

  @override
  State<_AttributesList> createState() => _AttributesListState();
}

class _AttributesListState extends State<_AttributesList> {
  final Set<int> _duplicateRows = {};

  void _setKey(int index, String rawKey) {
    final key = rawKey.trim();
    if (key.isEmpty) return;
    final dup = widget.attrs.attributes.indexed.any(
      (e) => e.$1 != index && e.$2.key == key,
    );
    if (dup) {
      setState(() => _duplicateRows.add(index));
      return;
    }
    setState(() => _duplicateRows.remove(index));
    final next = [
      for (var j = 0; j < widget.attrs.attributes.length; j++)
        j == index
            ? MapEntry(key, widget.attrs.attributes[j].value)
            : widget.attrs.attributes[j],
    ];
    widget.onChanged?.call(widget.attrs.copyWith(attributes: next));
  }

  void _setValue(int index, String value) {
    final next = [
      for (var j = 0; j < widget.attrs.attributes.length; j++)
        j == index
            ? MapEntry(widget.attrs.attributes[j].key, value)
            : widget.attrs.attributes[j],
    ];
    widget.onChanged?.call(widget.attrs.copyWith(attributes: next));
  }

  @override
  Widget build(BuildContext context) {
    final attrs = widget.attrs;
    final onChanged = widget.onChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Attributes',
                style: TextStyle(
                  color: context.appTokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            if (onChanged != null)
              UiIconButton(
                key: const ValueKey('stacki-add-attribute'),
                tooltip: 'Add attribute',
                icon: LucideIcons.plus,
                onPressed: () => onChanged(
                  attrs.copyWith(
                    attributes: [
                      ...attrs.attributes,
                      const MapEntry('data-', ''),
                    ],
                  ),
                ),
              ),
          ],
        ),
        for (var i = 0; i < attrs.attributes.length; i++)
          Column(
            key: ValueKey('stacki-attr-row-$i'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: _AttrInlineField(
                      key: ValueKey('stacki-attr-key-$i'),
                      initialValue: attrs.attributes[i].key,
                      hint: 'data-',
                      enabled: onChanged != null,
                      onCommit: (v) => _setKey(i, v),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Expanded(
                    flex: 3,
                    child: _AttrInlineField(
                      key: ValueKey('stacki-attr-value-$i'),
                      initialValue: attrs.attributes[i].value,
                      hint: 'value',
                      enabled: onChanged != null,
                      onCommit: (v) => _setValue(i, v),
                    ),
                  ),
                  if (onChanged != null)
                    UiIconButton(
                      tooltip: 'Remove attribute',
                      icon: LucideIcons.trash2,
                      onPressed: () => onChanged(
                        attrs.copyWith(
                          attributes: [
                            for (var j = 0; j < attrs.attributes.length; j++)
                              if (j != i) attrs.attributes[j],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              if (_duplicateRows.contains(i))
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xxs),
                  child: Text(
                    'Attribute already exists.',
                    style: TextStyle(
                      color: context.appTokens.textMuted,
                      fontSize: AppTypography.metadataSize,
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// One inline key/value editor for an attribute row: controller held
/// in State (never recreated in build), commits on submit/focus-loss.
class _AttrInlineField extends StatefulWidget {
  final String initialValue;
  final String hint;
  final bool enabled;
  final ValueChanged<String>? onCommit;

  const _AttrInlineField({
    super.key,
    required this.initialValue,
    required this.hint,
    required this.enabled,
    required this.onCommit,
  });

  @override
  State<_AttrInlineField> createState() => _AttrInlineFieldState();
}

class _AttrInlineFieldState extends State<_AttrInlineField> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
    _focusNode.addListener(_handleFocus);
  }

  @override
  void didUpdateWidget(covariant _AttrInlineField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && _controller.text != widget.initialValue) {
      _controller.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocus);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocus() {
    final has = _focusNode.hasFocus;
    if (_editing == has) return;
    setState(() => _editing = has);
    if (!has) widget.onCommit?.call(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    return UiTextField(
      controller: _controller,
      focusNode: _focusNode,
      label: null,
      showVisibleLabel: false,
      hint: widget.hint,
      enabled: widget.enabled,
      onSubmitted: widget.enabled ? (v) => widget.onCommit?.call(v) : null,
      textStyle: TextStyle(
        fontSize: AppTypography.labelSize,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Comment checkbox row + note field (study §5.15).
///
/// Stateful for the same reason as [_AttrTextRow]: the comment
/// controller must not be recreated inside build.
class _CommentRow extends StatefulWidget {
  final StackiSettingsAttributes attrs;
  final ValueChanged<StackiSettingsAttributes>? onChanged;

  const _CommentRow({required this.attrs, required this.onChanged});

  @override
  State<_CommentRow> createState() => _CommentRowState();
}

class _CommentRowState extends State<_CommentRow> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _editing = false;
  late String _lastCommitted;

  @override
  void initState() {
    super.initState();
    _lastCommitted = widget.attrs.comment;
    _controller = TextEditingController(text: widget.attrs.comment);
    _focusNode.addListener(_handleFocus);
  }

  @override
  void didUpdateWidget(_CommentRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing &&
        oldWidget.attrs.comment != widget.attrs.comment &&
        _controller.text != widget.attrs.comment) {
      _lastCommitted = widget.attrs.comment;
      _controller.text = widget.attrs.comment;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocus);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocus() {
    final has = _focusNode.hasFocus;
    if (_editing == has) return;
    setState(() => _editing = has);
    if (!has) _commit(_controller.text);
  }

  void _commit(String raw) {
    final onChanged = widget.onChanged;
    if (onChanged == null || raw == _lastCommitted) return;
    _lastCommitted = raw;
    onChanged(widget.attrs.copyWith(comment: raw));
  }

  @override
  Widget build(BuildContext context) {
    final attrs = widget.attrs;
    final onChanged = widget.onChanged;
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Comment',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: AppTypography.labelSize,
                ),
              ),
            ),
            UiSwitch(
              key: const ValueKey('stacki-comment-toggle'),
              value: attrs.hasComment,
              semanticsLabel: 'Comment',
              enabled: onChanged != null,
              onChange: onChanged == null
                  ? null
                  : (v) => onChanged(attrs.copyWith(hasComment: v)),
            ),
          ],
        ),
        if (attrs.hasComment)
          UiTextField(
            key: const ValueKey('stacki-comment-field'),
            controller: _controller,
            focusNode: _focusNode,
            label: null,
            showVisibleLabel: false,
            hint: 'Note above this element…',
            enabled: onChanged != null,
            onSubmitted: onChanged == null ? null : _commit,
          ),
      ],
    );
  }
}

/// Inline review surface for a pending plan (shared shape with the
/// original panel's review section; kept local so the original
/// panel/tests are untouched).
class _ReviewSection extends StatelessWidget {
  final MutationPlan<MutationPlanNodeBinding> plan;
  final MutationPlanRejectionReason? rejection;
  final VoidCallback? onApply;
  final VoidCallback onCancel;

  const _ReviewSection({
    required this.plan,
    required this.rejection,
    required this.onApply,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final stale = rejection == MutationPlanRejectionReason.staleBasis;
    return UiSurface(
      key: const ValueKey('stacki2-review-panel'),
      padding: const EdgeInsets.all(AppSpacing.md),
      bordered: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.gitCompare,
                size: AppIconSize.small,
                color: tokens.accent,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  CreativeStudioLocalizations.of(context).stackiReviewChanges,
                  style: TextStyle(
                    color: tokens.text,
                    fontSize: AppTypography.labelSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              UiBadge(
                '${plan.entries.length}',
                variant: UiBadgeVariant.secondary,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 96),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < plan.entries.length; index++) ...[
                    if (index > 0) const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            plan.entries[index].path,
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: AppTypography.labelSize,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Flexible(
                          child: Text(
                            '${_valueText(plan.entries[index].before)} → ${_valueText(plan.entries[index].after)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              color: tokens.text,
                              fontSize: AppTypography.labelSize,
                              fontWeight: FontWeight.w500,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (rejection case final reason?) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              stale
                  ? 'Canvas changed since this preview. Retry the action.'
                  : reason.userMessage,
              key: stale
                  ? const ValueKey('stacki2-review-stale-message')
                  : null,
              style: TextStyle(
                color: tokens.danger,
                fontSize: AppTypography.metadataSize,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              UiButton(
                key: const ValueKey('stacki2-review-cancel'),
                variant: UiButtonVariant.ghost,
                size: UiButtonSize.md,
                onPressed: onCancel,
                child: Text(CreativeStudioLocalizations.of(context).cancel),
              ),
              const SizedBox(width: AppSpacing.sm),
              UiButton(
                key: const ValueKey('stacki2-review-apply'),
                variant: UiButtonVariant.primary,
                size: UiButtonSize.md,
                onPressed: onApply,
                child: Text(CreativeStudioLocalizations.of(context).apply),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _valueText(Object? value) {
    return switch (value) {
      null => 'auto',
      num number =>
        number == number.truncateToDouble() ? '${number.toInt()}' : '$number',
      bool flag => '$flag',
      String text => text,
      _ => '$value',
    };
  }
}
