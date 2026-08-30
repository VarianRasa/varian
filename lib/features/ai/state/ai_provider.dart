import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../data/remote/backend_config.dart';
import '../../../domain/models/ai_job.dart';
import '../../../domain/models/node.dart';
import '../../canvas/state/document_nodes_provider.dart';
import '../data/ai_canvas_actions.dart';
import '../data/ai_service.dart';

class AICreativeEngineState {
  final List<AIJob> jobs;
  final AICreativeCategory activeCategory;
  final AICapability activeCapability;
  final String prompt;
  final String negativePrompt;
  final String selectedStylePreset;
  final double denoisingStrength;
  final double guidanceScale;
  final String? controlNetType;
  final double controlNetStrength;
  final int upscaleFactor;
  final String selectedMaterial;
  final String selectedRelighting;
  final String selectedEntourage;
  final String selectedCameraMotion;
  final bool isProcessing;
  final AIJob? activeJob;

  const AICreativeEngineState({
    this.jobs = const [],
    this.activeCategory = AICreativeCategory.generation,
    this.activeCapability = AICapability.textToImage,
    this.prompt = '',
    this.negativePrompt =
        'blurry, low quality, distorted, bad geometry, artifacts',
    this.selectedStylePreset = 'Photorealistic Architecture',
    this.denoisingStrength = 0.75,
    this.guidanceScale = 7.5,
    this.controlNetType = 'canny',
    this.controlNetStrength = 1.0,
    this.upscaleFactor = 4,
    this.selectedMaterial = 'Travertine Marble & Glass',
    this.selectedRelighting = 'Golden Hour Sunset',
    this.selectedEntourage = 'Modern Architectural Entourage (People & Trees)',
    this.selectedCameraMotion = 'Drone Orbit Flythrough',
    this.isProcessing = false,
    this.activeJob,
  });

  AICreativeEngineState copyWith({
    List<AIJob>? jobs,
    AICreativeCategory? activeCategory,
    AICapability? activeCapability,
    String? prompt,
    String? negativePrompt,
    String? selectedStylePreset,
    double? denoisingStrength,
    double? guidanceScale,
    String? controlNetType,
    double? controlNetStrength,
    int? upscaleFactor,
    String? selectedMaterial,
    String? selectedRelighting,
    String? selectedEntourage,
    String? selectedCameraMotion,
    bool? isProcessing,
    AIJob? activeJob,
  }) {
    return AICreativeEngineState(
      jobs: jobs ?? this.jobs,
      activeCategory: activeCategory ?? this.activeCategory,
      activeCapability: activeCapability ?? this.activeCapability,
      prompt: prompt ?? this.prompt,
      negativePrompt: negativePrompt ?? this.negativePrompt,
      selectedStylePreset: selectedStylePreset ?? this.selectedStylePreset,
      denoisingStrength: denoisingStrength ?? this.denoisingStrength,
      guidanceScale: guidanceScale ?? this.guidanceScale,
      controlNetType: controlNetType ?? this.controlNetType,
      controlNetStrength: controlNetStrength ?? this.controlNetStrength,
      upscaleFactor: upscaleFactor ?? this.upscaleFactor,
      selectedMaterial: selectedMaterial ?? this.selectedMaterial,
      selectedRelighting: selectedRelighting ?? this.selectedRelighting,
      selectedEntourage: selectedEntourage ?? this.selectedEntourage,
      selectedCameraMotion: selectedCameraMotion ?? this.selectedCameraMotion,
      isProcessing: isProcessing ?? this.isProcessing,
      activeJob: activeJob ?? this.activeJob,
    );
  }
}

class AICreativeEngineNotifier extends StateNotifier<AICreativeEngineState> {
  final Ref _ref;

  AICreativeEngineNotifier(this._ref) : super(const AICreativeEngineState());

  void setCategory(AICreativeCategory category) {
    AICapability defCap = AICapability.textToImage;
    switch (category) {
      case AICreativeCategory.generation:
        defCap = AICapability.textToImage;
        break;
      case AICreativeCategory.generativeEditing:
        defCap = AICapability.inpainting;
        break;
      case AICreativeCategory.visualTransformation:
        defCap = AICapability.relighting;
        break;
      case AICreativeCategory.enhancement:
        defCap = AICapability.upscale;
        break;
      case AICreativeCategory.compositionAI:
        defCap = AICapability.populate;
        break;
      case AICreativeCategory.videoAI:
        defCap = AICapability.imageToVideo;
        break;
      case AICreativeCategory.aiAssistant:
        defCap = AICapability.understandCanvas;
        break;
    }
    state = state.copyWith(activeCategory: category, activeCapability: defCap);
  }

  void setCapability(AICapability capability) {
    state = state.copyWith(
      activeCapability: capability,
      activeCategory: _categoryForCapability(capability),
    );
  }

  AICreativeCategory _categoryForCapability(AICapability cap) {
    final job = AIJob(
      id: '',
      projectId: '',
      capability: cap,
      prompt: '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(0),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
    );
    return job.category;
  }

  void setPrompt(String prompt) {
    if (state.prompt == prompt) return;
    state = state.copyWith(prompt: prompt);
  }

  void setNegativePrompt(String val) {
    if (state.negativePrompt == val) return;
    state = state.copyWith(negativePrompt: val);
  }

  void setStylePreset(String preset) {
    if (state.selectedStylePreset == preset) return;
    state = state.copyWith(selectedStylePreset: preset);
  }

  void setDenoising(double val) {
    if ((state.denoisingStrength - val).abs() < 0.0001) return;
    state = state.copyWith(denoisingStrength: val);
  }

  void setGuidance(double val) {
    if ((state.guidanceScale - val).abs() < 0.0001) return;
    state = state.copyWith(guidanceScale: val);
  }

  void setUpscaleFactor(int factor) {
    if (state.upscaleFactor == factor) return;
    state = state.copyWith(upscaleFactor: factor);
  }

  void setMaterial(String material) =>
      state = state.copyWith(selectedMaterial: material);
  void setRelighting(String preset) =>
      state = state.copyWith(selectedRelighting: preset);
  void setEntourage(String category) =>
      state = state.copyWith(selectedEntourage: category);
  void setCameraMotion(String motion) =>
      state = state.copyWith(selectedCameraMotion: motion);

  Future<AIJob> runJob({
    required String projectId,
    required AICapability capability,
    required String prompt,
  }) {
    setCapability(capability);
    setPrompt(prompt);
    return executeSequence(projectId: projectId);
  }

  Future<AIJob> executeSequence({
    required String projectId,
    String? sourceImageBase64,
    String? sourceImageUrl,
    String? variantOfNodeId,
    String? maskImageBase64,
    Offset? spawnCanvasPosition,
    void Function(CanvasNode node)? onNodeCreated,
    void Function(AICanvasAction action)? onCanvasAction,
  }) async {
    await _ref.read(backendConfigProvider.notifier).waitUntilReady();
    final aiService = _ref.read(aiServiceProvider);
    final nodesNotifier = _ref.read(documentNodesProvider.notifier);
    final currentNodes = _ref.read(documentNodesProvider);
    if (variantOfNodeId != null &&
        !currentNodes.any((node) => node.id == variantOfNodeId)) {
      throw ArgumentError.value(
        variantOfNodeId,
        'variantOfNodeId',
        'The source node no longer exists.',
      );
    }

    final params = AICreativeParams(
      negativePrompt: state.negativePrompt,
      stylePreset: state.selectedStylePreset,
      denoisingStrength: state.denoisingStrength,
      guidanceScale: state.guidanceScale,
      sourceImageBase64: sourceImageBase64,
      sourceImageUrl: sourceImageUrl,
      maskImageBase64: maskImageBase64,
      upscaleFactor: state.upscaleFactor,
      materialType: state.selectedMaterial,
      relightingPreset: state.selectedRelighting,
      entourageCategory: state.selectedEntourage,
      cameraMotionType: state.selectedCameraMotion,
    );

    final newJob = AIJob(
      id: const Uuid().v4(),
      projectId: projectId,
      capability: state.activeCapability,
      prompt: state.prompt.trim().isNotEmpty
          ? state.prompt.trim()
          : state.activeCapability.name,
      creativeParams: params,
      status: AIJobStatus.processing,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    state = state.copyWith(
      isProcessing: true,
      activeJob: newJob,
      jobs: [newJob, ...state.jobs],
    );

    try {
      final completedJob = await aiService.executeJob(newJob, currentNodes);

      // Auto-dispatch spawned canvas nodes
      if (completedJob.status == AIJobStatus.completed) {
        // Keep the completed result usable if its source was deleted while
        // the asynchronous request was pending.
        final linkedSourceId =
            variantOfNodeId != null &&
                _ref
                    .read(documentNodesProvider)
                    .any((node) => node.id == variantOfNodeId)
            ? variantOfNodeId
            : null;
        if (completedJob.category == AICreativeCategory.videoAI) {
          final videoNode = aiService.spawnVideoNodeFromJob(
            completedJob,
            position: spawnCanvasPosition,
            variantOfNodeId: linkedSourceId,
          );
          nodesNotifier.addNode(videoNode);
          onNodeCreated?.call(videoNode);
        } else if (completedJob.resultAssetUrl != null ||
            completedJob.resultImageUrls.isNotEmpty) {
          final imgNode = aiService.spawnImageNodeFromJob(
            completedJob,
            position: spawnCanvasPosition,
            variantOfNodeId: linkedSourceId,
          );
          nodesNotifier.addNode(imgNode);
          onNodeCreated?.call(imgNode);
        }

        // Assistant proposals are parsed through the same allow-listed,
        // typed action model used by the canvas action provider. They are
        // surfaced to the caller; mutations still require an explicit
        // confirmation boundary in AICanvasActionExecutor.
        for (final proposedAction in completedJob.proposedActions) {
          try {
            final action = AICanvasAction.fromAssistant(proposedAction);
            onCanvasAction?.call(action);
          } on AICanvasActionValidationException {
            // Ignore malformed or unknown assistant proposals. The job
            // result remains usable and no document state is changed.
          }
        }
      }

      state = state.copyWith(
        isProcessing: false,
        activeJob: completedJob,
        jobs: state.jobs
            .map((j) => j.id == completedJob.id ? completedJob : j)
            .toList(),
      );

      return completedJob;
    } catch (err) {
      final failedJob = newJob.copyWith(
        status: AIJobStatus.failed,
        errorMessage: err.toString(),
        updatedAt: DateTime.now(),
      );

      state = state.copyWith(
        isProcessing: false,
        activeJob: failedJob,
        jobs: state.jobs
            .map((j) => j.id == failedJob.id ? failedJob : j)
            .toList(),
      );

      return failedJob;
    }
  }

  // removed: stale direct node mutation for agentArrange; typed proposals are surfaced above.
}

final aiCreativeEngineProvider =
    StateNotifierProvider<AICreativeEngineNotifier, AICreativeEngineState>((
      ref,
    ) {
      return AICreativeEngineNotifier(ref);
    });

class AIJobsNotifier extends StateNotifier<List<AIJob>> {
  final Ref _ref;

  AIJobsNotifier(this._ref) : super(const []);

  Future<AIJob> runJob({
    required String projectId,
    required AICapability capability,
    required String prompt,
  }) async {
    final job = await _ref
        .read(aiCreativeEngineProvider.notifier)
        .runJob(projectId: projectId, capability: capability, prompt: prompt);
    state = _ref.read(aiCreativeEngineProvider).jobs;
    return job;
  }
}

final aiJobsProvider = StateNotifierProvider<AIJobsNotifier, List<AIJob>>((
  ref,
) {
  return AIJobsNotifier(ref);
});
