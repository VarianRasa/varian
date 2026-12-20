import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mix/mix.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/features/assets/data/asset_service.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/document_edges_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/canvas/state/document_assets_provider.dart';
import 'package:varian/features/home/presentation/widgets/backend_settings_dialog.dart';
import '../../link_card/domain/link_url_policy.dart';
import '../../../domain/models/ai_artifact.dart';
import '../../../domain/models/ai_job.dart';
import '../../../domain/models/durable_asset_reference.dart';
import '../../../domain/models/node.dart';
import '../data/ai_local_image_source.dart';
import '../data/ai_agent_runtime_contract.dart';
import '../data/ai_canvas_actions.dart';
import '../domain/ai_canvas_agent_tools.dart';
import '../domain/ai_agent_system_prompt.dart';
import '../data/image_artifact_store_types.dart';
import '../../../data/remote/supabase_sync_provider.dart';
import '../../../domain/models/node_payload.dart';
import 'package:varian/features/ai/data/video_media_validation.dart';
import '../state/ai_provider.dart';
import '../state/ai_agent_provider.dart';
import '../data/ai_service.dart';
import '../domain/ai_workflow_contract.dart';
import '../domain/ai_copilot_context.dart';
import '../domain/ai_agent_registry.dart';
import '../state/ai_canvas_transaction_provider.dart';
import 'ai_canvas_transaction_review.dart';
import 'ai_workflow_dialogs.dart';
import 'ai_governance_policy_dialog.dart';

@visibleForTesting
final aiImageAttachmentPickerProvider =
    Provider<Future<AssetPickerResult?> Function()>(
      (ref) =>
          () => AssetService().pickImage(),
    );

@visibleForTesting
final aiImageAttachmentMaxBytesProvider = Provider<int>(
  (ref) => 20 * 1024 * 1024,
);

List<AICapability> aiCapabilitiesForCategory(AICreativeCategory category) {
  switch (category) {
    case AICreativeCategory.generation:
      return [
        AICapability.textToImage,
        AICapability.sketchToImage,
        AICapability.imageToImage,
        AICapability.referenceToImage,
        AICapability.textTo3D,
        AICapability.imageTo3D,
      ];
    case AICreativeCategory.generativeEditing:
      return [
        AICapability.inpainting,
        AICapability.outpainting,
        AICapability.replaceObject,
        AICapability.removeObject,
        AICapability.addObject,
        AICapability.backgroundReplace,
      ];
    case AICreativeCategory.visualTransformation:
      return [
        AICapability.styleTransfer,
        AICapability.materialTransfer,
        AICapability.relighting,
        AICapability.recolor,
        AICapability.restyle,
      ];
    case AICreativeCategory.enhancement:
      return const [];
    case AICreativeCategory.compositionAI:
      return [
        AICapability.populate,
        AICapability.compositionRemove,
        AICapability.rearrange,
        AICapability.expandScene,
        AICapability.smartCutout,
      ];
    case AICreativeCategory.videoAI:
      return [AICapability.imageToVideo];
    case AICreativeCategory.aiAssistant:
      return [
        AICapability.understandCanvas,
        AICapability.understandSelection,
        AICapability.summarizeNotes,
      ];
  }
}

AIVariantSet _variantSetForJob(AIJob job) {
  final payload = job.variantSetPayload;
  if (payload != null) {
    try {
      final restored = AIVariantSet.fromJson(payload);
      if (restored.variants.isNotEmpty) return restored;
    } catch (_) {}
  }
  final imageReference = job.resultArtifact?.kind == AIArtifactKind.image
      ? validImageArtifactReference(job.resultArtifact?.reference)
      : null;
  final references = [?imageReference];
  final groupId = job.variantGroupId ?? job.id;
  return AIVariantSet(
    id: groupId,
    variants: [
      for (var index = 0; index < references.length; index++)
        AIOutputVariant(
          id: '$groupId-$index',
          index: index,
          artifactReference: references[index],
          license: job.provenance['license'] as String?,
          metadata: {
            if (job.provider != null) 'provider': job.provider,
            if (job.model != null) 'model': job.model,
          },
        ),
    ],
  );
}

/// Detects when a natural-language prompt in the unified AI Agent chat
/// explicitly asks to generate or transform visual media (image, 3D model, or
/// video), so users never need to switch to a separate "Create" tab or pick a
/// capability dropdown manually.
AICapability? detectImplicitMediaCapability(
  String rawPrompt, {
  required bool hasImageSource,
}) {
  final prompt = rawPrompt.trim().toLowerCase();
  if (prompt.isEmpty) return null;

  final asksVideo = RegExp(
    r'\b(image\s+to\s+video|generate\s+(a\s+)?video|create\s+(a\s+)?video|make\s+(a\s+)?video|animate\s+(this|the\s+image|image)|buat(kan)?\s+video|bikin\s+video|animasi(kan)?\s+(gambar|ini))\b',
  ).hasMatch(prompt);
  if (asksVideo && hasImageSource) {
    return AICapability.imageToVideo;
  }

  final asks3D = RegExp(
    r'\b(text\s+to\s+3d|image\s+to\s+3d|generate\s+(a\s+)?3d(\s+model)?|create\s+(a\s+)?3d(\s+model)?|make\s+(a\s+)?3d(\s+model)?|3d\s+model\s+of|buat(kan)?\s+(model\s+)?3d|bikin\s+(model\s+)?3d|model\s+3d\s+dari)\b',
  ).hasMatch(prompt);
  if (asks3D) {
    return hasImageSource ? AICapability.imageTo3D : AICapability.textTo3D;
  }

  final asksEditImage =
      hasImageSource &&
      RegExp(
        r'\b(edit\s+(this\s+)?(image|photo|picture)|recolor|inpaint|remove\s+background|sketch\s+to\s+image|edit\s+gambar|ubah\s+gambar|hapus\s+background)\b',
      ).hasMatch(prompt);
  if (asksEditImage) {
    if (prompt.contains('sketch')) return AICapability.sketchToImage;
    return AICapability.imageToImage;
  }

  final asksImage = RegExp(
    r'\b(text\s+to\s+image|generate\s+(an?\s+)?(image|picture|photo|illustration|artwork|poster|logo|icon)|create\s+(an?\s+)?(image|picture|photo|illustration|artwork|poster|logo)|draw\s+(an?\s+)?(image|picture|illustration)|render\s+(an?\s+)?(image|illustration|concept)|buat(kan)?\s+(sebuah\s+)?(gambar|ilustrasi|foto|poster|logo)|bikin(kan)?\s+(gambar|ilustrasi|foto|poster|logo)|gambar(in|kan)\s+)\b',
  ).hasMatch(prompt);
  if (asksImage) {
    return AICapability.textToImage;
  }

  return null;
}

class AIPanel extends ConsumerStatefulWidget {
  final String projectId;
  final void Function(CanvasNode node)? onNodeCreated;
  final bool Function()? canEditCanvas;
  final bool compact;
  final bool borderOnRight;
  final FocusNode? promptFocusNode;
  final VoidCallback? onClose;

  const AIPanel({
    super.key,
    required this.projectId,
    this.onNodeCreated,
    this.canEditCanvas,
    this.compact = false,
    this.borderOnRight = false,
    this.promptFocusNode,
    this.onClose,
  });

  @override
  ConsumerState<AIPanel> createState() => _AIPanelState();
}

class _AIPanelState extends ConsumerState<AIPanel> {
  final _promptController = TextEditingController();
  final _conversationScrollController = ScrollController();
  _AIImageAttachment? _attachment;
  AIService? _activeCanvasToolService;
  String? _agentProgressStatus;
  bool _useCanvasImageForPrompt = false;
  bool _showOptions = false;

  @override
  void initState() {
    super.initState();
    unawaited(
      Future<void>.microtask(() {
        if (mounted) {
          ref
              .read(aiCreativeEngineProvider.notifier)
              .setAgentAsInitialPanelMode();
        }
      }),
    );
    final state = ref.read(aiCreativeEngineProvider);
    _promptController.text = state.prompt;
    unawaited(
      ref
          .read(aiCreativeEngineProvider.notifier)
          .restoreJobHistory(widget.projectId),
    );
    _schedulePendingQuickSubmitCheck();
  }

  void _schedulePendingQuickSubmitCheck() {
    if (!ref.read(aiPendingQuickSubmitProvider)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!ref.read(aiPendingQuickSubmitProvider)) return;
      ref.read(aiPendingQuickSubmitProvider.notifier).state = false;
      final latestState = ref.read(aiCreativeEngineProvider);
      if (latestState.prompt.trim().isEmpty) return;
      _promptController.text = latestState.prompt;
      unawaited(
        _submitPrompt(latestState, ref.read(aiCreativeEngineProvider.notifier)),
      );
    });
  }

  @override
  void didUpdateWidget(covariant AIPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectId == widget.projectId) return;
    unawaited(
      ref
          .read(aiCreativeEngineProvider.notifier)
          .restoreJobHistory(widget.projectId),
    );
    unawaited(
      Future<void>.microtask(() async {
        if (!mounted) return;
        await _refreshAgentSessionConfiguration(
          ref.read(aiAgentSettingsProvider.notifier),
        );
      }),
    );
  }

  @override
  void dispose() {
    _activeCanvasToolService?.setCanvasToolHandler(widget.projectId, null);
    _activeCanvasToolService?.setCanvasToolProgressListener(
      widget.projectId,
      null,
    );
    _promptController.dispose();
    _conversationScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(aiQuickSubmitSeqProvider, (_, _) {
      _schedulePendingQuickSubmitCheck();
    });
    ref.listen(aiCreativeEngineProvider, (previous, next) {
      if (previous?.prompt != next.prompt &&
          _promptController.text != next.prompt) {
        _promptController.value = TextEditingValue(
          text: next.prompt,
          selection: TextSelection.collapsed(offset: next.prompt.length),
        );
      }
      if (previous?.jobs != next.jobs) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_conversationScrollController.hasClients) return;
          _conversationScrollController.animateTo(
            _conversationScrollController.position.maxScrollExtent,
            duration: AppMotion.durationFor(context, AppMotion.standard),
            curve: AppMotion.smoothCurve,
          );
        });
      }
    });
    final aiState = ref.watch(aiCreativeEngineProvider);
    ref.watch(selectionProvider);
    ref.watch(documentNodesProvider);
    final notifier = ref.read(aiCreativeEngineProvider.notifier);
    final tokens = context.appTokens;
    final media = MediaQuery.of(context);

    if (widget.compact) {
      return MixScope.inherit(
        colors: AppMixTokens.colors(tokens),
        child: Align(
          alignment: Alignment.center,
          child: _buildCompactComposer(context, aiState, notifier, tokens),
        ),
      );
    }

    return MixScope.inherit(
      colors: AppMixTokens.colors(tokens),
      child: SizedBox(
        width: double.infinity,
        child: Box(
          key: const ValueKey('ai-panel-shell'),
          style: widget.borderOnRight
              ? BoxStyler()
                    .color(AppMixTokens.panel())
                    .borderRight(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    )
              : BoxStyler()
                    .color(AppMixTokens.panel())
                    .borderLeft(
                      color: tokens.panelBorder,
                      width: AppBorder.thin,
                    ),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final panelHeight = constraints.maxHeight;
                  final scrollComposer =
                      media.textScaler.scale(1) > 1.5 ||
                      media.size.height < 540 ||
                      panelHeight < 540;
                  final composerMaxHeight = panelHeight.isFinite
                      ? panelHeight * 0.4
                      : media.size.height * 0.4;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        key: const ValueKey('ai-panel-header'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: tokens.panelBorder,
                              width: AppBorder.thin,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.hexagon,
                              color: tokens.textMuted,
                              size: 15,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                'AI AGENT',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelSmall!
                                    .copyWith(
                                      color: tokens.text,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing:
                                          AppTypography.overlineTracking,
                                    ),
                              ),
                            ),
                            Consumer(
                              builder: (context, ref, _) {
                                final cfg = ref.watch(backendConfigProvider);
                                final agentState = ref.watch(
                                  aiAgentSettingsProvider,
                                );
                                final selectedAgent = aiAgentDefinitionById(
                                  agentState.selectedProviderId,
                                );
                                final isAgentMode =
                                    aiState.activeCategory ==
                                    AICreativeCategory.aiAssistant;
                                final usesLocalAgent =
                                    selectedAgent != null &&
                                    selectedAgent.id != openAICompatibleAgentId;
                                final isConfigured = cfg.isOpenAiConfigured;
                                final badgeText = usesLocalAgent
                                    ? agentState.isConnected
                                          ? 'ACP CONNECTED'
                                          : 'LOCAL AGENT'
                                    : isConfigured
                                    ? 'BYOK SET: ${cfg.openAiModel}'
                                    : isAgentMode
                                    ? 'PROVIDER REQUIRED'
                                    : 'SIMULATION MODE';
                                final badgeVariant = usesLocalAgent
                                    ? UiBadgeVariant.info
                                    : isConfigured
                                    ? UiBadgeVariant.info
                                    : UiBadgeVariant.warning;

                                return Tooltip(
                                  message: usesLocalAgent
                                      ? agentState.isConnected
                                            ? 'ACP is connected to ${agentState.connectedAgentName ?? selectedAgent.name}. Provider sign-in and model access are checked when the agent replies.'
                                            : kIsWeb
                                            ? 'Local ACP agents run in the desktop app. Click to open Agent mode.'
                                            : 'Click to open Agent mode and connect ${selectedAgent.name}.'
                                      : isConfigured
                                      ? 'An AI endpoint and API key are saved. Authentication is confirmed only after the provider accepts a request.'
                                      : isAgentMode
                                      ? 'Configure a chat API provider or choose a local agent to use canvas AI.'
                                      : 'Simulation mode. Click to configure an API key.',
                                  child: UiButton(
                                    key: const ValueKey(
                                      'ai-backend-settings-button',
                                    ),
                                    variant: UiButtonVariant.ghost,
                                    onPressed: () {
                                      if (usesLocalAgent) {
                                        ref
                                            .read(
                                              aiCreativeEngineProvider.notifier,
                                            )
                                            .setCapability(
                                              AICapability.understandCanvas,
                                            );
                                        setState(() => _showOptions = true);
                                      } else {
                                        showUiDialog(
                                          context: context,
                                          builder: (_) =>
                                              const BackendSettingsDialog(),
                                        );
                                      }
                                    },
                                    semanticsLabel: usesLocalAgent
                                        ? 'Open AI agent settings: $badgeText'
                                        : 'Open AI backend settings: $badgeText',
                                    mainAxisSize: MainAxisSize.min,
                                    size: UiButtonSize.xs,
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 132,
                                      ),
                                      child: UiBadge(
                                        badgeText,
                                        variant: badgeVariant,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            UiIconButton(
                              key: const ValueKey('ai-governance-button'),
                              icon: LucideIcons.shieldHalf,
                              tooltip: 'AI governance policy',
                              size: UiButtonSize.xs,
                              onPressed: () async {
                                final service = ref.read(aiServiceProvider);
                                await showUiDialog<void>(
                                  context: context,
                                  builder: (_) => AIGovernancePolicyDialog(
                                    initialPolicy: service.governancePolicy,
                                    onSave: (policy) =>
                                        service.saveGovernancePolicy(
                                          projectId: widget.projectId,
                                          policy: policy,
                                        ),
                                  ),
                                );
                              },
                            ),
                            UiIconButton(
                              key: const ValueKey('ai-new-chat-button'),
                              icon: LucideIcons.squarePen,
                              tooltip: 'New chat',
                              size: UiButtonSize.xs,
                              onPressed: aiState.isProcessing
                                  ? null
                                  : () async {
                                      _promptController.clear();
                                      setState(() {
                                        _attachment = null;
                                        _attachmentError = null;
                                        _useCanvasImageForPrompt = false;
                                      });
                                      await notifier.clearChatHistory(
                                        widget.projectId,
                                      );
                                      widget.promptFocusNode?.requestFocus();
                                    },
                            ),
                            if (widget.onClose != null)
                              UiIconButton(
                                icon: LucideIcons.x,
                                tooltip: 'Close AI panel',
                                size: UiButtonSize.xs,
                                onPressed: widget.onClose,
                              ),
                          ],
                        ),
                      ),
                      if (aiState.activeCategory ==
                              AICreativeCategory.aiAssistant &&
                          media.size.height >= 960)
                        _buildAgentWorkspaceStrip(aiState),

                      Expanded(
                        child: ListView(
                          controller: _conversationScrollController,
                          padding: const EdgeInsets.all(
                            AppSpacing.md + AppSpacing.xxs,
                          ),
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _targetIcon(aiState.activeCapability),
                                  size: 16,
                                  color: tokens.accent,
                                ),
                                const SizedBox(
                                  width: AppSpacing.xs + AppSpacing.xxs,
                                ),
                                Expanded(
                                  child: Text(
                                    aiState.activeCategory ==
                                                AICreativeCategory
                                                    .aiAssistant &&
                                            aiState.jobs.isEmpty
                                        ? 'New chat'
                                        : _targetLabel(
                                            aiState.activeCapability,
                                          ),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall!
                                        .copyWith(
                                          color: tokens.text,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                                UiIconButton(
                                  key: const ValueKey('ai-panel-options'),
                                  tooltip: _showOptions
                                      ? 'Hide options'
                                      : 'Show options',
                                  onPressed: () => setState(
                                    () => _showOptions = !_showOptions,
                                  ),
                                  iconSize: 16,
                                  color: _showOptions
                                      ? tokens.accent
                                      : tokens.textMuted,
                                  icon: _showOptions
                                      ? LucideIcons.slidersHorizontal
                                      : LucideIcons.slidersHorizontal,
                                ),
                              ],
                            ),
                            if (_showOptions) ...[
                              const SizedBox(height: AppSpacing.sm),
                              if (aiState.activeCategory !=
                                  AICreativeCategory.aiAssistant)
                                _buildOutputModeDropdown(aiState, notifier),
                              if (aiState.activeCategory !=
                                  AICreativeCategory.aiAssistant) ...[
                                const SizedBox(height: AppSpacing.sm),
                                _buildCapabilityDropdown(aiState, notifier),
                              ],
                              const SizedBox(height: AppSpacing.sm),
                              _buildTargetOptions(aiState, notifier),
                            ],
                            const SizedBox(height: AppSpacing.md),
                            if (aiState.activeCategory !=
                                    AICreativeCategory.aiAssistant ||
                                aiState.jobs.isNotEmpty) ...[
                              const UiSectionHeader(title: 'CONVERSATION'),
                              const SizedBox(height: AppSpacing.xs),
                            ],
                            _buildJobHistory(
                              aiState.jobs,
                              isProcessing: aiState.isProcessing,
                            ),
                            if (aiState.activeCategory ==
                                AICreativeCategory.aiAssistant) ...[
                              const SizedBox(height: AppSpacing.xs),
                              AICanvasTransactionReview(
                                projectId: widget.projectId,
                                canEditCanvas: widget.canEditCanvas,
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (scrollComposer)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: composerMaxHeight,
                          ),
                          child: SingleChildScrollView(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.md + AppSpacing.xxs,
                                AppSpacing.xs,
                                AppSpacing.md + AppSpacing.xxs,
                                AppSpacing.md,
                              ),
                              child: _buildComposer(aiState, notifier),
                            ),
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.md + AppSpacing.xxs,
                            AppSpacing.xs,
                            AppSpacing.md + AppSpacing.xxs,
                            AppSpacing.md,
                          ),
                          child: _buildComposer(aiState, notifier),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAgentWorkspaceStrip(AICreativeEngineState state) {
    final tokens = context.appTokens;
    final agentState = ref.watch(aiAgentSettingsProvider);
    final localAgent = agentState.selectedProviderId != openAICompatibleAgentId;
    final connected = localAgent
        ? agentState.isConnected
        : ref.watch(backendConfigProvider).isOpenAiConfigured;
    final statusLabel = connected
        ? localAgent
              ? 'Connected'
              : 'Provider ready'
        : localAgent
        ? 'Desktop connection needed'
        : 'Provider setup needed';
    return Container(
      key: const ValueKey('ai-agent-workspace-strip'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        border: Border(
          bottom: BorderSide(color: tokens.panelBorder, width: AppBorder.thin),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: connected
                      ? tokens.success.withValues(alpha: 0.12)
                      : tokens.accentSoft,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(color: tokens.panelBorder),
                ),
                child: Icon(
                  localAgent ? LucideIcons.hexagon : LucideIcons.cloud,
                  size: 16,
                  color: connected ? tokens.success : tokens.textMuted,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Workspace agent',
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      localAgent ? 'Local ACP runtime' : 'Remote API runtime',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: tokens.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: UiBadge(
                    statusLabel,
                    variant: connected
                        ? UiBadgeVariant.success
                        : UiBadgeVariant.warning,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Icon(LucideIcons.layers, size: 13, color: tokens.textMuted),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: Text(
                  '${state.selectedCopilotScope.label} context · ${agentState.toolAccessMode.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                ),
              ),
              UiButton(
                key: const ValueKey('ai-agent-workspace-options'),
                size: UiButtonSize.xs,
                variant: UiButtonVariant.ghost,
                prefix: const Icon(LucideIcons.slidersHorizontal, size: 13),
                onPressed: () => setState(() => _showOptions = !_showOptions),
                child: Text(_showOptions ? 'Hide options' : 'Options'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompactComposer(
    BuildContext context,
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
    AppTokens tokens,
  ) {
    final agentState = ref.watch(aiAgentSettingsProvider);
    final localAssistantAgent =
        state.activeCategory == AICreativeCategory.aiAssistant &&
        agentState.selectedProviderId != openAICompatibleAgentId;
    final hasCompatibleProvider = _hasCompatibleProvider(
      state.activeCapability,
      state,
    );
    final requiresImage = _requiresImageSource(state.activeCapability);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 520;
        final providerTooltip = hasCompatibleProvider
            ? localAssistantAgent
                  ? '${agentState.connectedAgentName ?? 'AI agent'} connected'
                  : 'Compatible AI provider ready'
            : _providerRequirement(state.activeCapability, state);

        return ConstrainedBox(
          key: const ValueKey('ai-prompt-composer'),
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: constraints.maxHeight
                .clamp(0.0, AppOverlaySize.menuMaxHeight)
                .toDouble(),
          ),
          child: SizedBox(
            width: double.infinity,
            child: SingleChildScrollView(
              child: AppFloatingBar(
                padding: const EdgeInsets.all(AppSpacing.xs + AppSpacing.xxs),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (state.activeCategory !=
                            AICreativeCategory.aiAssistant &&
                        (_attachment != null || requiresImage)) ...[
                      _attachment != null
                          ? _attachmentChip(tokens)
                          : _selectedSourceChip(tokens),
                      const SizedBox(height: AppSpacing.xs),
                    ],
                    if (state.activeCategory == AICreativeCategory.aiAssistant)
                      _buildComposer(state, notifier, compact: true)
                    else
                      LayoutBuilder(
                        builder: (context, rowConstraints) {
                          final narrowComposer = rowConstraints.maxWidth < 380;
                          final controls = <Widget>[
                            if (!isNarrow)
                              Tooltip(
                                message: providerTooltip,
                                child: UiBadge(
                                  hasCompatibleProvider ? 'READY' : 'SETUP',
                                  variant: hasCompatibleProvider
                                      ? UiBadgeVariant.success
                                      : UiBadgeVariant.warning,
                                ),
                              ),
                            UiIconButton(
                              key: const ValueKey(
                                'ai-composer-provider-settings',
                              ),
                              icon: localAssistantAgent
                                  ? LucideIcons.hexagon
                                  : LucideIcons.lock,
                              tooltip: localAssistantAgent
                                  ? 'Show agent connection settings'
                                  : 'AI provider settings',
                              variant: hasCompatibleProvider
                                  ? UiButtonVariant.ghost
                                  : UiButtonVariant.secondary,
                              size: UiButtonSize.xs,
                              color: hasCompatibleProvider
                                  ? tokens.textMuted
                                  : tokens.warning,
                              onPressed: localAssistantAgent
                                  ? () => setState(() => _showOptions = true)
                                  : () {
                                      showUiDialog(
                                        context: context,
                                        builder: (_) =>
                                            const BackendSettingsDialog(),
                                      );
                                    },
                            ),
                            UiIconButton(
                              key: const ValueKey('ai-composer-options'),
                              icon: LucideIcons.slidersHorizontal,
                              tooltip: _showOptions
                                  ? 'Hide AI options'
                                  : 'Show AI options',
                              variant: _showOptions
                                  ? UiButtonVariant.secondary
                                  : UiButtonVariant.ghost,
                              size: UiButtonSize.xs,
                              selected: _showOptions,
                              onPressed: () =>
                                  setState(() => _showOptions = !_showOptions),
                            ),
                          ];
                          return narrowComposer
                              ? Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _buildComposer(
                                      state,
                                      notifier,
                                      compact: true,
                                    ),
                                    const SizedBox(height: AppSpacing.xxs),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: controls,
                                    ),
                                  ],
                                )
                              : Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: _buildComposer(
                                        state,
                                        notifier,
                                        compact: true,
                                      ),
                                    ),
                                    Container(
                                      width: AppBorder.thin,
                                      height: 22,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.xs,
                                      ),
                                      color: tokens.panelBorder,
                                    ),
                                    ...controls,
                                  ],
                                );
                        },
                      ),
                    if (_showOptions) ...[
                      const SizedBox(height: AppSpacing.xs),
                      if (state.activeCategory !=
                          AICreativeCategory.aiAssistant) ...[
                        _buildOutputModeDropdown(state, notifier),
                        const SizedBox(height: AppSpacing.xs),
                        _buildCapabilityDropdown(state, notifier),
                      ],
                      const SizedBox(height: AppSpacing.xs),
                      _buildTargetOptions(state, notifier),
                      const SizedBox(height: AppSpacing.xs),
                      UiButton(
                        key: const ValueKey('ai-composer-governance-settings'),
                        onPressed: () async {
                          final service = ref.read(aiServiceProvider);
                          await showUiDialog<void>(
                            context: context,
                            builder: (_) => AIGovernancePolicyDialog(
                              initialPolicy: service.governancePolicy,
                              onSave: (policy) => service.saveGovernancePolicy(
                                projectId: widget.projectId,
                                policy: policy,
                              ),
                            ),
                          );
                        },
                        prefix: const Icon(LucideIcons.shieldHalf, size: 16),
                        child: const Text('AI governance policy'),
                      ),
                    ],
                    if (state.activeCapability == AICapability.imageToVideo)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(
                          'Video generation requires a source image and a configured video provider.',
                          style: Theme.of(context).textTheme.bodySmall!
                              .copyWith(color: tokens.textMuted),
                        ),
                      ),
                    if (_attachmentError != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      UiAlert(
                        title: 'Image attachment issue',
                        description: _attachmentError!,
                        icon: LucideIcons.circleAlert,
                        variant: UiAlertVariant.destructive,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _targetLabel(AICapability capability) => switch (capability) {
    AICapability.textToImage => 'Image',
    AICapability.sketchToImage => 'Sketch to image',
    AICapability.imageToImage => 'Edit image',
    AICapability.referenceToImage => 'Reference to image',
    AICapability.textTo3D || AICapability.imageTo3D => '3D model',
    AICapability.imageToVideo => 'Video',
    AICapability.understandCanvas ||
    AICapability.understandSelection ||
    AICapability.summarizeNotes => 'Assistant',
    _ => _capabilityLabel(capability),
  };

  Widget _buildAssistantQuickConnection() {
    final tokens = context.appTokens;
    final agentState = ref.watch(aiAgentSettingsProvider);
    final definition = aiAgentDefinitionById(agentState.selectedProviderId);
    final isLocal =
        definition != null && definition.id != openAICompatibleAgentId;
    if (!isLocal) return const SizedBox.shrink();
    final notifier = ref.read(aiAgentSettingsProvider.notifier);
    final inAppAuthMethods = isLocal && definition.supportsAgentAuthentication
        ? agentState.authMethods
              .where((method) => method.canAuthenticateInApp)
              .toList(growable: false)
        : const <AIAgentAuthMethod>[];
    final terminalAuthMethods = isLocal
        ? agentState.authMethods
              .where((method) => method.type == 'terminal')
              .toList(growable: false)
        : const <AIAgentAuthMethod>[];
    return UiSurface(
      key: const ValueKey('ai-agent-connection-card'),
      padding: const EdgeInsets.all(AppSpacing.sm),
      color: tokens.panelElevated,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      agentState.isConnected && agentState.supportsCanvasTools
                          ? LucideIcons.circleCheck
                          : LucideIcons.info,
                      size: 13,
                      color:
                          agentState.isConnected &&
                              agentState.supportsCanvasTools
                          ? tokens.success
                          : tokens.textMuted,
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    Flexible(
                      child: Text(
                        agentState.isConnected
                            ? agentState.supportsCanvasTools
                                  ? 'Canvas tools ready'
                                  : 'Connected · chat only'
                            : kIsWeb
                            ? 'Connect in the desktop app'
                            : definition.setupInstructions,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              UiButton(
                key: const ValueKey('ai-agent-quick-connect'),
                size: UiButtonSize.xs,
                variant: agentState.isConnected
                    ? UiButtonVariant.secondary
                    : UiButtonVariant.primary,
                onPressed:
                    kIsWeb ||
                        agentState.isConnecting ||
                        agentState.isDisconnecting
                    ? null
                    : agentState.isConnected
                    ? () => unawaited(notifier.disconnectSelected())
                    : () => unawaited(_connectAndPrepareAgent(notifier)),
                prefix: agentState.isConnecting || agentState.isDisconnecting
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: UiProgressIndicator(),
                      )
                    : Icon(
                        agentState.isConnected
                            ? LucideIcons.link
                            : LucideIcons.link,
                        size: 13,
                      ),
                child: Text(
                  agentState.isConnecting
                      ? 'Starting'
                      : agentState.isDisconnecting
                      ? 'Disconnecting'
                      : agentState.isConnected
                      ? 'Disconnect'
                      : 'Connect',
                ),
              ),
            ],
          ),
          if (isLocal &&
              agentState.isConnected &&
              (inAppAuthMethods.isNotEmpty ||
                  terminalAuthMethods.isNotEmpty ||
                  agentState.canLogout)) ...[
            const SizedBox(height: AppSpacing.xxs),
            Wrap(
              spacing: AppSpacing.xxs,
              runSpacing: AppSpacing.xxs,
              children: [
                for (final method in inAppAuthMethods)
                  UiButton(
                    key: ValueKey('ai-agent-auth-${method.id}'),
                    variant: UiButtonVariant.secondary,
                    size: UiButtonSize.xs,
                    onPressed: () => unawaited(
                      _authenticateAndPrepareAgent(method.id, notifier),
                    ),
                    prefix: const Icon(LucideIcons.zoomIn, size: 13),
                    child: Text(method.name),
                  ),
                for (final method in terminalAuthMethods)
                  UiButton(
                    key: ValueKey('ai-agent-terminal-auth-${method.id}'),
                    variant: UiButtonVariant.secondary,
                    size: UiButtonSize.xs,
                    onPressed: () => unawaited(
                      _openTerminalAuthentication(method, notifier),
                    ),
                    prefix: const Icon(LucideIcons.code, size: 13),
                    child: Text(method.name),
                  ),
                if (agentState.canLogout)
                  UiButton(
                    key: const ValueKey('ai-agent-logout'),
                    variant: UiButtonVariant.ghost,
                    size: UiButtonSize.xs,
                    onPressed: () => unawaited(notifier.logoutSelected()),
                    prefix: const Icon(LucideIcons.logOut, size: 13),
                    child: const Text('Sign out'),
                  ),
              ],
            ),
          ],
          if (isLocal &&
              agentState.isConnected &&
              !agentState.isLoadingSessionConfiguration &&
              agentState.sessionConfigError == null &&
              agentState.sessionConfigProjectId == widget.projectId &&
              agentState.sessionConfigOptions.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xxs),
            Wrap(
              spacing: AppSpacing.xxs,
              runSpacing: AppSpacing.xxs,
              children: [
                for (final option in agentState.sessionConfigOptions)
                  if (option.category != 'model' &&
                      !(option.category == 'mode' &&
                          definition.requiredSafeModeId != null))
                    _buildAgentSessionConfigControl(
                      option,
                      notifier,
                      agentState,
                    ),
              ],
            ),
          ],
          if (isLocal &&
              agentState.isConnected &&
              agentState.isLoadingSessionConfiguration) ...[
            const SizedBox(height: AppSpacing.xxs),
            const UiLinearProgressIndicator(
              semanticsLabel: 'Loading session configuration',
            ),
          ],
          if (isLocal &&
              agentState.isConnected &&
              !agentState.isLoadingSessionConfiguration &&
              agentState.sessionConfigError == null &&
              agentState.sessionConfigProjectId == widget.projectId &&
              !agentState.sessionConfigOptions.any(
                (option) => option.category == 'model',
              )) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'This agent did not advertise a model selector. Sign in or enable a provider/model in its setup, then reconnect.',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
            ),
          ],
          if (isLocal &&
              agentState.isConnected &&
              agentState.sessionConfigError != null) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              agentState.sessionConfigError!,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
            ),
          ],
          if (agentState.message != null) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              agentState.message!,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: agentState.messageIsError
                    ? tokens.danger
                    : tokens.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _connectAndPrepareAgent(AIAgentSettingsNotifier notifier) async {
    await notifier.connectSelected();
    await _refreshAgentSessionConfiguration(notifier);
  }

  Future<void> _authenticateAndPrepareAgent(
    String methodId,
    AIAgentSettingsNotifier notifier,
  ) async {
    await notifier.authenticate(methodId);
    await _refreshAgentSessionConfiguration(notifier);
  }

  Future<void> _refreshAgentSessionConfiguration(
    AIAgentSettingsNotifier notifier,
  ) async {
    final agentState = ref.read(aiAgentSettingsProvider);
    if (!agentState.isConnected) return;
    final aiState = ref.read(aiCreativeEngineProvider);
    await notifier.refreshSessionConfiguration(
      projectId: widget.projectId,
      canvasToolHandler: agentState.supportsCanvasTools
          ? _canvasToolHandler(aiState)
          : null,
    );
  }

  Widget _buildAgentSessionConfigControl(
    AIAgentSessionConfigOption option,
    AIAgentSettingsNotifier notifier,
    AIAgentSettingsState agentState,
  ) {
    final tokens = context.appTokens;
    final items = <UiMenuAction<Object>>[];
    if (option.isBoolean) {
      items
        ..add(
          UiMenuAction<Object>(
            value: true,
            label: 'On',
            icon: LucideIcons.copy,
            selected: option.currentValue == true,
          ),
        )
        ..add(
          UiMenuAction<Object>(
            value: false,
            label: 'Off',
            icon: LucideIcons.micOff,
            selected: option.currentValue == false,
          ),
        );
    } else {
      String? previousGroup;
      for (final choice in option.choices) {
        final separatorBefore =
            previousGroup != null && choice.groupName != previousGroup;
        previousGroup = choice.groupName;
        items.add(
          UiMenuAction<Object>(
            value: choice.value,
            label: choice.name,
            icon: LucideIcons.slidersHorizontal,
            selected: choice.value == option.currentValue,
            separatorBefore: separatorBefore,
          ),
        );
      }
    }
    final category = option.category;
    final icon = switch (category) {
      'model' => LucideIcons.sparkles,
      'thought_level' => LucideIcons.sparkles,
      'mode' => LucideIcons.slidersHorizontal,
      _ => option.isBoolean ? LucideIcons.copy : LucideIcons.settings,
    };
    final label = option.category == 'model'
        ? 'Model: ${option.currentLabel}'
        : option.category == 'thought_level'
        ? 'Effort: ${option.currentLabel}'
        : '${option.name}: ${option.currentLabel}';
    return UiMenuButton<Object>(
      key: ValueKey('ai-agent-config-${option.id}'),
      tooltip: option.description ?? option.name,
      enabled: !agentState.isLoadingSessionConfiguration,
      onSelected: (value) => unawaited(
        notifier.setSessionConfigurationOption(
          projectId: widget.projectId,
          configId: option.id,
          value: value,
          canvasToolHandler: agentState.supportsCanvasTools
              ? _canvasToolHandler(ref.read(aiCreativeEngineProvider))
              : null,
        ),
      ),
      items: items,
      trigger: _assistantComposerMenuControl(
        tokens,
        icon: icon,
        label: label,
        maxWidth: 184,
      ),
    );
  }

  IconData _targetIcon(AICapability capability) => switch (capability) {
    AICapability.imageToVideo => LucideIcons.film,
    AICapability.textTo3D || AICapability.imageTo3D => LucideIcons.package,
    AICapability.understandCanvas ||
    AICapability.understandSelection ||
    AICapability.summarizeNotes => LucideIcons.messageCircle,
    AICapability.textToImage => LucideIcons.image,
    _ => LucideIcons.pencil,
  };

  Widget _buildTargetOptions(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) {
    if (_isThreeDCapability(state.activeCapability)) {
      return _buildThreeDParams(state, notifier);
    }
    if (state.activeCapability == AICapability.imageToVideo) {
      return _buildVideoAIParams(state, notifier);
    }
    if (state.activeCategory == AICreativeCategory.generation) {
      return _buildGenerationParams(state, notifier);
    }
    if (state.activeCategory == AICreativeCategory.generativeEditing) {
      return _buildGenerativeEditingParams(state, notifier);
    }
    if (state.activeCategory == AICreativeCategory.visualTransformation) {
      return _buildTransformParams(state, notifier);
    }
    if (state.activeCategory == AICreativeCategory.compositionAI) {
      return _buildCompositionParams(state, notifier);
    }
    if (state.activeCategory == AICreativeCategory.videoAI) {
      return _buildVideoAIParams(state, notifier);
    }
    if (state.activeCategory == AICreativeCategory.aiAssistant) {
      return _buildAssistantParams();
    }
    return const SizedBox.shrink();
  }

  Widget _buildAssistantActionsMenu(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) {
    final agentState = ref.watch(aiAgentSettingsProvider);
    final localAgent = agentState.selectedProviderId != openAICompatibleAgentId;
    final canUseImages =
        !localAgent ||
        (agentState.isConnected && agentState.supportsImagePrompts);
    final hasSelectedImage = _hasSelectedImageSource();
    return UiMenuButton<_AIComposerAction>(
      buttonKey: const ValueKey('ai-assistant-add-menu'),
      icon: LucideIcons.plus,
      tooltip: 'Add image, context, or command',
      items: [
        UiMenuAction(
          value: _AIComposerAction.uploadImage,
          label: 'Attach image',
          icon: LucideIcons.image,
          enabled: !state.isProcessing && canUseImages,
          suffix: localAgent && !agentState.isConnected
              ? const Text('Connect first')
              : localAgent && !agentState.supportsImagePrompts
              ? const Text('Unsupported')
              : null,
        ),
        UiMenuAction(
          value: _AIComposerAction.useCanvasImage,
          label: 'Use selected canvas image',
          icon: LucideIcons.layoutGrid,
          enabled: !state.isProcessing && canUseImages && hasSelectedImage,
          separatorBefore: true,
        ),
        const UiMenuAction(
          value: _AIComposerAction.explainCanvas,
          label: 'Explain this canvas',
          icon: LucideIcons.lightbulb,
          separatorBefore: true,
        ),
        const UiMenuAction(
          value: _AIComposerAction.summarizeSelection,
          label: 'Summarize selection',
          icon: LucideIcons.scan,
        ),
        const UiMenuAction(
          value: _AIComposerAction.summarizeNotes,
          label: 'Summarize notes',
          icon: LucideIcons.alignLeft,
        ),
        const UiMenuAction(
          value: _AIComposerAction.skillGeneral,
          label: 'Skill: General assistant',
          icon: LucideIcons.sparkles,
          separatorBefore: true,
        ),
        const UiMenuAction(
          value: _AIComposerAction.skillDesignCritic,
          label: 'Skill: Design critic',
          icon: LucideIcons.scanSearch,
        ),
        const UiMenuAction(
          value: _AIComposerAction.skillPlanner,
          label: 'Skill: Implementation planner',
          icon: LucideIcons.listChecks,
        ),
        const UiMenuAction(
          value: _AIComposerAction.skillCopyEditor,
          label: 'Skill: Copy editor',
          icon: LucideIcons.pencilLine,
        ),
        UiMenuAction(
          value: _AIComposerAction.parallelAgents,
          label: 'Run parallel agents',
          icon: LucideIcons.gitBranch,
          separatorBefore: true,
          enabled: !state.isProcessing,
        ),
        const UiMenuAction(
          value: _AIComposerAction.assistantContext,
          label: 'Context settings',
          icon: LucideIcons.slidersHorizontal,
          separatorBefore: true,
        ),
        UiMenuAction(
          value: _AIComposerAction.removeAttachment,
          label: 'Remove image attachment',
          icon: LucideIcons.x,
          enabled: _attachment != null || _useCanvasImageForPrompt,
          separatorBefore: true,
        ),
      ],
      onSelected: (action) => _selectComposerAction(action, notifier),
    );
  }

  Widget _buildAssistantProviderPicker() {
    final tokens = context.appTokens;
    final agentState = ref.watch(aiAgentSettingsProvider);
    final selectedAgent = aiAgentDefinitionById(agentState.selectedProviderId);
    final backendConfig = ref.watch(backendConfigProvider);
    final isCompatibleProvider =
        agentState.selectedProviderId == openAICompatibleAgentId;
    final displayName = isCompatibleProvider
        ? backendConfig.openAiModel.trim().isNotEmpty
              ? backendConfig.openAiModel.trim()
              : 'API model'
        : selectedAgent?.name ?? 'Choose agent';

    final availableDefinitions = canUseLocalAIAgentRuntime()
        ? aiAgentDefinitions
        : aiAgentDefinitions
              .where((definition) => definition.id == openAICompatibleAgentId)
              .toList(growable: false);

    return UiMenuButton<String>(
      key: const ValueKey('ai-assistant-provider-picker'),
      tooltip: '$displayName · Choose an AI agent or model',
      onSelected: (providerId) {
        if (providerId == '__assistant_settings__') {
          if (agentState.selectedProviderId == openAICompatibleAgentId) {
            showUiDialog(
              context: context,
              builder: (_) => const BackendSettingsDialog(),
            );
          } else {
            setState(() => _showOptions = true);
          }
          return;
        }
        unawaited(
          ref.read(aiAgentSettingsProvider.notifier).selectProvider(providerId),
        );
        setState(() => _showOptions = false);
      },
      items: [
        for (final definition in availableDefinitions)
          UiMenuAction<String>(
            value: definition.id,
            label: definition.name,
            icon: definition.id == openAICompatibleAgentId
                ? LucideIcons.cloud
                : LucideIcons.hexagon,
            selected: definition.id == agentState.selectedProviderId,
          ),
        const UiMenuAction<String>(
          value: '__assistant_settings__',
          label: 'Agent settings',
          icon: LucideIcons.slidersHorizontal,
          separatorBefore: true,
        ),
      ],
      trigger: _assistantComposerMenuControl(
        tokens,
        icon: isCompatibleProvider ? LucideIcons.sparkles : LucideIcons.hexagon,
        label: displayName,
        maxWidth: 220,
      ),
    );
  }

  Widget _buildAssistantDesignModePicker() {
    final tokens = context.appTokens;
    final agentState = ref.watch(aiAgentSettingsProvider);
    final designMode = agentState.designMode;

    return UiMenuButton<AIAgentDesignMode>(
      key: const ValueKey('ai-assistant-design-mode'),
      tooltip: designMode.description,
      onSelected: (mode) => unawaited(
        ref.read(aiAgentSettingsProvider.notifier).setDesignMode(mode),
      ),
      items: [
        for (final mode in AIAgentDesignMode.values)
          UiMenuAction<AIAgentDesignMode>(
            value: mode,
            label: mode.label,
            icon: switch (mode) {
              AIAgentDesignMode.general => LucideIcons.messagesSquare,
              AIAgentDesignMode.layout => LucideIcons.layoutGrid,
              AIAgentDesignMode.style => LucideIcons.paintbrush,
              AIAgentDesignMode.creative => LucideIcons.sparkles,
            },
            selected: mode == designMode,
          ),
      ],
      trigger: _assistantComposerMenuControl(
        tokens,
        icon: switch (designMode) {
          AIAgentDesignMode.general => LucideIcons.messagesSquare,
          AIAgentDesignMode.layout => LucideIcons.layoutGrid,
          AIAgentDesignMode.style => LucideIcons.paintbrush,
          AIAgentDesignMode.creative => LucideIcons.sparkles,
        },
        label: designMode.label,
        maxWidth: 112,
      ),
    );
  }

  Widget _buildAssistantModelPicker() {
    final tokens = context.appTokens;
    final agentState = ref.watch(aiAgentSettingsProvider);
    final definition = aiAgentDefinitionById(agentState.selectedProviderId);
    final isCompatibleProvider =
        agentState.selectedProviderId == openAICompatibleAgentId;
    final modelOption = agentState.sessionConfigOptions
        .where((option) => option.category == 'model')
        .firstOrNull;
    if (isCompatibleProvider || modelOption == null) {
      return const SizedBox.shrink();
    }
    final notifier = ref.read(aiAgentSettingsProvider.notifier);
    final isReady =
        agentState.isConnected &&
        agentState.sessionConfigProjectId == widget.projectId;
    final items = [
      for (final choice in modelOption.choices)
        UiMenuAction<String>(
          value: choice.value,
          label: choice.name,
          icon: LucideIcons.cpu,
          selected: choice.value == modelOption.currentValue,
        ),
    ];
    return UiMenuButton<String>(
      key: const ValueKey('ai-agent-config-model'),
      enabled: isReady && !agentState.isLoadingSessionConfiguration,
      tooltip: isReady
          ? 'Choose a model from ${definition?.name ?? 'the connected agent'}.'
          : 'Connect the agent to load its available models.',
      onSelected: (value) => unawaited(
        notifier.setSessionConfigurationOption(
          projectId: widget.projectId,
          configId: modelOption.id,
          value: value,
          canvasToolHandler: agentState.supportsCanvasTools
              ? _canvasToolHandler(ref.read(aiCreativeEngineProvider))
              : null,
        ),
      ),
      items: items,
      trigger: _assistantComposerMenuControl(
        tokens,
        icon: LucideIcons.cpu,
        label: 'Model: ${modelOption.currentLabel}',
        maxWidth: 168,
      ),
    );
  }

  Widget _buildAssistantCanvasAccess() {
    final agentState = ref.watch(aiAgentSettingsProvider);
    final mode = agentState.toolAccessMode;
    final description = switch (mode) {
      AIAgentToolAccessMode.ask =>
        'Canvas changes are prepared for your review.',
      AIAgentToolAccessMode.editAutomatically =>
        'Requested canvas changes can be applied automatically.',
      AIAgentToolAccessMode.readOnly =>
        'The agent can inspect the canvas but cannot change it.',
    };

    return Tooltip(
      message: 'One configured Varian agent. ${mode.label}. $description',
      child: Row(
        children: [
          Icon(LucideIcons.user, size: 13, color: context.appTokens.textMuted),
          const SizedBox(width: AppSpacing.xxs),
          Flexible(
            child: Text(
              '1 agent · ${mode.label}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: context.appTokens.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAssistantComposerHeader() {
    final agentState = ref.watch(aiAgentSettingsProvider);
    final isLocalAgent =
        agentState.selectedProviderId != openAICompatibleAgentId;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compactHeader = constraints.maxWidth < 440;
        final usageButton = Tooltip(
          message: _usageTooltip(),
          child: UiIconButton(
            icon: LucideIcons.chartPie,
            tooltip: 'Provider usage',
            size: UiButtonSize.xs,
            onPressed: () => showUiToast(context, _usageTooltip()),
          ),
        );
        final compactControls = Wrap(
          spacing: AppSpacing.xxs,
          runSpacing: AppSpacing.xxs,
          children: [
            _buildAssistantModelPicker(),
            _buildAssistantDesignModePicker(),
            usageButton,
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compactHeader) ...[
              _buildAssistantProviderPicker(),
              const SizedBox(height: AppSpacing.xxs),
              compactControls,
            ] else
              Row(
                children: [
                  Expanded(child: _buildAssistantProviderPicker()),
                  const SizedBox(width: AppSpacing.xxs),
                  _buildAssistantModelPicker(),
                  const SizedBox(width: AppSpacing.xxs),
                  _buildAssistantDesignModePicker(),
                  usageButton,
                ],
              ),
            const SizedBox(height: AppSpacing.xxs),
            _buildAssistantCanvasAccess(),
            if (isLocalAgent) ...[
              const SizedBox(height: AppSpacing.xs),
              _buildAssistantQuickConnection(),
            ],
          ],
        );
      },
    );
  }

  Widget _buildAssistantContextPicker(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) {
    final tokens = context.appTokens;
    return UiMenuButton<AICopilotContextScope>(
      tooltip: 'Choose canvas context',
      onSelected: notifier.setCopilotScope,
      items: [
        for (final scope in AICopilotContextScope.values)
          UiMenuAction<AICopilotContextScope>(
            value: scope,
            label: scope.label,
            icon: LucideIcons.layers,
            selected: scope == state.selectedCopilotScope,
          ),
      ],
      trigger: _assistantComposerMenuControl(
        tokens,
        icon: LucideIcons.layers,
        label: state.selectedCopilotScope.label,
        maxWidth: 116,
      ),
    );
  }

  Widget _assistantComposerMenuControl(
    AppTokens tokens, {
    required IconData icon,
    required String label,
    required double maxWidth,
  }) => Container(
    constraints: BoxConstraints(
      minHeight: AppControlSize.extraSmall,
      maxWidth: maxWidth,
    ),
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.xs,
      vertical: AppSpacing.xxs,
    ),
    decoration: BoxDecoration(
      color: tokens.panel.withValues(alpha: 0.62),
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      border: Border.all(color: tokens.panelBorder),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: tokens.textMuted),
        const SizedBox(width: AppSpacing.xxs),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: tokens.text),
          ),
        ),
        const SizedBox(width: AppSpacing.xxs),
        Icon(LucideIcons.chevronDown, size: 14, color: tokens.textMuted),
      ],
    ),
  );

  Widget _buildAssistantSafetyChip() {
    final agentState = ref.watch(aiAgentSettingsProvider);
    final mode = agentState.toolAccessMode;
    final label = switch (mode) {
      AIAgentToolAccessMode.ask => 'Ask',
      AIAgentToolAccessMode.editAutomatically => 'Auto edit',
      AIAgentToolAccessMode.readOnly => 'Read-only',
    };
    final detail = switch (mode) {
      AIAgentToolAccessMode.ask =>
        'Canvas changes become previews. Apply or reject each preview in the conversation.',
      AIAgentToolAccessMode.editAutomatically =>
        'Canvas tools apply changes automatically. App edit permissions and action validation still apply.',
      AIAgentToolAccessMode.readOnly =>
        'The agent may read canvas context and notes. Canvas changes are blocked.',
    };
    final tokens = context.appTokens;
    return UiMenuButton<AIAgentToolAccessMode>(
      key: const ValueKey('ai-assistant-safety-mode'),
      tooltip: detail,
      onSelected: (value) => unawaited(
        ref.read(aiAgentSettingsProvider.notifier).setToolAccessMode(value),
      ),
      items: [
        for (final value in AIAgentToolAccessMode.values)
          UiMenuAction<AIAgentToolAccessMode>(
            value: value,
            label: value.label,
            icon: value == AIAgentToolAccessMode.readOnly
                ? LucideIcons.lock
                : LucideIcons.shield,
            selected: value == mode,
          ),
      ],
      trigger: _assistantComposerMenuControl(
        tokens,
        icon: mode == AIAgentToolAccessMode.readOnly
            ? LucideIcons.lock
            : LucideIcons.shield,
        label: label,
        maxWidth: 108,
      ),
    );
  }

  String _usageTooltip() {
    final agentState = ref.read(aiAgentSettingsProvider);
    final agent = aiAgentDefinitionById(agentState.selectedProviderId);
    return agentState.selectedProviderId == openAICompatibleAgentId
        ? 'Usage and billing are managed by the configured API provider.'
        : 'Token usage is managed by ${agent?.name ?? 'the selected agent'} and is not reported to Varian yet.';
  }

  Widget _buildGenerationModelButton(
    AICreativeEngineState state,
    AICapability capability,
  ) {
    final config = ref.watch(backendConfigProvider);
    final hasProvider = _hasCompatibleProvider(capability, state);
    final model = switch (capability) {
      AICapability.imageToVideo => config.videoModel.trim(),
      AICapability.textTo3D || AICapability.imageTo3D => config.threeDProvider,
      _ => config.openAiImageModel,
    };
    final label = hasProvider && model.isNotEmpty ? model : 'Set up model';

    return Tooltip(
      message: hasProvider
          ? 'Current model: $model. Change it in AI provider settings.'
          : 'Configure a compatible provider and model.',
      child: UiButton(
        key: const ValueKey('ai-generation-model'),
        variant: UiButtonVariant.ghost,
        size: UiButtonSize.xs,
        onPressed: () => showUiDialog(
          context: context,
          builder: (_) => const BackendSettingsDialog(),
        ),
        prefix: const Icon(LucideIcons.sparkles, size: 14),
        suffix: const Icon(LucideIcons.chevronDown, size: 14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 104),
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }

  Widget _buildGenerationOutputModeButton(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) => UiMenuButton<AIOutputMode>(
    buttonKey: const ValueKey('ai-generation-output-mode'),
    icon: LucideIcons.layers,
    tooltip: state.outputMode == AIOutputMode.insert
        ? 'Insert as a new canvas object'
        : 'Replace the selected source object',
    items: const [
      UiMenuAction(
        value: AIOutputMode.insert,
        label: 'Insert as new object',
        icon: LucideIcons.squarePlus,
      ),
      UiMenuAction(
        value: AIOutputMode.replace,
        label: 'Replace selected source',
        icon: LucideIcons.arrowLeftRight,
      ),
    ],
    onSelected: notifier.setOutputMode,
  );

  Widget _buildGenerationUsageButton() => Tooltip(
    message: 'Usage and billing are managed by the configured AI provider.',
    child: UiIconButton(
      key: const ValueKey('ai-generation-usage'),
      icon: LucideIcons.chartPie,
      tooltip: 'Provider usage',
      size: UiButtonSize.xs,
      onPressed: () => showUiToast(
        context,
        'Usage and billing are managed by the configured AI provider.',
      ),
    ),
  );

  Future<void> _showGenerationGovernanceSettings() async {
    final service = ref.read(aiServiceProvider);
    await showUiDialog<void>(
      context: context,
      builder: (_) => AIGovernancePolicyDialog(
        initialPolicy: service.governancePolicy,
        onSave: (policy) => service.saveGovernancePolicy(
          projectId: widget.projectId,
          policy: policy,
        ),
      ),
    );
  }

  Widget _buildComposer(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier, {
    bool compact = false,
  }) {
    final tokens = context.appTokens;
    final isAssistant = state.activeCategory == AICreativeCategory.aiAssistant;
    final requiresImage = _requiresImageSource(state.activeCapability);
    final capability = state.activeCapability;
    final hasCompatibleProvider = _hasCompatibleProvider(capability, state);

    final promptField = UiTextField(
      key: compact ? const ValueKey('ai-prompt-field') : null,
      controller: _promptController,
      focusNode: widget.promptFocusNode,
      minimal: isAssistant && !compact,
      minLines: isAssistant
          ? 2
          : compact
          ? 1
          : 2,
      maxLines: isAssistant
          ? 4
          : compact
          ? 4
          : 5,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      textAlignVertical: compact ? TextAlignVertical.top : null,
      onChanged: notifier.setPrompt,
      hint: compact
          ? 'Where shall we start?'
          : 'Where shall we start? Ask, build on canvas, or generate media...',
      prefix: compact && !isAssistant
          ? Tooltip(
              message: _targetLabel(capability),
              child: Icon(
                _targetIcon(capability),
                size: 16,
                color: tokens.accent,
              ),
            )
          : null,
    );
    final targetMenuButton = isAssistant
        ? _buildAssistantActionsMenu(state, notifier)
        : UiMenuButton<_AIComposerAction>(
            buttonKey: const ValueKey('ai-generation-target'),
            icon: LucideIcons.plus,
            tooltip: 'Add or choose output',
            items: [
              const UiMenuAction(
                value: _AIComposerAction.image,
                label: 'Create image',
                icon: LucideIcons.image,
              ),
              const UiMenuAction(
                value: _AIComposerAction.editImage,
                label: 'Edit image',
                icon: LucideIcons.pencil,
              ),
              const UiMenuAction(
                value: _AIComposerAction.sketchToImage,
                label: 'Sketch to image',
                icon: LucideIcons.pencil,
              ),
              const UiMenuAction(
                value: _AIComposerAction.referenceToImage,
                label: 'Reference to image',
                icon: LucideIcons.images,
              ),
              const UiMenuAction(
                value: _AIComposerAction.video,
                label: 'Create video',
                icon: LucideIcons.film,
              ),
              const UiMenuAction(
                value: _AIComposerAction.model3d,
                label: 'Create 3D model',
                icon: LucideIcons.package,
              ),
              const UiMenuAction(
                value: _AIComposerAction.assistant,
                label: 'Ask about canvas',
                icon: LucideIcons.messageCircle,
              ),
              UiMenuAction(
                value: _AIComposerAction.uploadImage,
                label: 'Upload image',
                icon: LucideIcons.fileUp,
                enabled: !state.isProcessing,
              ),
              UiMenuAction(
                value: _AIComposerAction.useCanvasImage,
                label: 'Use selected canvas image',
                icon: LucideIcons.layoutGrid,
                enabled: !state.isProcessing,
              ),
              UiMenuAction(
                value: _AIComposerAction.removeAttachment,
                label: 'Remove uploaded image',
                icon: LucideIcons.x,
                enabled: _attachment != null,
              ),
            ],
            onSelected: (action) => _selectComposerAction(action, notifier),
          );
    final implicitMedia = detectImplicitMediaCapability(
      _promptController.text,
      hasImageSource: _attachment != null || _useCanvasImageForPrompt,
    );
    final agentStateForSend = ref.watch(aiAgentSettingsProvider);
    final connectedLocalCli =
        agentStateForSend.selectedProviderId != openAICompatibleAgentId &&
        agentStateForSend.isConnected &&
        agentStateForSend.supportsCanvasTools;
    final canImplicitlyGenerate = implicitMedia != null && !connectedLocalCli;
    final sendLabel = state.isProcessing
        ? 'Working...'
        : canImplicitlyGenerate
        ? 'Generate'
        : isAssistant
        ? 'Ask'
        : 'Generate';
    final sendIcon = canImplicitlyGenerate
        ? LucideIcons.sparkles
        : isAssistant
        ? LucideIcons.arrowUp
        : LucideIcons.sparkles;
    final sendButton = Tooltip(
      message: isAssistant && !hasCompatibleProvider && !canImplicitlyGenerate
          ? _providerRequirement(capability, state)
          : sendLabel,
      child: UiButton(
        key: const ValueKey('ai-composer-send'),
        onPressed:
            state.isProcessing ||
                (isAssistant &&
                    !hasCompatibleProvider &&
                    !canImplicitlyGenerate)
            ? null
            : () => _submitPrompt(state, notifier),
        size: compact ? UiButtonSize.xs : UiButtonSize.sm,
        iconOnly: compact,
        semanticsLabel: compact ? sendLabel : null,
        prefix: compact
            ? null
            : state.isProcessing
            ? const SizedBox(
                width: 14,
                height: 14,
                child: UiProgressIndicator(),
              )
            : Icon(sendIcon, size: 15),
        child: compact
            ? state.isProcessing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: UiProgressIndicator(),
                    )
                  : Icon(sendIcon, size: 15)
            : Text(sendLabel),
      ),
    );

    if (isAssistant) {
      final assistantContent = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildAssistantComposerHeader(),
          SizedBox(height: compact ? AppSpacing.xs : AppSpacing.sm),
          if (_attachment != null)
            Padding(
              padding: EdgeInsets.only(
                bottom: compact ? AppSpacing.xs : AppSpacing.sm,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _attachmentChip(tokens),
              ),
            )
          else if (_useCanvasImageForPrompt)
            Padding(
              padding: EdgeInsets.only(
                bottom: compact ? AppSpacing.xs : AppSpacing.sm,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _selectedSourceChip(tokens),
              ),
            ),
          promptField,
          SizedBox(height: compact ? AppSpacing.xs : AppSpacing.sm),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.xxs,
            runSpacing: AppSpacing.xxs,
            children: [
              targetMenuButton,
              _buildAssistantContextPicker(state, notifier),
              _buildAssistantSafetyChip(),
              sendButton,
            ],
          ),
          if (!hasCompatibleProvider) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              _providerRequirement(capability, state),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.warning),
            ),
          ],
          if (!compact && _attachmentError != null) ...[
            const SizedBox(height: AppSpacing.xs),
            UiAlert(
              title: 'Image attachment issue',
              description: _attachmentError!,
              icon: LucideIcons.circleAlert,
              variant: UiAlertVariant.destructive,
            ),
          ],
        ],
      );
      if (compact) return assistantContent;
      return UiSurface(
        padding: const EdgeInsets.all(AppSpacing.md),
        color: tokens.panelElevated,
        child: assistantContent,
      );
    }

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            targetMenuButton,
            const SizedBox(width: AppSpacing.xxs),
            Expanded(child: promptField),
            const SizedBox(width: AppSpacing.xs),
            sendButton,
          ],
        ),
      );
    }

    return UiSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      color: tokens.panelElevated,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_attachment != null) ...[
            _attachmentChip(tokens),
            const SizedBox(height: AppSpacing.sm),
          ] else if (requiresImage) ...[
            _selectedSourceChip(tokens),
            const SizedBox(height: AppSpacing.sm),
          ],
          promptField,
          if (!hasCompatibleProvider) ...[
            const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
            UiAlert(
              title: 'Provider required',
              description: _providerRequirement(capability, state),
              icon: LucideIcons.info,
              variant: UiAlertVariant.warning,
              trailing: UiButton(
                key: const ValueKey('ai-generation-provider-setup'),
                size: UiButtonSize.xs,
                onPressed: () => showUiDialog(
                  context: context,
                  builder: (_) => const BackendSettingsDialog(),
                ),
                child: const Text('Set up'),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.xxs,
            runSpacing: AppSpacing.xxs,
            children: [
              targetMenuButton,
              _buildGenerationModelButton(state, capability),
              UiIconButton(
                key: const ValueKey('ai-generation-governance'),
                icon: LucideIcons.lock,
                tooltip: 'AI governance policy',
                size: UiButtonSize.xs,
                onPressed: _showGenerationGovernanceSettings,
              ),
              _buildGenerationOutputModeButton(state, notifier),
              _buildGenerationUsageButton(),
              sendButton,
            ],
          ),
          if (state.activeCapability == AICapability.imageToVideo) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Video generation currently requires a source image and a configured video provider.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall!.copyWith(color: tokens.textMuted),
            ),
          ],
          if (_attachmentError != null) ...[
            const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
            UiAlert(
              title: 'Image attachment issue',
              description: _attachmentError!,
              icon: LucideIcons.circleAlert,
              variant: UiAlertVariant.destructive,
            ),
          ],
        ],
      ),
    );
  }

  String? _attachmentError;

  void _selectComposerAction(
    _AIComposerAction action,
    AICreativeEngineNotifier notifier,
  ) {
    switch (action) {
      case _AIComposerAction.image:
        notifier.setCapability(AICapability.textToImage);
      case _AIComposerAction.editImage:
        notifier.setCapability(AICapability.imageToImage);
      case _AIComposerAction.sketchToImage:
        notifier.setCapability(AICapability.sketchToImage);
      case _AIComposerAction.referenceToImage:
        notifier.setCapability(AICapability.referenceToImage);
      case _AIComposerAction.video:
        notifier.setCapability(AICapability.imageToVideo);
      case _AIComposerAction.model3d:
        notifier.setCapability(
          _attachment != null || _hasSelectedImageSource()
              ? AICapability.imageTo3D
              : AICapability.textTo3D,
        );
      case _AIComposerAction.assistant:
        notifier.setCapability(AICapability.understandCanvas);
      case _AIComposerAction.explainCanvas:
        _setAssistantCommand(
          notifier,
          AICapability.understandCanvas,
          'Explain the structure and key relationships on this canvas.',
        );
      case _AIComposerAction.summarizeSelection:
        _setAssistantCommand(
          notifier,
          AICapability.understandSelection,
          'Summarize the selected objects and how they relate.',
          scope: AICopilotContextScope.selection,
        );
      case _AIComposerAction.summarizeNotes:
        _setAssistantCommand(
          notifier,
          AICapability.summarizeNotes,
          'Summarize the notes in this project.',
        );
      case _AIComposerAction.skillGeneral:
        _applyAssistantSkill(_AIAssistantSkill.general, notifier);
      case _AIComposerAction.skillDesignCritic:
        _applyAssistantSkill(_AIAssistantSkill.designCritic, notifier);
      case _AIComposerAction.skillPlanner:
        _applyAssistantSkill(_AIAssistantSkill.planner, notifier);
      case _AIComposerAction.skillCopyEditor:
        _applyAssistantSkill(_AIAssistantSkill.copyEditor, notifier);
      case _AIComposerAction.parallelAgents:
        unawaited(_runParallelAgents(notifier));
      case _AIComposerAction.assistantContext:
        setState(() => _showOptions = true);
      case _AIComposerAction.uploadImage:
        unawaited(_pickAttachment(notifier));
      case _AIComposerAction.useCanvasImage:
        setState(() {
          _attachment = null;
          _attachmentError = null;
          _useCanvasImageForPrompt = true;
        });
        if (!_hasSelectedImageSource()) {
          setState(() => _useCanvasImageForPrompt = false);
          showUiToast(
            context,
            'Select an image or image LinkCard on canvas first.',
          );
        }
      case _AIComposerAction.removeAttachment:
        setState(() {
          _attachment = null;
          _attachmentError = null;
          _useCanvasImageForPrompt = false;
        });
    }
  }

  void _applyAssistantSkill(
    _AIAssistantSkill skill,
    AICreativeEngineNotifier notifier,
  ) {
    final prompt = skill.prompt;
    _promptController.value = TextEditingValue(
      text: prompt,
      selection: TextSelection.collapsed(offset: prompt.length),
    );
    notifier.setPrompt(prompt);
    widget.promptFocusNode?.requestFocus();
  }

  Future<void> _runParallelAgents(AICreativeEngineNotifier notifier) async {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty) {
      showUiToast(context, 'Write a prompt before running parallel agents.');
      return;
    }
    final request = await showUiDialog<_ParallelAgentRequest>(
      context: context,
      builder: (dialogContext) => const _ParallelAgentDialog(),
    );
    if (request == null || !mounted) return;
    final prompts = request.buildPrompts(prompt);
    final state = ref.read(aiCreativeEngineProvider);
    try {
      await notifier.runParallelJobs(
        projectId: widget.projectId,
        capability: state.activeCapability,
        prompts: prompts,
        maxConcurrency: request.agentCount,
        copilotContext: _copilotContext(state),
      );
      if (mounted) {
        showUiToast(
          context,
          'Completed ${prompts.length} parallel agent runs.',
          variant: UiToastVariant.success,
        );
      }
    } catch (error) {
      if (mounted) {
        showUiToast(context, error.toString(), variant: UiToastVariant.error);
      }
    }
  }

  void _setAssistantCommand(
    AICreativeEngineNotifier notifier,
    AICapability capability,
    String prompt, {
    AICopilotContextScope? scope,
  }) {
    notifier.setCapability(capability);
    if (scope != null) notifier.setCopilotScope(scope);
    _promptController.value = TextEditingValue(
      text: prompt,
      selection: TextSelection.collapsed(offset: prompt.length),
    );
    notifier.setPrompt(prompt);
    widget.promptFocusNode?.requestFocus();
  }

  Widget _attachmentChip(AppTokens tokens) => UiSurface(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.sm,
      vertical: AppSpacing.xs,
    ),
    color: tokens.panel,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(LucideIcons.image, size: 14, color: tokens.accent),
        const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 180),
          child: Tooltip(
            message: _attachment!.name,
            child: Text(_attachment!.name, overflow: TextOverflow.ellipsis),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        UiIconButton(
          icon: LucideIcons.x,
          tooltip: 'Remove attachment',
          size: UiButtonSize.sm,
          onPressed: () => setState(() {
            _attachment = null;
            _attachmentError = null;
            _useCanvasImageForPrompt = false;
          }),
        ),
      ],
    ),
  );

  Widget _selectedSourceChip(AppTokens tokens) {
    final selectedNode = _selectedImageNode();
    final sourceLabel =
        selectedNode?.name ??
        (selectedNode == null
            ? 'No canvas image selected'
            : 'Selected canvas image');
    return UiSurface(
      key: const ValueKey('ai-canvas-source-chip'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      color: tokens.panel,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.image, size: 14, color: tokens.accent),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Tooltip(
              message: sourceLabel,
              child: Text(
                sourceLabel,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
              ),
            ),
          ),
          if (selectedNode != null) ...[
            const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
            UiIconButton(
              icon: LucideIcons.x,
              tooltip: 'Clear canvas image selection',
              size: UiButtonSize.sm,
              onPressed: () {
                ref.read(selectionProvider.notifier).clear();
                setState(() => _useCanvasImageForPrompt = false);
              },
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickAttachment(AICreativeEngineNotifier notifier) async {
    setState(() => _attachmentError = null);
    try {
      final picker = ref.read(aiImageAttachmentPickerProvider);
      final result = await picker();
      if (!mounted || result == null) return;
      final bytes = result.bytes;
      final maxBytes = ref.read(aiImageAttachmentMaxBytesProvider);
      if (bytes == null || bytes.isEmpty) {
        setState(() => _attachmentError = 'Could not read the selected image.');
        return;
      }
      if (bytes.length > maxBytes) {
        setState(
          () => _attachmentError =
              'Image exceeds the ${maxBytes ~/ (1024 * 1024)} MB limit.',
        );
        return;
      }
      if (!isValidImageBytes(bytes)) {
        setState(
          () => _attachmentError = 'Choose a valid PNG, JPEG, or WebP image.',
        );
        return;
      }
      final mimeType = _mimeTypeForBytes(bytes);
      final currentCapability = ref
          .read(aiCreativeEngineProvider)
          .activeCapability;
      final inferredCapability = switch (currentCapability) {
        AICapability.textToImage => AICapability.imageToImage,
        AICapability.textTo3D => AICapability.imageTo3D,
        _ => null,
      };
      setState(() {
        _attachment = _AIImageAttachment(
          name: result.name,
          bytes: Uint8List.fromList(bytes),
          mimeType: mimeType,
        );
        _attachmentError = null;
        _useCanvasImageForPrompt = false;
      });
      if (inferredCapability != null) {
        notifier.setCapability(inferredCapability);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _attachmentError = 'Image selection failed. Try again.');
      }
    }
  }

  CanvasNode? _selectedImageNode() {
    final selectedIds = ref.read(selectionProvider);
    return ref
        .read(documentNodesProvider)
        .where(
          (node) =>
              selectedIds.contains(node.id) && _hasReadableImageSource(node),
        )
        .firstOrNull;
  }

  bool _hasSelectedImageSource() => _selectedImageNode() != null;

  bool _hasCompatibleProvider(
    AICapability capability,
    AICreativeEngineState state,
  ) {
    final config = ref.watch(backendConfigProvider);
    final agentState = ref.watch(aiAgentSettingsProvider);
    final hasChatProvider =
        agentState.selectedProviderId == openAICompatibleAgentId
        ? config.isOpenAiConfigured
        : agentState.isConnected;
    return switch (capability) {
      AICapability.textToImage ||
      AICapability.sketchToImage ||
      AICapability.imageToImage ||
      AICapability.referenceToImage ||
      AICapability.inpainting ||
      AICapability.outpainting ||
      AICapability.replaceObject ||
      AICapability.removeObject ||
      AICapability.addObject ||
      AICapability.backgroundReplace ||
      AICapability.styleTransfer ||
      AICapability.materialTransfer ||
      AICapability.relighting ||
      AICapability.recolor ||
      AICapability.restyle ||
      AICapability.populate ||
      AICapability.compositionRemove ||
      AICapability.rearrange ||
      AICapability.expandScene ||
      AICapability.smartCutout => config.isOpenAiConfigured,
      AICapability.imageToVideo => config.isVideoConfigured,
      AICapability.textTo3D || AICapability.imageTo3D =>
        config.isThreeDConfigured &&
            (capability != AICapability.textTo3D ||
                !_threeDProviderNeedsImageGeneration(state) ||
                config.isOpenAiConfigured),
      AICapability.understandCanvas ||
      AICapability.understandSelection ||
      AICapability.summarizeNotes => hasChatProvider,
      _ => false,
    };
  }

  bool _threeDProviderNeedsImageGeneration(AICreativeEngineState state) =>
      const {
        'triposr',
        'trellis',
        'fal-trellis2',
        'hunyuan3d',
      }.contains(state.selectedThreeDProvider.trim().toLowerCase());

  String _providerRequirement(
    AICapability capability,
    AICreativeEngineState state,
  ) => switch (capability) {
    AICapability.imageToVideo =>
      'Configure a compatible video provider. Video currently supports image-to-video.',
    AICapability.textTo3D =>
      'Configure a 3D worker/provider${_threeDProviderNeedsImageGeneration(state) ? ' and an image-generation provider' : ''} for text-to-3D.',
    AICapability.imageTo3D =>
      'Configure a 3D worker/provider to convert the selected image.',
    AICapability.understandCanvas ||
    AICapability.understandSelection ||
    AICapability.summarizeNotes => _assistantProviderRequirement(),
    _ => 'Configure a compatible image provider and model in BYOK settings.',
  };

  String _assistantProviderRequirement() {
    final agentState = ref.watch(aiAgentSettingsProvider);
    if (agentState.selectedProviderId == openAICompatibleAgentId) {
      return 'Configure a chat-compatible BYOK endpoint to ask about the canvas.';
    }
    final definition = aiAgentDefinitionById(agentState.selectedProviderId);
    if (kIsWeb) {
      return 'Local agents run from the desktop app. Open this project in the desktop app to connect ${definition?.name ?? 'the selected agent'}.';
    }
    return 'Connect ${definition?.name ?? 'the selected agent'} in assistant options before sending a message.';
  }

  bool _requiresImageSource(AICapability capability) => switch (capability) {
    AICapability.sketchToImage ||
    AICapability.imageToImage ||
    AICapability.referenceToImage ||
    AICapability.imageToVideo ||
    AICapability.imageTo3D ||
    AICapability.inpainting ||
    AICapability.outpainting ||
    AICapability.replaceObject ||
    AICapability.removeObject ||
    AICapability.addObject ||
    AICapability.backgroundReplace ||
    AICapability.styleTransfer ||
    AICapability.materialTransfer ||
    AICapability.relighting ||
    AICapability.recolor ||
    AICapability.restyle ||
    AICapability.populate ||
    AICapability.compositionRemove ||
    AICapability.rearrange ||
    AICapability.expandScene ||
    AICapability.smartCutout => true,
    _ => false,
  };

  Future<_SelectedImageSource> _effectiveImageSource() async {
    final attachment = _attachment;
    if (attachment != null) {
      return _SelectedImageSource(
        bytes: attachment.bytes,
        base64: base64Encode(attachment.bytes),
        mimeType: attachment.mimeType,
        byteLength: attachment.bytes.length,
      );
    }
    return _selectedImageSource();
  }

  Future<_SelectedImageSource> _assistantImageSource() async {
    if (_attachment != null) return _effectiveImageSource();
    if (_useCanvasImageForPrompt) return _selectedImageSource();
    return const _SelectedImageSource.empty();
  }

  String? _assistantImageBase64(_SelectedImageSource source) {
    final encoded = source.base64?.trim();
    if (encoded?.isNotEmpty == true) return encoded;
    final bytes = source.bytes;
    if (bytes == null || bytes.isEmpty) return null;
    return base64Encode(bytes);
  }

  Future<void> _submitPrompt(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) async {
    notifier.setPrompt(_promptController.text);
    final capability = state.activeCapability;
    if (capability == AICapability.textToImage ||
        capability == AICapability.textTo3D) {
      await notifier.executeSequence(
        projectId: widget.projectId,
        variantOfNodeId: _selectedReplacementNodeId(state),
        copilotContext: _copilotContext(state),
        onNodeCreated: widget.onNodeCreated,
        canEditCanvas: widget.canEditCanvas,
      );
      return;
    }
    if (capability == AICapability.understandCanvas ||
        capability == AICapability.understandSelection ||
        capability == AICapability.summarizeNotes) {
      final source = await _assistantImageSource();
      if (!mounted || !context.mounted) return;
      final agentState = ref.read(aiAgentSettingsProvider);
      final connectedLocalCli =
          agentState.selectedProviderId != openAICompatibleAgentId &&
          agentState.isConnected &&
          agentState.supportsCanvasTools;
      final implicitMediaCapability = connectedLocalCli
          ? null
          : detectImplicitMediaCapability(
              _promptController.text,
              hasImageSource: source.hasReadableValue,
            );
      if (implicitMediaCapability != null) {
        final effectiveSource = source.hasReadableValue
            ? source
            : await _effectiveImageSource();
        if (!mounted || !context.mounted) return;
        await notifier.executeSequence(
          projectId: widget.projectId,
          requestedCapability: implicitMediaCapability,
          requestedPrompt: _promptController.text.trim(),
          copilotContext: _copilotContext(state),
          sourceImageBase64: effectiveSource.base64,
          sourceImageUrl: effectiveSource.url,
          sourceImageArtifactReference: effectiveSource.artifactReference,
          sourceImageStoragePath: effectiveSource.storagePath,
          sourceImageMimeType: effectiveSource.mimeType,
          sourceImageByteLength: effectiveSource.byteLength,
          variantOfNodeId: _selectedReplacementNodeId(state),
          spawnCanvasPosition: effectiveSource.spawnPosition,
          onNodeCreated: widget.onNodeCreated,
          canEditCanvas: widget.canEditCanvas,
        );
        return;
      }
      final imageBase64 = _assistantImageBase64(source);
      if (source.hasReadableValue && imageBase64 == null) {
        showUiToast(
          context,
          'Could not read this image for the assistant. Upload it again to attach it.',
          variant: UiToastVariant.error,
        );
        return;
      }
      final maxBytes = ref.read(aiImageAttachmentMaxBytesProvider);
      if ((source.byteLength ?? 0) > maxBytes) {
        showUiToast(
          context,
          'Assistant image attachments are limited to ${maxBytes ~/ (1024 * 1024)} MB.',
          variant: UiToastVariant.error,
        );
        return;
      }
      if (imageBase64 != null &&
          agentState.selectedProviderId != openAICompatibleAgentId &&
          agentState.isConnected &&
          !agentState.supportsImagePrompts) {
        showUiToast(
          context,
          'The selected agent does not support image prompts. Remove the image or choose another agent.',
          variant: UiToastVariant.error,
        );
        return;
      }
      await ref.read(backendConfigProvider.notifier).waitUntilReady();
      if (!mounted || !context.mounted) return;
      final aiService = ref.read(aiServiceProvider);
      _activeCanvasToolService = aiService;
      final toolsAvailable =
          agentState.selectedProviderId == openAICompatibleAgentId ||
          agentState.supportsCanvasTools;
      if (agentState.isConnected &&
          agentState.selectedProviderId != openAICompatibleAgentId &&
          agentState.sessionConfigProjectId != widget.projectId) {
        await _refreshAgentSessionConfiguration(
          ref.read(aiAgentSettingsProvider.notifier),
        );
      }
      aiService.setCanvasToolHandler(
        widget.projectId,
        toolsAvailable ? _canvasToolHandler(state) : null,
      );
      aiService.setCanvasToolProgressListener(widget.projectId, (status) {
        if (mounted && _agentProgressStatus != status) {
          setState(() => _agentProgressStatus = status);
        }
      });
      if (mounted && _agentProgressStatus != null) {
        setState(() => _agentProgressStatus = null);
      }
      try {
        await notifier.executeSequence(
          projectId: widget.projectId,
          variantOfNodeId: _selectedReplacementNodeId(state),
          copilotContext: _copilotContext(state),
          sourceImageBase64: imageBase64,
          sourceImageMimeType: source.mimeType,
          sourceImageByteLength: source.byteLength,
          onNodeCreated: widget.onNodeCreated,
          canEditCanvas: widget.canEditCanvas,
        );
      } finally {
        aiService.setCanvasToolHandler(widget.projectId, null);
        aiService.setCanvasToolProgressListener(widget.projectId, null);
        if (identical(_activeCanvasToolService, aiService)) {
          _activeCanvasToolService = null;
        }
        if (mounted && _agentProgressStatus != null) {
          setState(() => _agentProgressStatus = null);
        }
      }
      if (mounted) {
        await _refreshAgentSessionConfiguration(
          ref.read(aiAgentSettingsProvider.notifier),
        );
      }
      return;
    }

    final source = await _effectiveImageSource();
    if (!mounted || !context.mounted) return;
    if (!source.hasReadableValue) {
      showUiToast(
        context,
        'Attach an image or select an image node on canvas first.',
        variant: UiToastVariant.error,
      );
      return;
    }
    final outputTarget = capability == AICapability.imageToVideo
        ? NodeType.videoCard
        : capability == AICapability.imageTo3D
        ? NodeType.model3d
        : NodeType.image;
    final sourceNode = source.nodeId == null
        ? null
        : ref
              .read(documentNodesProvider)
              .where((node) => node.id == source.nodeId)
              .firstOrNull;
    final selectedOutputNode = ref
        .read(documentNodesProvider)
        .where(
          (node) =>
              ref.read(selectionProvider).contains(node.id) &&
              node.type == outputTarget,
        )
        .firstOrNull;
    final replaceNodeId = state.outputMode == AIOutputMode.replace
        ? (sourceNode?.type == outputTarget
              ? sourceNode?.id
              : selectedOutputNode?.id)
        : source.nodeId;
    final position =
        source.spawnPosition ??
        (sourceNode == null
            ? null
            : Offset(sourceNode.x + sourceNode.width + 40, sourceNode.y));
    await notifier.executeSequence(
      projectId: widget.projectId,
      copilotContext: _copilotContext(state),
      sourceImageBase64: source.base64,
      sourceImageUrl: source.url,
      sourceImageArtifactReference: source.artifactReference,
      sourceImageStoragePath: source.storagePath,
      sourceImageMimeType: source.mimeType,
      sourceImageByteLength: source.byteLength,
      variantOfNodeId: replaceNodeId,
      spawnCanvasPosition: position,
      onNodeCreated: widget.onNodeCreated,
      canEditCanvas: widget.canEditCanvas,
    );
  }

  AIAgentCanvasToolHandler _canvasToolHandler(AICreativeEngineState state) {
    final rawContext = _copilotContext(state);
    final snapshot = rawContext == null
        ? AICopilotContextSnapshot.fromCanvas(
            projectId: widget.projectId,
            scope: state.selectedCopilotScope,
            allNodes: ref.read(documentNodesProvider),
            selectedNodeIds: ref.read(selectionProvider),
          )
        : AICopilotContextSnapshot.fromJson(rawContext);
    final createdNodeIds = <String>{};
    return (toolName, arguments) => _handleCanvasAgentTool(
      toolName,
      arguments,
      snapshot,
      ref.read(aiAgentSettingsProvider).toolAccessMode,
      createdNodeIds,
    );
  }

  Future<Map<String, dynamic>> _handleCanvasAgentTool(
    String toolName,
    Map<String, dynamic> arguments,
    AICopilotContextSnapshot snapshot,
    AIAgentToolAccessMode accessMode,
    Set<String> createdNodeIds,
  ) async {
    final allowedNodeIds =
        snapshot.nodes
            .map((node) => node['id']?.toString())
            .whereType<String>()
            .where((id) => id.isNotEmpty)
            .toSet()
          ..addAll(createdNodeIds);

    try {
      switch (toolName) {
        case 'get_ai_settings':
          _validateToolKeys(arguments, const <String>{});
          final agentState = ref.read(aiAgentSettingsProvider);
          final definition = aiAgentDefinitionById(
            agentState.selectedProviderId,
          );
          final backend = ref.read(backendConfigProvider);
          return {
            'ok': true,
            'settings': {
              'providerId': agentState.selectedProviderId,
              'providerName': definition?.name ?? agentState.selectedProviderId,
              'connected': agentState.isConnected,
              'canvasTools': agentState.supportsCanvasTools,
              'imagePrompts': agentState.supportsImagePrompts,
              'toolAccessMode': agentState.toolAccessMode.name,
              'designMode': agentState.designMode.name,
              'chatProviderConfigured': backend.isOpenAiConfigured,
              'videoProviderConfigured': backend.isVideoConfigured,
              'threeDProviderConfigured': backend.isThreeDConfigured,
            },
          };
        case 'set_ai_settings':
          _validateToolKeys(arguments, const {'toolAccessMode', 'designMode'});
          if (accessMode != AIAgentToolAccessMode.editAutomatically) {
            return {
              'ok': false,
              'error': 'confirmation_required',
              'message':
                  'Change the AI access or design mode in Edit automatically mode, then try again.',
            };
          }
          final rawAccessMode = arguments['toolAccessMode'];
          final rawDesignMode = arguments['designMode'];
          if (rawAccessMode == null && rawDesignMode == null) {
            return {
              'ok': false,
              'error': 'invalid_settings',
              'message': 'Provide at least one setting to change.',
            };
          }
          final nextAccessMode = rawAccessMode == null
              ? null
              : aiAgentToolAccessModeFromName(rawAccessMode);
          final nextDesignMode = rawDesignMode == null
              ? null
              : aiAgentDesignModeFromName(rawDesignMode);
          final validDesignMode =
              rawDesignMode is String &&
              AIAgentDesignMode.values.any(
                (mode) => mode.name == rawDesignMode,
              );
          if ((rawAccessMode != null && nextAccessMode == null) ||
              (rawDesignMode != null && !validDesignMode)) {
            return {
              'ok': false,
              'error': 'invalid_settings',
              'message': 'Use one of the advertised access or design modes.',
            };
          }
          final settingsNotifier = ref.read(aiAgentSettingsProvider.notifier);
          if (nextAccessMode != null) {
            await settingsNotifier.setToolAccessMode(nextAccessMode);
          }
          if (rawDesignMode != null) {
            await settingsNotifier.setDesignMode(nextDesignMode!);
          }
          final updated = ref.read(aiAgentSettingsProvider);
          return {
            'ok': true,
            'settings': {
              'toolAccessMode': updated.toolAccessMode.name,
              'designMode': updated.designMode.name,
            },
          };
        case 'get_context':
          _validateToolKeys(arguments, const {'offset', 'limit'});
          final offset = _toolInteger(
            arguments['offset'] ?? 0,
            'offset',
            minimum: 0,
            maximum: 1000000,
          );
          final limit = _toolInteger(
            arguments['limit'] ?? 100,
            'limit',
            minimum: 1,
            maximum: 100,
          );
          final currentNodes = ref
              .read(documentNodesProvider)
              .where((node) => allowedNodeIds.contains(node.id))
              .toList(growable: false);
          final nodePage = currentNodes.skip(offset).take(limit).toList();
          final currentEdges = ref
              .read(documentEdgesProvider)
              .where(
                (edge) =>
                    (edge.sourceNodeId == null ||
                        allowedNodeIds.contains(edge.sourceNodeId)) &&
                    (edge.targetNodeId == null ||
                        allowedNodeIds.contains(edge.targetNodeId)),
              )
              .toList(growable: false);
          return {
            'ok': true,
            'context': {
              'projectId': snapshot.projectId,
              'scope': snapshot.scope.name,
              'frameId': snapshot.frameId,
              'pageId': snapshot.pageId,
              'selectedNodeIds': snapshot.selectedNodeIds.take(100).toList(),
              'nodes': nodePage
                  .map(
                    (node) => {
                      'id': _clipToolText(node.id, 128),
                      'type': _clipToolText(node.type.name, 40),
                      'name': _clipToolText(node.name, 160),
                      'x': node.x,
                      'y': node.y,
                      'width': node.width,
                      'height': node.height,
                      'rotation': node.rotation,
                      'opacity': node.opacity,
                      'visible': node.visible,
                      'locked': node.locked,
                      'zIndex': node.zIndex,
                      'parentId': _clipToolText(node.parentId, 128),
                    },
                  )
                  .toList(),
              'totalNodes': currentNodes.length,
              'offset': offset,
              'nextOffset': offset + nodePage.length,
              'hasMoreNodes': offset + nodePage.length < currentNodes.length,
              'connectors': currentEdges
                  .take(100)
                  .map(
                    (edge) => {
                      'id': _clipToolText(edge.id, 128),
                      'sourceNodeId': _clipToolText(edge.sourceNodeId, 128),
                      'targetNodeId': _clipToolText(edge.targetNodeId, 128),
                      'label': _clipToolText(edge.label, 120),
                      'routing': edge.routing.name,
                      'strokeStyle': edge.strokeStyle.name,
                      'strokeWidth': edge.strokeWidth,
                    },
                  )
                  .toList(),
              'totalConnectors': currentEdges.length,
              'connectorsTruncated': currentEdges.length > 100,
              'assets': snapshot.assets
                  .take(50)
                  .map(
                    (asset) => {
                      'id': _clipToolText(asset['id'], 128),
                      'kind': _clipToolText(asset['kind'], 40),
                      'name': _clipToolText(asset['name'], 160),
                      'mimeType': _clipToolText(asset['mimeType'], 100),
                      if (asset['sizeBytes'] is num)
                        'sizeBytes': asset['sizeBytes'],
                    },
                  )
                  .toList(),
              'truncated':
                  currentNodes.length > nodePage.length ||
                  snapshot.assets.length > 50,
            },
          };
        case 'search_canvas_nodes':
          _validateToolKeys(arguments, const {
            'query',
            'nodeType',
            'parentId',
            'visible',
            'offset',
            'limit',
          });
          final query = _toolOptionalSearchText(arguments['query'], 'query');
          final nodeType = _toolOptionalSearchText(
            arguments['nodeType'],
            'nodeType',
          );
          final parentId = arguments['parentId'];
          if (parentId != null &&
              (parentId is! String ||
                  parentId.isEmpty ||
                  parentId.length > 128 ||
                  !allowedNodeIds.contains(parentId))) {
            throw const FormatException(
              'parentId must reference a node in the current canvas context.',
            );
          }
          final visible = arguments['visible'];
          if (visible != null && visible is! bool) {
            throw const FormatException('visible must be a boolean.');
          }
          final offset = _toolInteger(
            arguments['offset'] ?? 0,
            'offset',
            minimum: 0,
            maximum: 1000000,
          );
          final limit = _toolInteger(
            arguments['limit'] ?? 50,
            'limit',
            minimum: 1,
            maximum: 100,
          );
          final normalizedQuery = query?.toLowerCase();
          final matches = ref
              .read(documentNodesProvider)
              .where((node) => allowedNodeIds.contains(node.id))
              .where((node) {
                if (nodeType != null && node.type.name != nodeType) {
                  return false;
                }
                if (parentId != null && node.parentId != parentId) return false;
                if (visible != null && node.visible != visible) return false;
                if (normalizedQuery == null) return true;
                return node.id.toLowerCase().contains(normalizedQuery) ||
                    node.type.name.toLowerCase().contains(normalizedQuery) ||
                    (node.name?.toLowerCase().contains(normalizedQuery) ??
                        false);
              })
              .toList(growable: false);
          final results = matches.skip(offset).take(limit).toList();
          return {
            'ok': true,
            'results': results
                .map(
                  (node) => {
                    'id': _clipToolText(node.id, 128),
                    'type': node.type.name,
                    'name': _clipToolText(node.name, 160),
                    'x': node.x,
                    'y': node.y,
                    'width': node.width,
                    'height': node.height,
                    'rotation': node.rotation,
                    'visible': node.visible,
                    'locked': node.locked,
                    'parentId': _clipToolText(node.parentId, 128),
                  },
                )
                .toList(),
            'totalMatches': matches.length,
            'offset': offset,
            'nextOffset': offset + results.length,
            'hasMore': offset + results.length < matches.length,
          };
        case 'search_canvas_connectors':
          _validateToolKeys(arguments, const {
            'query',
            'nodeId',
            'offset',
            'limit',
          });
          final query = _toolOptionalSearchText(arguments['query'], 'query');
          final nodeId = arguments['nodeId'];
          if (nodeId != null &&
              (nodeId is! String ||
                  nodeId.isEmpty ||
                  nodeId.length > 128 ||
                  !allowedNodeIds.contains(nodeId))) {
            throw const FormatException(
              'nodeId must reference a node in the current canvas context.',
            );
          }
          final offset = _toolInteger(
            arguments['offset'] ?? 0,
            'offset',
            minimum: 0,
            maximum: 1000000,
          );
          final limit = _toolInteger(
            arguments['limit'] ?? 50,
            'limit',
            minimum: 1,
            maximum: 100,
          );
          final normalizedQuery = query?.toLowerCase();
          final matches = ref
              .read(documentEdgesProvider)
              .where(
                (edge) =>
                    (edge.sourceNodeId == null ||
                        allowedNodeIds.contains(edge.sourceNodeId)) &&
                    (edge.targetNodeId == null ||
                        allowedNodeIds.contains(edge.targetNodeId)),
              )
              .where((edge) {
                if (nodeId != null &&
                    edge.sourceNodeId != nodeId &&
                    edge.targetNodeId != nodeId) {
                  return false;
                }
                if (normalizedQuery == null) return true;
                return edge.id.toLowerCase().contains(normalizedQuery) ||
                    (edge.label?.toLowerCase().contains(normalizedQuery) ??
                        false) ||
                    (edge.sourceNodeId?.toLowerCase().contains(
                          normalizedQuery,
                        ) ??
                        false) ||
                    (edge.targetNodeId?.toLowerCase().contains(
                          normalizedQuery,
                        ) ??
                        false);
              })
              .toList(growable: false);
          final results = matches.skip(offset).take(limit).toList();
          return {
            'ok': true,
            'results': results
                .map(
                  (edge) => {
                    'id': _clipToolText(edge.id, 128),
                    'sourceNodeId': _clipToolText(edge.sourceNodeId, 128),
                    'targetNodeId': _clipToolText(edge.targetNodeId, 128),
                    'label': _clipToolText(edge.label, 120),
                    'routing': edge.routing.name,
                    'strokeStyle': edge.strokeStyle.name,
                    'strokeWidth': edge.strokeWidth,
                  },
                )
                .toList(),
            'totalMatches': matches.length,
            'offset': offset,
            'nextOffset': offset + results.length,
            'hasMore': offset + results.length < matches.length,
          };
        case 'get_selection':
          if (arguments.isNotEmpty) return _invalidToolArguments();
          final selected = AICopilotContextSnapshot.fromCanvas(
            projectId: snapshot.projectId,
            scope: AICopilotContextScope.selection,
            allNodes: ref
                .read(documentNodesProvider)
                .where((node) => allowedNodeIds.contains(node.id)),
            selectedNodeIds: snapshot.selectedNodeIds,
          );
          return {
            'ok': true,
            'selectedNodeIds': selected.selectedNodeIds,
            'nodes': selected.nodes,
          };
        case 'read_notes':
          _validateToolKeys(arguments, const {'nodeIds', 'description'});
          _toolDescription(arguments);
          final ids = _requestedNodeIds(
            arguments,
            allowedNodeIds,
            defaultIds: snapshot.selectedNodeIds.isNotEmpty
                ? snapshot.selectedNodeIds
                : allowedNodeIds.take(100),
          );
          final notes = ref
              .read(documentNodesProvider)
              .where((node) => ids.contains(node.id))
              .where((node) => node.payload is StickyNotePayload)
              .map((node) {
                final payload = node.payload as StickyNotePayload;
                final text = payload.text.trim();
                return {
                  'id': node.id,
                  'name': node.name,
                  'text': text.length <= 1000
                      ? text
                      : '${text.substring(0, 1000)}…[truncated]',
                };
              })
              .take(20)
              .toList(growable: false);
          return {'ok': true, 'notes': notes};
        case 'generate_diagram':
          _validateToolKeys(arguments, const {
            'title',
            'x',
            'y',
            'description',
          });
          final title = arguments['title']?.toString() ?? 'Flow';
          final x = _toolCoordinate(arguments['x'], 'x');
          final y = _toolCoordinate(arguments['y'], 'y');
          final result = await _stageCanvasAgentAction(
            AICanvasAction.generateDiagram(
              title: title,
              origin: Offset(x, y),
              description: _toolDescription(arguments),
            ),
            accessMode,
          );
          if (result['status'] == 'applied') {
            createdNodeIds.addAll(
              (result['affectedNodeIds'] as List).whereType<String>(),
            );
          }
          return result;
        case 'connect_canvas_nodes':
          _validateToolKeys(arguments, const {'connections', 'description'});
          final rawConnections = arguments['connections'];
          if (rawConnections is! List ||
              rawConnections.isEmpty ||
              rawConnections.length > 40) {
            throw const FormatException(
              'connections must contain between 1 and 40 canvas links.',
            );
          }
          final connections = rawConnections
              .map((value) {
                if (value is! Map) {
                  throw const FormatException(
                    'Each canvas connection must be an object.',
                  );
                }
                final connection = Map<String, dynamic>.from(value);
                _validateToolKeys(connection, const {
                  'sourceNodeId',
                  'targetNodeId',
                  'label',
                });
                final sourceNodeId = connection['sourceNodeId'];
                final targetNodeId = connection['targetNodeId'];
                final label = connection['label'];
                if (sourceNodeId is! String ||
                    sourceNodeId.trim().isEmpty ||
                    sourceNodeId.length > 128 ||
                    targetNodeId is! String ||
                    targetNodeId.trim().isEmpty ||
                    targetNodeId.length > 128 ||
                    (label != null && label is! String)) {
                  throw const FormatException(
                    'Each canvas link needs valid source and target node IDs and an optional text label.',
                  );
                }
                if (!allowedNodeIds.contains(sourceNodeId) ||
                    !allowedNodeIds.contains(targetNodeId)) {
                  throw const FormatException(
                    'A connection endpoint is outside the selected canvas context.',
                  );
                }
                return AICanvasConnectionSpec(
                  sourceNodeId: sourceNodeId,
                  targetNodeId: targetNodeId,
                  label: label as String?,
                );
              })
              .toList(growable: false);
          return _stageCanvasAgentAction(
            AICanvasAction.connectCanvasNodes(
              connections: connections,
              description: _toolDescription(arguments),
            ),
            accessMode,
          );
        case 'create_canvas_objects':
          _validateToolKeys(arguments, const {'objects', 'description'});
          final rawObjects = arguments['objects'];
          if (rawObjects is! List ||
              rawObjects.isEmpty ||
              rawObjects.length > 20) {
            throw const FormatException(
              'objects must contain between 1 and 20 canvas objects.',
            );
          }
          final objects = rawObjects
              .map((value) {
                if (value is! Map) {
                  throw const FormatException(
                    'Each canvas object must be an object.',
                  );
                }
                final object = Map<String, dynamic>.from(value);
                _validateToolKeys(object, const {
                  'type',
                  'text',
                  'x',
                  'y',
                  'width',
                  'height',
                  'backText',
                  'language',
                  'options',
                  'segments',
                  'prompt',
                  'source',
                  'items',
                });
                if (object['type'] is! String || object['text'] is! String) {
                  throw const FormatException(
                    'Each canvas object needs a type and text.',
                  );
                }
                final objectType = object['type'] as String;
                final x = _toolCoordinate(object['x'], 'x');
                final y = _toolCoordinate(object['y'], 'y');
                final width = object['width'] == null
                    ? null
                    : _toolCoordinate(object['width'], 'width');
                final height = object['height'] == null
                    ? null
                    : _toolCoordinate(object['height'], 'height');
                List<String>? parseStringList(Object? raw) {
                  if (raw == null) return null;
                  if (raw is! List) {
                    throw const FormatException('Expected a list of strings.');
                  }
                  return raw
                      .map((item) => item.toString().trim())
                      .where((item) => item.isNotEmpty)
                      .take(30)
                      .toList(growable: false);
                }

                return AICanvasObjectSpec(
                  type: objectType,
                  text: object['text'] as String,
                  position: Offset(x, y),
                  width: width,
                  height: height,
                  backText: object['backText'] is String
                      ? object['backText'] as String
                      : null,
                  language: object['language'] is String
                      ? object['language'] as String
                      : null,
                  options: parseStringList(object['options']),
                  segments: parseStringList(object['segments']),
                  prompt: object['prompt'] is String
                      ? object['prompt'] as String
                      : null,
                  source: object['source'] is String
                      ? object['source'] as String
                      : null,
                  items: parseStringList(object['items']),
                );
              })
              .toList(growable: false);
          final result = await _stageCanvasAgentAction(
            AICanvasAction.createCanvasObjects(
              objects: objects,
              description: _toolDescription(arguments),
            ),
            accessMode,
          );
          if (result['status'] == 'applied') {
            createdNodeIds.addAll(
              (result['affectedNodeIds'] as List).whereType<String>(),
            );
          }
          return result;
        case 'move_canvas_objects':
          _validateToolKeys(arguments, const {'moves', 'description'});
          final rawMoves = arguments['moves'];
          if (rawMoves is! List || rawMoves.isEmpty || rawMoves.length > 100) {
            throw const FormatException(
              'moves must contain between 1 and 100 canvas objects.',
            );
          }
          final moveIds = <String>{};
          final moves = rawMoves
              .map((value) {
                if (value is! Map) {
                  throw const FormatException(
                    'Each canvas move must be an object.',
                  );
                }
                final move = Map<String, dynamic>.from(value);
                _validateToolKeys(move, const {'nodeId', 'x', 'y'});
                final nodeId = move['nodeId'];
                if (nodeId is! String ||
                    nodeId.trim().isEmpty ||
                    nodeId.length > 128 ||
                    !allowedNodeIds.contains(nodeId)) {
                  throw const FormatException(
                    'A requested node is outside the selected canvas context.',
                  );
                }
                if (!moveIds.add(nodeId)) {
                  throw const FormatException(
                    'Canvas move IDs must not contain duplicates.',
                  );
                }
                return AICanvasNodeMove(
                  nodeId: nodeId,
                  position: Offset(
                    _toolCoordinate(move['x'], 'x'),
                    _toolCoordinate(move['y'], 'y'),
                  ),
                );
              })
              .toList(growable: false);
          return _stageCanvasAgentAction(
            AICanvasAction.moveCanvasObjects(
              moves: moves,
              description: _toolDescription(arguments),
            ),
            accessMode,
          );
        case 'update_canvas_text':
          _validateToolKeys(arguments, const {'edits', 'description'});
          final rawEdits = arguments['edits'];
          if (rawEdits is! List || rawEdits.isEmpty || rawEdits.length > 100) {
            throw const FormatException(
              'edits must contain between 1 and 100 canvas objects.',
            );
          }
          final editIds = <String>{};
          final edits = rawEdits
              .map((value) {
                if (value is! Map) {
                  throw const FormatException(
                    'Each canvas text edit must be an object.',
                  );
                }
                final edit = Map<String, dynamic>.from(value);
                _validateToolKeys(edit, const {'nodeId', 'text'});
                final nodeId = edit['nodeId'];
                final text = edit['text'];
                if (nodeId is! String ||
                    nodeId.trim().isEmpty ||
                    nodeId.length > 128 ||
                    !allowedNodeIds.contains(nodeId)) {
                  throw const FormatException(
                    'A requested node is outside the selected canvas context.',
                  );
                }
                if (!editIds.add(nodeId)) {
                  throw const FormatException(
                    'Canvas text edit IDs must not contain duplicates.',
                  );
                }
                if (text is! String) {
                  throw const FormatException('Canvas text must be a string.');
                }
                return AICanvasTextEdit(nodeId: nodeId, text: text);
              })
              .toList(growable: false);
          return _stageCanvasAgentAction(
            AICanvasAction.updateCanvasText(
              edits: edits,
              description: _toolDescription(arguments),
            ),
            accessMode,
          );
        case 'delete_canvas_objects':
        case 'duplicate_canvas_objects':
        case 'ungroup_canvas_objects':
        case 'transform_canvas_objects':
        case 'update_canvas_objects':
        case 'reorder_canvas_layers':
        case 'update_canvas_connectors':
        case 'delete_canvas_connectors':
          final result = await _handleAdditionalCanvasAgentTool(
            toolName: toolName,
            arguments: arguments,
            snapshot: snapshot,
            allowedNodeIds: allowedNodeIds,
            accessMode: accessMode,
          );
          if (toolName == 'duplicate_canvas_objects' &&
              result['status'] == 'applied' &&
              result['affectedNodeIds'] is List) {
            createdNodeIds.addAll(
              (result['affectedNodeIds'] as List).whereType<String>(),
            );
          }
          return result;
        case 'group_nodes':
          _validateToolKeys(arguments, const {'nodeIds', 'description'});
          final ids = _requestedNodeIds(
            arguments,
            allowedNodeIds,
            defaultIds: snapshot.selectedNodeIds,
            requireNonEmpty: true,
          );
          return _stageCanvasAgentAction(
            AICanvasAction.groupSelectedNodes(
              selectionIds: ids,
              description: _toolDescription(arguments),
            ),
            accessMode,
          );
        case 'tidy_nodes':
          _validateToolKeys(arguments, const {
            'nodeIds',
            'strategy',
            'gap',
            'description',
          });
          final ids = _requestedNodeIds(
            arguments,
            allowedNodeIds,
            defaultIds: snapshot.selectedNodeIds,
            requireNonEmpty: true,
          );
          final strategy = arguments['strategy']?.toString() ?? 'smart_grid';
          final gap = _toolCoordinate(arguments['gap'] ?? 40, 'gap');
          return _stageCanvasAgentAction(
            AICanvasAction.tidySelectedNodes(
              selectionIds: ids,
              strategy: strategy,
              gap: gap,
              description: _toolDescription(arguments),
            ),
            accessMode,
          );
        case 'suggest_title':
          _validateToolKeys(arguments, const {'nodeIds', 'description'});
          final ids = _requestedNodeIds(
            arguments,
            allowedNodeIds,
            defaultIds: snapshot.selectedNodeIds.isEmpty
                ? allowedNodeIds.take(100)
                : snapshot.selectedNodeIds,
          );
          return _stageCanvasAgentAction(
            AICanvasAction.suggestTitle(
              selectionIds: ids,
              description: _toolDescription(arguments),
            ),
            accessMode,
          );
        case 'generate_image':
          return _handleMediaGenerationAgentTool(
            toolName: 'generate_image',
            arguments: arguments,
            accessMode: accessMode,
            allowedNodeIds: allowedNodeIds,
          );
        case 'generate_3d':
          return _handleMediaGenerationAgentTool(
            toolName: 'generate_3d',
            arguments: arguments,
            accessMode: accessMode,
            allowedNodeIds: allowedNodeIds,
          );
        case 'generate_video':
          return _handleMediaGenerationAgentTool(
            toolName: 'generate_video',
            arguments: arguments,
            accessMode: accessMode,
            allowedNodeIds: allowedNodeIds,
          );
        default:
          return {'ok': false, 'error': 'Unknown Varian canvas tool.'};
      }
    } on AICanvasActionValidationException catch (error) {
      return {'ok': false, 'error': error.message};
    } on FormatException catch (error) {
      return {'ok': false, 'error': error.message};
    }
  }

  Future<Map<String, dynamic>> _handleMediaGenerationAgentTool({
    required String toolName,
    required Map<String, dynamic> arguments,
    required AIAgentToolAccessMode accessMode,
    required Set<String> allowedNodeIds,
  }) async {
    if (accessMode == AIAgentToolAccessMode.readOnly) {
      return {
        'ok': false,
        'error':
            'Media generation onto the canvas is blocked in Read-only mode.',
      };
    }
    if (widget.canEditCanvas != null && !widget.canEditCanvas!()) {
      return {
        'ok': false,
        'error': 'You do not have permission to edit this canvas.',
      };
    }
    final allowedKeys = switch (toolName) {
      'generate_image' => const {
        'prompt',
        'mode',
        'stylePreset',
        'sourceNodeId',
        'x',
        'y',
      },
      'generate_3d' => const {'prompt', 'mode', 'sourceNodeId', 'x', 'y'},
      'generate_video' => const {
        'prompt',
        'sourceNodeId',
        'cameraMotion',
        'x',
        'y',
      },
      _ => const <String>{},
    };
    _validateToolKeys(arguments, allowedKeys);
    final rawPrompt = arguments['prompt'];
    if (rawPrompt is! String ||
        rawPrompt.trim().isEmpty ||
        rawPrompt.length > 2000) {
      throw const FormatException(
        'prompt must be a non-empty string up to 2000 characters.',
      );
    }
    final prompt = rawPrompt.trim();
    final rawSourceNodeId = arguments['sourceNodeId'];
    if (rawSourceNodeId != null) {
      if (rawSourceNodeId is! String ||
          rawSourceNodeId.trim().isEmpty ||
          !allowedNodeIds.contains(rawSourceNodeId)) {
        throw const FormatException(
          'sourceNodeId is outside the active canvas context.',
        );
      }
    }
    Offset? spawnPosition;
    if (arguments['x'] != null || arguments['y'] != null) {
      spawnPosition = Offset(
        _toolCoordinate(arguments['x'] ?? 0, 'x'),
        _toolCoordinate(arguments['y'] ?? 0, 'y'),
      );
    }

    final notifier = ref.read(aiCreativeEngineProvider.notifier);
    if (toolName == 'generate_image' &&
        arguments['stylePreset'] is String &&
        (arguments['stylePreset'] as String).trim().isNotEmpty) {
      notifier.setStylePreset((arguments['stylePreset'] as String).trim());
    }
    if (toolName == 'generate_video' &&
        arguments['cameraMotion'] is String &&
        (arguments['cameraMotion'] as String).trim().isNotEmpty) {
      notifier.setCameraMotion((arguments['cameraMotion'] as String).trim());
    }

    final rawMode = arguments['mode']?.toString();
    final capability = switch (toolName) {
      'generate_image' => switch (rawMode) {
        'edit_image' => AICapability.imageToImage,
        'sketch_to_image' => AICapability.sketchToImage,
        'reference_to_image' => AICapability.referenceToImage,
        _ => AICapability.textToImage,
      },
      'generate_3d' =>
        rawMode == 'image_to_3d'
            ? AICapability.imageTo3D
            : AICapability.textTo3D,
      'generate_video' => AICapability.imageToVideo,
      _ => AICapability.textToImage,
    };

    final requiresSource =
        capability == AICapability.imageToImage ||
        capability == AICapability.sketchToImage ||
        capability == AICapability.referenceToImage ||
        capability == AICapability.imageTo3D ||
        capability == AICapability.imageToVideo;
    final source = requiresSource ? await _effectiveImageSource() : null;
    if (requiresSource && (source == null || !source.hasReadableValue)) {
      return {
        'ok': false,
        'error':
            'Attach an image or select an image node on the canvas before calling $toolName in $rawMode mode.',
      };
    }

    final createdIds = <String>[];
    final job = await notifier.executeSequence(
      projectId: widget.projectId,
      requestedCapability: capability,
      requestedPrompt: prompt,
      copilotContext: _copilotContext(ref.read(aiCreativeEngineProvider)),
      sourceImageBase64: source?.base64,
      sourceImageUrl: source?.url,
      sourceImageArtifactReference: source?.artifactReference,
      sourceImageStoragePath: source?.storagePath,
      sourceImageMimeType: source?.mimeType,
      sourceImageByteLength: source?.byteLength,
      spawnCanvasPosition: spawnPosition ?? source?.spawnPosition,
      onNodeCreated: (node) {
        createdIds.add(node.id);
        widget.onNodeCreated?.call(node);
      },
      canEditCanvas: widget.canEditCanvas,
      allowDuringActiveAgentRun: true,
    );
    return {
      'ok': job.status == AIJobStatus.completed,
      'status': job.status.name,
      'jobId': job.id,
      'capability': capability.name,
      if (job.errorMessage != null) 'error': job.errorMessage,
      if (createdIds.isNotEmpty) 'createdNodeIds': createdIds,
    };
  }

  Future<Map<String, dynamic>> _stageCanvasAgentAction(
    AICanvasAction action,
    AIAgentToolAccessMode accessMode,
  ) async {
    if (accessMode == AIAgentToolAccessMode.readOnly && action.isMutation) {
      return {
        'ok': false,
        'error': 'Canvas mutations are blocked in Read-only mode.',
      };
    }
    final transactions = ref.read(
      aiCanvasTransactionProvider(widget.projectId).notifier,
    );
    final entry = await transactions.previewAction(
      action,
      canEditCanvas: widget.canEditCanvas,
    );
    if (entry == null || !entry.canApply) {
      return {
        'ok': false,
        'status': entry?.phase.name ?? 'rejected',
        'error': entry?.message ?? 'Canvas action could not be previewed.',
      };
    }
    if (accessMode == AIAgentToolAccessMode.editAutomatically) {
      final result = await transactions.apply(
        entry.id,
        canEditCanvas: widget.canEditCanvas,
      );
      if (result == null || !result.isSuccess) {
        return {
          'ok': false,
          'status': result?.status.name ?? 'rejected',
          'error': result?.message ?? 'Canvas action could not be applied.',
        };
      }
      final liveNodesById = {
        for (final node in ref.read(documentNodesProvider)) node.id: node,
      };
      final affectedNodes = [
        for (final nodeId in result.affectedNodeIds)
          if (liveNodesById[nodeId] case final node?)
            {
              'id': node.id,
              'name': node.name ?? '',
              'type': node.type.name,
              'x': node.x,
              'y': node.y,
              'width': node.width,
              'height': node.height,
            },
      ];
      return {
        'ok': true,
        'status': 'applied',
        'action': action.type.wireName,
        'message': result.message,
        'text': result.text,
        'suggestedTitle': result.suggestedTitle,
        'affectedNodeIds': result.affectedNodeIds,
        if (affectedNodes.isNotEmpty) 'affectedNodes': affectedNodes,
      };
    }
    return {
      'ok': true,
      'status': 'preview_pending',
      'transactionId': entry.id,
      'action': action.type.wireName,
      'preview': entry.preview?.text ?? entry.preview?.message,
      'plannedNodes': entry.preview?.plannedNodes.length ?? 0,
      'plannedEdges': entry.preview?.plannedEdges.length ?? 0,
      'message': 'Preview is waiting for user approval in the conversation.',
    };
  }

  Future<Map<String, dynamic>> _handleAdditionalCanvasAgentTool({
    required String toolName,
    required Map<String, dynamic> arguments,
    required AICopilotContextSnapshot snapshot,
    required Set<String> allowedNodeIds,
    required AIAgentToolAccessMode accessMode,
  }) async {
    final description = _toolDescription(arguments);
    final payload = <String, dynamic>{};
    late final String actionType;

    if (toolName == 'delete_canvas_objects' ||
        toolName == 'duplicate_canvas_objects' ||
        toolName == 'ungroup_canvas_objects') {
      _validateToolKeys(arguments, const {'nodeIds', 'description'});
      final ids = _requestedNodeIds(
        arguments,
        allowedNodeIds,
        defaultIds: snapshot.selectedNodeIds,
        requireNonEmpty: true,
      );
      payload['selectionIds'] = ids;
      actionType = switch (toolName) {
        'delete_canvas_objects' => 'deleteNodes',
        'duplicate_canvas_objects' => 'duplicateNodes',
        _ => 'ungroupNodes',
      };
    } else if (toolName == 'transform_canvas_objects') {
      _validateToolKeys(arguments, const {'transforms', 'description'});
      final raw = arguments['transforms'];
      if (raw is! List || raw.isEmpty || raw.length > 100) {
        throw const FormatException(
          'transforms must contain between 1 and 100 canvas objects.',
        );
      }
      payload['transforms'] = raw
          .map((value) {
            if (value is! Map) {
              throw const FormatException(
                'Each canvas transform must be an object.',
              );
            }
            final item = Map<String, dynamic>.from(value);
            _validateToolKeys(item, const {
              'nodeId',
              'width',
              'height',
              'rotationDegrees',
            });
            final nodeId = _toolNodeId(item['nodeId']);
            if (!allowedNodeIds.contains(nodeId)) {
              throw const FormatException(
                'A requested node is outside the selected canvas context.',
              );
            }
            final transform = <String, dynamic>{'nodeId': nodeId};
            if (item.containsKey('width')) {
              transform['width'] = _toolRangedNumber(
                item['width'],
                'width',
                minimum: 40,
                maximum: 5000,
              );
            }
            if (item.containsKey('height')) {
              transform['height'] = _toolRangedNumber(
                item['height'],
                'height',
                minimum: 40,
                maximum: 5000,
              );
            }
            if (item.containsKey('rotationDegrees')) {
              final degrees = _toolRangedNumber(
                item['rotationDegrees'],
                'rotationDegrees',
                minimum: -3600,
                maximum: 3600,
              );
              transform['rotation'] = degrees * 0.017453292519943295;
            }
            return transform;
          })
          .toList(growable: false);
      actionType = 'transformCanvasObjects';
    } else if (toolName == 'update_canvas_objects') {
      _validateToolKeys(arguments, const {'edits', 'description'});
      final raw = arguments['edits'];
      if (raw is! List || raw.isEmpty || raw.length > 100) {
        throw const FormatException(
          'edits must contain between 1 and 100 canvas objects.',
        );
      }
      payload['edits'] = raw
          .map((value) {
            if (value is! Map) {
              throw const FormatException(
                'Each canvas property edit must be an object.',
              );
            }
            final item = Map<String, dynamic>.from(value);
            _validateToolKeys(item, const {
              'nodeId',
              'name',
              'visible',
              'opacity',
              'layerColor',
              'fillColor',
              'strokeColor',
              'textColor',
              'strokeWidth',
            });
            final nodeId = _toolNodeId(item['nodeId']);
            if (!allowedNodeIds.contains(nodeId)) {
              throw const FormatException(
                'A requested node is outside the selected canvas context.',
              );
            }
            final edit = <String, dynamic>{'nodeId': nodeId};
            if (item.containsKey('name')) {
              final name = item['name'];
              if (name is! String || name.trim().isEmpty || name.length > 160) {
                throw const FormatException(
                  'name must contain 1 to 160 characters.',
                );
              }
              edit['name'] = name;
            }
            if (item.containsKey('visible')) {
              if (item['visible'] is! bool) {
                throw const FormatException('visible must be a boolean.');
              }
              edit['visible'] = item['visible'];
            }
            if (item.containsKey('opacity')) {
              edit['opacity'] = _toolRangedNumber(
                item['opacity'],
                'opacity',
                minimum: 0,
                maximum: 1,
              );
            }
            for (final field in [
              'layerColor',
              'fillColor',
              'strokeColor',
              'textColor',
            ]) {
              if (item.containsKey(field)) {
                edit[field] = _toolColor(item[field], field);
              }
            }
            if (item.containsKey('strokeWidth')) {
              edit['strokeWidth'] = _toolRangedNumber(
                item['strokeWidth'],
                'strokeWidth',
                minimum: 0,
                maximum: 64,
              );
            }
            return edit;
          })
          .toList(growable: false);
      actionType = 'updateCanvasObjects';
    } else if (toolName == 'reorder_canvas_layers') {
      _validateToolKeys(arguments, const {
        'nodeIds',
        'operation',
        'description',
      });
      payload['selectionIds'] = _requestedNodeIds(
        arguments,
        allowedNodeIds,
        defaultIds: snapshot.selectedNodeIds,
        requireNonEmpty: true,
      );
      final operation = arguments['operation'];
      if (operation is! String) {
        throw const FormatException('operation must be text.');
      }
      payload['operation'] = operation;
      actionType = 'reorderCanvasLayers';
    } else if (toolName == 'update_canvas_connectors' ||
        toolName == 'delete_canvas_connectors') {
      final scopedEdges = ref
          .read(documentEdgesProvider)
          .where(
            (edge) =>
                (edge.sourceNodeId == null ||
                    allowedNodeIds.contains(edge.sourceNodeId)) &&
                (edge.targetNodeId == null ||
                    allowedNodeIds.contains(edge.targetNodeId)),
          )
          .map((edge) => edge.id)
          .toSet();
      if (toolName == 'delete_canvas_connectors') {
        _validateToolKeys(arguments, const {'edgeIds', 'description'});
        final raw = arguments['edgeIds'];
        if (raw is! List || raw.isEmpty || raw.length > 100) {
          throw const FormatException(
            'edgeIds must contain between 1 and 100 connector IDs.',
          );
        }
        final edgeIds = raw.map(_toolNodeId).toList(growable: false);
        if (edgeIds.any((id) => !scopedEdges.contains(id))) {
          throw const FormatException(
            'A requested connector is outside the selected canvas context.',
          );
        }
        payload['edgeIds'] = edgeIds;
        actionType = 'deleteCanvasConnectors';
      } else {
        _validateToolKeys(arguments, const {'edits', 'description'});
        final raw = arguments['edits'];
        if (raw is! List || raw.isEmpty || raw.length > 100) {
          throw const FormatException(
            'edits must contain between 1 and 100 connectors.',
          );
        }
        payload['edits'] = raw
            .map((value) {
              if (value is! Map) {
                throw const FormatException(
                  'Each connector edit must be an object.',
                );
              }
              final item = Map<String, dynamic>.from(value);
              _validateToolKeys(item, const {
                'edgeId',
                'sourceNodeId',
                'targetNodeId',
                'label',
                'strokeColor',
                'strokeWidth',
                'routing',
                'strokeStyle',
                'startMarker',
                'endMarker',
                'isAnimated',
              });
              final edgeId = _toolNodeId(item['edgeId']);
              if (!scopedEdges.contains(edgeId)) {
                throw const FormatException(
                  'A requested connector is outside the selected canvas context.',
                );
              }
              final edit = <String, dynamic>{'edgeId': edgeId};
              for (final endpoint in ['sourceNodeId', 'targetNodeId']) {
                if (item.containsKey(endpoint)) {
                  final nodeId = _toolNodeId(item[endpoint]);
                  if (!allowedNodeIds.contains(nodeId)) {
                    throw const FormatException(
                      'Connector endpoints must be inside the selected canvas context.',
                    );
                  }
                  edit[endpoint] = nodeId;
                }
              }
              if (item.containsKey('label')) {
                final label = item['label'];
                if (label is! String || label.length > 120) {
                  throw const FormatException(
                    'label must be at most 120 characters.',
                  );
                }
                edit['label'] = label;
              }
              if (item.containsKey('strokeColor')) {
                edit['strokeColor'] = _toolColor(
                  item['strokeColor'],
                  'strokeColor',
                );
              }
              if (item.containsKey('strokeWidth')) {
                edit['strokeWidth'] = _toolRangedNumber(
                  item['strokeWidth'],
                  'strokeWidth',
                  minimum: 0.5,
                  maximum: 24,
                );
              }
              for (final field in [
                'routing',
                'strokeStyle',
                'startMarker',
                'endMarker',
              ]) {
                if (item.containsKey(field)) edit[field] = item[field];
              }
              if (item.containsKey('isAnimated')) {
                if (item['isAnimated'] is! bool) {
                  throw const FormatException('isAnimated must be a boolean.');
                }
                edit['isAnimated'] = item['isAnimated'];
              }
              return edit;
            })
            .toList(growable: false);
        actionType = 'updateCanvasConnectors';
      }
    } else {
      return {'ok': false, 'error': 'Unknown Varian canvas tool.'};
    }

    final action = AICanvasAction.fromJson({
      'actionType': actionType,
      'payload': payload,
      'description': ?description,
    });
    return _stageCanvasAgentAction(action, accessMode);
  }

  List<String> _requestedNodeIds(
    Map<String, dynamic> arguments,
    Set<String> allowedNodeIds, {
    required Iterable<String> defaultIds,
    bool requireNonEmpty = false,
  }) {
    final raw = arguments['nodeIds'];
    final ids = raw == null
        ? defaultIds.toList(growable: false)
        : raw is List && raw.length <= 100
        ? raw.every((id) => id is String)
              ? raw.cast<String>().map((id) => id.trim()).toList()
              : throw const FormatException(
                  'nodeIds must contain only strings.',
                )
        : throw const FormatException(
            'nodeIds must be an array with at most 100 items.',
          );
    if (ids.length > 100 || ids.any((id) => id.isEmpty || id.length > 128)) {
      throw const FormatException('Canvas node IDs are invalid.');
    }
    if (ids.any((id) => !allowedNodeIds.contains(id))) {
      throw const FormatException(
        'The requested nodes are outside the selected canvas context.',
      );
    }
    final uniqueIds = ids.toSet().toList(growable: false);
    if (requireNonEmpty && uniqueIds.isEmpty) {
      throw const FormatException(
        'Select nodes or provide nodeIds from the current canvas context.',
      );
    }
    return uniqueIds;
  }

  String? _clipToolText(Object? raw, int maximumLength) {
    final text = raw?.toString();
    if (text == null) return null;
    return text.length <= maximumLength
        ? text
        : '${text.substring(0, maximumLength)}…';
  }

  void _validateToolKeys(
    Map<String, dynamic> arguments,
    Set<String> allowedKeys,
  ) {
    if (arguments.keys.any((key) => !allowedKeys.contains(key))) {
      throw const FormatException('Tool arguments contain unknown fields.');
    }
  }

  double _toolCoordinate(Object? value, String field) {
    if (value == null && (field == 'x' || field == 'y')) return 200;
    if (value is! num) {
      throw FormatException('$field must be a number.');
    }
    final number = value.toDouble();
    if (!number.isFinite ||
        number.abs() > 100000 ||
        number < 0 && field == 'gap') {
      throw FormatException('$field is outside the allowed range.');
    }
    return number;
  }

  int _toolInteger(
    Object? value,
    String field, {
    required int minimum,
    required int maximum,
  }) {
    if (value is! num ||
        !value.isFinite ||
        value.toInt() != value ||
        value < minimum ||
        value > maximum) {
      throw FormatException(
        '$field must be an integer from $minimum to $maximum.',
      );
    }
    return value.toInt();
  }

  double _toolRangedNumber(
    Object? value,
    String field, {
    required double minimum,
    required double maximum,
  }) {
    if (value is! num ||
        !value.isFinite ||
        value < minimum ||
        value > maximum) {
      throw FormatException('$field must be from $minimum to $maximum.');
    }
    return value.toDouble();
  }

  String _toolNodeId(Object? value) {
    if (value is! String || value.trim().isEmpty || value.length > 128) {
      throw const FormatException('A valid canvas object ID is required.');
    }
    return value;
  }

  int _toolColor(Object? value, String field) {
    if (value is! String ||
        !RegExp(r'^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$').hasMatch(value)) {
      throw FormatException('$field must be a #RRGGBB or #AARRGGBB string.');
    }
    final raw = value.substring(1);
    return int.parse(raw.length == 6 ? 'FF$raw' : raw, radix: 16);
  }

  String? _toolOptionalSearchText(Object? value, String field) {
    if (value == null) return null;
    if (value is! String || value.length > 160) {
      throw FormatException(
        '$field must be a string of at most 160 characters.',
      );
    }
    final normalized = value.trim();
    return normalized.isEmpty ? null : normalized;
  }

  String? _toolDescription(Map<String, dynamic> arguments) {
    final raw = arguments['description'];
    if (raw == null) return null;
    if (raw is! String || raw.length > 500) {
      throw const FormatException(
        'description must be a string of at most 500 characters.',
      );
    }
    return raw.trim().isEmpty ? null : raw.trim();
  }

  Map<String, dynamic> _invalidToolArguments() => {
    'ok': false,
    'error': 'This canvas tool does not accept arguments.',
  };

  String? _selectedReplacementNodeId(AICreativeEngineState state) {
    if (state.outputMode != AIOutputMode.replace) return null;
    final selectedIds = ref.read(selectionProvider);
    final targetType = switch (state.activeCapability) {
      AICapability.textTo3D || AICapability.imageTo3D => NodeType.model3d,
      AICapability.imageToVideo => NodeType.videoCard,
      _ => NodeType.image,
    };
    return ref
        .read(documentNodesProvider)
        .where(
          (node) => selectedIds.contains(node.id) && node.type == targetType,
        )
        .firstOrNull
        ?.id;
  }

  Future<_SelectedImageSource> _selectedImageSource() async {
    final selected = ref.read(selectionProvider);
    CanvasNode? node;
    for (final candidate in ref.read(documentNodesProvider)) {
      if (selected.contains(candidate.id) &&
          _hasReadableImageSource(candidate)) {
        node = candidate;
        break;
      }
    }
    if (node == null) return const _SelectedImageSource.empty();

    final source = await _sourceForNode(node);
    if (!source.hasReadableValue) return const _SelectedImageSource.empty();
    return source.copyWith(
      nodeId: node.id,
      spawnPosition: Offset(node.x + node.width + 40, node.y),
    );
  }

  bool _hasReadableImageSource(CanvasNode node) {
    final payload = node.payload;
    if (payload is ImagePayload) {
      return _hasImageUrl(payload.url) ||
          validImageArtifactReference(payload.imageArtifactReference) != null ||
          _isProjectStoragePath(payload.storagePath) ||
          (!kIsWeb && payload.localPath?.trim().isNotEmpty == true);
    }
    if (payload is LinkPayload) {
      final imageUrl = payload.imageUrl?.trim();
      if (_isDataUri(imageUrl) || _isHttpUrl(imageUrl)) return true;
      return (payload.mediaType == 'image' || isDirectImageUrl(payload.url)) &&
          _isHttpUrl(payload.url);
    }
    return false;
  }

  Future<_SelectedImageSource> _sourceForNode(CanvasNode node) async {
    final payload = node.payload;
    String? value;
    String? localPath;
    if (payload is ImagePayload) {
      final artifactReference = validImageArtifactReference(
        payload.imageArtifactReference,
      );
      if (artifactReference != null) {
        final store = ref.read(imageArtifactStoreProvider);
        final hydrated = await store.hydrate(artifactReference);
        final bytes =
            hydrated?.bytes ??
            (hydrated == null ? null : await store.read(hydrated));
        if (bytes != null && bytes.isNotEmpty) {
          return _SelectedImageSource(
            bytes: bytes,
            artifactReference: artifactReference,
            mimeType: payload.mimeType ?? _mimeTypeForBytes(bytes),
            byteLength: bytes.length,
          );
        }
      }
      final storagePath = payload.storagePath;
      if (_isProjectStoragePath(storagePath)) {
        final sync = ref.read(supabaseSyncServiceProvider);
        final bytes = await sync.readPrivateStorageBytes(
          projectId: widget.projectId,
          path: storagePath!,
          maxBytes: maxImageArtifactBytes,
        );
        if (bytes != null && bytes.isNotEmpty) {
          return _SelectedImageSource(
            bytes: bytes,
            storagePath: storagePath,
            mimeType: payload.mimeType ?? _mimeTypeForBytes(bytes),
            byteLength: bytes.length,
          );
        }
      }
      value = payload.url?.trim();
      localPath = payload.localPath?.trim();
    } else if (payload is LinkPayload) {
      value = payload.imageUrl?.trim();
      if (!_isDataUri(value) && !_isHttpUrl(value)) {
        value = payload.mediaType == 'image' || isDirectImageUrl(payload.url)
            ? payload.url.trim()
            : null;
      }
    }

    if (_isDataUri(value)) {
      final comma = value!.indexOf(',');
      final encoded = comma >= 0 ? value.substring(comma + 1) : value;
      final bytes = Uint8List.fromList(base64Decode(encoded));
      return _SelectedImageSource(
        bytes: bytes,
        base64: encoded,
        mimeType: _mimeTypeFromDataUri(value),
        byteLength: bytes.length,
      );
    }
    if (_isHttpUrl(value)) return _SelectedImageSource(url: value);

    if (!kIsWeb && localPath != null && localPath.isNotEmpty) {
      final bytes = await readLocalAIImageBytes(localPath);
      if (bytes != null && bytes.isNotEmpty) {
        return _SelectedImageSource(
          bytes: bytes,
          base64: base64Encode(bytes),
          mimeType: _mimeTypeForBytes(bytes),
          byteLength: bytes.length,
        );
      }
    }
    return const _SelectedImageSource.empty();
  }

  bool _isProjectStoragePath(String? value) =>
      value != null &&
      ref
          .read(supabaseSyncServiceProvider)
          .storageResolver
          .isStoragePath(value, projectId: widget.projectId);

  String _mimeTypeForBytes(Uint8List bytes) {
    if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return 'image/webp';
    }
    if (bytes.length >= 3 && bytes[0] == 0xff && bytes[1] == 0xd8) {
      return 'image/jpeg';
    }
    return 'image/png';
  }

  String _mimeTypeFromDataUri(String value) {
    final comma = value.indexOf(',');
    if (comma <= 5) return 'image/png';
    final type = value
        .substring(5, comma)
        .split(';')
        .first
        .trim()
        .toLowerCase();
    return type.startsWith('image/') ? type : 'image/png';
  }

  bool _hasImageUrl(String? value) => _isDataUri(value) || _isHttpUrl(value);

  bool _isDataUri(String? value) =>
      value?.trim().toLowerCase().startsWith('data:image/') ?? false;

  bool _isHttpUrl(String? value) {
    final uri = value == null ? null : Uri.tryParse(value.trim());
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  Widget _buildCapabilityDropdown(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) {
    final capabilities = aiCapabilitiesForCategory(state.activeCategory);
    return UiSelect<AICapability>(
      items: {
        for (final capability in capabilities)
          _capabilityLabel(capability): capability,
      },
      value: state.activeCapability,
      label: 'ADVANCED OPERATION',
      onChanged: (value) {
        if (value != null) notifier.setCapability(value);
      },
    );
  }

  Widget _buildOutputModeDropdown(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) => UiSelect<AIOutputMode>(
    items: const {
      'Insert as new node': AIOutputMode.insert,
      'Replace selected source': AIOutputMode.replace,
    },
    value: state.outputMode,
    label: 'OUTPUT SEMANTICS',
    onChanged: (value) {
      if (value != null) notifier.setOutputMode(value);
    },
  );

  Widget _buildAiSelect<T>({
    required String label,
    required T? value,
    required Iterable<T> values,
    required String Function(T) format,
    required ValueChanged<T> onChanged,
  }) => UiSelect<T>(
    items: {for (final item in values) format(item): item},
    value: value,
    label: label,
    onChanged: (next) {
      if (next != null) onChanged(next);
    },
  );

  String _capabilityLabel(AICapability cap) {
    switch (cap) {
      case AICapability.textToImage:
        return 'Text → Image (Configured Image Provider)';
      case AICapability.sketchToImage:
        return 'Sketch → Image (Prompted Edit)';
      case AICapability.imageToImage:
        return 'Image → Image (Prompted Edit)';
      case AICapability.imageToVideo:
        return 'Image → Video (Configured Video Provider)';
      case AICapability.referenceToImage:
        return 'Reference → Image (Prompted Edit)';
      case AICapability.textTo3D:
        return 'Text → 3D (Configured Worker)';
      case AICapability.imageTo3D:
        return 'Image → 3D (Configured Worker)';
      case AICapability.inpainting:
        return 'Masked Image Edit';
      case AICapability.outpainting:
        return 'Scene Expansion (Image Edit)';
      case AICapability.replaceObject:
        return 'Replace Object (Image Edit)';
      case AICapability.removeObject:
        return 'Remove Object (Image Edit)';
      case AICapability.addObject:
        return 'Add Object (Image Edit)';
      case AICapability.backgroundReplace:
        return 'Background Edit';
      case AICapability.styleTransfer:
        return 'Style Edit';
      case AICapability.materialTransfer:
        return 'Material Edit';
      case AICapability.relighting:
        return 'Relight by Prompt';
      case AICapability.recolor:
        return 'Recolor by Prompt';
      case AICapability.restyle:
        return 'Restyle by Prompt';
      case AICapability.upscale:
        return 'Upscale (Unsupported)';
      case AICapability.denoise:
        return 'Denoise (Unsupported)';
      case AICapability.sharpen:
        return 'Sharpen (Unsupported)';
      case AICapability.restore:
        return 'Restore (Unsupported)';
      case AICapability.detailEnhancement:
        return 'Detail Enhancement (Unsupported)';
      case AICapability.populate:
        return 'Populate Scene (Image Edit)';
      case AICapability.compositionRemove:
        return 'Remove Clutter (Image Edit)';
      case AICapability.rearrange:
        return 'Recompose Scene (Image Edit)';
      case AICapability.expandScene:
        return 'Expand Scene (Image Edit)';
      case AICapability.smartCutout:
        return 'Cutout (Image Edit)';
      case AICapability.videoFromImage:
        return 'Video Sequence (Unsupported)';
      case AICapability.firstLastFrame:
        return 'Frame Interpolation (Unsupported)';
      case AICapability.cameraMotion:
        return 'Camera Motion (Unsupported)';
      case AICapability.animateObject:
        return 'Object Animation (Unsupported)';
      case AICapability.videoRestyle:
        return 'Video Restyle (Unsupported)';
      case AICapability.understandCanvas:
        return 'Understand Canvas Structure';
      case AICapability.understandSelection:
        return 'Analyze Selection Context';
      case AICapability.callTools:
        return 'Tool Execution (Unsupported)';
      case AICapability.agentGenerate:
        return 'Agent Generation (Unsupported)';
      case AICapability.agentEdit:
        return 'Agent Edit (Unsupported)';
      case AICapability.agentArrange:
        return 'Agent Layout (Unsupported)';
      case AICapability.summarizeNotes:
        return 'Summarize Sticky Notes';
      case AICapability.promptToDiagram:
        return 'Prompt to Diagram (Unsupported)';
    }
  }

  Widget _buildGenerationParams(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) {
    const presets = [
      'Photorealistic Architecture',
      'Clay Model / Conceptual',
      'Atmospheric Watercolor',
      'Cyberpunk Neon Urban',
      'Interior Design Editorial',
      'Minimalist Scandi',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAiSelect<String>(
          label: 'STYLE PRESET',
          value: state.selectedStylePreset,
          values: presets,
          format: (value) => value,
          onChanged: notifier.setStylePreset,
        ),
        if (_isThreeDCapability(state.activeCapability)) ...[
          const SizedBox(height: AppSpacing.sm),
          _buildThreeDParams(state, notifier),
        ],
      ],
    );
  }

  bool _isThreeDCapability(AICapability capability) =>
      capability == AICapability.textTo3D ||
      capability == AICapability.imageTo3D;

  Widget _buildThreeDParams(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) {
    final tokens = context.appTokens;
    const providers = [
      'triposr',
      'trellis',
      'fal-trellis2',
      'hunyuan3d',
      'comfyui',
    ];
    const meshQualities = ['draft', 'balanced', 'high'];
    const textureModes = ['none', 'vertex_color', 'pbr'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAiSelect<String>(
          label: '3D PROVIDER',
          value: providers.contains(state.selectedThreeDProvider)
              ? state.selectedThreeDProvider
              : providers.first,
          values: providers,
          format: (value) => value == 'fal-trellis2'
              ? 'FAL TRELLIS2 (METERED)'
              : value.toUpperCase(),
          onChanged: notifier.setThreeDProvider,
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _buildAiSelect<String>(
                label: 'MESH QUALITY',
                value: meshQualities.contains(state.selectedMeshQuality)
                    ? state.selectedMeshQuality
                    : meshQualities[1],
                values: meshQualities,
                format: (value) => value.toUpperCase(),
                onChanged: notifier.setMeshQuality,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _buildAiSelect<String>(
                label: 'TEXTURE MODE',
                value: textureModes.contains(state.selectedTextureMode)
                    ? state.selectedTextureMode
                    : textureModes.last,
                values: textureModes,
                format: (value) => value.toUpperCase(),
                onChanged: notifier.setTextureMode,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Text(
              'Triangle budget',
              style: Theme.of(
                context,
              ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
            ),
            Expanded(
              child: UiSlider(
                value: ((state.triangleBudget - 25000) / 225000).clamp(
                  0.0,
                  1.0,
                ),
                onChanged: (value) => _deferProviderUpdate(
                  () => notifier.setTriangleBudget(
                    (25000 + value * 225000).round(),
                  ),
                ),
              ),
            ),
            Text(
              '${(state.triangleBudget / 1000).round()}k',
              style: Theme.of(
                context,
              ).textTheme.labelSmall!.copyWith(color: tokens.textMuted),
            ),
          ],
        ),
        Text(
          state.activeCapability == AICapability.textTo3D
              ? 'Text → 3D memakai provider yang mendukung text input; TripoSR memerlukan reference image.'
              : 'Pilih satu image node di canvas agar worker dapat menjalankan image-to-3D.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall!.copyWith(color: tokens.warning),
        ),
      ],
    );
  }

  Widget _buildGenerativeEditingParams(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) {
    final tokens = context.appTokens;
    final configuredMask = state.maskDocument;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: UiButton(
            variant: UiButtonVariant.ghost,
            prefix: const Icon(LucideIcons.paintbrush, size: 15),
            onPressed: () async {
              final mask = await showUiDialog<AIMaskDocument>(
                context: context,
                builder: (_) => AIMaskEditorDialog(
                  initialMask:
                      configuredMask ??
                      const AIMaskDocument(
                        width: 512,
                        height: 512,
                        operation: AIMaskOperation.inpaint,
                      ),
                ),
              );
              if (mask != null && mounted) {
                notifier.setMaskDocument(mask);
                showUiToast(
                  context,
                  'Mask ready: ${mask.strokes.length} stroke(s).',
                  variant: UiToastVariant.success,
                );
              }
            },
            child: const Text('Open Mask Editor'),
          ),
        ),
        if (configuredMask != null) ...[
          const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Mask configured · ${configuredMask.operation.name} · ${configuredMask.strokes.length} stroke(s)',
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall!.copyWith(color: tokens.success),
                ),
              ),
              UiButton(
                variant: UiButtonVariant.ghost,
                onPressed: notifier.clearMaskDocument,
                child: const Text('Clear'),
              ),
            ],
          ),
        ],
      ],
    );
  }

  void _deferProviderUpdate(VoidCallback update) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) update();
    });
  }

  Widget _buildTransformParams(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) {
    const materials = [
      'Travertine Marble & Glass',
      'Exposed Brutalist Concrete',
      'Charred Shou Sugi Ban Wood',
      'Brushed Champagne Gold & Steel',
    ];

    const relighting = [
      'Golden Hour Sunset',
      'Overcast Diffuse Daylight',
      'Dramatic Studio Softbox',
      'Midnight Blue & Neon Glow',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAiSelect<String>(
          label: 'MATERIAL SHADER',
          value: state.selectedMaterial,
          values: materials,
          format: (value) => value,
          onChanged: notifier.setMaterial,
        ),
        const SizedBox(height: AppSpacing.sm),
        _buildAiSelect<String>(
          label: 'RELIGHTING PRESET',
          value: state.selectedRelighting,
          values: relighting,
          format: (value) => value,
          onChanged: notifier.setRelighting,
        ),
      ],
    );
  }

  Widget _buildCompositionParams(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) {
    const entourages = [
      'Modern Architectural Entourage (People & Trees)',
      'Luxury Vehicles & Street Furniture',
      'Lush Tropical Foliage & Plants',
      'Contemporary Office Furniture & Fixtures',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAiSelect<String>(
          label: 'ENTOURAGE ASSET PACK',
          value: state.selectedEntourage,
          values: entourages,
          format: (value) => value,
          onChanged: notifier.setEntourage,
        ),
      ],
    );
  }

  Widget _buildVideoAIParams(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) {
    const motions = [
      'Drone Orbit Flythrough',
      'Smooth Dolly Zoom In',
      'Horizontal Tracking Pan',
      'Slow Pedestal Rise',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildAiSelect<String>(
          label: 'CAMERA MOTION TRAJECTORY',
          value: state.selectedCameraMotion,
          values: motions,
          format: (value) => value,
          onChanged: notifier.setCameraMotion,
        ),
      ],
    );
  }

  Map<String, dynamic>? _copilotContext(AICreativeEngineState state) {
    if (state.activeCategory != AICreativeCategory.aiAssistant) return null;
    final snapshot = AICopilotContextSnapshot.fromCanvas(
      projectId: widget.projectId,
      scope: state.selectedCopilotScope,
      allNodes: ref.read(documentNodesProvider),
      assets: ref.read(documentAssetsProvider).items,
      selectedNodeIds: ref.read(selectionProvider),
    );
    return snapshot.toJson();
  }

  Widget _buildAssistantParams() {
    final agentState = ref.watch(aiAgentSettingsProvider);
    final agentSettings = ref.read(aiAgentSettingsProvider.notifier);
    final selectedAgent = aiAgentDefinitionById(agentState.selectedProviderId);
    final usesLocalAgent =
        selectedAgent != null && selectedAgent.id != openAICompatibleAgentId;
    final backendConfig = ref.watch(backendConfigProvider);
    final modelName = backendConfig.openAiModel.trim().isEmpty
        ? 'Chat model'
        : backendConfig.openAiModel.trim();
    final agentDescription = !usesLocalAgent
        ? 'Uses the configured API endpoint. Canvas actions follow the access mode in the composer.'
        : !agentState.isConnected
        ? kIsWeb
              ? 'Local ACP agents run in the desktop app.'
              : selectedAgent.setupInstructions
        : agentState.supportsCanvasTools
        ? 'Connected with scoped canvas tools.'
        : 'Connected in chat-only mode; this agent cannot call canvas tools.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              usesLocalAgent ? LucideIcons.hexagon : LucideIcons.sparkles,
              size: 16,
              color: context.appTokens.textMuted,
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Tooltip(
                message: usesLocalAgent ? selectedAgent.name : modelName,
                child: Text(
                  usesLocalAgent ? selectedAgent.name : modelName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: context.appTokens.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (!usesLocalAgent)
              UiButton(
                key: const ValueKey('ai-agent-api-settings'),
                variant: UiButtonVariant.secondary,
                size: UiButtonSize.xs,
                onPressed: () => showUiDialog(
                  context: context,
                  builder: (_) => const BackendSettingsDialog(),
                ),
                prefix: const Icon(LucideIcons.slidersHorizontal, size: 13),
                child: const Text('Provider settings'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          agentDescription,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: context.appTokens.textMuted),
        ),
        if (selectedAgent?.id == customACPAgentId) ...[
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: Text(
                  agentState.customExecutable.isEmpty
                      ? 'Set the executable for another ACP v1 agent.'
                      : agentState.customExecutable,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.appTokens.textMuted,
                  ),
                ),
              ),
              UiButton(
                key: const ValueKey('ai-agent-custom-configure'),
                variant: UiButtonVariant.secondary,
                size: UiButtonSize.xs,
                onPressed: () =>
                    _editCustomACPCommand(agentState, agentSettings),
                child: const Text('Configure'),
              ),
            ],
          ),
        ],
        if (selectedAgent?.id == 'claude-code') ...[
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: Text(
                  kIsWeb
                      ? 'Claude Agent runs locally and is available in the desktop app.'
                      : agentState.claudeApiKeyConfigured
                      ? 'Anthropic API key saved securely on this device.'
                      : 'Connect to see sign-in methods offered by the Claude Agent adapter, or add an API key.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.appTokens.textMuted,
                  ),
                ),
              ),
              if (!kIsWeb)
                UiButton(
                  key: const ValueKey('ai-agent-claude-api-key'),
                  variant: UiButtonVariant.secondary,
                  size: UiButtonSize.xs,
                  onPressed: () => _editClaudeAgentApiKey(
                    agentState.claudeApiKeyConfigured,
                    agentSettings,
                  ),
                  child: Text(
                    agentState.claudeApiKeyConfigured
                        ? 'Change key'
                        : 'Add key',
                  ),
                ),
            ],
          ),
        ],
        if (usesLocalAgent && agentState.message != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(
            agentState.message!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: agentState.messageIsError
                  ? context.appTokens.danger
                  : context.appTokens.textMuted,
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _openTerminalAuthentication(
    AIAgentAuthMethod method,
    AIAgentSettingsNotifier notifier,
  ) async {
    try {
      final selectedId = ref.read(aiAgentSettingsProvider).selectedProviderId;
      final definition = aiAgentDefinitionById(selectedId);
      if (definition == null) {
        throw const AIAgentRuntimeException(
          'The selected agent is no longer available.',
        );
      }
      final approved = await showUiDialog<bool>(
        context: context,
        builder: (_) => _AIAgentTerminalAuthReviewDialog(
          definition: definition,
          method: method,
        ),
      );
      if (approved != true || !mounted) return;
      final session = await notifier.startTerminalAuthentication(method.id);
      if (!mounted) {
        await session.cancel();
        return;
      }
      final shouldReconnect = await showUiDialog<bool>(
        context: context,
        builder: (_) =>
            _AIAgentTerminalAuthDialog(method: method, session: session),
      );
      if (shouldReconnect == true && mounted) {
        await notifier.reconnectSelected();
        await _refreshAgentSessionConfiguration(notifier);
      }
    } catch (error) {
      if (mounted) {
        showUiToast(context, error.toString(), variant: UiToastVariant.error);
      }
    }
  }

  Future<void> _cancelAIJob(
    String jobId,
    AICreativeEngineNotifier notifier,
  ) async {
    try {
      await notifier.cancelJob(jobId);
    } catch (error) {
      if (!mounted) return;
      showUiToast(
        context,
        'The provider did not confirm cancellation: $error',
        variant: UiToastVariant.error,
      );
    }
  }

  Future<void> _editClaudeAgentApiKey(
    bool hasSavedKey,
    AIAgentSettingsNotifier notifier,
  ) async {
    final controller = TextEditingController();
    try {
      await showUiDialog<void>(
        context: context,
        builder: (dialogContext) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Claude Agent API key',
                  style: Theme.of(dialogContext).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                UiTextField(
                  controller: controller,
                  label: 'Anthropic API key',
                  hint: 'Paste the API key',
                  obscureText: true,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Stored with the device secure storage. The key is passed only to the local Claude ACP adapter.',
                  style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    color: dialogContext.appTokens.textMuted,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: AppSpacing.xs,
                  children: [
                    if (hasSavedKey)
                      UiButton(
                        variant: UiButtonVariant.destructive,
                        size: UiButtonSize.xs,
                        onPressed: () async {
                          await notifier.setClaudeApiKey('');
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop();
                          }
                        },
                        child: const Text('Remove key'),
                      ),
                    UiButton(
                      variant: UiButtonVariant.ghost,
                      size: UiButtonSize.xs,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('Cancel'),
                    ),
                    UiButton(
                      size: UiButtonSize.xs,
                      onPressed: () async {
                        await notifier.setClaudeApiKey(controller.text);
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                        }
                      },
                      child: const Text('Save key'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _editCustomACPCommand(
    AIAgentSettingsState agentState,
    AIAgentSettingsNotifier notifier,
  ) async {
    final executableController = TextEditingController(
      text: agentState.customExecutable,
    );
    final argumentsController = TextEditingController(
      text: agentState.customArgumentsJson,
    );
    try {
      await showUiDialog<void>(
        context: context,
        builder: (dialogContext) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Custom ACP agent',
                  style: Theme.of(dialogContext).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                UiTextField(
                  controller: executableController,
                  label: 'Executable or path',
                  hint: 'my-agent.exe',
                  autofocus: true,
                ),
                const SizedBox(height: AppSpacing.xs),
                UiTextField(
                  controller: argumentsController,
                  label: 'Arguments (JSON array)',
                  hint: '["acp"]',
                  minLines: 2,
                  maxLines: 4,
                  autocorrect: false,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Arguments are saved on this device. Do not put API keys or other secrets in them. The agent must speak ACP v1 over stdio.',
                  style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    color: dialogContext.appTokens.textMuted,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: AppSpacing.xs,
                  children: [
                    UiButton(
                      variant: UiButtonVariant.ghost,
                      size: UiButtonSize.xs,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('Cancel'),
                    ),
                    UiButton(
                      size: UiButtonSize.xs,
                      onPressed: () async {
                        final saved = await notifier.setCustomACPCommand(
                          executable: executableController.text,
                          argumentsJson: argumentsController.text,
                        );
                        if (saved && dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                        }
                      },
                      child: const Text('Save command'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      executableController.dispose();
      argumentsController.dispose();
    }
  }

  Widget _buildJobHistory(List<AIJob> jobs, {required bool isProcessing}) {
    final recentJobs = jobs.take(8).toList(growable: false);
    if (recentJobs.isEmpty) {
      if (ref.read(aiCreativeEngineProvider).activeCategory ==
          AICreativeCategory.aiAssistant) {
        return _buildAssistantEmptyState();
      }
      return _buildMessageBubble(
        fromUser: false,
        speaker: 'Varian AI',
        child: Text(
          'Ask about this canvas or describe what you want to create.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: context.appTokens.text,
            height: 1.35,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final job in recentJobs.reversed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildMessageBubble(
                  fromUser: true,
                  speaker: 'You',
                  child: Text(
                    job.prompt,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.appTokens.text,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                _buildAssistantMessage(job, isProcessing: isProcessing),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildAssistantEmptyState() {
    final tokens = context.appTokens;
    const starterItems = <({String label, String prompt, IconData icon})>[
      (
        label: 'Map a process or flowchart',
        prompt:
            'Map a 4-step product launch flowchart on the canvas and connect the steps',
        icon: LucideIcons.gitBranch,
      ),
      (
        label: 'Prep a workshop',
        prompt:
            'Create a workshop board with a 2x2 prioritization matrix, a team poll, and a spinner wheel',
        icon: LucideIcons.layoutGrid,
      ),
      (
        label: 'Generate an image on canvas',
        prompt: 'Generate an image of ',
        icon: LucideIcons.image,
      ),
      (
        label: 'Create a 3D model on canvas',
        prompt: 'Generate a 3D model of ',
        icon: LucideIcons.package,
      ),
      (
        label: 'Summarize & tidy this canvas',
        prompt: 'Summarize this canvas and organize the notes cleanly',
        icon: LucideIcons.listChecks,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.lg),
        Text(
          'What do you need help with?',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: tokens.text,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Ask naturally: build canvas tools, edit objects, or generate images, 3D models, and video directly.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: tokens.textMuted, height: 1.4),
        ),
        const SizedBox(height: AppSpacing.md),
        for (var index = 0; index < starterItems.length; index++) ...[
          if (index > 0) const SizedBox(height: AppSpacing.xs),
          Material(
            color: Colors.transparent,
            child: UiPressable(
              key: ValueKey('ai-agent-starter-prompt-$index'),
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              onTap: () {
                final prompt = starterItems[index].prompt;
                _promptController
                  ..text = prompt
                  ..selection = TextSelection.collapsed(offset: prompt.length);
                ref.read(aiCreativeEngineProvider.notifier).setPrompt(prompt);
                widget.promptFocusNode?.requestFocus();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs + 2,
                ),
                decoration: BoxDecoration(
                  color: tokens.panelElevated,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(color: tokens.panelBorder),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: tokens.panel,
                        borderRadius: BorderRadius.circular(
                          tokens.controlRadius * 0.75,
                        ),
                        border: Border.all(
                          color: tokens.panelBorder,
                          width: AppBorder.thin,
                        ),
                      ),
                      child: Icon(
                        starterItems[index].icon,
                        size: 13,
                        color: tokens.textMuted,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Tooltip(
                        message: starterItems[index].prompt,
                        child: Text(
                          starterItems[index].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: tokens.text,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMessageBubble({
    required bool fromUser,
    required String speaker,
    required Widget child,
  }) {
    final tokens = context.appTokens;
    return Align(
      alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: UiSurface(
          padding: const EdgeInsets.all(AppSpacing.sm),
          color: fromUser
              ? tokens.accent.withValues(alpha: 0.13)
              : tokens.panelElevated,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderColor: fromUser
              ? tokens.accent.withValues(alpha: 0.32)
              : tokens.panelBorder,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                speaker,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: fromUser ? tokens.accent : tokens.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              child,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAssistantMessage(AIJob job, {required bool isProcessing}) {
    final tokens = context.appTokens;
    final notifier = ref.read(aiCreativeEngineProvider.notifier);
    final isSuccess = job.status == AIJobStatus.completed;
    final isFailed = job.status == AIJobStatus.failed;
    final isThreeDRetryable = isFailed && _isThreeDCapability(job.capability);
    final isAssistantRetryable =
        isFailed && job.category == AICreativeCategory.aiAssistant;
    final errorLower = (job.errorMessage ?? '').toLowerCase();
    final isProviderConfigError =
        isFailed &&
        (errorLower.contains('401') ||
            errorLower.contains('403') ||
            errorLower.contains('api key') ||
            errorLower.contains('endpoint') ||
            errorLower.contains('provider') ||
            errorLower.contains('configure'));
    final response = _jobResponseText(job);
    final responseColor = isFailed ? tokens.danger : tokens.text;
    final actions = <Widget>[
      if (isThreeDRetryable)
        UiIconButton(
          icon: LucideIcons.refreshCw,
          size: UiButtonSize.sm,
          tooltip: 'Retry 3D generation',
          onPressed: isProcessing
              ? null
              : () => notifier.retryJob(
                  job: job,
                  onNodeCreated: widget.onNodeCreated,
                  canEditCanvas: widget.canEditCanvas,
                ),
        ),
      if (isAssistantRetryable)
        UiButton(
          key: ValueKey('ai-job-retry-${job.id}'),
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.xs,
          prefix: const Icon(LucideIcons.refreshCw, size: 13),
          onPressed: isProcessing
              ? null
              : () {
                  _promptController
                    ..text = job.prompt
                    ..selection = TextSelection.collapsed(
                      offset: job.prompt.length,
                    );
                  notifier.setCapability(job.capability);
                  unawaited(
                    _submitPrompt(ref.read(aiCreativeEngineProvider), notifier),
                  );
                },
          child: const Text('Retry'),
        ),
      if (isProviderConfigError)
        UiButton(
          key: ValueKey('ai-job-settings-${job.id}'),
          variant: UiButtonVariant.outline,
          size: UiButtonSize.xs,
          prefix: const Icon(LucideIcons.settings, size: 13),
          onPressed: () {
            final agentState = ref.read(aiAgentSettingsProvider);
            if (agentState.selectedProviderId != openAICompatibleAgentId) {
              setState(() => _showOptions = true);
            } else {
              showUiDialog(
                context: context,
                builder: (_) => const BackendSettingsDialog(),
              );
            }
          },
          child: const Text('Provider settings'),
        ),
      if (job.status == AIJobStatus.processing)
        UiIconButton(
          icon: LucideIcons.circleStop,
          variant: UiButtonVariant.destructive,
          size: UiButtonSize.sm,
          tooltip: 'Cancel AI job',
          onPressed: isProcessing
              ? () => unawaited(_cancelAIJob(job.id, notifier))
              : null,
        ),
      if (job.resultImageUrls.length > 1)
        UiIconButton(
          icon: LucideIcons.arrowLeftRight,
          size: UiButtonSize.sm,
          tooltip: 'Review AI variants',
          onPressed: () async {
            final reviewed = await showUiDialog<AIVariantSet>(
              context: context,
              builder: (_) => AIWorkflowReviewDialog(
                initialVariants: _variantSetForJob(job),
                provenance: job.provenance.isEmpty
                    ? null
                    : AIProvenanceNotice(
                        provider: job.provider ?? 'configured provider',
                        model: job.model,
                        license: job.provenance['license'] as String?,
                      ),
              ),
            );
            if (!mounted || reviewed == null) return;
            await notifier.saveVariantSet(jobId: job.id, variants: reviewed);
          },
        ),
    ];

    return _buildMessageBubble(
      fromUser: false,
      speaker: 'Varian AI',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                isSuccess
                    ? LucideIcons.circleCheck
                    : (isFailed
                          ? LucideIcons.circleAlert
                          : LucideIcons.refreshCw),
                size: 14,
                color: isSuccess
                    ? tokens.success
                    : (isFailed ? tokens.danger : tokens.accent),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Tooltip(
                  message: _capabilityLabel(job.capability),
                  child: Text(
                    _capabilityLabel(job.capability),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall!.copyWith(
                      color: tokens.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Semantics(
                key: ValueKey('ai-job-status-${job.id}'),
                container: true,
                liveRegion: job.status == AIJobStatus.processing,
                label:
                    '${job.capability.name} job ${job.status.name}${job.isSimulated ? ', simulated' : ''}',
                child: ExcludeSemantics(
                  child: UiBadge(
                    isFailed
                        ? 'FAILED'
                        : (job.isSimulated
                              ? 'SIMULATED'
                              : job.status.name.toUpperCase()),
                    variant: isFailed
                        ? UiBadgeVariant.destructive
                        : (job.isSimulated
                              ? UiBadgeVariant.warning
                              : isSuccess
                              ? UiBadgeVariant.success
                              : UiBadgeVariant.info),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            response,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: responseColor, height: 1.35),
          ),
          if (job.status == AIJobStatus.processing) ...[
            const SizedBox(height: AppSpacing.xs),
            UiLinearProgressIndicator(
              value: job.progress?.clamp(0.0, 1.0).toDouble(),
              semanticsLabel: 'Processing job progress',
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xxs),
            Wrap(spacing: AppSpacing.xxs, children: actions),
          ],
        ],
      ),
    );
  }

  String _jobResponseText(AIJob job) {
    final result = job.resultText?.trim();
    if (result != null && result.isNotEmpty) return result;
    final error = job.errorMessage?.trim();
    if (error != null && error.isNotEmpty) return error;
    return switch (job.status) {
      AIJobStatus.queued => 'Queued and waiting to start.',
      AIJobStatus.processing =>
        _agentProgressStatus ?? 'Working on your request…',
      AIJobStatus.completed => 'Request completed.',
      AIJobStatus.failed => 'The request failed.',
      AIJobStatus.canceled => 'Request canceled.',
    };
  }
}

class _AIAgentTerminalAuthReviewDialog extends StatelessWidget {
  final AIAgentDefinition definition;
  final AIAgentAuthMethod method;

  const _AIAgentTerminalAuthReviewDialog({
    required this.definition,
    required this.method,
  });

  bool get _hasSensitiveEnv => method.hasUnsafeTerminalEnvironment;

  bool get _hasUnsafeWindowsArguments =>
      defaultTargetPlatform == TargetPlatform.windows &&
      method.arguments.any(
        (argument) => RegExp(r'[%!&|<>^"\r\n]').hasMatch(argument),
      );

  String _environmentValue(String name, String value) {
    if (RegExp(
      r'(TOKEN|KEY|SECRET|PASSWORD|PASS|CREDENTIAL)',
      caseSensitive: false,
    ).hasMatch(name)) {
      return '••••••';
    }
    return value;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final allArguments = [...definition.arguments, ...method.arguments];
    final environmentLines = method.environment.entries
        .map(
          (entry) =>
              '${entry.key}=${_environmentValue(entry.key, entry.value)}',
        )
        .toList(growable: false);
    final blocked = _hasSensitiveEnv || _hasUnsafeWindowsArguments;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Review sign-in command',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Varian will launch this local command to authenticate ${definition.name}.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
            const SizedBox(height: AppSpacing.sm),
            _reviewValue(
              context,
              'Executable and arguments',
              jsonEncode([definition.executable, ...allArguments]),
            ),
            const SizedBox(height: AppSpacing.xs),
            _reviewValue(
              context,
              'Environment overrides',
              environmentLines.isEmpty ? 'None' : environmentLines.join('\n'),
            ),
            if (_hasSensitiveEnv || _hasUnsafeWindowsArguments) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                _hasSensitiveEnv
                    ? 'This agent requested environment overrides that can change executable lookup, code loading, network routing, or certificate trust. Varian blocks them.'
                    : 'This agent requested shell-sensitive arguments that cannot be launched safely on Windows.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.danger),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.xs,
              children: [
                UiButton(
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.xs,
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
                UiButton(
                  key: const ValueKey('ai-agent-terminal-review-continue'),
                  size: UiButtonSize.xs,
                  onPressed: blocked
                      ? null
                      : () => Navigator.of(context).pop(true),
                  child: const Text('Run sign-in'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _reviewValue(BuildContext context, String label, String value) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: AppSpacing.xxs),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.xs),
          decoration: BoxDecoration(
            color: tokens.panel,
            borderRadius: BorderRadius.circular(tokens.controlRadius),
            border: Border.all(color: tokens.panelBorder),
          ),
          child: SelectableText(
            value,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
          ),
        ),
      ],
    );
  }
}

class _AIAgentTerminalAuthDialog extends StatefulWidget {
  final AIAgentAuthMethod method;
  final AIAgentTerminalAuthSession session;

  const _AIAgentTerminalAuthDialog({
    required this.method,
    required this.session,
  });

  @override
  State<_AIAgentTerminalAuthDialog> createState() =>
      _AIAgentTerminalAuthDialogState();
}

class _AIAgentTerminalAuthDialogState
    extends State<_AIAgentTerminalAuthDialog> {
  static const _maxOutputCharacters = 32000;

  final _inputController = TextEditingController();
  final _outputController = ScrollController();
  StreamSubscription<String>? _outputSubscription;
  String _output = '';
  String? _streamError;
  int? _exitCode;
  bool _sending = false;

  bool get _isRunning => _exitCode == null;

  bool get _hideInput => RegExp(
    r'(password|passphrase|secret|token)\s*[:?]?\s*$',
    caseSensitive: false,
  ).hasMatch(_output.trimRight().split('\n').lastOrNull ?? '');

  @override
  void initState() {
    super.initState();
    _outputSubscription = widget.session.output.listen(
      _appendOutput,
      onError: (Object error) {
        if (mounted) setState(() => _streamError = error.toString());
      },
    );
    unawaited(_waitForExit());
  }

  void _appendOutput(String chunk) {
    if (!mounted) return;
    final readable = chunk.replaceAll(RegExp(r'\x1B\[[0-?]*[ -/]*[@-~]'), '');
    setState(() {
      _output = '$_output$readable';
      if (_output.length > _maxOutputCharacters) {
        _output = _output.substring(_output.length - _maxOutputCharacters);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_outputController.hasClients) return;
      _outputController.jumpTo(_outputController.position.maxScrollExtent);
    });
  }

  Future<void> _waitForExit() async {
    try {
      final code = await widget.session.exitCode;
      if (mounted) setState(() => _exitCode = code);
    } catch (error) {
      if (mounted) {
        setState(() {
          _streamError = error.toString();
          _exitCode = -1;
        });
      }
    }
  }

  Future<void> _sendInput([String? submitted]) async {
    if (!_isRunning || _sending) return;
    final value = submitted ?? _inputController.text;
    if (value.isEmpty) return;
    setState(() => _sending = true);
    try {
      await widget.session.writeInput('$value\n');
      _inputController.clear();
    } catch (error) {
      if (mounted) setState(() => _streamError = error.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _cancelAndClose() async {
    if (_isRunning) {
      try {
        await widget.session.cancel();
      } catch (_) {}
    }
    if (mounted) Navigator.of(context).pop(false);
  }

  @override
  void dispose() {
    unawaited(_outputSubscription?.cancel());
    if (_isRunning) unawaited(widget.session.cancel());
    _inputController.dispose();
    _outputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.code, size: 18),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Sign in · ${widget.method.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                UiIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Close sign-in terminal',
                  size: UiButtonSize.xs,
                  onPressed: _cancelAndClose,
                ),
              ],
            ),
            if (widget.method.description?.trim().isNotEmpty == true) ...[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                widget.method.description!,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: Container(
                constraints: const BoxConstraints(minHeight: 160),
                width: double.infinity,
                decoration: BoxDecoration(
                  color: tokens.panel,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(color: tokens.panelBorder),
                ),
                child: SingleChildScrollView(
                  controller: _outputController,
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: SelectableText(
                    _output.isEmpty ? 'Starting sign-in…' : _output,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      height: 1.35,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: UiTextField(
                    controller: _inputController,
                    hint: _hideInput
                        ? 'Enter hidden response…'
                        : 'Enter response…',
                    obscureText: _hideInput,
                    enabled: _isRunning && !_sending,
                    autocorrect: false,
                    enableSuggestions: false,
                    onSubmitted: _sendInput,
                    textInputAction: TextInputAction.send,
                  ),
                ),
                const SizedBox(width: AppSpacing.xxs),
                UiButton(
                  key: const ValueKey('ai-agent-terminal-send'),
                  size: UiButtonSize.xs,
                  onPressed: !_isRunning || _sending ? null : _sendInput,
                  prefix: const Icon(LucideIcons.send, size: 13),
                  child: const Text('Send'),
                ),
              ],
            ),
            if (_streamError != null) ...[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                _streamError!,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.danger),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isRunning
                        ? 'Sign-in runs locally on this device.'
                        : _exitCode == 0
                        ? 'Sign-in process completed.'
                        : 'Sign-in process exited with code $_exitCode.',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: _isRunning
                          ? tokens.textMuted
                          : _exitCode == 0
                          ? tokens.success
                          : tokens.danger,
                    ),
                  ),
                ),
                if (_isRunning)
                  UiButton(
                    size: UiButtonSize.xs,
                    variant: UiButtonVariant.ghost,
                    onPressed: _cancelAndClose,
                    child: const Text('Cancel'),
                  )
                else
                  UiButton(
                    size: UiButtonSize.xs,
                    onPressed: () => Navigator.of(context).pop(_exitCode == 0),
                    child: Text(_exitCode == 0 ? 'Reconnect' : 'Close'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _AIComposerAction {
  image,
  editImage,
  sketchToImage,
  referenceToImage,
  video,
  model3d,
  assistant,
  explainCanvas,
  summarizeSelection,
  summarizeNotes,
  assistantContext,
  uploadImage,
  useCanvasImage,
  removeAttachment,
  parallelAgents,
  skillGeneral,
  skillDesignCritic,
  skillPlanner,
  skillCopyEditor,
}

enum _AIAssistantSkill {
  general,
  designCritic,
  planner,
  copyEditor;

  String get label => switch (this) {
    general => 'General assistant',
    designCritic => 'Design critic',
    planner => 'Implementation planner',
    copyEditor => 'Copy editor',
  };

  String get prompt => switch (this) {
    general => 'Help me with the next task on this canvas.',
    designCritic =>
      'Review this canvas as a design critic. Identify hierarchy, alignment, spacing, and clarity issues, then suggest concrete fixes.',
    planner =>
      'Create an implementation plan for the requested canvas change. Break it into ordered, actionable steps with risks and validation checks.',
    copyEditor =>
      'Review the text on this canvas as a copy editor. Suggest concise, clear, and consistent wording while preserving the intended meaning.',
  };
}

enum _ParallelAgentStrategy { independent, critique, alternatives }

class _ParallelAgentRequest {
  final int agentCount;
  final _ParallelAgentStrategy strategy;

  const _ParallelAgentRequest({
    required this.agentCount,
    required this.strategy,
  });

  List<String> buildPrompts(String prompt) {
    switch (strategy) {
      case _ParallelAgentStrategy.independent:
        return [
          for (var index = 0; index < agentCount; index++)
            '$prompt\n\nProvide an independent solution. Label this response as run ${index + 1} of $agentCount and avoid assuming another agent has responded.',
        ];
      case _ParallelAgentStrategy.critique:
        return [
          for (var index = 0; index < agentCount; index++)
            '$prompt\n\nAct as critique run ${index + 1} of $agentCount. Identify risks, edge cases, and concrete improvements before proposing your recommendation.',
        ];
      case _ParallelAgentStrategy.alternatives:
        return [
          for (var index = 0; index < agentCount; index++)
            '$prompt\n\nDevelop alternative ${index + 1} of $agentCount. Choose a meaningfully different approach and explain its trade-offs.',
        ];
    }
  }
}

class _ParallelAgentDialog extends StatefulWidget {
  const _ParallelAgentDialog();

  @override
  State<_ParallelAgentDialog> createState() => _ParallelAgentDialogState();
}

class _ParallelAgentDialogState extends State<_ParallelAgentDialog> {
  int _agentCount = 2;
  _ParallelAgentStrategy _strategy = _ParallelAgentStrategy.independent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Run parallel agents',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'The selected agent and model will run several independent jobs. Results stay in chat for review before any canvas change is applied.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
            const SizedBox(height: AppSpacing.md),
            UiSelect<int>(
              label: 'AGENT RUNS',
              items: const {'2 runs': 2, '3 runs': 3, '4 runs': 4},
              value: _agentCount,
              onChanged: (value) {
                if (value != null) setState(() => _agentCount = value);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            UiSelect<_ParallelAgentStrategy>(
              label: 'STRATEGY',
              items: const {
                'Independent solutions': _ParallelAgentStrategy.independent,
                'Risk and critique passes': _ParallelAgentStrategy.critique,
                'Distinct alternatives': _ParallelAgentStrategy.alternatives,
              },
              value: _strategy,
              onChanged: (value) {
                if (value != null) setState(() => _strategy = value);
              },
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.xs,
              children: [
                UiButton(
                  variant: UiButtonVariant.ghost,
                  size: UiButtonSize.xs,
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                UiButton(
                  size: UiButtonSize.xs,
                  onPressed: () => Navigator.of(context).pop(
                    _ParallelAgentRequest(
                      agentCount: _agentCount,
                      strategy: _strategy,
                    ),
                  ),
                  child: const Text('Run agents'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AIImageAttachment {
  final String name;
  final Uint8List bytes;
  final String mimeType;

  const _AIImageAttachment({
    required this.name,
    required this.bytes,
    required this.mimeType,
  });
}

class _SelectedImageSource {
  final String? nodeId;
  final Uint8List? bytes;
  final String? base64;
  final String? url;
  final String? artifactReference;
  final String? storagePath;
  final String? mimeType;
  final int? byteLength;
  final Offset? spawnPosition;

  const _SelectedImageSource({
    this.nodeId,
    this.bytes,
    this.base64,
    this.url,
    this.artifactReference,
    this.storagePath,
    this.mimeType,
    this.byteLength,
    this.spawnPosition,
  });

  const _SelectedImageSource.empty()
    : nodeId = null,
      bytes = null,
      base64 = null,
      url = null,
      artifactReference = null,
      storagePath = null,
      mimeType = null,
      byteLength = null,
      spawnPosition = null;

  bool get hasReadableValue =>
      bytes?.isNotEmpty == true ||
      base64?.trim().isNotEmpty == true ||
      url?.trim().isNotEmpty == true;

  _SelectedImageSource copyWith({
    String? nodeId,
    Uint8List? bytes,
    String? base64,
    String? url,
    String? artifactReference,
    String? storagePath,
    String? mimeType,
    int? byteLength,
    Offset? spawnPosition,
  }) => _SelectedImageSource(
    nodeId: nodeId ?? this.nodeId,
    bytes: bytes ?? this.bytes,
    base64: base64 ?? this.base64,
    url: url ?? this.url,
    artifactReference: artifactReference ?? this.artifactReference,
    storagePath: storagePath ?? this.storagePath,
    mimeType: mimeType ?? this.mimeType,
    byteLength: byteLength ?? this.byteLength,
    spawnPosition: spawnPosition ?? this.spawnPosition,
  );
}
