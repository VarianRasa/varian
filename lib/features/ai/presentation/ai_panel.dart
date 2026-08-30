import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/features/canvas/state/document_nodes_provider.dart';
import 'package:varian/features/canvas/state/selection_provider.dart';
import 'package:varian/features/home/presentation/widgets/backend_settings_dialog.dart';
import '../../../domain/models/ai_job.dart';
import '../../../domain/models/node.dart';
import '../data/ai_local_image_source.dart';
import '../../../domain/models/node_payload.dart';
import '../state/ai_provider.dart';

List<AICapability> aiCapabilitiesForCategory(AICreativeCategory category) {
  switch (category) {
    case AICreativeCategory.generation:
      return [
        AICapability.textToImage,
        AICapability.sketchToImage,
        AICapability.imageToImage,
        AICapability.imageToVideo,
        AICapability.referenceToImage,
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
      return [
        AICapability.upscale,
        AICapability.denoise,
        AICapability.sharpen,
        AICapability.restore,
        AICapability.detailEnhancement,
      ];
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
        AICapability.callTools,
        AICapability.agentGenerate,
        AICapability.agentEdit,
        AICapability.agentArrange,
      ];
  }
}

class AIPanel extends ConsumerStatefulWidget {
  final String projectId;
  final void Function(CanvasNode node)? onNodeCreated;

  const AIPanel({super.key, required this.projectId, this.onNodeCreated});

  @override
  ConsumerState<AIPanel> createState() => _AIPanelState();
}

class _AIPanelState extends ConsumerState<AIPanel> {
  final _promptController = TextEditingController();
  final _negativePromptController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final state = ref.read(aiCreativeEngineProvider);
    _promptController.text = state.prompt;
    _negativePromptController.text = state.negativePrompt;
  }

  @override
  void dispose() {
    _promptController.dispose();
    _negativePromptController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final aiState = ref.watch(aiCreativeEngineProvider);
    final notifier = ref.read(aiCreativeEngineProvider.notifier);
    final tokens = context.theme.appTokens;

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 360),
      decoration: BoxDecoration(
        color: tokens.panel,
        border: Border(left: BorderSide(color: tokens.panelBorder, width: 1.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: tokens.panelBorder)),
            ),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, color: tokens.accent, size: 18),
                const SizedBox(width: 8),
                Text(
                  'AI CREATIVE ENGINE',
                  style: context.theme.typography.body.xs.copyWith(
                    color: tokens.text,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                const Spacer(),
                Flexible(
                  child: Consumer(
                    builder: (context, ref, _) {
                      final cfg = ref.watch(backendConfigProvider);
                      final isConfigured = cfg.isOpenAiConfigured;
                      final badgeColor = isConfigured
                          ? tokens.success
                          : tokens.warning;
                      final badgeText = isConfigured
                          ? 'CONFIGURED: ${cfg.openAiModel}'
                          : 'SIMULATION MODE';

                      return Tooltip(
                        message: isConfigured
                            ? 'Configured endpoint: ${cfg.openAiBaseUrl}'
                            : 'Simulation mode. Click to configure an API key.',
                        child: GestureDetector(
                          onTap: () {
                            showUiDialog(
                              context: context,
                              builder: (_) => const BackendSettingsDialog(),
                            );
                          },
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 150),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: badgeColor.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: badgeColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    badgeText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: badgeColor,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          // Sub-Engine Category Tabs Bar
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              children: [
                _CategoryTab(
                  label: 'Generate',
                  icon: Icons.brush_outlined,
                  isSelected:
                      aiState.activeCategory == AICreativeCategory.generation,
                  onTap: () =>
                      notifier.setCategory(AICreativeCategory.generation),
                ),
                _CategoryTab(
                  label: 'Edit & Inpaint',
                  icon: Icons.auto_fix_high_outlined,
                  isSelected:
                      aiState.activeCategory ==
                      AICreativeCategory.generativeEditing,
                  onTap: () => notifier.setCategory(
                    AICreativeCategory.generativeEditing,
                  ),
                ),
                _CategoryTab(
                  label: 'Transform',
                  icon: Icons.wb_sunny_outlined,
                  isSelected:
                      aiState.activeCategory ==
                      AICreativeCategory.visualTransformation,
                  onTap: () => notifier.setCategory(
                    AICreativeCategory.visualTransformation,
                  ),
                ),
                _CategoryTab(
                  label: 'Enhance',
                  icon: Icons.hd_outlined,
                  isSelected:
                      aiState.activeCategory == AICreativeCategory.enhancement,
                  onTap: () =>
                      notifier.setCategory(AICreativeCategory.enhancement),
                ),
                _CategoryTab(
                  label: 'Composition',
                  icon: Icons.architecture_outlined,
                  isSelected:
                      aiState.activeCategory ==
                      AICreativeCategory.compositionAI,
                  onTap: () =>
                      notifier.setCategory(AICreativeCategory.compositionAI),
                ),
                _CategoryTab(
                  label: 'Video AI',
                  icon: Icons.movie_filter_outlined,
                  isSelected:
                      aiState.activeCategory == AICreativeCategory.videoAI,
                  onTap: () => notifier.setCategory(AICreativeCategory.videoAI),
                ),
                _CategoryTab(
                  label: 'Assistant',
                  icon: Icons.smart_toy_outlined,
                  isSelected:
                      aiState.activeCategory == AICreativeCategory.aiAssistant,
                  onTap: () =>
                      notifier.setCategory(AICreativeCategory.aiAssistant),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: tokens.panelBorder),

          // Specific Operation & Parameter Controls
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                // Capability Selector
                _buildCapabilityDropdown(aiState, notifier),
                const SizedBox(height: 12),

                // Prompt Input
                const UiSectionHeader(title: 'CREATIVE PROMPT'),
                const SizedBox(height: 4),
                UiTextField(
                  controller: _promptController,
                  maxLines: 3,
                  onChanged: notifier.setPrompt,
                  hint: _getPromptHint(aiState.activeCapability),
                ),
                const SizedBox(height: 12),

                // Category-specific Controls
                if (aiState.activeCategory == AICreativeCategory.generation)
                  _buildGenerationParams(aiState, notifier),

                if (aiState.activeCategory ==
                    AICreativeCategory.generativeEditing)
                  _buildGenerativeEditingParams(aiState, notifier),

                if (aiState.activeCategory ==
                    AICreativeCategory.visualTransformation)
                  _buildTransformParams(aiState, notifier),

                if (aiState.activeCategory == AICreativeCategory.enhancement)
                  _buildEnhanceParams(aiState, notifier),

                if (aiState.activeCategory == AICreativeCategory.compositionAI)
                  _buildCompositionParams(aiState, notifier),

                if (aiState.activeCategory == AICreativeCategory.videoAI ||
                    aiState.activeCapability == AICapability.imageToVideo)
                  _buildVideoAIParams(aiState, notifier),

                if (aiState.activeCategory == AICreativeCategory.aiAssistant)
                  _buildAssistantParams(),

                const SizedBox(height: 16),

                // Execute Sequence Button
                SizedBox(
                  width: double.infinity,
                  child: UiButton(
                    onPressed: aiState.isProcessing
                        ? null
                        : () async {
                            notifier.setPrompt(_promptController.text);
                            if (aiState.activeCapability ==
                                AICapability.textToImage) {
                              await notifier.executeSequence(
                                projectId: widget.projectId,
                                onNodeCreated: widget.onNodeCreated,
                              );
                              return;
                            }

                            final source = await _selectedImageSource();
                            if (!mounted) return;
                            await notifier.executeSequence(
                              projectId: widget.projectId,
                              sourceImageBase64: source.base64,
                              sourceImageUrl: source.url,
                              variantOfNodeId: source.nodeId,
                              spawnCanvasPosition: source.spawnPosition,
                              onNodeCreated: widget.onNodeCreated,
                            );
                          },
                    prefix: aiState.isProcessing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: FCircularProgress(),
                          )
                        : const Icon(Icons.bolt, size: 18),
                    child: Text(
                      aiState.isProcessing
                          ? 'SYNTHESIZING...'
                          : 'EXECUTE SEQUENCE',
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Telemetry & Results
                Divider(height: 1, color: tokens.panelBorder),
                const SizedBox(height: 8),
                const UiSectionHeader(title: 'TELEMETRY & RESULTS'),
                const SizedBox(height: 6),
                _buildJobHistory(aiState.jobs),
              ],
            ),
          ),
        ],
      ),
    );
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
    if (source.base64 == null && source.url == null) {
      return const _SelectedImageSource.empty();
    }
    return source.copyWith(
      nodeId: node.id,
      spawnPosition: Offset(node.x + node.width + 40, node.y),
    );
  }

  bool _hasReadableImageSource(CanvasNode node) {
    final payload = node.payload;
    if (payload is ImagePayload) {
      return _hasImageUrl(payload.url) ||
          (!kIsWeb && payload.localPath?.trim().isNotEmpty == true);
    }
    if (payload is LinkPayload) {
      final imageUrl = payload.imageUrl?.trim();
      if (_isDataUri(imageUrl) || _isHttpUrl(imageUrl)) return true;
      return payload.mediaType == 'image' && _isHttpUrl(payload.url);
    }
    return false;
  }

  Future<_SelectedImageSource> _sourceForNode(CanvasNode node) async {
    final payload = node.payload;
    String? value;
    String? localPath;
    if (payload is ImagePayload) {
      value = payload.url?.trim();
      localPath = payload.localPath?.trim();
    } else if (payload is LinkPayload) {
      value = payload.imageUrl?.trim();
      if (!_isDataUri(value) && !_isHttpUrl(value)) {
        value = payload.mediaType == 'image' ? payload.url.trim() : null;
      }
    }

    if (_isDataUri(value)) {
      final comma = value!.indexOf(',');
      return _SelectedImageSource(
        base64: comma >= 0 ? value.substring(comma + 1) : value,
      );
    }
    if (_isHttpUrl(value)) return _SelectedImageSource(url: value);

    if (!kIsWeb && localPath != null && localPath.isNotEmpty) {
      final bytes = await readLocalAIImageBytes(localPath);
      if (bytes != null && bytes.isNotEmpty) {
        return _SelectedImageSource(base64: base64Encode(bytes));
      }
    }
    return const _SelectedImageSource.empty();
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
      label: 'SUB-ENGINE OPERATION',
      onChanged: (value) {
        if (value != null) notifier.setCapability(value);
      },
    );
  }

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
        return 'Text → Image (DALL-E / Flux)';
      case AICapability.sketchToImage:
        return 'Sketch → Image (ControlNet)';
      case AICapability.imageToImage:
        return 'Image → Image (Arch Render)';
      case AICapability.imageToVideo:
        return 'Image → Video (Motion)';
      case AICapability.referenceToImage:
        return 'Reference → Image (IP-Adapter)';
      case AICapability.inpainting:
        return 'Inpainting (Generative Fill)';
      case AICapability.outpainting:
        return 'Outpainting (Canvas Expand)';
      case AICapability.replaceObject:
        return 'Replace Object';
      case AICapability.removeObject:
        return 'Remove Object (Magic Erase)';
      case AICapability.addObject:
        return 'Add Contextual Object';
      case AICapability.backgroundReplace:
        return 'Background Replace (Auto Cutout)';
      case AICapability.styleTransfer:
        return 'Style Transfer (Clay / Watercolor)';
      case AICapability.materialTransfer:
        return 'Material Transfer (PBR Shaders)';
      case AICapability.relighting:
        return 'Relighting (HDR Day/Sunset/Night)';
      case AICapability.recolor:
        return 'Harmonic Recolor';
      case AICapability.restyle:
        return 'Restyle Atmosphere';
      case AICapability.upscale:
        return 'Upscale (2x / 4x / 8x ESRGAN)';
      case AICapability.denoise:
        return 'Denoise & Clean Artifacts';
      case AICapability.sharpen:
        return 'Sharpen & Geometric Edge Boost';
      case AICapability.restore:
        return 'Restore Faces & Architecture';
      case AICapability.detailEnhancement:
        return 'Detail Enhancement & Foliage';
      case AICapability.populate:
        return 'Populate (Perspective Entourage)';
      case AICapability.compositionRemove:
        return 'Clutter Removal';
      case AICapability.rearrange:
        return 'Rearrange Spatial Layout';
      case AICapability.expandScene:
        return 'Expand Scene Depth';
      case AICapability.smartCutout:
        return 'Smart Cutout (SAM Segment)';
      case AICapability.videoFromImage:
        return 'Image → Video Sequence';
      case AICapability.firstLastFrame:
        return 'First / Last Frame Interpolation';
      case AICapability.cameraMotion:
        return 'Camera Motion (Pan/Orbit/Zoom)';
      case AICapability.animateObject:
        return 'Animate Object Kinematics';
      case AICapability.videoRestyle:
        return 'Temporal Video Restyle';
      case AICapability.understandCanvas:
        return 'Understand Canvas Structure';
      case AICapability.understandSelection:
        return 'Analyze Selection Context';
      case AICapability.callTools:
        return 'Autonomous Tool Execution';
      case AICapability.agentGenerate:
        return 'Agent Multistep Generation';
      case AICapability.agentEdit:
        return 'Agent Autonomous Edit';
      case AICapability.agentArrange:
        return 'Agent Smart Alignment & Layout';
      case AICapability.summarizeNotes:
        return 'Summarize Sticky Notes';
      case AICapability.promptToDiagram:
        return 'Prompt to Architecture Diagram';
    }
  }

  String _getPromptHint(AICapability cap) {
    switch (cap) {
      case AICapability.sketchToImage:
        return 'Transform this sketch into a modernist villa with travertine stone and floor-to-ceiling glass...';
      case AICapability.relighting:
        return 'Golden hour lighting with warm amber sunset glow and long atmospheric shadows...';
      case AICapability.materialTransfer:
        return 'Replace concrete facade with dark cedar timber slats and black matte steel frame...';
      case AICapability.populate:
        return 'Add modern architectural entourage: pedestrians in casual attire and birch trees in perspective...';
      case AICapability.cameraMotion:
        return 'Smooth cinematic drone orbit around the building exterior with slow pull-back...';
      default:
        return 'Enter prompt specifications (e.g. Modernist pavilion in forest, ultra photorealistic 8k)...';
    }
  }

  Widget _buildGenerationParams(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) {
    final tokens = context.theme.appTokens;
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
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              'Guidance: ',
              style: TextStyle(color: tokens.textMuted, fontSize: 11),
            ),
            Expanded(
              child: FSlider(
                control: FSliderControl.managedContinuous(
                  initial: FSliderValue(
                    max: ((state.guidanceScale - 1.0) / 14.0).clamp(0.0, 1.0),
                  ),
                  onChange: (value) => _deferProviderUpdate(
                    () => notifier.setGuidance(1.0 + value.max * 14.0),
                  ),
                ),
                tooltipControls: const FSliderTooltipControls.disabled(),
              ),
            ),
            Text(
              state.guidanceScale.toStringAsFixed(1),
              style: TextStyle(color: tokens.textMuted, fontSize: 11),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGenerativeEditingParams(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) {
    final tokens = context.theme.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Denoising: ',
              style: TextStyle(color: tokens.textMuted, fontSize: 11),
            ),
            Expanded(
              child: FSlider(
                control: FSliderControl.managedContinuous(
                  initial: FSliderValue(
                    max: ((state.denoisingStrength - 0.1) / 0.9).clamp(
                      0.0,
                      1.0,
                    ),
                  ),
                  onChange: (value) => _deferProviderUpdate(
                    () => notifier.setDenoising(0.1 + value.max * 0.9),
                  ),
                ),
                tooltipControls: const FSliderTooltipControls.disabled(),
              ),
            ),
            Text(
              '${(state.denoisingStrength * 100).toInt()}%',
              style: TextStyle(color: tokens.textMuted, fontSize: 11),
            ),
          ],
        ),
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
        const SizedBox(height: 8),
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

  Widget _buildEnhanceParams(
    AICreativeEngineState state,
    AICreativeEngineNotifier notifier,
  ) {
    final tokens = context.theme.appTokens;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          'Upscale Factor:',
          style: TextStyle(color: tokens.textMuted, fontSize: 11),
        ),
        UiButton(
          onPressed: () => notifier.setUpscaleFactor(2),
          variant: state.upscaleFactor == 2
              ? FButtonVariant.primary
              : FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          child: const Text('2x'),
        ),
        UiButton(
          onPressed: () => notifier.setUpscaleFactor(4),
          variant: state.upscaleFactor == 4
              ? FButtonVariant.primary
              : FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          child: const Text('4x (HD)'),
        ),
        UiButton(
          onPressed: () => notifier.setUpscaleFactor(8),
          variant: state.upscaleFactor == 8
              ? FButtonVariant.primary
              : FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          child: const Text('8x (Ultra)'),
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

  Widget _buildAssistantParams() {
    final tokens = context.theme.appTokens;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tokens.panelElevated,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: tokens.panelBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.hub_outlined, color: tokens.accent, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Canvas Agent is monitoring live nodes. Instructions will automatically spawn, re-align, and transform canvas elements.',
              style: TextStyle(color: tokens.textMuted, fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildJobHistory(List<AIJob> jobs) {
    final tokens = context.theme.appTokens;
    if (jobs.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        alignment: Alignment.center,
        child: Text(
          'No recent telemetry jobs.',
          style: TextStyle(color: tokens.textMuted, fontSize: 11),
        ),
      );
    }

    return Column(
      children: jobs.take(5).map((job) {
        final isSuccess = job.status == AIJobStatus.completed;
        final isFailed = job.status == AIJobStatus.failed;

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: tokens.panelElevated,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: isFailed
                  ? tokens.danger.withValues(alpha: 0.5)
                  : tokens.panelBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    isSuccess
                        ? Icons.check_circle_outline
                        : (isFailed ? Icons.error_outline : Icons.sync),
                    size: 14,
                    color: isSuccess
                        ? tokens.success
                        : (isFailed ? tokens.danger : tokens.accent),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      job.capability.name.toUpperCase(),
                      style: TextStyle(
                        color: tokens.text,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    isFailed
                        ? 'FAILED'
                        : (job.isSimulated
                              ? 'SIMULATED'
                              : job.status.name.toUpperCase()),
                    style: TextStyle(
                      color: isFailed
                          ? tokens.danger
                          : (job.isSimulated ? tokens.warning : tokens.success),
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                job.prompt,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: tokens.textMuted, fontSize: 11),
              ),
              if (job.errorMessage != null) ...[
                const SizedBox(height: 4),
                Text(
                  job.errorMessage!,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: tokens.danger, fontSize: 10),
                ),
              ] else if (job.resultText != null) ...[
                const SizedBox(height: 4),
                Text(
                  job.resultText!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: 10,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _SelectedImageSource {
  final String? nodeId;
  final String? base64;
  final String? url;
  final Offset? spawnPosition;

  const _SelectedImageSource({
    this.nodeId,
    this.base64,
    this.url,
    this.spawnPosition,
  });

  const _SelectedImageSource.empty()
    : nodeId = null,
      base64 = null,
      url = null,
      spawnPosition = null;

  _SelectedImageSource copyWith({
    String? nodeId,
    String? base64,
    String? url,
    Offset? spawnPosition,
  }) => _SelectedImageSource(
    nodeId: nodeId ?? this.nodeId,
    base64: base64 ?? this.base64,
    url: url ?? this.url,
    spawnPosition: spawnPosition ?? this.spawnPosition,
  );
}

class _CategoryTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _CategoryTab({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return UiButton(
      onPressed: onTap,
      variant: isSelected ? FButtonVariant.primary : FButtonVariant.ghost,
      size: FButtonSizeVariant.sm,
      prefix: Icon(icon, size: 12),
      child: Text(label),
    );
  }
}
