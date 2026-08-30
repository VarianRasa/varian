enum AIJobStatus { queued, processing, completed, failed }

enum AICreativeCategory {
  generation,
  generativeEditing,
  visualTransformation,
  enhancement,
  compositionAI,
  videoAI,
  aiAssistant,
}

enum AICapability {
  // 1. Generation
  textToImage,
  sketchToImage,
  imageToImage,
  imageToVideo,
  referenceToImage,

  // 2. Generative Editing
  inpainting,
  outpainting,
  replaceObject,
  removeObject,
  addObject,
  backgroundReplace,

  // 3. Visual Transformation
  styleTransfer,
  materialTransfer,
  relighting,
  recolor,
  restyle,

  // 4. Enhancement
  upscale,
  denoise,
  sharpen,
  restore,
  detailEnhancement,

  // 5. Composition AI
  populate,
  compositionRemove,
  rearrange,
  expandScene,
  smartCutout,

  // 6. Video AI
  videoFromImage,
  firstLastFrame,
  cameraMotion,
  animateObject,
  videoRestyle,

  // 7. AI Assistant
  understandCanvas,
  understandSelection,
  callTools,
  agentGenerate,
  agentEdit,
  agentArrange,

  // Legacy / Workflow
  summarizeNotes,
  promptToDiagram,
}

class AICreativeParams {
  final String? negativePrompt;
  final String? stylePreset;
  final double denoisingStrength;
  final double guidanceScale;
  final int seed;
  final String? controlNetType;
  final double controlNetStrength;
  final String? sourceImageBase64;
  final String? sourceImageUrl;
  final String? maskImageBase64;
  final String? referenceImageUrl;
  final String? secondFrameImageUrl;
  final String? cameraMotionType;
  final int upscaleFactor;
  final String? materialType;
  final String? relightingPreset;
  final String? entourageCategory;
  final Map<String, dynamic> extraConfig;

  const AICreativeParams({
    this.negativePrompt,
    this.stylePreset,
    this.denoisingStrength = 0.75,
    this.guidanceScale = 7.5,
    this.seed = -1,
    this.controlNetType,
    this.controlNetStrength = 1.0,
    this.sourceImageBase64,
    this.sourceImageUrl,
    this.maskImageBase64,
    this.referenceImageUrl,
    this.secondFrameImageUrl,
    this.cameraMotionType,
    this.upscaleFactor = 2,
    this.materialType,
    this.relightingPreset,
    this.entourageCategory,
    this.extraConfig = const {},
  });

  Map<String, dynamic> toJson() => {
    'negativePrompt': negativePrompt,
    'stylePreset': stylePreset,
    'denoisingStrength': denoisingStrength,
    'guidanceScale': guidanceScale,
    'seed': seed,
    'controlNetType': controlNetType,
    'controlNetStrength': controlNetStrength,
    'sourceImageBase64': sourceImageBase64,
    'sourceImageUrl': sourceImageUrl,
    'maskImageBase64': maskImageBase64,
    'referenceImageUrl': referenceImageUrl,
    'secondFrameImageUrl': secondFrameImageUrl,
    'cameraMotionType': cameraMotionType,
    'upscaleFactor': upscaleFactor,
    'materialType': materialType,
    'relightingPreset': relightingPreset,
    'entourageCategory': entourageCategory,
    'extraConfig': extraConfig,
  };

  factory AICreativeParams.fromJson(
    Map<String, dynamic> json,
  ) => AICreativeParams(
    negativePrompt: json['negativePrompt'] as String?,
    stylePreset: json['stylePreset'] as String?,
    denoisingStrength: (json['denoisingStrength'] as num?)?.toDouble() ?? 0.75,
    guidanceScale: (json['guidanceScale'] as num?)?.toDouble() ?? 7.5,
    seed: (json['seed'] as num?)?.toInt() ?? -1,
    controlNetType: json['controlNetType'] as String?,
    controlNetStrength: (json['controlNetStrength'] as num?)?.toDouble() ?? 1.0,
    sourceImageBase64: json['sourceImageBase64'] as String?,
    sourceImageUrl: json['sourceImageUrl'] as String?,
    maskImageBase64: json['maskImageBase64'] as String?,
    referenceImageUrl: json['referenceImageUrl'] as String?,
    secondFrameImageUrl: json['secondFrameImageUrl'] as String?,
    cameraMotionType: json['cameraMotionType'] as String?,
    upscaleFactor: (json['upscaleFactor'] as num?)?.toInt() ?? 2,
    materialType: json['materialType'] as String?,
    relightingPreset: json['relightingPreset'] as String?,
    entourageCategory: json['entourageCategory'] as String?,
    extraConfig: json['extraConfig'] as Map<String, dynamic>? ?? const {},
  );
}

class AIAssistantAction {
  final String
  actionType; // 'create_node', 'transform_node', 'delete_node', 'add_layer', 'apply_filter'
  final Map<String, dynamic> payload;
  final String description;

  const AIAssistantAction({
    required this.actionType,
    required this.payload,
    required this.description,
  });

  Map<String, dynamic> toJson() => {
    'actionType': actionType,
    'payload': payload,
    'description': description,
  };

  factory AIAssistantAction.fromJson(Map<String, dynamic> json) =>
      AIAssistantAction(
        actionType: json['actionType'] as String? ?? '',
        payload: json['payload'] as Map<String, dynamic>? ?? const {},
        description: json['description'] as String? ?? '',
      );
}

class AIJob {
  final String id;
  final String projectId;
  final AICapability capability;
  final String prompt;
  final AICreativeParams? creativeParams;
  final AIJobStatus status;
  final bool isSimulated;
  final String? resultText;
  final String? resultAssetUrl;
  final String? resultVideoPath;
  final String? resultVideoUrl;
  final String? resultVideoReference;
  final List<String> resultImageUrls;
  final List<AIAssistantAction> proposedActions;
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime updatedAt;

  const AIJob({
    required this.id,
    required this.projectId,
    required this.capability,
    required this.prompt,
    this.creativeParams,
    this.status = AIJobStatus.queued,
    this.isSimulated = false,
    this.resultText,
    this.resultAssetUrl,
    this.resultVideoPath,
    this.resultVideoUrl,
    this.resultVideoReference,
    this.resultImageUrls = const [],
    this.proposedActions = const [],
    this.errorMessage,
    required this.createdAt,
    required this.updatedAt,
  });

  AICreativeCategory get category {
    switch (capability) {
      case AICapability.textToImage:
      case AICapability.sketchToImage:
      case AICapability.imageToImage:
      case AICapability.referenceToImage:
        return AICreativeCategory.generation;

      case AICapability.inpainting:
      case AICapability.outpainting:
      case AICapability.replaceObject:
      case AICapability.removeObject:
      case AICapability.addObject:
      case AICapability.backgroundReplace:
        return AICreativeCategory.generativeEditing;

      case AICapability.styleTransfer:
      case AICapability.materialTransfer:
      case AICapability.relighting:
      case AICapability.recolor:
      case AICapability.restyle:
        return AICreativeCategory.visualTransformation;

      case AICapability.upscale:
      case AICapability.denoise:
      case AICapability.sharpen:
      case AICapability.restore:
      case AICapability.detailEnhancement:
        return AICreativeCategory.enhancement;

      case AICapability.populate:
      case AICapability.compositionRemove:
      case AICapability.rearrange:
      case AICapability.expandScene:
      case AICapability.smartCutout:
        return AICreativeCategory.compositionAI;

      case AICapability.imageToVideo:
      case AICapability.videoFromImage:
      case AICapability.firstLastFrame:
      case AICapability.cameraMotion:
      case AICapability.animateObject:
      case AICapability.videoRestyle:
        return AICreativeCategory.videoAI;

      case AICapability.understandCanvas:
      case AICapability.understandSelection:
      case AICapability.callTools:
      case AICapability.agentGenerate:
      case AICapability.agentEdit:
      case AICapability.agentArrange:
      case AICapability.summarizeNotes:
      case AICapability.promptToDiagram:
        return AICreativeCategory.aiAssistant;
    }
  }

  AIJob copyWith({
    String? id,
    String? projectId,
    AICapability? capability,
    String? prompt,
    AICreativeParams? creativeParams,
    AIJobStatus? status,
    bool? isSimulated,
    String? resultText,
    String? resultAssetUrl,
    String? resultVideoPath,
    String? resultVideoUrl,
    String? resultVideoReference,
    List<String>? resultImageUrls,
    List<AIAssistantAction>? proposedActions,
    String? errorMessage,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return AIJob(
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      capability: capability ?? this.capability,
      prompt: prompt ?? this.prompt,
      creativeParams: creativeParams ?? this.creativeParams,
      status: status ?? this.status,
      isSimulated: isSimulated ?? this.isSimulated,
      resultText: resultText ?? this.resultText,
      resultAssetUrl: resultAssetUrl ?? this.resultAssetUrl,
      resultVideoPath: resultVideoPath ?? this.resultVideoPath,
      resultVideoUrl: resultVideoUrl ?? this.resultVideoUrl,
      resultVideoReference: resultVideoReference ?? this.resultVideoReference,
      resultImageUrls: resultImageUrls ?? this.resultImageUrls,
      proposedActions: proposedActions ?? this.proposedActions,
      errorMessage: errorMessage ?? this.errorMessage,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'projectId': projectId,
    'capability': capability.name,
    'prompt': prompt,
    'creativeParams': creativeParams?.toJson(),
    'status': status.name,
    'isSimulated': isSimulated,
    'resultText': resultText,
    'resultAssetUrl': resultAssetUrl,
    'resultVideoPath': resultVideoPath,
    'resultVideoUrl': resultVideoUrl,
    'resultVideoReference': resultVideoReference,
    'resultImageUrls': resultImageUrls,
    'proposedActions': proposedActions.map((a) => a.toJson()).toList(),
    'errorMessage': errorMessage,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory AIJob.fromJson(Map<String, dynamic> json) {
    return AIJob(
      id: json['id'] as String,
      projectId: json['projectId'] as String,
      capability: AICapability.values.firstWhere(
        (e) => e.name == json['capability'],
        orElse: () => AICapability.textToImage,
      ),
      prompt: json['prompt'] as String? ?? '',
      creativeParams: json['creativeParams'] != null
          ? AICreativeParams.fromJson(
              json['creativeParams'] as Map<String, dynamic>,
            )
          : null,
      status: AIJobStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => AIJobStatus.queued,
      ),
      isSimulated: json['isSimulated'] as bool? ?? false,
      resultText: json['resultText'] as String?,
      resultAssetUrl: json['resultAssetUrl'] as String?,
      resultVideoPath: json['resultVideoPath'] as String?,
      resultVideoUrl: json['resultVideoUrl'] as String?,
      resultVideoReference: json['resultVideoReference'] as String?,
      resultImageUrls:
          (json['resultImageUrls'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      proposedActions:
          (json['proposedActions'] as List<dynamic>?)
              ?.map(
                (a) => AIAssistantAction.fromJson(a as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      errorMessage: json['errorMessage'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }
}
