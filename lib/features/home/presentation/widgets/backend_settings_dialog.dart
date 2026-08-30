import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/data/remote/supabase_service.dart';
import 'package:varian/features/ai/data/video_provider.dart';
import 'package:varian/features/canvas/state/autosave_controller.dart';

class BackendSettingsDialog extends ConsumerStatefulWidget {
  const BackendSettingsDialog({super.key});

  @override
  ConsumerState<BackendSettingsDialog> createState() =>
      _BackendSettingsDialogState();
}

class _BackendSettingsDialogState extends ConsumerState<BackendSettingsDialog> {
  late final TextEditingController _supabaseUrlCtrl;
  late final TextEditingController _supabaseKeyCtrl;
  late final TextEditingController _openAiKeyCtrl;
  late final TextEditingController _openAiBaseCtrl;
  late final TextEditingController _openAiModelCtrl;
  late final TextEditingController _openAiImageModelCtrl;
  late final TextEditingController _videoKeyCtrl;
  late final TextEditingController _videoBaseCtrl;
  late final TextEditingController _videoModelCtrl;
  late ImageApiMode _imageApiMode;
  late VideoProviderMode _videoProviderMode;
  late final TextEditingController _userNameCtrl;

  bool _isTestingSupabase = false;
  String? _supabaseTestResult;
  bool? _supabaseTestSuccess;
  bool _isTestingOpenAi = false;
  String? _openAiTestResult;
  bool? _openAiTestSuccess;
  bool _isTestingVideo = false;
  String? _videoTestResult;
  bool? _videoTestSuccess;
  List<String> _discoveredImageModels = const [];

  @override
  void initState() {
    super.initState();
    final cfg = ref.read(backendConfigProvider);
    _supabaseUrlCtrl = TextEditingController(text: cfg.supabaseUrl);
    _supabaseKeyCtrl = TextEditingController(text: cfg.supabaseAnonKey);
    _openAiKeyCtrl = TextEditingController(text: cfg.openAiApiKey);
    _openAiBaseCtrl = TextEditingController(text: cfg.openAiBaseUrl);
    _openAiModelCtrl = TextEditingController(text: cfg.openAiModel);
    _openAiImageModelCtrl = TextEditingController(text: cfg.openAiImageModel);
    _videoKeyCtrl = TextEditingController(text: cfg.videoApiKey);
    _videoBaseCtrl = TextEditingController(text: cfg.videoApiBaseUrl);
    _videoModelCtrl = TextEditingController(text: cfg.videoModel);
    _imageApiMode = cfg.imageApiMode;
    _videoProviderMode = cfg.videoProviderMode;
    _userNameCtrl = TextEditingController(text: cfg.currentUserName);
  }

  @override
  void dispose() {
    _supabaseUrlCtrl.dispose();
    _supabaseKeyCtrl.dispose();
    _openAiKeyCtrl.dispose();
    _openAiBaseCtrl.dispose();
    _openAiModelCtrl.dispose();
    _openAiImageModelCtrl.dispose();
    _videoKeyCtrl.dispose();
    _videoBaseCtrl.dispose();
    _videoModelCtrl.dispose();
    _userNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _runSupabaseTest() async {
    setState(() {
      _isTestingSupabase = true;
      _supabaseTestResult = null;
      _supabaseTestSuccess = null;
    });
    final (ok, error) = await testSupabaseConnection(
      url: _supabaseUrlCtrl.text,
      publishableKey: _supabaseKeyCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _isTestingSupabase = false;
      _supabaseTestSuccess = ok;
      _supabaseTestResult = ok
          ? 'Connected successfully'
          : (error ?? 'Connection failed');
    });
  }

  Future<void> _runOpenAiTest() async {
    setState(() {
      _isTestingOpenAi = true;
      _openAiTestResult = null;
      _openAiTestSuccess = null;
      _discoveredImageModels = const [];
    });
    final tempConfig = BackendConfig(
      openAiApiKey: _openAiKeyCtrl.text.trim(),
      openAiBaseUrl: _openAiBaseCtrl.text.trim().isEmpty
          ? 'https://api.openai.com/v1'
          : _openAiBaseCtrl.text.trim(),
      openAiModel: _openAiModelCtrl.text.trim().isEmpty
          ? 'gpt-4o-mini'
          : _openAiModelCtrl.text.trim(),
      openAiImageModel: _openAiImageModelCtrl.text.trim().isEmpty
          ? 'gpt-image-2'
          : _openAiImageModelCtrl.text.trim(),
      imageApiMode: _imageApiMode,
    );

    final (ok, error) = await tempConfig.testOpenAiConnection();
    final imageModels = ok
        ? await tempConfig.discoverImageModels()
        : const <String>[];
    if (!mounted) return;
    setState(() {
      _isTestingOpenAi = false;
      _discoveredImageModels = imageModels;
      _openAiTestSuccess = ok;
      _openAiTestResult = ok
          ? imageModels.isEmpty
                ? 'API connected. No image model advertised; verify the manual image model name.'
                : 'API connected. Found ${imageModels.length} image model(s).'
          : (error ?? 'API test failed');
    });
  }

  Future<void> _runVideoTest() async {
    setState(() {
      _isTestingVideo = true;
      _videoTestResult = null;
      _videoTestSuccess = null;
    });
    try {
      final tempConfig = BackendConfig(
        openAiApiKey: _openAiKeyCtrl.text.trim(),
        openAiBaseUrl: _openAiBaseCtrl.text.trim().isEmpty
            ? 'https://api.openai.com/v1'
            : _openAiBaseCtrl.text.trim(),
        videoApiKey: _videoKeyCtrl.text.trim(),
        videoApiBaseUrl: _videoBaseCtrl.text.trim(),
        videoModel: _videoModelCtrl.text.trim(),
        videoProviderMode: _videoProviderMode,
      );
      if (!tempConfig.isVideoConfigured) {
        throw const FormatException(
          'Configure a video API key, valid video base URL, and video model first.',
        );
      }
      if (_videoProviderMode == VideoProviderMode.ffmpeg) {
        throw const FormatException(
          'FFmpeg fallback is not available in this build.',
        );
      }
      final provider = OpenAiVideosProviderClient(
        baseUrl: tempConfig.effectiveVideoBaseUrl,
        apiKey: tempConfig.effectiveVideoApiKey,
        model: tempConfig.videoModel,
      );
      final (ok, error) = await provider.testConnection();
      if (!mounted) return;
      setState(() {
        _isTestingVideo = false;
        _videoTestSuccess = ok;
        _videoTestResult = ok
            ? (error ?? 'Video API reachable. No video job was created.')
            : (error ?? 'Video API test failed.');
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _isTestingVideo = false;
        _videoTestSuccess = false;
        _videoTestResult = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isTestingVideo = false;
        _videoTestSuccess = false;
        _videoTestResult = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    final size = MediaQuery.sizeOf(context);
    final width = (size.width - 32).clamp(280.0, 540.0);
    return FDialog(
      semanticsLabel: 'Backend and live integrations',
      constraints: BoxConstraints(minWidth: 280, maxWidth: width),
      builder: (context, style) => SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.settings_ethernet,
                      color: tokens.accent,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'BACKEND & LIVE INTEGRATIONS',
                        style: style.titleTextStyle,
                      ),
                    ),
                    UiIconButton(
                      icon: Icons.close,
                      tooltip: 'Close backend settings',
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _buildSectionHeader('COLLABORATION USER IDENTITY'),
                const SizedBox(height: 8),
                _buildField(
                  'Your Display Name',
                  _userNameCtrl,
                  'e.g. Alex Doe',
                ),
                const SizedBox(height: 16),
                _buildSectionHeaderWithAction(
                  'SUPABASE BACKEND (REALTIME & CLOUD DB)',
                  'Test Connection',
                  _isTestingSupabase ? null : _runSupabaseTest,
                  _isTestingSupabase,
                ),
                const SizedBox(height: 8),
                _buildField(
                  'Supabase Project URL',
                  _supabaseUrlCtrl,
                  'https://your-project.supabase.co',
                ),
                const SizedBox(height: 8),
                _buildField(
                  'Anon Public Key',
                  _supabaseKeyCtrl,
                  'eyJhbGciOi...',
                  obscure: true,
                ),
                if (_supabaseTestResult != null) ...[
                  const SizedBox(height: 6),
                  _buildTestBanner(
                    _supabaseTestSuccess == true,
                    _supabaseTestResult!,
                  ),
                ],
                const SizedBox(height: 16),
                _buildSectionHeaderWithAction(
                  'AI SYNTHESIS PROVIDER (OPENAI / OLLAMA)',
                  'Test AI API',
                  _isTestingOpenAi ? null : _runOpenAiTest,
                  _isTestingOpenAi,
                ),
                const SizedBox(height: 8),
                _buildField(
                  'API Key',
                  _openAiKeyCtrl,
                  'sk-proj-...',
                  obscure: true,
                ),
                const SizedBox(height: 8),
                _buildField(
                  'API Base URL',
                  _openAiBaseCtrl,
                  'https://api.openai.com/v1 or http://localhost:11434/v1',
                ),
                const SizedBox(height: 8),
                _buildField(
                  'Chat Model Identifier',
                  _openAiModelCtrl,
                  'gpt-4o-mini / llama3.2',
                ),
                const SizedBox(height: 8),
                _buildField(
                  'Image Generator Model',
                  _openAiImageModelCtrl,
                  'gpt-image-2 / dall-e-3 / flux / custom-combo',
                ),
                const SizedBox(height: 8),
                UiSelect<ImageApiMode>(
                  label: 'Image API Mode',
                  hint: 'Choose how the provider receives image requests',
                  items: const {
                    'Auto (recommended)': ImageApiMode.auto,
                    'Responses': ImageApiMode.responses,
                    'Chat Completions': ImageApiMode.chatCompletions,
                    'Images Generations': ImageApiMode.imagesGenerations,
                  },

                  value: _imageApiMode,
                  onChanged: (mode) {
                    if (mode == null) return;
                    setState(() {
                      _imageApiMode = mode;
                    });
                  },
                ),
                if (_discoveredImageModels.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  UiSelect<String>(
                    label: 'Detected Image Models',
                    hint: 'Select a detected image model',
                    items: {
                      for (final model in _discoveredImageModels) model: model,
                    },
                    value:
                        _discoveredImageModels.contains(
                          _openAiImageModelCtrl.text.trim(),
                        )
                        ? _openAiImageModelCtrl.text.trim()
                        : null,
                    onChanged: (model) {
                      if (model == null) return;
                      setState(() {
                        _openAiImageModelCtrl.text = model;
                      });
                    },
                  ),
                ],
                const SizedBox(height: 16),
                _buildSectionHeaderWithAction(
                  'VIDEO GENERATION PROVIDER',
                  'Test Video API',
                  _isTestingVideo ? null : _runVideoTest,
                  _isTestingVideo,
                ),
                const SizedBox(height: 8),
                UiSelect<VideoProviderMode>(
                  label: 'Video Provider Mode',
                  hint: 'Use an OpenAI-compatible Videos API',
                  items: const {
                    'OpenAI-compatible Videos API':
                        VideoProviderMode.openAiVideos,
                  },

                  value: _videoProviderMode,
                  onChanged: (mode) {
                    if (mode == null) return;
                    setState(() => _videoProviderMode = mode);
                  },
                ),
                const SizedBox(height: 8),
                _buildField(
                  'Video API Key (optional override)',
                  _videoKeyCtrl,
                  'Uses general API key when empty',
                  obscure: true,
                ),
                const SizedBox(height: 8),
                _buildField(
                  'Video API Base URL (optional override)',
                  _videoBaseCtrl,
                  'Uses general base URL when empty',
                ),
                const SizedBox(height: 8),
                _buildField(
                  'Video Model Identifier',
                  _videoModelCtrl,
                  'sora-2 / provider-video-model',
                ),
                const SizedBox(height: 6),
                Text(
                  'OpenAI-compatible does not guarantee video support. The provider must implement POST /videos with input_reference, seconds, and size. Empty video key/base uses the general AI settings. Web API keys remain visible in the browser session.',
                  style: TextStyle(fontSize: 11, color: tokens.warning),
                ),
                if (_videoTestResult != null) ...[
                  const SizedBox(height: 6),
                  _buildTestBanner(
                    _videoTestSuccess == true,
                    _videoTestResult!,
                  ),
                ],
                if (ref.watch(backendConfigProvider).webEndpointWarning
                    case final warning?) ...[
                  const SizedBox(height: 6),
                  _buildTestBanner(false, warning),
                ],
                if (_openAiTestResult != null) ...[
                  const SizedBox(height: 6),
                  _buildTestBanner(
                    _openAiTestSuccess == true,
                    _openAiTestResult!,
                  ),
                ],
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    UiButton(
                      onPressed: () => Navigator.pop(context),
                      variant: FButtonVariant.ghost,
                      child: const Text('Cancel'),
                    ),
                    UiButton(
                      onPressed: () async {
                        try {
                          final updatedConfig = BackendConfig(
                            supabaseUrl: _supabaseUrlCtrl.text.trim(),
                            supabaseAnonKey: _supabaseKeyCtrl.text.trim(),
                            openAiApiKey: _openAiKeyCtrl.text.trim(),
                            openAiBaseUrl: _openAiBaseCtrl.text.trim().isEmpty
                                ? 'https://api.openai.com/v1'
                                : _openAiBaseCtrl.text.trim(),
                            openAiModel: _openAiModelCtrl.text.trim().isEmpty
                                ? 'gpt-4o-mini'
                                : _openAiModelCtrl.text.trim(),
                            openAiImageModel:
                                _openAiImageModelCtrl.text.trim().isEmpty
                                ? 'gpt-image-2'
                                : _openAiImageModelCtrl.text.trim(),
                            imageApiMode: _imageApiMode,
                            videoApiKey: _videoKeyCtrl.text.trim(),
                            videoApiBaseUrl: _videoBaseCtrl.text.trim(),
                            videoModel: _videoModelCtrl.text.trim(),
                            videoProviderMode: _videoProviderMode,
                            currentUserName: _userNameCtrl.text.trim().isEmpty
                                ? 'Architect'
                                : _userNameCtrl.text.trim(),
                          );
                          await ref
                              .read(backendConfigProvider.notifier)
                              .saveConfig(updatedConfig);
                          await initializeSupabaseFromConfig(
                            url: updatedConfig.supabaseUrl,
                            publishableKey: updatedConfig.supabaseAnonKey,
                          );
                          ref.invalidate(supabaseClientProvider);
                          ref.invalidate(supabaseSyncServiceProvider);
                          if (!context.mounted) return;

                          showUiToast(
                            context,
                            'Backend configuration saved and applied.',
                            variant: UiToastVariant.success,
                          );
                          Navigator.pop(context);
                        } on FormatException catch (error) {
                          if (!context.mounted) return;
                          setState(() {
                            _videoTestSuccess = false;
                            _videoTestResult = error.message;
                          });
                        }
                      },
                      prefix: const Icon(Icons.save_outlined),
                      child: const Text('Save & Apply'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) => UiSectionHeader(title: title);

  Widget _buildSectionHeaderWithAction(
    String title,
    String action,
    VoidCallback? onPressed,
    bool loading,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      final button = UiButton(
        onPressed: onPressed,
        variant: FButtonVariant.ghost,
        size: FButtonSizeVariant.sm,
        prefix: loading
            ? const SizedBox(width: 12, height: 12, child: FCircularProgress())
            : const Icon(Icons.speed_outlined),
        child: Text(action),
      );
      if (constraints.maxWidth < 380) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UiSectionHeader(title: title),
            button,
          ],
        );
      }
      return UiSectionHeader(title: title, trailing: button);
    },
  );

  Widget _buildField(
    String label,
    TextEditingController controller,
    String hint, {
    bool obscure = false,
  }) {
    return UiTextField(
      controller: controller,
      label: label,
      hint: hint,
      obscureText: obscure,
    );
  }

  Widget _buildTestBanner(bool success, String message) {
    final tokens = context.theme.appTokens;
    final color = success ? tokens.success : tokens.danger;
    return UiSurface(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      color: color.withValues(alpha: 0.12),
      child: Row(
        children: [
          Icon(
            success ? Icons.check_circle_outline : Icons.error_outline,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
