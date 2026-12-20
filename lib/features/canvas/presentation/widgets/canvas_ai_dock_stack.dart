import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/features/ai/state/ai_provider.dart';
import 'package:varian/features/canvas/presentation/widgets/canvas_tool_artwork.dart';
import 'package:varian/features/canvas/state/tool_provider.dart';

/// Stacked bottom-center creative dock inspired by tactile spatial workspaces:
/// - Top layer (peeking behind the AI prompt bar): fanned deck of angled
///   quick-action cards with sculpted 3D tool previews.
/// - Middle layer: floating AI prompt bar synced directly with [AIPanel] via
///   [aiCreativeEngineProvider] and [aiQuickSubmitSeqProvider].
/// - Bottom clearance reserves space for the pinned [CanvasToolbar].
class CanvasAiDockStack extends ConsumerStatefulWidget {
  final double bottomOffset;
  final bool visible;
  final bool aiEnabled;
  final VoidCallback onOpenAiPanel;
  final VoidCallback onSubmitPrompt;

  const CanvasAiDockStack({
    super.key,
    required this.bottomOffset,
    required this.visible,
    required this.aiEnabled,
    required this.onOpenAiPanel,
    required this.onSubmitPrompt,
  });

  @override
  ConsumerState<CanvasAiDockStack> createState() => _CanvasAiDockStackState();
}

class _CanvasAiDockStackState extends ConsumerState<CanvasAiDockStack> {
  final TextEditingController _promptController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _fanExpanded = true;
  bool _isFocused = false;
  bool _syncingFromProvider = false;

  @override
  void initState() {
    super.initState();
    _promptController.text = ref.read(aiCreativeEngineProvider).prompt;
    _focusNode.addListener(_handleFocusChange);
    _promptController.addListener(_handleTextChange);
  }

  void _handleFocusChange() {
    if (!mounted) return;
    if (_isFocused != _focusNode.hasFocus) {
      setState(() => _isFocused = _focusNode.hasFocus);
    }
  }

  void _handleTextChange() {
    if (_syncingFromProvider) return;
    ref
        .read(aiCreativeEngineProvider.notifier)
        .setPrompt(_promptController.text);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _promptController.removeListener(_handleTextChange);
    _focusNode.dispose();
    _promptController.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _promptController.text.trim();
    if (text.isEmpty || !widget.aiEnabled) {
      widget.onOpenAiPanel();
      return;
    }
    final notifier = ref.read(aiCreativeEngineProvider.notifier);
    notifier.setPrompt(text);
    _focusNode.unfocus();
    ref.read(aiPendingQuickSubmitProvider.notifier).state = true;
    ref.read(aiQuickSubmitSeqProvider.notifier).state++;
    widget.onSubmitPrompt();
  }

  void _selectCard(_QuickFanCardSpec spec) {
    if (spec.isAiImage && widget.aiEnabled) {
      final notifier = ref.read(aiCreativeEngineProvider.notifier);
      notifier.setCategory(AICreativeCategory.generation);
      notifier.setCapability(AICapability.textToImage);
      _focusNode.requestFocus();
      return;
    }
    final tool = spec.tool;
    if (tool != null) {
      ref.read(activeToolProvider.notifier).setTool(tool);
    }
  }

  void _toggleImageMode() {
    final aiState = ref.read(aiCreativeEngineProvider);
    final notifier = ref.read(aiCreativeEngineProvider.notifier);
    if (aiState.activeCapability == AICapability.textToImage) {
      notifier.setCategory(AICreativeCategory.aiAssistant);
      notifier.setCapability(AICapability.understandCanvas);
    } else {
      notifier.setCategory(AICreativeCategory.generation);
      notifier.setCapability(AICapability.textToImage);
    }
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String>(aiCreativeEngineProvider.select((s) => s.prompt), (
      _,
      next,
    ) {
      if (_promptController.text == next) return;
      _syncingFromProvider = true;
      _promptController.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
      _syncingFromProvider = false;
    });

    final tokens = context.appTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeCapability = ref.watch(
      aiCreativeEngineProvider.select((s) => s.activeCapability),
    );
    final isImageMode = activeCapability == AICapability.textToImage;
    final activeTool = ref.watch(activeToolProvider);
    final canSubmit = _promptController.text.trim().isNotEmpty;
    final duration = AppMotion.durationFor(context, AppMotion.smooth);

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 560;
        final shortViewport = constraints.maxHeight < 520;
        final barWidth = math.min(
          540.0,
          math.max(264.0, constraints.maxWidth - (AppSpacing.lg * 2)),
        );
        final showFan =
            widget.visible && _fanExpanded && !shortViewport && !compact;
        final showCompactFan =
            widget.visible && _fanExpanded && !shortViewport && compact;

        final cards = widget.aiEnabled
            ? const <_QuickFanCardSpec>[
                _QuickFanCardSpec(
                  id: 'frame',
                  label: 'New Frame',
                  tool: CanvasTool.frame,
                  tintLight: Color(0xFFEFF6FF),
                  tintDark: Color(0xFF1B2B4A),
                  labelColorLight: Color(0xFF1E3A8A),
                  labelColorDark: Color(0xFFBFDBFE),
                  accentBorder: Color(0xFF93C5FD),
                  angle: -0.22,
                  dy: 18,
                ),
                _QuickFanCardSpec(
                  id: 'stickyNote',
                  label: 'Add Note',
                  tool: CanvasTool.stickyNote,
                  tintLight: Color(0xFFFFFBEB),
                  tintDark: Color(0xFF3B3014),
                  labelColorLight: Color(0xFF854D0E),
                  labelColorDark: Color(0xFFFDE68A),
                  accentBorder: Color(0xFFFCD34D),
                  angle: -0.11,
                  dy: 7,
                ),
                _QuickFanCardSpec(
                  id: 'aiImage',
                  label: 'Create Image',
                  tool: CanvasTool.image,
                  isAiImage: true,
                  tintLight: Color(0xFFEEF2FF),
                  tintDark: Color(0xFF232552),
                  labelColorLight: Color(0xFF3730A3),
                  labelColorDark: Color(0xFFC7D2FE),
                  accentBorder: Color(0xFF818CF8),
                  angle: 0.0,
                  dy: 0,
                ),
                _QuickFanCardSpec(
                  id: 'text',
                  label: 'Add Text',
                  tool: CanvasTool.text,
                  tintLight: Color(0xFFF8FAFC),
                  tintDark: Color(0xFF242C3D),
                  labelColorLight: Color(0xFF1E293B),
                  labelColorDark: Color(0xFFE2E8F0),
                  accentBorder: Color(0xFFCBD5E1),
                  angle: 0.11,
                  dy: 7,
                ),
                _QuickFanCardSpec(
                  id: 'arrow',
                  label: 'Connect',
                  tool: CanvasTool.arrow,
                  tintLight: Color(0xFFECFDF5),
                  tintDark: Color(0xFF14352B),
                  labelColorLight: Color(0xFF065F46),
                  labelColorDark: Color(0xFFA7F3D0),
                  accentBorder: Color(0xFF6EE7B7),
                  angle: 0.22,
                  dy: 18,
                ),
              ]
            : const <_QuickFanCardSpec>[
                _QuickFanCardSpec(
                  id: 'frame',
                  label: 'New Frame',
                  tool: CanvasTool.frame,
                  tintLight: Color(0xFFEFF6FF),
                  tintDark: Color(0xFF1B2B4A),
                  labelColorLight: Color(0xFF1E3A8A),
                  labelColorDark: Color(0xFFBFDBFE),
                  accentBorder: Color(0xFF93C5FD),
                  angle: -0.22,
                  dy: 18,
                ),
                _QuickFanCardSpec(
                  id: 'stickyNote',
                  label: 'Add Note',
                  tool: CanvasTool.stickyNote,
                  tintLight: Color(0xFFFFFBEB),
                  tintDark: Color(0xFF3B3014),
                  labelColorLight: Color(0xFF854D0E),
                  labelColorDark: Color(0xFFFDE68A),
                  accentBorder: Color(0xFFFCD34D),
                  angle: -0.11,
                  dy: 7,
                ),
                _QuickFanCardSpec(
                  id: 'rectangle',
                  label: 'Add Shape',
                  tool: CanvasTool.rectangle,
                  tintLight: Color(0xFFEEF2FF),
                  tintDark: Color(0xFF232552),
                  labelColorLight: Color(0xFF3730A3),
                  labelColorDark: Color(0xFFC7D2FE),
                  accentBorder: Color(0xFF818CF8),
                  angle: 0.0,
                  dy: 0,
                ),
                _QuickFanCardSpec(
                  id: 'text',
                  label: 'Add Text',
                  tool: CanvasTool.text,
                  tintLight: Color(0xFFF8FAFC),
                  tintDark: Color(0xFF242C3D),
                  labelColorLight: Color(0xFF1E293B),
                  labelColorDark: Color(0xFFE2E8F0),
                  accentBorder: Color(0xFFCBD5E1),
                  angle: 0.11,
                  dy: 7,
                ),
                _QuickFanCardSpec(
                  id: 'arrow',
                  label: 'Connect',
                  tool: CanvasTool.arrow,
                  tintLight: Color(0xFFECFDF5),
                  tintDark: Color(0xFF14352B),
                  labelColorLight: Color(0xFF065F46),
                  labelColorDark: Color(0xFFA7F3D0),
                  accentBorder: Color(0xFF6EE7B7),
                  angle: 0.22,
                  dy: 18,
                ),
              ];

        final visibleCards = showCompactFan
            ? cards.sublist(1, 4)
            : (showFan ? cards : const <_QuickFanCardSpec>[]);
        final fanCardHeight = showCompactFan ? 80.0 : 92.0;
        final fanLiftHeadroom = 24.0;
        final fanBottomOverlap = 34.0;
        final stackHeight = visibleCards.isNotEmpty
            ? fanBottomOverlap + fanCardHeight + fanLiftHeadroom
            : 48.0;

        return IgnorePointer(
          ignoring: !widget.visible,
          child: AnimatedOpacity(
            opacity: widget.visible ? 1.0 : 0.0,
            duration: duration,
            curve: Curves.easeOutCubic,
            child: AnimatedSlide(
              offset: widget.visible ? Offset.zero : const Offset(0, 0.12),
              duration: duration,
              curve: AppMotion.settleCurve,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: EdgeInsets.only(bottom: widget.bottomOffset),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: barWidth,
                        height: stackHeight,
                        child: Stack(
                          alignment: Alignment.bottomCenter,
                          clipBehavior: Clip.none,
                          children: [
                            // Back layer: fanned angled quick-action cards peeking out behind the AI bar.
                            if (visibleCards.isNotEmpty)
                              Positioned(
                                bottom: fanBottomOverlap,
                                child: _CanvasQuickActionFan(
                                  cards: visibleCards,
                                  compact: showCompactFan,
                                  activeTool: activeTool,
                                  isImageMode: isImageMode,
                                  onCardTap: _selectCard,
                                ),
                              ),
                            // Front layer: floating AI prompt composer pill.
                            Material(
                              color: Colors.transparent,
                              child: Container(
                                key: const ValueKey('canvas-floating-ai-bar'),
                                width: barWidth,
                                height: 48,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.xs + 2,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.panelElevated,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: _isFocused
                                        ? tokens.accent
                                        : tokens.panelBorder,
                                    width: _isFocused
                                        ? AppBorder.focus
                                        : AppBorder.thin,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Theme.of(context).shadowColor
                                          .withValues(
                                            alpha: isDark ? 0.42 : 0.12,
                                          ),
                                      blurRadius: 20,
                                      offset: const Offset(0, 6),
                                    ),
                                    BoxShadow(
                                      color: Theme.of(context).shadowColor
                                          .withValues(
                                            alpha: isDark ? 0.24 : 0.05,
                                          ),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  children: [
                                    UiFollowerSafeTooltip(
                                      message: 'Open AI Studio panel',
                                      preferBelow: false,
                                      child: Semantics(
                                        button: true,
                                        label: 'Open AI Studio panel',
                                        child: UiPressable(
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.pill,
                                          ),
                                          onTap: widget.onOpenAiPanel,
                                          child: SizedBox(
                                            key: const ValueKey(
                                              'canvas-floating-ai-open-panel',
                                            ),
                                            width: 36,
                                            height: 36,
                                            child: Center(
                                              child: Icon(
                                                LucideIcons.panelLeftOpen,
                                                size: AppIconSize.regular,
                                                color: tokens.textMuted,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.xxs),
                                    Expanded(
                                      child: TextField(
                                        key: const ValueKey(
                                          'canvas-floating-ai-input',
                                        ),
                                        controller: _promptController,
                                        focusNode: _focusNode,
                                        textInputAction: TextInputAction.send,
                                        onSubmitted: (_) => _submit(),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: tokens.text),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          border: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: AppSpacing.xs,
                                                vertical: AppSpacing.sm,
                                              ),
                                          hintText: isImageMode
                                              ? 'Describe image to generate...'
                                              : 'Describe what to create...',
                                          hintStyle: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: tokens.textMuted,
                                              ),
                                        ),
                                      ),
                                    ),
                                    if (widget.aiEnabled)
                                      UiFollowerSafeTooltip(
                                        message: isImageMode
                                            ? 'Switch to Assistant chat'
                                            : 'Switch to Image generation',
                                        preferBelow: false,
                                        child: Semantics(
                                          button: true,
                                          toggled: isImageMode,
                                          label: isImageMode
                                              ? 'Switch to Assistant chat'
                                              : 'Switch to Image generation',
                                          child: UiPressable(
                                            borderRadius: BorderRadius.circular(
                                              AppRadius.pill,
                                            ),
                                            onTap: _toggleImageMode,
                                            child: AnimatedContainer(
                                              key: const ValueKey(
                                                'canvas-floating-ai-mode-toggle',
                                              ),
                                              duration: AppMotion.durationFor(
                                                context,
                                                AppMotion.hover,
                                              ),
                                              width: 32,
                                              height: 32,
                                              decoration: BoxDecoration(
                                                color: isImageMode
                                                    ? tokens.accentSoft
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      AppRadius.pill,
                                                    ),
                                              ),
                                              child: Center(
                                                child: Icon(
                                                  isImageMode
                                                      ? LucideIcons.image
                                                      : LucideIcons
                                                            .messageSquare,
                                                  size: 15,
                                                  color: isImageMode
                                                      ? tokens.accent
                                                      : tokens.textMuted,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    UiFollowerSafeTooltip(
                                      message: _fanExpanded
                                          ? 'Hide quick cards'
                                          : 'Show quick cards',
                                      preferBelow: false,
                                      child: Semantics(
                                        button: true,
                                        toggled: _fanExpanded,
                                        label: _fanExpanded
                                            ? 'Hide quick cards'
                                            : 'Show quick cards',
                                        child: UiPressable(
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.pill,
                                          ),
                                          onTap: () => setState(
                                            () => _fanExpanded = !_fanExpanded,
                                          ),
                                          child: Container(
                                            key: const ValueKey(
                                              'canvas-floating-ai-fan-toggle',
                                            ),
                                            width: 32,
                                            height: 32,
                                            decoration: BoxDecoration(
                                              color: _fanExpanded
                                                  ? tokens.accentSoft
                                                  : Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    AppRadius.pill,
                                                  ),
                                            ),
                                            child: Center(
                                              child: Icon(
                                                LucideIcons.layers,
                                                size: 15,
                                                color: _fanExpanded
                                                    ? tokens.accent
                                                    : tokens.textMuted,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.xxs),
                                    UiFollowerSafeTooltip(
                                      message: canSubmit
                                          ? 'Send prompt'
                                          : 'Open AI panel',
                                      preferBelow: false,
                                      child: Semantics(
                                        button: true,
                                        label: canSubmit
                                            ? 'Send prompt'
                                            : 'Open AI panel',
                                        child: UiPressable(
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.pill,
                                          ),
                                          onTap: _submit,
                                          child: AnimatedContainer(
                                            key: const ValueKey(
                                              'canvas-floating-ai-send',
                                            ),
                                            duration: AppMotion.durationFor(
                                              context,
                                              AppMotion.hover,
                                            ),
                                            width: 34,
                                            height: 34,
                                            decoration: BoxDecoration(
                                              color: canSubmit
                                                  ? tokens.accent
                                                  : tokens.panelBorder
                                                        .withValues(
                                                          alpha: 0.45,
                                                        ),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    AppRadius.pill,
                                                  ),
                                            ),
                                            child: Center(
                                              child: Icon(
                                                LucideIcons.arrowUp,
                                                size: 16,
                                                color: canSubmit
                                                    ? tokens.accentForeground
                                                    : tokens.textMuted,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

@immutable
class _QuickFanCardSpec {
  final String id;
  final String label;
  final CanvasTool? tool;
  final bool isAiImage;
  final Color tintLight;
  final Color tintDark;
  final Color labelColorLight;
  final Color labelColorDark;
  final Color accentBorder;
  final double angle;
  final double dy;

  const _QuickFanCardSpec({
    required this.id,
    required this.label,
    required this.tool,
    this.isAiImage = false,
    required this.tintLight,
    required this.tintDark,
    required this.labelColorLight,
    required this.labelColorDark,
    required this.accentBorder,
    required this.angle,
    required this.dy,
  });
}

class _CanvasQuickActionFan extends StatelessWidget {
  final List<_QuickFanCardSpec> cards;
  final bool compact;
  final CanvasTool activeTool;
  final bool isImageMode;
  final ValueChanged<_QuickFanCardSpec> onCardTap;

  const _CanvasQuickActionFan({
    required this.cards,
    required this.compact,
    required this.activeTool,
    required this.isImageMode,
    required this.onCardTap,
  });

  @override
  Widget build(BuildContext context) {
    final cardWidth = compact ? 76.0 : 90.0;
    final cardHeight = compact ? 80.0 : 92.0;
    final spread = compact ? 66.0 : 82.0;
    final totalWidth = cardWidth + spread * (cards.length - 1);
    final mid = (cards.length - 1) / 2.0;

    return SizedBox(
      key: const ValueKey('canvas-quick-action-fan'),
      width: totalWidth,
      height: cardHeight + 24,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < cards.length; i++)
            Positioned(
              left: i * spread,
              bottom: 18 - cards[i].dy,
              child: _FannedCardTile(
                spec: cards[i],
                width: cardWidth,
                height: cardHeight,
                selected: cards[i].isAiImage
                    ? isImageMode
                    : (cards[i].tool != null && activeTool == cards[i].tool),
                depthOffset: (i - mid).abs(),
                onTap: () => onCardTap(cards[i]),
              ),
            ),
        ],
      ),
    );
  }
}

class _FannedCardTile extends StatefulWidget {
  final _QuickFanCardSpec spec;
  final double width;
  final double height;
  final bool selected;
  final double depthOffset;
  final VoidCallback onTap;

  const _FannedCardTile({
    required this.spec,
    required this.width,
    required this.height,
    required this.selected,
    required this.depthOffset,
    required this.onTap,
  });

  @override
  State<_FannedCardTile> createState() => _FannedCardTileState();
}

class _FannedCardTileState extends State<_FannedCardTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = context.appTokens;
    final duration = AppMotion.durationFor(context, AppMotion.hover);
    final lift = _hovered
        ? -14.0
        : widget.selected
        ? -8.0
        : 0.0;
    final targetAngle = _hovered ? widget.spec.angle * 0.25 : widget.spec.angle;
    final bg = isDark ? widget.spec.tintDark : widget.spec.tintLight;
    final labelColor = isDark
        ? widget.spec.labelColorDark
        : widget.spec.labelColorLight;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        key: ValueKey('canvas-fan-card-${widget.spec.id}'),
        duration: duration,
        curve: AppMotion.snappyCurve,
        transformAlignment: Alignment.bottomCenter,
        transform: Matrix4.identity()
          ..translateByDouble(0.0, lift, 0.0, 1.0)
          ..rotateZ(targetAngle)
          ..scaleByDouble(
            _hovered ? 1.05 : 1.0,
            _hovered ? 1.05 : 1.0,
            1.0,
            1.0,
          ),
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: widget.selected
                ? tokens.accent
                : widget.spec.accentBorder.withValues(
                    alpha: isDark ? 0.45 : 0.78,
                  ),
            width: widget.selected ? 1.6 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Theme.of(context).shadowColor.withValues(
                alpha: _hovered
                    ? (isDark ? 0.44 : 0.16)
                    : (isDark ? 0.28 : 0.09),
              ),
              blurRadius: _hovered ? 18 : 10,
              offset: Offset(0, _hovered ? 8 : 4),
            ),
          ],
        ),
        child: Semantics(
          button: true,
          selected: widget.selected,
          label: widget.spec.label,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            child: UiPressable(
              borderRadius: BorderRadius.circular(14),
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 22),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      widget.spec.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: labelColor,
                        height: 1.1,
                      ),
                    ),
                    if (widget.spec.tool != null)
                      CanvasToolArtwork(
                        tool: widget.spec.tool!,
                        size: 32,
                        height: 32,
                        isSelected: widget.selected,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
