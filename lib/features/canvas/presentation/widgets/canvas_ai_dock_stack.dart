import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/features/ai/state/ai_provider.dart';

/// Optional floating AI prompt bar positioned above the bottom [CanvasToolbar].
///
/// Hidden by default and toggled from AI Agent Settings
/// (`aiAgentSettingsProvider.showFloatingAiBar`). Syncs bidirectionally with
/// [AIPanel] through [aiCreativeEngineProvider] and [aiQuickSubmitSeqProvider].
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
    final canSubmit = _promptController.text.trim().isNotEmpty;
    final duration = AppMotion.durationFor(context, AppMotion.smooth);

    return LayoutBuilder(
      builder: (context, constraints) {
        final barWidth = math.min(
          540.0,
          math.max(264.0, constraints.maxWidth - (AppSpacing.lg * 2)),
        );

        return IgnorePointer(
          ignoring: !widget.visible,
          child: AnimatedOpacity(
            opacity: widget.visible ? 1.0 : 0.0,
            duration: duration,
            curve: Curves.easeOutCubic,
            child: AnimatedSlide(
              offset: widget.visible ? Offset.zero : const Offset(0, 0.14),
              duration: duration,
              curve: AppMotion.settleCurve,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: EdgeInsets.only(bottom: widget.bottomOffset),
                  child: Material(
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
                          width: _isFocused ? AppBorder.focus : AppBorder.thin,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Theme.of(context).shadowColor.withValues(
                              alpha: isDark ? 0.42 : 0.12,
                            ),
                            blurRadius: 20,
                            offset: const Offset(0, 6),
                          ),
                          BoxShadow(
                            color: Theme.of(context).shadowColor.withValues(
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
                              key: const ValueKey('canvas-floating-ai-input'),
                              controller: _promptController,
                              focusNode: _focusNode,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _submit(),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.text),
                              decoration: InputDecoration(
                                isDense: true,
                                border: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.xs,
                                  vertical: AppSpacing.sm,
                                ),
                                hintText: isImageMode
                                    ? 'Describe image to generate...'
                                    : 'Describe what to create...',
                                hintStyle: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: tokens.textMuted),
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
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.pill,
                                      ),
                                    ),
                                    child: Center(
                                      child: Icon(
                                        isImageMode
                                            ? LucideIcons.image
                                            : LucideIcons.messageSquare,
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
                                        : tokens.panelBorder.withValues(
                                            alpha: 0.45,
                                          ),
                                    borderRadius: BorderRadius.circular(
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
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
